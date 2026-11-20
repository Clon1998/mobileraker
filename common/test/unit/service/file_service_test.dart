/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:common/data/dto/files/folder.dart';
import 'package:common/data/dto/files/gcode_file.dart';
import 'package:common/data/dto/files/generic_file.dart';
import 'package:common/data/dto/files/moonraker/file_action_response.dart';
import 'package:common/data/enums/file_action_enum.dart';
import 'package:common/data/enums/sort_kind_enum.dart';
import 'package:common/data/enums/sort_mode_enum.dart';
import 'package:common/data/model/hive/folder_cache_entry.dart';
import 'package:common/data/model/file_operation.dart';
import 'package:common/data/model/sort_configuration.dart';
import 'package:common/exceptions/file_fetch_exception.dart';
import 'package:common/network/dio_provider.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/moonraker/file_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:test_support/test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    setUpTestLogger();
    await openTestHiveBoxes();
    // The folder cache (HiveFolderCacheStorage) in memory.
    void register<T>(TypeAdapter<T> adapter) {
      if (!Hive.isAdapterRegistered(adapter.typeId)) Hive.registerAdapter<T>(adapter);
    }

    register(FolderCacheEntryAdapter());
    register(CachedFolderAdapter());
    register(CachedGCodeFileAdapter());
    register(CachedGenericFileAdapter());
    register(CachedGCodeThumbnailAdapter());
    await Hive.openBox<FolderCacheEntry>('fileContentCache', bytes: Uint8List(0));
  });
  tearDown(() async {
    await clearTestHiveBoxes();
    await Hive.box<FolderCacheEntry>('fileContentCache').clear();
  });

  const uuid = 'test-machine';

  late FakeJsonRpcClient rpc;
  late StreamController<Map<String, dynamic>> fileListChanged;
  late _FakeHttpAdapter http;

  Map<String, dynamic> fileJson(String name, {double modified = 1, int size = 10}) => {
    'filename': name,
    'modified': modified,
    'size': size,
    'permissions': 'rw',
  };

  Map<String, dynamic> dirJson(String name) => {'dirname': name, 'modified': 1.0, 'size': 4096, 'permissions': 'rw'};

  Map<String, dynamic> itemJson(String root, String path) => {
    'root': root,
    'path': path,
    'modified': 1.0,
    'size': 10,
    'permissions': 'rw',
  };

  Map<String, dynamic> actionJson(String action, String root, String path, {String? sourcePath}) => {
    'action': action,
    'item': itemJson(root, path),
    if (sourcePath != null) 'source_item': itemJson(root, sourcePath),
  };

  ProviderContainer makeContainer({Map<String, Map<String, dynamic> Function(dynamic params)> responses = const {}}) {
    rpc = FakeJsonRpcClient(responses: {...responses});
    fileListChanged = StreamController.broadcast();
    addTearDown(fileListChanged.close);
    http = _FakeHttpAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://printer.local'))..httpClientAdapter = http;

    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        jrpcClientProvider(uuid).overrideWithValue(rpc),
        jrpcClientStateProvider(uuid).overrideWith((ref) async => ClientState.connected),
        jrpcMethodEventProvider(uuid, 'notify_filelist_changed').overrideWith((ref) => fileListChanged.stream),
        dioClientProvider(uuid).overrideWithValue(dio),
      ],
    );
    return container;
  }

  /// The service, kept alive for the test.
  FileService serviceOf(ProviderContainer container) {
    container.listen(fileServiceProvider(uuid), (_, _) {});
    return container.read(fileServiceProvider(uuid));
  }

  JRpcError rpcError(String message) => JRpcError(400, message);

  group('fetchRoots', () {
    test('reads the roots, the client wraps the list', () async {
      final service = serviceOf(
        makeContainer(
          responses: {
            'server.files.roots': (_) => {
              'list': [
                {'name': 'gcodes', 'path': '/home/pi/printer_data/gcodes', 'permissions': 'rw'},
                {'name': 'config', 'path': '/home/pi/printer_data/config', 'permissions': 'rw'},
              ],
            },
          },
        ),
      );

      final roots = await service.fetchRoots();

      expect(roots.map((r) => r.name), ['gcodes', 'config']);
    });
  });

  group('fetchDirectoryInfo', () {
    test('requests the directory with the extended flag', () async {
      final service = serviceOf(makeContainer());

      await service.fetchDirectoryInfo('gcodes/parts', true);

      expect(rpc.calls.single.method, 'server.files.get_directory');
      expect(rpc.calls.single.params, {'path': 'gcodes/parts', 'extended': true});
    });

    test('the extended flag is off by default', () async {
      final service = serviceOf(makeContainer());

      await service.fetchDirectoryInfo('gcodes');

      expect(rpc.calls.single.params, {'path': 'gcodes', 'extended': false});
    });

    test('in gcodes: G-code files become GCodeFiles, backups and archives GenericFiles, the rest is dropped', () async {
      final service = serviceOf(
        makeContainer(
          responses: {
            'server.files.get_directory': (_) => {
              'dirs': [dirJson('parts')],
              'files': [
                fileJson('benchy.gcode'),
                fileJson('CUBE.GCO'),
                fileJson('old.gcode.bak'),
                fileJson('bundle.zip'),
                fileJson('model.stl'),
                fileJson('notes.txt'),
              ],
            },
          },
        ),
      );

      final content = await service.fetchDirectoryInfo('gcodes');

      expect(content.folderPath, 'gcodes');
      expect(content.folders.map((f) => f.name), ['parts']);
      expect(content.folders.single.parentPath, 'gcodes');
      expect(content.files.map((f) => f.name), ['benchy.gcode', 'CUBE.GCO', 'old.gcode.bak', 'bundle.zip']);
      expect(content.files.map((f) => f is GCodeFile), [true, true, false, false]);
      expect(content.files.first.parentPath, 'gcodes');
    });

    test('in config: config, text, image, backup and archive files are listed', () async {
      final service = serviceOf(
        makeContainer(
          responses: {
            'server.files.get_directory': (_) => {
              'files': [
                for (final name in [
                  'printer.cfg',
                  'moonraker.conf',
                  'readme.md',
                  'klippy.log',
                  'data.json',
                  'settings.yaml',
                  'mesh.png',
                  'printer.cfg.bak',
                  'backup.tar',
                  'firmware.bin',
                  'model.stl',
                ])
                  fileJson(name),
              ],
            },
          },
        ),
      );

      final content = await service.fetchDirectoryInfo('config');

      expect(content.files.map((f) => f.name), [
        'printer.cfg',
        'moonraker.conf',
        'readme.md',
        'klippy.log',
        'data.json',
        'settings.yaml',
        'mesh.png',
        'printer.cfg.bak',
        'backup.tar',
      ]);
      expect(content.files, everyElement(isA<GenericFile>()));
    });

    test('in timelapse: only videos are listed', () async {
      final service = serviceOf(
        makeContainer(
          responses: {
            'server.files.get_directory': (_) => {
              'files': [fileJson('benchy.mp4'), fileJson('frame_001.jpg')],
            },
          },
        ),
      );

      final content = await service.fetchDirectoryInfo('timelapse');

      expect(content.files.map((f) => f.name), ['benchy.mp4']);
    });

    test('other roots list every file', () async {
      final service = serviceOf(
        makeContainer(
          responses: {
            'server.files.get_directory': (_) => {
              'files': [fileJson('a.stl'), fileJson('b.bin'), fileJson('c.gcode')],
            },
          },
        ),
      );

      final content = await service.fetchDirectoryInfo('docs');

      expect(content.files.map((f) => f.name), ['a.stl', 'b.bin', 'c.gcode']);
      expect(content.files.last, isA<GCodeFile>());
    });

    test('hidden folders are dropped, hidden files are left to the UI filter', () async {
      final service = serviceOf(
        makeContainer(
          responses: {
            'server.files.get_directory': (_) => {
              'dirs': [dirJson('.thumbs'), dirJson('parts')],
              'files': [fileJson('.hidden.gcode'), fileJson('visible.gcode')],
            },
          },
        ),
      );

      final content = await service.fetchDirectoryInfo('gcodes');

      expect(content.folders.map((f) => f.name), ['parts']);
      expect(content.files.map((f) => f.name), ['.hidden.gcode', 'visible.gcode']);
    });

    test('a response without dirs or files is an empty folder', () async {
      final service = serviceOf(makeContainer(responses: {'server.files.get_directory': (_) => {}}));

      final content = await service.fetchDirectoryInfo('gcodes/empty');

      expect(content.isEmpty, isTrue);
      expect(content.folderPath, 'gcodes/empty');
    });

    test('a JSON-RPC error becomes a FileFetchException with the path', () async {
      final service = serviceOf(
        makeContainer(responses: {'server.files.get_directory': (_) => throw rpcError('Directory does not exist')}),
      );

      await expectLater(
        service.fetchDirectoryInfo('gcodes/missing'),
        throwsA(isA<FileFetchException>().having((e) => e.reqPath, 'reqPath', 'gcodes/missing')),
      );
    });

    test('in gcodes: files that only end with the letters of an extension are dropped', () async {
      final service = serviceOf(
        makeContainer(
          responses: {
            'server.files.get_directory': (_) => {
              'files': [fileJson('photo.jpg'), fileJson('vector.svg'), fileJson('catalog')],
            },
          },
        ),
      );

      final content = await service.fetchDirectoryInfo('gcodes');

      expect(content.files, isEmpty);
    });
  });

  group('getGCodeMetadata', () {
    test('requests the metadata and puts the file below the gcodes root', () async {
      final service = serviceOf(
        makeContainer(
          responses: {
            'server.files.metadata': (_) => {
              'filename': 'parts/benchy.gcode',
              'modified': 100.0,
              'size': 2048,
              'slicer': 'PrusaSlicer',
              'estimated_time': 3600.0,
            },
          },
        ),
      );

      final file = await service.getGCodeMetadata('parts/benchy.gcode');

      expect(rpc.calls.single.method, 'server.files.metadata');
      expect(rpc.calls.single.params, {'filename': 'parts/benchy.gcode'});
      expect(file.name, 'benchy.gcode');
      expect(file.parentPath, 'gcodes/parts');
      expect(file.slicer, 'PrusaSlicer');
      expect(file.estimatedTime, 3600.0);
    });

    test('a file in the root has the gcodes root as parent', () async {
      final service = serviceOf(
        makeContainer(
          responses: {
            'server.files.metadata': (_) => {'filename': 'cube.gcode', 'modified': 1.0, 'size': 1},
          },
        ),
      );

      final file = await service.getGCodeMetadata('cube.gcode');

      expect(file.parentPath, 'gcodes');
      expect(file.absolutPath, 'gcodes/cube.gcode');
    });

    test('without metadata it returns a placeholder file', () async {
      final service = serviceOf(
        makeContainer(
          responses: {'server.files.metadata': (_) => throw rpcError('Metadata not available for <parts/new.gcode>')},
        ),
      );

      final file = await service.getGCodeMetadata('parts/new.gcode');

      expect(file.name, 'new.gcode');
      expect(file.parentPath, 'gcodes/parts');
      expect(file.modified, -1);
      expect(file.size, -1);
    });

    test('other errors become a FileFetchException', () async {
      final service = serviceOf(
        makeContainer(responses: {'server.files.metadata': (_) => throw rpcError('Internal error')}),
      );

      await expectLater(service.getGCodeMetadata('x.gcode'), throwsA(isA<FileFetchException>()));
    });
  });

  group('file actions', () {
    Map<String, dynamic> Function(dynamic) answer(String action, String path) =>
        (_) => actionJson(action, path.split('/').first, path.split('/').skip(1).join('/'));

    test('createDir', () async {
      final service = serviceOf(
        makeContainer(responses: {'server.files.post_directory': answer('create_dir', 'gcodes/new')}),
      );

      final res = await service.createDir('gcodes/new');

      expect(rpc.calls.single.method, 'server.files.post_directory');
      expect(rpc.calls.single.params, {'path': 'gcodes/new'});
      expect(res.action, FileAction.create_dir);
      expect(res.item.fullPath, 'gcodes/new');
    });

    test('deleteFile', () async {
      final service = serviceOf(
        makeContainer(responses: {'server.files.delete_file': answer('delete_file', 'gcodes/a.gcode')}),
      );

      final res = await service.deleteFile('gcodes/a.gcode');

      expect(rpc.calls.single.method, 'server.files.delete_file');
      expect(rpc.calls.single.params, {'path': 'gcodes/a.gcode'});
      expect(res.action, FileAction.delete_file);
    });

    test('deleteDirForced deletes with force', () async {
      final service = serviceOf(
        makeContainer(responses: {'server.files.delete_directory': answer('delete_dir', 'gcodes/old')}),
      );

      final res = await service.deleteDirForced('gcodes/old');

      expect(rpc.calls.single.method, 'server.files.delete_directory');
      expect(rpc.calls.single.params, {'path': 'gcodes/old', 'force': true});
      expect(res.action, FileAction.delete_dir);
    });

    test('moveFile', () async {
      final service = serviceOf(
        makeContainer(responses: {'server.files.move': answer('move_file', 'gcodes/b/a.gcode')}),
      );

      final res = await service.moveFile('gcodes/a.gcode', 'gcodes/b/a.gcode');

      expect(rpc.calls.single.method, 'server.files.move');
      expect(rpc.calls.single.params, {'source': 'gcodes/a.gcode', 'dest': 'gcodes/b/a.gcode'});
      expect(res.item.fullPath, 'gcodes/b/a.gcode');
    });

    test('copyFile', () async {
      final service = serviceOf(
        makeContainer(responses: {'server.files.copy': answer('create_file', 'gcodes/a_copy.gcode')}),
      );

      final res = await service.copyFile('gcodes/a.gcode', 'gcodes/a_copy.gcode');

      expect(rpc.calls.single.method, 'server.files.copy');
      expect(rpc.calls.single.params, {'source': 'gcodes/a.gcode', 'dest': 'gcodes/a_copy.gcode'});
      expect(res.action, FileAction.create_file);
    });

    test('zipFiles compresses by default and returns the archive', () async {
      final service = serviceOf(
        makeContainer(
          responses: {
            'server.files.zip': (_) => {'destination': itemJson('gcodes', 'parts.zip'), 'action': 'zip_files'},
          },
        ),
      );

      final item = await service.zipFiles('gcodes/parts.zip', ['gcodes/a.gcode', 'gcodes/b.gcode']);

      expect(rpc.calls.single.method, 'server.files.zip');
      expect(rpc.calls.single.params, {
        'dest': 'gcodes/parts.zip',
        'items': ['gcodes/a.gcode', 'gcodes/b.gcode'],
        'store_only': false,
      });
      expect(item.fullPath, 'gcodes/parts.zip');
    });

    test('zipFiles without compression stores only, without a destination Moonraker picks one', () async {
      final service = serviceOf(
        makeContainer(
          responses: {
            'server.files.zip': (_) => {'destination': itemJson('config', 'collection-1.zip'), 'action': 'zip_files'},
          },
        ),
      );

      await service.zipFiles(null, ['config/printer.cfg'], false);

      expect(rpc.calls.single.params, {
        'dest': null,
        'items': ['config/printer.cfg'],
        'store_only': true,
      });
    });

    for (final (name, call) in <(String, Future<Object?> Function(FileService))>[
      ('createDir', (s) => s.createDir('gcodes/x')),
      ('deleteFile', (s) => s.deleteFile('gcodes/x')),
      ('deleteDirForced', (s) => s.deleteDirForced('gcodes/x')),
      ('moveFile', (s) => s.moveFile('gcodes/x', 'gcodes/y')),
      ('copyFile', (s) => s.copyFile('gcodes/x', 'gcodes/y')),
      ('zipFiles', (s) => s.zipFiles('gcodes/x.zip', ['gcodes/x'])),
    ]) {
      test('$name: a JSON-RPC error becomes a FileActionException', () async {
        final container = makeContainer();
        for (final method in [
          'server.files.post_directory',
          'server.files.delete_file',
          'server.files.delete_directory',
          'server.files.move',
          'server.files.copy',
          'server.files.zip',
        ]) {
          rpc.responses[method] = (_) => throw rpcError('Access denied');
        }

        await expectLater(call(serviceOf(container)), throwsA(isA<FileActionException>()));
      });
    }
  });

  group('file list notifications', () {
    Map<String, dynamic> notification(Map<String, dynamic> params) => {
      'jsonrpc': '2.0',
      'method': 'notify_filelist_changed',
      'params': [params],
    };

    test('known actions are passed on as FileActionResponses', () async {
      final service = serviceOf(makeContainer());
      final received = <FileActionResponse>[];
      service.fileNotificationStream.listen(received.add);

      fileListChanged.add(notification(actionJson('create_file', 'gcodes', 'a.gcode')));
      fileListChanged.add(notification(actionJson('move_file', 'gcodes', 'b/a.gcode', sourcePath: 'a.gcode')));
      await pumpEventQueue();

      expect(received.map((r) => r.action), [FileAction.create_file, FileAction.move_file]);
      expect(received.last.sourceItem?.fullPath, 'gcodes/a.gcode');
    });

    test('unknown actions are ignored', () async {
      final service = serviceOf(makeContainer());
      final received = <FileActionResponse>[];
      service.fileNotificationStream.listen(received.add);

      fileListChanged.add(notification(actionJson('something_new', 'gcodes', 'a.gcode')));
      await pumpEventQueue();

      expect(received, isEmpty);
    });

    test('errors of the notification stream are passed on', () async {
      final service = serviceOf(makeContainer());
      final errors = [];
      service.fileNotificationStream.listen(null, onError: errors.add);

      fileListChanged.addError(StateError('socket closed'));
      await pumpEventQueue();

      expect(errors.single, isA<StateError>());
    });

    test('fileNotificationsProvider only passes on changes of the folder', () async {
      final container = makeContainer();
      final received = <String>[];
      container.listen(
        fileNotificationsProvider(uuid, 'gcodes/parts'),
        (_, next) => next.whenData((r) => received.add(r.item.fullPath)),
      );
      await pumpEventQueue();

      for (final path in [
        'parts/a.gcode', // in the folder
        'parts/deeper/b.gcode', // in a sub folder
        'other.gcode', // in the parent
        'parts', // the folder itself
      ]) {
        fileListChanged.add(notification(actionJson('create_file', 'gcodes', path)));
      }
      // Moved out of the folder.
      fileListChanged.add(notification(actionJson('move_file', 'gcodes', 'c.gcode', sourcePath: 'parts/c.gcode')));
      await pumpEventQueue();

      expect(received, ['gcodes/parts/a.gcode', 'gcodes/parts', 'gcodes/c.gcode']);
    });

    test('a change of the folder reloads its content', () async {
      var files = [fileJson('a.gcode')];
      final container = makeContainer(
        responses: {
          'server.files.get_directory': (_) => {'files': files},
        },
      );
      final sub = container.listen(directoryInfoApiResponseProvider(uuid, 'gcodes'), (_, _) {});
      await container.read(directoryInfoApiResponseProvider(uuid, 'gcodes').future);
      expect(sub.read().value!.files.map((f) => f.name), ['a.gcode']);

      files = [fileJson('a.gcode'), fileJson('b.gcode')];
      fileListChanged.add(notification(actionJson('create_file', 'gcodes', 'b.gcode')));
      await pumpEventQueue();
      await container.read(directoryInfoApiResponseProvider(uuid, 'gcodes').future);

      expect(sub.read().value!.files.map((f) => f.name), ['a.gcode', 'b.gcode']);
      expect(rpc.methods.where((m) => m == 'server.files.get_directory'), hasLength(2));
    });
  });

  group('moonrakerFolderContent', () {
    const byName = SortConfiguration(SortMode.name, SortKind.ascending);

    ProviderContainer containerWith(List<Map<String, dynamic>> files, {List<Map<String, dynamic>> dirs = const []}) =>
        // Fresh lists per request, the service filters them in place.
        makeContainer(
          responses: {
            'server.files.get_directory': (_) => {
              'files': [...files],
              'dirs': [...dirs],
            },
          },
        );

    Future<List<String>> namesOf(ProviderContainer container, [SortConfiguration sort = byName]) async {
      final provider = moonrakerFolderContentProvider(uuid, 'config', sort);
      container.listen(provider, (_, _) {});
      await container.read(directoryInfoApiResponseProvider(uuid, 'config').future);
      final content = await container.read(provider.future);
      return content.folderFileNames;
    }

    test('sorts folders and files', () async {
      final container = containerWith(
        [fileJson('b.cfg'), fileJson('a.cfg')],
        dirs: [dirJson('z_dir'), dirJson('m_dir')],
      );

      expect(await namesOf(container), ['m_dir', 'z_dir', 'a.cfg', 'b.cfg']);
    });

    test('sorts descending', () async {
      final container = containerWith([fileJson('a.cfg'), fileJson('c.cfg'), fileJson('b.cfg')]);

      expect(await namesOf(container, const SortConfiguration(SortMode.name, SortKind.descending)), [
        'c.cfg',
        'b.cfg',
        'a.cfg',
      ]);
    });

    test('hides hidden files unless they should be shown', () async {
      final files = [fileJson('.secret.cfg'), fileJson('printer.cfg')];
      expect(await namesOf(containerWith(files)), ['printer.cfg']);

      await testSettingsBox.put(AppSettingKeys.showHiddenFiles.key, true);
      expect(await namesOf(containerWith(files)), ['.secret.cfg', 'printer.cfg']);
    });

    test('hides backup files and Klipper\'s config backups if wanted', () async {
      final files = [
        fileJson('printer.cfg'),
        fileJson('printer.cfg.bak'),
        fileJson('old.backup'),
        fileJson('printer-20240102_030405.cfg'),
      ];
      // Only ends with the letters of a backup extension.
      final dirs = [dirJson('kebak')];
      expect(await namesOf(containerWith(files, dirs: dirs)), hasLength(5), reason: 'shown by default');

      await testSettingsBox.put(AppSettingKeys.hideBackupFiles.key, true);
      expect(await namesOf(containerWith(files, dirs: dirs)), ['kebak', 'printer.cfg']);
    });
  });

  group('remoteFile', () {
    test('finds the file in the content of its parent', () async {
      final container = makeContainer(
        responses: {
          'server.files.get_directory': (params) => {
            'files': [fileJson('a.gcode'), fileJson('b.gcode')],
          },
        },
      );
      container.listen(remoteFileProvider(uuid, 'gcodes/parts/b.gcode'), (_, _) {});

      final file = await container.read(remoteFileProvider(uuid, 'gcodes/parts/b.gcode').future);

      expect(file.name, 'b.gcode');
      expect(rpc.calls.single.params, {'path': 'gcodes/parts', 'extended': true});
    });
  });

  group('uploadFile', () {
    test('posts the file to its root and reports the uploaded path', () async {
      final service = serviceOf(makeContainer());
      http.handler = (options, body) =>
          _json(201, {'action': 'create_file', 'item': itemJson('gcodes', 'parts/benchy.gcode')});

      final events = await service
          .uploadFile('gcodes/parts/benchy.gcode', MultipartFile.fromBytes([1, 2, 3], filename: 'parts/benchy.gcode'))
          .toList();

      expect(http.requests.single.path, '/server/files/upload');
      expect(http.requests.single.method, 'POST');
      final body = utf8.decode(http.bodies.single, allowMalformed: true);
      expect(body, contains('name="root"'));
      expect(body, contains('gcodes'));
      expect(body, contains('filename="parts/benchy.gcode"'));
      expect(events.whereType<FileOperationProgress>(), isNotEmpty);
      expect((events.last as FileUploadComplete).uploadPath, 'gcodes/parts/benchy.gcode');
    });

    test('a response other than 201 is an error', () async {
      final service = serviceOf(makeContainer());
      http.handler = (options, body) => _json(200, {'result': 'ok'});

      await expectLater(
        service.uploadFile('config/x.cfg', MultipartFile.fromBytes([1], filename: 'x.cfg')).toList(),
        throwsA(isA<DioException>()),
      );
    });

    test('a cancelled upload ends with FileOperationCanceled', () async {
      final service = serviceOf(makeContainer());
      final token = CancelToken();
      http.handler = (options, body) async {
        token.cancel();
        await Future<void>.delayed(Duration.zero);
        return _json(201, {});
      };

      final events = await service
          .uploadFile('gcodes/x.gcode', MultipartFile.fromBytes([1], filename: 'x.gcode'), token)
          .toList();

      expect(events.last, isA<FileOperationCanceled>());
    });
  });

  group('downloadFile', () {
    late Directory tmp;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('file_service_test');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => tmp.path,
      );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        null,
      );
      tmp.deleteSync(recursive: true);
    });

    test('downloads into the temp folder of the machine and reports progress', () async {
      final service = serviceOf(makeContainer());
      http.handler = (options, body) async => ResponseBody.fromBytes(
        List.filled(1000, 7),
        200,
        headers: {
          Headers.contentLengthHeader: ['1000'],
        },
      );

      final events = await service.downloadFile(filePath: 'gcodes/benchy.gcode').toList();

      expect(http.requests.single.path, '/server/files/gcodes/benchy.gcode');
      final done = events.last as FileDownloadComplete;
      expect(done.file.path, '${tmp.path}/$uuid/gcodes/benchy.gcode');
      expect(done.file.lengthSync(), 1000);
      final progress = events.whereType<FileOperationProgress>().map((e) => e.progress).toList();
      expect(progress, isNotEmpty);
      expect(progress.last, 1.0);
    });

    test('a recent local copy is not downloaded again', () async {
      final service = serviceOf(makeContainer());
      File('${tmp.path}/$uuid/config/printer.cfg')
        ..createSync(recursive: true)
        ..writeAsStringSync('[printer]');

      final events = await service.downloadFile(filePath: 'config/printer.cfg').toList();

      expect(http.requests, isEmpty);
      expect((events.single as FileDownloadComplete).file.readAsStringSync(), '[printer]');
    });

    test('overWriteLocal downloads even with a recent local copy', () async {
      final service = serviceOf(makeContainer());
      File('${tmp.path}/$uuid/config/printer.cfg')
        ..createSync(recursive: true)
        ..writeAsStringSync('old');
      http.handler = (options, body) async => ResponseBody.fromString('new', 200);

      final events = await service.downloadFile(filePath: 'config/printer.cfg', overWriteLocal: true).toList();

      expect((events.last as FileDownloadComplete).file.readAsStringSync(), 'new');
    });

    test('without a content length the expected size is used for the progress', () async {
      final service = serviceOf(makeContainer());
      http.handler = (options, body) async => ResponseBody.fromBytes(List.filled(500, 1), 200);

      final events = await service.downloadFile(filePath: 'gcodes/a.gcode', expectedFileSize: 1000).toList();

      final progress = events.whereType<FileOperationProgress>().map((e) => e.progress).toList();
      expect(progress, isNotEmpty);
      expect(progress.last, 0.5);
    });

    test('a failed download is an error', () async {
      final service = serviceOf(makeContainer());
      http.handler = (options, body) async => ResponseBody.fromString('not found', 404);

      await expectLater(service.downloadFile(filePath: 'gcodes/missing.gcode').toList(), throwsA(isA<DioException>()));
    });
  });
}

ResponseBody _json(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

/// Answers Dio requests with [handler] and records them.
class _FakeHttpAdapter implements HttpClientAdapter {
  FutureOr<ResponseBody> Function(RequestOptions options, Uint8List body) handler = (_, _) =>
      ResponseBody.fromString('', 200);

  final List<RequestOptions> requests = [];
  final List<Uint8List> bodies = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final bytes = BytesBuilder();
    if (requestStream != null) await requestStream.forEach(bytes.add);
    final body = bytes.takeBytes();
    bodies.add(body);
    final response = handler(options, body);
    if (cancelFuture == null) return response;
    return Future.any([
      Future.value(response),
      cancelFuture.then((_) => throw DioException.requestCancelled(requestOptions: options, reason: 'cancelled')),
    ]);
  }

  @override
  void close({bool force = false}) {}
}
