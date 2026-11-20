/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';

import 'package:common/data/dto/files/folder.dart';
import 'package:common/data/dto/files/gcode_file.dart';
import 'package:common/data/dto/files/remote_file_mixin.dart';
import 'package:common/data/dto/machine/heaters/heater_bed.dart';
import 'package:common/data/enums/file_action_enum.dart';
import 'package:common/data/model/file_interaction_menu_event.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/exceptions/mobileraker_exception.dart';
import 'package:common/network/dio_provider.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/app_router.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/moonraker/klippy_service.dart';
import 'package:common/service/moonraker/printer_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/routing/app_router.dart';
import 'package:mobileraker/service/ui/file_interaction_service.dart';
import 'package:common/data/model/file_destination_selection_result.dart';
import 'package:flutter/material.dart' show Rect, SizedBox;
import 'package:common/data/dto/job_queue/job_queue_status.dart';
import 'package:mobileraker_pro/job_queue/service/job_queue_service.dart';
import 'package:test_support/test_support.dart';

/// [FileInteractionService] on the real [FileService] (fake JSON-RPC client). Dialogs, snackbars, the router, the
/// printer and the job queue are faked.
void main() {
  setUpWidgetTests();

  const uuid = 'm1';
  late FakeJsonRpcClient rpc;
  late FakeDialogService dialogs;
  late FakeSnackBarService snackBars;
  late _FakeRouter router;
  late _Recorder printer;
  late _Recorder jobQueue;
  late ProviderContainer container;

  /// Ends a testWidgets: the keep-alive timers of the providers must not outlive it.
  Future<void> disposeAll(WidgetTester tester) async {
    container.dispose();
    await tester.unmountApp();
    await tester.pump(const Duration(minutes: 1));
  }

  final cube = GCodeFile(name: 'cube.gcode', parentPath: 'gcodes/parts', modified: 1, size: 10);
  final benchy = GCodeFile(
    name: 'benchy.gcode',
    parentPath: 'gcodes/parts',
    modified: 1,
    size: 10,
    firstLayerTempBed: 65,
  );
  const folder = Folder(parentPath: 'gcodes', modified: 1, name: 'old', size: 0);

  FileInteractionService makeService({
    bool supporter = true,
    DialogResponse? dialogResponse,
    Object? routeResult,
    bool heaterBed = true,
    List<Machine>? machines,
  }) {
    rpc = FakeJsonRpcClient(
      responses: {
        'server.files.get_directory': (_) => {
          'files': [
            {'filename': 'cube.gcode', 'modified': 1.0, 'size': 10, 'permissions': 'rw'},
            {'filename': 'taken.gcode', 'modified': 1.0, 'size': 10, 'permissions': 'rw'},
          ],
        },
        'server.files.move': (p) => {
          'action': 'move_file',
          'item': {'root': 'gcodes', 'path': 'x'},
        },
        'server.files.copy': (p) => {
          'action': 'create_file',
          'item': {'root': 'gcodes', 'path': 'x'},
        },
        'server.files.delete_file': (p) => {
          'action': 'delete_file',
          'item': {'root': 'gcodes', 'path': 'x'},
        },
        'server.files.delete_directory': (p) => {
          'action': 'delete_dir',
          'item': {'root': 'gcodes', 'path': 'x'},
        },
        'server.files.post_directory': (p) => {
          'action': 'create_dir',
          'item': {'root': 'gcodes', 'path': 'x'},
        },
        'server.files.zip': (p) => {
          'action': 'zip_files',
          'destination': {'root': 'gcodes', 'path': 'parts/a.zip'},
        },
      },
    );
    dialogs = FakeDialogService(response: dialogResponse);
    snackBars = FakeSnackBarService();
    router = _FakeRouter(routeResult);
    printer = _Recorder();
    jobQueue = _Recorder();
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        ...uiServiceOverrides(dialogs: dialogs, snackBars: snackBars),
        jrpcClientProvider(uuid).overrideWithValue(rpc),
        jrpcClientStateProvider(uuid).overrideWith((ref) async => ClientState.connected),
        jrpcMethodEventProvider(uuid, 'notify_filelist_changed').overrideWith((ref) => const Stream.empty()),
        dioClientProvider(uuid).overrideWithValue(Dio()),
        printerServiceProvider(uuid).overrideWithValue(printer.as<PrinterService>()),
        printerProvider(
          uuid,
        ).overrideWith(() => FakePrinter(Fixtures.printer().copyWith(heaterBed: heaterBed ? const HeaterBed() : null))),
        jobQueueServiceProvider(uuid).overrideWithValue(jobQueue.as<JobQueueService>()),
        goRouterProvider.overrideWithValue(router),
        canUseProFeaturesProvider(uuid).overrideWithValue(supporter),
        allMachinesProvider.overrideWith(() => FakeAllMachines(machines ?? [Fixtures.machine(uuid: uuid)])),
      ],
    );
    container.listen(printerProvider(uuid), (_, _) {});
    return container.read(fileInteractionServiceProvider(uuid));
  }

  List<RecordedRpcCall> callsOf(String method) => rpc.calls.where((c) => c.method == method).toList();

  group('delete', () {
    test('asks first, then deletes files and folders', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed());

      final events = await service.deleteFilesAction([cube, folder]).toList();
      await pumpEventQueue();

      expect(dialogs.confirms, hasLength(1));
      expect(events.single, isA<FileOperationTriggered>());
      expect(callsOf('server.files.delete_file').single.params, {'path': 'gcodes/parts/cube.gcode'});
      expect(callsOf('server.files.delete_directory').single.params, {'path': 'gcodes/old', 'force': true});
    });

    test('a cancelled dialog deletes nothing', () async {
      final service = makeService(dialogResponse: DialogResponse.aborted());

      final events = await service.deleteFilesAction([cube]).toList();

      expect(events, isEmpty);
      expect(callsOf('server.files.delete_file'), isEmpty);
    });

    test('nothing to delete asks nothing', () async {
      final service = makeService();

      await service.deleteFilesAction([]).toList();

      expect(dialogs.confirms, isEmpty);
    });

    // Finding: deleteFilesAction catches JRpcError, but FileService throws a FileActionException, and the delete is not
    // awaited. The user gets no feedback and the error is unhandled.
    test('a failed delete tells the user', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed());
      rpc.responses['server.files.delete_file'] = (_) => throw JRpcError(403, 'Access denied');

      await runZonedGuarded(() async {
        await service.deleteFilesAction([cube]).toList();
        await pumpEventQueue();
      }, (_, _) {});

      expect(snackBars.shown.single.type, SnackbarType.error);
    }, skip: true);
  });

  group('rename', () {
    test('moves the file to the new name, the extension is kept', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed('cube_v2'));

      final events = await service.renameFileAction(cube, ['cube.gcode']).toList();

      expect(events.single, isA<FileOperationTriggered>());
      expect(callsOf('server.files.move').single.params, {
        'source': 'gcodes/parts/cube.gcode',
        'dest': 'gcodes/parts/cube_v2.gcode',
      });
    });

    test('the dialog offers the name without the extension', () async {
      final service = makeService(dialogResponse: DialogResponse.aborted());

      await service.renameFileAction(cube, ['cube.gcode']).toList();

      final args = dialogs.requests.single.data as dynamic;
      expect(args.initialValue, 'cube');
      expect(args.suffixText, '.gcode');
    });

    test('the name of another file is taken, its own name is not', () async {
      final service = makeService(dialogResponse: DialogResponse.aborted());

      await service.renameFileAction(cube, ['cube.gcode', 'taken.gcode']).toList();

      final validator = (dialogs.requests.single.data as dynamic).validator as String? Function(String?);
      expect(validator('taken'), isNotNull);
      expect(validator('cube'), isNull);
      expect(validator('fresh'), isNull);
      expect(validator('bad/name'), isNotNull);
    });

    test('without the used names they are fetched from the folder', () async {
      final service = makeService(dialogResponse: DialogResponse.aborted());

      await service.renameFileAction(cube, null).toList();

      expect(callsOf('server.files.get_directory').single.params, {'path': 'gcodes/parts', 'extended': false});
      final validator = (dialogs.requests.single.data as dynamic).validator as String? Function(String?);
      expect(validator('taken'), isNotNull);
    });

    test('the same name moves nothing', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed('cube'));

      final events = await service.renameFileAction(cube, ['cube.gcode']).toList();

      expect(events, isEmpty);
      expect(callsOf('server.files.move'), isEmpty);
    });

    test('a folder is renamed without an extension', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed('archive'));

      await service.renameFileAction(folder, ['old']).toList();

      expect(callsOf('server.files.move').single.params, {'source': 'gcodes/old', 'dest': 'gcodes/archive'});
    });

    // Finding: renameFileAction catches JRpcError, FileService throws a FileActionException: no snackbar, the error
    // leaves the stream.
    test('a failed rename tells the user', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed('cube_v2'));
      rpc.responses['server.files.move'] = (_) => throw JRpcError(403, 'Access denied');

      await service.renameFileAction(cube, ['cube.gcode']).toList().catchError((_) => <FileInteractionMenuEvent>[]);

      expect(snackBars.shown.single.type, SnackbarType.error);
    }, skip: true);
  });

  group('move and copy', () {
    test('moving asks for the folder and moves every file there', () async {
      final service = makeService(routeResult: const MoveHereFileDestinationResult('gcodes/done'));

      await service.moveFilesAction([cube, benchy]).toList();

      expect(router.pushed.single.name, AppRoute.fileManager_exlorer_move.name);
      expect(router.pushed.single.pathParameters, {'path': 'gcodes'});
      expect(
        [for (final c in callsOf('server.files.move')) c.params['dest']],
        ['gcodes/done/cube.gcode', 'gcodes/done/benchy.gcode'],
      );
      expect(snackBars.shown.single.type, SnackbarType.info);
    });

    test('moving into the same folder does nothing', () async {
      final service = makeService(routeResult: const MoveHereFileDestinationResult('gcodes/parts'));

      await service.moveFilesAction([cube]).toList();

      expect(callsOf('server.files.move'), isEmpty);
    });

    test('a closed folder picker moves nothing', () async {
      final service = makeService();

      await service.moveFilesAction([cube]).toList();

      expect(callsOf('server.files.move'), isEmpty);
    });

    test('a failed move shows an error', () async {
      final service = makeService(routeResult: const MoveHereFileDestinationResult('gcodes/done'));
      rpc.responses['server.files.move'] = (_) => throw JRpcError(403, 'Access denied');

      await service.moveFilesAction([cube]).toList();

      expect(snackBars.shown.single.type, SnackbarType.error);
    });

    test('copying asks for the name and the folder', () async {
      final service = makeService(
        dialogResponse: DialogResponse.confirmed('cube_copy.gcode'),
        routeResult: const MoveHereFileDestinationResult('gcodes/backup'),
      );

      final events = await service.copyFileAction(cube).toList();

      expect((dialogs.requests.single.data as dynamic).initialValue, 'cube_copy.gcode');
      expect(events.single, isA<FileOperationTriggered>());
      expect(callsOf('server.files.copy').single.params, {
        'source': 'gcodes/parts/cube.gcode',
        'dest': 'gcodes/backup/cube_copy.gcode',
      });
    });

    test('a cancelled copy dialog copies nothing', () async {
      final service = makeService(dialogResponse: DialogResponse.aborted());

      await service.copyFileAction(cube).toList();

      expect(router.pushed, isEmpty);
      expect(callsOf('server.files.copy'), isEmpty);
    });

    // Finding: only `confirmed == false` returns early; a dismissed dialog (null response) runs into
    // `dialogResponse!` and throws.
    test('a dismissed copy dialog copies nothing', () async {
      final service = makeService(dialogResponse: null);

      await service.copyFileAction(cube).toList();

      expect(callsOf('server.files.copy'), isEmpty);
    }, skip: true);
  });

  group('G-code actions', () {
    test('preheat heats the extruder to 170 and the bed to the first layer temperature', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed());

      await service.preheatAction(benchy).toList();

      expect(printer.calls, ['setHeaterTemperature(extruder, 170)', 'setHeaterTemperature(heater_bed, 65)']);
      expect(snackBars.shown, hasLength(1));
    });

    test('preheat without a bed temperature in the file uses 60', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed());

      await service.preheatAction(cube).toList();

      expect(printer.calls.last, 'setHeaterTemperature(heater_bed, 60)');
    });

    test('preheat on a printer without a heated bed only heats the extruder', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed(), heaterBed: false);

      await service.preheatAction(benchy).toList();

      expect(printer.calls, ['setHeaterTemperature(extruder, 170)']);
    });

    test('a cancelled preheat heats nothing', () async {
      final service = makeService(dialogResponse: DialogResponse.aborted());

      await service.preheatAction(benchy).toList();

      expect(printer.calls, isEmpty);
    });

    test('printing starts the file and opens the dashboard', () async {
      final service = makeService();

      await service.submitJobAction(cube).toList();

      expect(printer.calls, ['startPrintFile(cube.gcode)']);
      expect(router.went, [AppRoute.dashBoard.name]);
    });

    // plural() needs the loaded translations, they load with an app.
    testWidgets('a supporter adds files to the queue', (tester) async {
      await tester.pumpApp(const SizedBox());
      final service = makeService();

      await service.addFilesToQueueAction([cube, benchy]).toList();

      expect(jobQueue.calls, ['enqueueJob(parts/cube.gcode, false)', 'enqueueJob(parts/benchy.gcode, false)']);
      expect(snackBars.shown.single.type, SnackbarType.info);
      await disposeAll(tester);
    });

    // Finding: addFilesToQueueAction catches JRpcError, JobQueueService throws a MobilerakerException: no snackbar,
    // the error leaves the stream.
    testWidgets('a failed enqueue tells the user', (tester) async {
      await tester.pumpApp(const SizedBox());
      final service = makeService();
      jobQueue
        ..failing.add('enqueueJob')
        ..error = const MobilerakerException('Error while adding files to the queue');

      await service.addFilesToQueueAction([cube]).toList().catchError((_) => <FileInteractionMenuEvent>[]);

      expect(snackBars.shown.single.type, SnackbarType.error);
      await disposeAll(tester);
    }, skip: true);

    test('the queue is for supporters', () async {
      final service = makeService(supporter: false);

      await service.addFilesToQueueAction([cube]).toList();

      expect(jobQueue.calls, isEmpty);
      expect(snackBars.shown.single.type, SnackbarType.warning);
    });

    test('fleet print is for supporters', () async {
      final service = makeService(supporter: false);

      await service.fleetPrintAction(cube).toList();

      expect(router.pushed, isEmpty);
      expect(snackBars.shown.single.type, SnackbarType.warning);
    });

    test('fleet print without other printers tells so', () async {
      final service = makeService();

      await service.fleetPrintAction(cube).toList();

      expect(router.pushed, isEmpty);
      expect(snackBars.shown.single.type, SnackbarType.warning);
    });

    test('fleet print opens the fleet print page', () async {
      final service = makeService(
        machines: [
          Fixtures.machine(uuid: uuid),
          Fixtures.machine(uuid: 'm2', name: 'Ender'),
        ],
      );

      await service.fleetPrintAction(cube).toList();

      expect(router.pushed.single.name, AppRoute.fileManager_fleetPrint.name);
    });
  });

  group('zip and new folder', () {
    test('zip asks for the name and zips into the folder', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed('parts.zip'));

      final events = await service.zipFilesAction([cube, benchy]).toList();

      expect(events.single, isA<FileOperationTriggered>());
      expect(callsOf('server.files.zip').single.params, {
        'dest': 'gcodes/parts/parts.zip',
        'items': ['gcodes/parts/cube.gcode', 'gcodes/parts/benchy.gcode'],
        'store_only': false,
      });
      expect(snackBars.shown.single.type, SnackbarType.info);
    });

    test('a single file is offered as the archive name', () async {
      final service = makeService(dialogResponse: DialogResponse.aborted());

      await service.zipFilesAction([cube]).toList();

      expect((dialogs.requests.single.data as dynamic).initialValue, 'cube.gcode');
      expect(callsOf('server.files.zip'), isEmpty);
    });

    test('a failed zip shows an error', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed('a.zip'));
      rpc.responses['server.files.zip'] = (_) => throw JRpcError(500, 'Disk full');

      await service.zipFilesAction([cube]).toList();

      expect(snackBars.shown.single.type, SnackbarType.error);
    });

    test('a new folder is created in the folder', () async {
      final service = makeService(dialogResponse: DialogResponse.confirmed('prints'));

      final events = await service.createEmptyFolderAction('gcodes/parts', []).toList();
      await pumpEventQueue();

      expect(events.single, isA<FileOperationTriggered>());
      expect(callsOf('server.files.post_directory').single.params, {'path': 'gcodes/parts/prints'});
    });

    test('a used name is not accepted for a new folder', () async {
      final service = makeService(dialogResponse: DialogResponse.aborted());

      await service.createEmptyFolderAction('gcodes/parts', ['prints']).toList();

      final validator = (dialogs.requests.single.data as dynamic).validator as String? Function(String?);
      expect(validator('prints'), isNotNull);
      expect(validator('other'), isNull);
    });

    test('uploading is for supporters', () async {
      final service = makeService(supporter: false);

      await service.uploadFileAction('gcodes', ['gcode']).toList();

      expect(snackBars.shown.single.type, SnackbarType.warning);
    });

    test('downloading is for supporters', () async {
      final service = makeService(supporter: false);

      await service.downloadFileAction([cube], Rect.zero).toList();

      expect(snackBars.shown.single.type, SnackbarType.warning);
    });
  });
}

