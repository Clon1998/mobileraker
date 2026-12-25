/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/moonraker_db/fcm/device_fcm_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final reportedAt = DateTime.utc(2026, 12, 20, 3, 51, 20);
  final reported = DeviceFcmSettings.fallback(
    '',
    'V2.4',
    '2.9.18-android',
    null,
  ).copyWith(fcmTokenUnregisteredAt: reportedAt);

  test('reads the marker the companion writes', () {
    final json = DeviceFcmSettings.fallback('', 'V2.4', '2.9.18-android', null).toJson()
      // Python's datetime.now(timezone.utc).isoformat()
      ..['fcmTokenUnregisteredAt'] = '2026-12-20T03:51:20.904123+00:00';

    final settings = DeviceFcmSettings.fromJson(json);

    expect(settings.fcmTokenUnregisteredAt, DateTime.utc(2026, 12, 20, 3, 51, 20, 904, 123));
  });

  test('an entry without the marker has no dead token', () {
    expect(
      DeviceFcmSettings.fromJson(DeviceFcmSettings.fallback('t', 'V2.4', null, null).toJson()).fcmTokenUnregisteredAt,
      isNull,
    );
  });

  group('isTokenReportedDead', () {
    test('a reported token is dead if the device never renewed it', () {
      expect(reported.isTokenReportedDead(null), isTrue);
    });

    test('a reported token is dead if the device renewed it before the report', () {
      expect(reported.isTokenReportedDead(reportedAt.subtract(const Duration(hours: 1))), isTrue);
    });

    test('a renewal after the report means the device has a new token', () {
      expect(reported.isTokenReportedDead(reportedAt.add(const Duration(minutes: 1))), isFalse);
    });

    test('an empty token without the marker is not dead, e.g. a device without FCM', () {
      expect(DeviceFcmSettings.fallback('', 'V2.4', null, null).isTokenReportedDead(null), isFalse);
    });

    test('a token written after the report is not dead', () {
      expect(reported.copyWith(fcmToken: 'new-token').isTokenReportedDead(null), isFalse);
    });
  });
}
