/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:convert';

import 'package:common/data/model/moonraker_db/fcm/device_fcm_settings.dart';
import 'package:common/data/repository/fcm/device_fcm_settings_repository_impl.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/util/logger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:test_support/test_support.dart';

import '../../test_utils.dart';

void main() {
  setUpAll(setupTestLogger);

  const uuid = 'machine-1';
  const key = 'fcm.$uuid';

  late FakeJsonRpcClient rpc;
  late ProviderContainer container;
  Object? stored;

  final settings = DeviceFcmSettings.fallback('token', 'V2.4', '1.0-ios', null);

  Map<String, dynamic> asStored(DeviceFcmSettings s) => jsonDecode(jsonEncode(s)) as Map<String, dynamic>;

  List<RecordedRpcCall> writes() => [
    for (final c in rpc.calls)
      if (c.method == 'server.database.post_item') c,
  ];

  setUp(() {
    stored = null;
    rpc = FakeJsonRpcClient(
      responses: {
        'server.database.get_item': (_) => stored == null
            ? throw JRpcError(404, "Key '$key' in namespace 'mobileraker' not found")
            : stored is Exception
            ? throw stored!
            : {'value': stored},
        'server.database.post_item': (params) => {'value': params['value']},
      },
    );
    container = ProviderContainer(overrides: [jrpcClientProvider(uuid).overrideWithValue(rpc)]);
    addTearDown(container.dispose);
    talker.info('setup');
  });

  Future<void> update(DeviceFcmSettings s) async {
    final sub = container.listen(deviceFcmSettingsRepositoryProvider(uuid), (_, _) {});
    await sub.read().update(uuid, s);
  }

  test('a new device writes the whole entry', () async {
    await update(settings);

    expect(writes().single.params['key'], key);
  });

  test('an entry without a token is replaced', () async {
    stored = {
      'liveActivity': {'device': {}},
    };

    await update(settings);

    expect(writes().single.params['key'], key);
  });

  test('an existing entry keeps the data of the companion', () async {
    stored = {
      ...asStored(settings),
      'liveActivity': {
        'state': {'file': 'benchy.gcode'},
      },
      'snap': {'state': 'printing'},
      'apns': {'liveActivity': 'abc'},
    };

    await update(settings.copyWith(machineName: 'Renamed', settings: settings.settings.copyWith(states: {})));

    final written = {for (final c in writes()) c.params['key']};
    expect(written, {'$key.lastModified', '$key.machineName', '$key.settings'});
    final newSettings = writes().firstWhere((c) => c.params['key'] == '$key.settings').params['value'];
    expect(newSettings['states'], isEmpty);
  });

  test('the app never writes the marker of an unregistered token, the companion owns it', () async {
    stored = {...asStored(settings), 'fcmToken': '', 'fcmTokenUnregisteredAt': '2026-12-20T03:51:20.904123+00:00'};

    // e.g. an entry the app read before the companion marked the token again
    await update(settings.copyWith(fcmToken: 'new-token', fcmTokenUnregisteredAt: DateTime.utc(2026, 12, 1)));

    final written = {for (final c in writes()) c.params['key']};
    expect(written, {'$key.lastModified', '$key.fcmToken'});
  });

  test('nothing is replaced if the entry can not be read', () async {
    stored = JRpcTimeoutError('timeout');

    await expectLater(update(settings), throwsA(isA<JRpcTimeoutError>()));
    expect(writes(), isEmpty);
  });
}