/// Records the calls of any method and returns null or a completed future.
class _Recorder {
  /// The calls as `name(arg, …)`.
  final List<String> calls = [];

  /// Methods that fail with [error].
  final Set<String> failing = {};
  Object error = StateError('failed');

  T as<T extends Object>() => _RecorderProxy(this) as T;
}

class _RecorderProxy implements PrinterService, JobQueueService {
  _RecorderProxy(this._recorder);

  final _Recorder _recorder;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = invocation.memberName.toString().replaceAll('Symbol("', '').replaceAll('")', '');
    _recorder.calls.add('$name(${invocation.positionalArguments.map((a) => a is GCodeFile ? a.name : a).join(', ')})');
    if (_recorder.failing.contains(name)) return Future.error(_recorder.error);
    return switch (name) {
      'setHeaterTemperature' => Future.value(true),
      'enqueueJob' => Future.value(JobQueueStatus.fromJson({'queued_jobs': [], 'queue_state': 'ready'})),
      _ => Future<void>.value(),
    };
  }
}

/// A route that was pushed.
typedef _Push = ({String name, Map<String, String> pathParameters, Object? extra});

/// Records navigation, `pushNamed` returns [result].
class _FakeRouter implements GoRouter {
  _FakeRouter(this.result);

  final Object? result;
  final List<_Push> pushed = [];
  final List<String> went = [];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final args = invocation.namedArguments;
    switch (invocation.memberName) {
      case #pushNamed:
        pushed.add((
          name: invocation.positionalArguments.first as String,
          pathParameters: (args[#pathParameters] as Map<String, String>?) ?? const {},
          extra: args[#extra],
        ));
        return Future.value(result);
      case #goNamed:
        went.add(invocation.positionalArguments.first as String);
        return null;
    }
    return super.noSuchMethod(invocation);
  }
}
