/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:convert';

import 'package:common/data/model/moonraker_db/fcm/device_fcm_settings.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/device_fcm_settings_service.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/misc_providers.dart';
import 'package:common/service/notification_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:test_support/test_support.dart';

/// Answers what the sync asks of FCM. Counts the token deletions.
class _FakeNotificationService extends Fake implements NotificationService {
  bool firebaseAvailable = true;
  bool deleteSucceeds = true;
  int deleteCalls = 0;

  @override
  Future<bool> isFirebaseAvailable() async => firebaseAvailable;

  @override
  Future<bool> deleteFirebaseToken() async {
    deleteCalls++;
    return deleteSucceeds;
  }
}

void main() {
  setUpAll(() async {
    setUpTestLogger();
    await openTestHiveBoxes();
  });
  tearDown(clearTestHiveBoxes);

  final machine = Fixtures.machine();
  final key = 'fcm.${machine.uuid}';

  late _FakeNotificationService notifications;
  late ProviderContainer container;

  /// The device's current FCM token, as Firebase hands it out
  late String deviceToken;

  /// The fcm.<uuid> entry in the printer's Moonraker database, null if there is none
  Map<String, dynamic>? entry;

  /// An entry the companion marked: the token was reported as no longer registered at [reportedAt] and emptied
  Map<String, dynamic> reportedEntry(DateTime reportedAt) => {
    ...jsonDecode(jsonEncode(DeviceFcmSettings.fallback('', machine.name, null, null))) as Map<String, dynamic>,
    'fcmTokenUnregisteredAt': reportedAt.toUtc().toIso8601String(),
  };

  DateTime? lastRenewal() => testSettingsBox.get(UtilityKeys.fcmTokenLastReset.key) as DateTime?;

  setUp(() {
    entry = null;
    deviceToken = 'dead-token';
    notifications = _FakeNotificationService();

    final rpc = FakeJsonRpcClient(
      responses: {
        'server.database.get_item': (params) {
          if (params['key'] != key) return {'value': null};
          if (entry == null) throw JRpcError(404, "Key '$key' in namespace 'mobileraker' not found");
          return {'value': entry};
        },
        'server.database.post_item': (params) {
          final String itemKey = params['key'];
          final value = jsonDecode(jsonEncode(params['value']));
          if (itemKey == key) {
            entry = value as Map<String, dynamic>;
          } else if (itemKey.startsWith('$key.')) {
            entry![itemKey.substring(key.length + 1)] = value;
          }
          return {'value': value};
        },
      },
    );

    container = ProviderContainer(
      overrides: [
        jrpcClientProvider(machine.uuid).overrideWithValue(rpc),
        machineServiceProvider.overrideWithValue(FakeMachineService(machines: [machine])),
        notificationServiceProvider.overrideWithValue(notifications),
        fcmTokenProvider.overrideWith((ref) async => deviceToken),
        versionInfoProvider.overrideWith(
          (ref) async =>
              PackageInfo(appName: 'Mobileraker', packageName: 'mobileraker', version: '2.9.18', buildNumber: '1'),
        ),
      ],
    );
    addTearDown(container.dispose);
    // Keeps the token like the app does, so a new token needs the invalidation
    container.listen(fcmTokenProvider, (_, _) {});
  });

  DeviceFcmSettingsService service() => container.read(deviceFcmSettingsServiceProvider);

  Future<void> sync() => service().syncDeviceFcmToMachine(machine);

  test('a new printer gets the device token', () async {
    await sync();

    expect(entry?['fcmToken'], 'dead-token');
    expect(notifications.deleteCalls, 0);
  });

  group('a token the companion reported as no longer registered', () {
    test('is not written back, and the device requests a new one', () async {
      entry = reportedEntry(DateTime.now());

      await sync();

      expect(entry?['fcmToken'], '');
      expect(notifications.deleteCalls, 1);
      expect(lastRenewal(), isNotNull);
    });

    test('the new token reaches the printer', () async {
      entry = reportedEntry(DateTime.now().subtract(const Duration(minutes: 5)));

      await sync();
      deviceToken = 'new-token';
      await sync();

      expect(entry?['fcmToken'], 'new-token');
      expect(notifications.deleteCalls, 1);
    });

    test('is renewed once if several printers report it at the same time', () async {
      entry = reportedEntry(DateTime.now());

      await Future.wait([service().renewDeadFcmToken(), service().renewDeadFcmToken(), sync()]);

      expect(notifications.deleteCalls, 1);
    });

    test('is not renewed again within the cooldown, e.g. if the new token fails as well', () async {
      await testSettingsBox.put(UtilityKeys.fcmTokenLastReset.key, DateTime.now().subtract(const Duration(hours: 1)));
      entry = reportedEntry(DateTime.now());

      await sync();

      expect(notifications.deleteCalls, 0);
      expect(entry?['fcmToken'], '', reason: 'the token was reported after the last renewal, so it is dead');
    });

    test('is renewed again after the cooldown', () async {
      await testSettingsBox.put(
        UtilityKeys.fcmTokenLastReset.key,
        DateTime.now().subtract(fcmTokenRenewCooldown + const Duration(hours: 1)),
      );
      entry = reportedEntry(DateTime.now());

      await sync();

      expect(notifications.deleteCalls, 1);
    });

    test('is not renewed on a device without FCM', () async {
      notifications.firebaseAvailable = false;
      entry = reportedEntry(DateTime.now());

      await sync();

      expect(notifications.deleteCalls, 0);
      expect(lastRenewal(), isNull);
      expect(entry?['fcmToken'], '');
    });

    test('a failed deletion does not count as renewal', () async {
      notifications.deleteSucceeds = false;
      entry = reportedEntry(DateTime.now());

      await sync();

      expect(lastRenewal(), isNull);
      expect(entry?['fcmToken'], '', reason: 'the device still has the dead token');
    });
  });

  test('an empty token without the marker gets the device token', () async {
    entry = jsonDecode(jsonEncode(DeviceFcmSettings.fallback('', machine.name, null, null))) as Map<String, dynamic>;

    await sync();

    expect(entry?['fcmToken'], 'dead-token');
    expect(notifications.deleteCalls, 0);
  });

  test('a device without a token leaves the entry alone', () async {
    deviceToken = '';
    entry = reportedEntry(DateTime.now());
    notifications.firebaseAvailable = false;

    await sync();

    expect(entry?['fcmToken'], '');
    expect(notifications.deleteCalls, 0);
  });
}
