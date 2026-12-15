/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:convert';

import 'package:common/data/dto/jrpc/rpc_response.dart';
import 'package:common/data/model/moonraker_db/webcam_info.dart';
import 'package:common/data/repository/webcam_info_repository_impl.dart';
import 'package:common/data/repository/webcam_info_repository_legacy.dart';
import 'package:common/exceptions/mobileraker_exception.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/network/moonraker_database_client.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_utils.dart';

void main() {
  setUpAll(setupTestLogger);

  group('WebcamInfoRepositoryLegacy', () {
    late _FakeDb db;
    late WebcamInfoRepositoryLegacy repo;

    setUp(() {
      db = _FakeDb();
      repo = WebcamInfoRepositoryLegacy(db);
    });

    test('a new webcam keeps its generated uid', () async {
      final added = await repo.addOrUpdate(WebcamInfo.mjpegDefault());

      expect(db.cams.keys, [added.uid]);
      expect(db.cams[added.uid]['uid'], added.uid);
      expect((await repo.fetchAll()).single.uid, added.uid);
      expect((await repo.get(added.uid!)).uid, added.uid);
    });

    test('renaming and saving again does not duplicate the webcam', () async {
      await repo.addOrUpdate(WebcamInfo.mjpegDefault());
      await repo.addOrUpdate((await repo.fetchAll()).single.copyWith(name: 'Nozzle'));
      await repo.addOrUpdate((await repo.fetchAll()).single);

      expect((await repo.fetchAll()).single.name, 'Nozzle');
    });

    test('entries with missing or wrong uid use the DB key and can be deleted', () async {
      final raw = _json(WebcamInfo.mjpegDefault());
      db.cams['key-a'] = {...raw, 'name': 'Default3'};
      db.cams['Default'] = {...raw, 'uid': 'Default', 'name': 'Default2'};
      db.cams['key-c'] = {...raw, 'uid': 'Default'};

      final cams = await repo.fetchAll();
      expect(cams.map((e) => e.uid), ['key-a', 'Default', 'key-c']);

      for (final cam in cams) {
        await repo.remove(cam.uid!);
      }
      expect(db.cams, isEmpty);
    });

    test('deleting a missing webcam succeeds, other errors are reported', () async {
      await repo.remove('missing');

      db.deleteError = JRpcError(500, 'boom');
      await expectLater(repo.remove('missing'), throwsA(isA<MobilerakerException>()));
    });
  });

  group('WebcamInfoRepositoryImpl', () {
    test('get and delete send uid and name', () async {
      final rpc = _FakeRpc({..._json(WebcamInfo.mjpegDefault()), 'uid': 'u1'});
      final repo = WebcamInfoRepositoryImpl(rpc);
      await repo.get('u1');
      await repo.remove('u1');

      expect(rpc.calls.map((e) => e.$2), everyElement({'uid': 'u1', 'name': 'u1'}));
    });

    test('rename without uid support removes the webcam with the old name', () async {
      final renamed = WebcamInfo.mjpegDefault().copyWith(uid: 'Old', name: 'New');
      final rpc = _FakeRpc(_json(renamed)..remove('uid'));
      await WebcamInfoRepositoryImpl(rpc).addOrUpdate(renamed);

      expect(rpc.calls.map((e) => e.$1), ['server.webcams.post_item', 'server.webcams.delete_item']);
      expect(rpc.calls.last.$2!['name'], 'Old');
    });

    test('rename with uid support only updates', () async {
      final renamed = WebcamInfo.mjpegDefault().copyWith(uid: 'u1', name: 'New');
      final rpc = _FakeRpc(_json(renamed));
      await WebcamInfoRepositoryImpl(rpc).addOrUpdate(renamed);

      expect(rpc.calls.map((e) => e.$1), ['server.webcams.post_item']);
    });
  });
}

Map<String, dynamic> _json(Object value) => jsonDecode(jsonEncode(value)) as Map<String, dynamic>;

class _FakeDb implements MoonrakerDatabaseClient {
  final Map<String, dynamic> cams = {};
  JRpcError? deleteError;

  String _id(String key) => key.substring('webcams.'.length);

  @override
  Future<dynamic> getDatabaseItem(String namespace, {String? key, bool throwOnError = false}) async =>
      key == 'webcams' ? _json(cams) : _json(cams[_id(key!)]);

  @override
  Future<dynamic> addDatabaseItem<T>(String namespace, String key, T value) async =>
      cams[_id(key)] = _json(value as Object);

  @override
  Future<dynamic> deleteDatabaseItem(String namespace, String key, {bool throwOnError = false}) async {
    if (deleteError != null) throw deleteError!;
    if (!cams.containsKey(_id(key))) throw JRpcError(404, "Key '$key' in namespace '$namespace' not found");
    return cams.remove(_id(key));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRpc implements JsonRpcClient {
  _FakeRpc(this.webcam);

  final Map<String, dynamic> webcam;
  final List<(String, Map<String, dynamic>?)> calls = [];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName != #sendJRpcMethod) return super.noSuchMethod(invocation);
    calls.add((
      invocation.positionalArguments.first as String,
      invocation.namedArguments[#params] as Map<String, dynamic>?,
    ));
    return Future.value(RpcResponse.fromJson({'jsonrpc': '2.0', 'id': 1, 'result': {'webcam': webcam}}));
  }
}
