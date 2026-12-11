/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/machine/print_state_enum.dart';
import 'package:common/service/setting_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:test_support/test_support.dart';

void main() {
  setUpAll(() async {
    setUpTestLogger();
    await openTestHiveBoxes();
  });
  tearDown(clearTestHiveBoxes);

  final service = SettingService();
  final key = CompositeKey.keyWithString(UtilityKeys.gCodeIndex, 'test');

  test('the notification defaults are what the settings page shows', () {
    expect(service.readBool(AppSettingKeys.useProgressbarNotifications), isTrue);
    expect(
      service.readList<PrintState>(AppSettingKeys.statesTriggeringNotification, elementDecoder: PrintState.fromJson),
      unorderedEquals(PrintState.values),
    );
  });

  group('read and write', () {
    test('a missing value is the fallback', () {
      expect(service.readBool(key), isFalse);
      expect(service.readBool(key, true), isTrue);
      expect(service.readInt(key, 7), 7);
      expect(service.readDouble(key, 1.5), 1.5);
      expect(service.readString(key, 'x'), 'x');
      expect(service.readList<String>(key, fallback: ['a']), ['a']);
    });

    test('values are written to the settings box', () async {
      await service.writeBool(key, true);
      expect(testSettingsBox.get(key.key), isTrue);
      expect(service.readBool(key), isTrue);

      await service.writeInt(key, 3);
      expect(service.readInt(key), 3);

      await service.write(key, 'text');
      expect(service.readString(key), 'text');
    });

    test('lists come back typed', () async {
      await service.write(key, ['a', 'b']);

      expect(service.readList<String>(key), ['a', 'b']);
    });

    test('delete removes the value', () async {
      await service.writeBool(key, true);

      await service.delete(key);

      expect(testSettingsBox.containsKey(key.key), isFalse);
      expect(service.readBool(key, true), isTrue);
    });

    test('composite keys join the parts', () {
      expect(CompositeKey.keyWithString(UtilityKeys.gCodeIndex, 'm1').key, '${UtilityKeys.gCodeIndex.key}_m1');
      expect(
        CompositeKey.keyWithStrings(UtilityKeys.gCodeIndex, ['m1', 'card']).key,
        '${UtilityKeys.gCodeIndex.key}_m1_card',
      );
    });
  });

  group('setting providers', () {
    test('boolSetting follows the box', () async {
      final c = ProviderContainer.test();
      final seen = <bool>[];
      c.listen(boolSettingProvider(key), (_, next) => seen.add(next), fireImmediately: true);

      await service.writeBool(key, true);
      await pumpEventQueue();
      await service.writeBool(key, false);
      await pumpEventQueue();

      expect(seen, [false, true, false]);
    });

    test('boolSetting uses its fallback', () {
      final c = ProviderContainer.test();

      expect(c.read(boolSettingProvider(AppSettingKeys.showRecentPrints, true)), isTrue);
    });

    test('intSetting, doubleSetting and stringSetting follow the box', () async {
      final c = ProviderContainer.test();
      final intKey = CompositeKey.keyWithString(UtilityKeys.gCodeIndex, 'int');
      final doubleKey = CompositeKey.keyWithString(UtilityKeys.gCodeIndex, 'double');
      final stringKey = CompositeKey.keyWithString(UtilityKeys.gCodeIndex, 'string');
      c.listen(intSettingProvider(intKey, 1), (_, _) {});
      c.listen(doubleSettingProvider(doubleKey, 1), (_, _) {});
      c.listen(stringSettingProvider(stringKey, 'x'), (_, _) {});
      expect(c.read(intSettingProvider(intKey, 1)), 1);

      await service.writeInt(intKey, 5);
      await service.writeDouble(doubleKey, 2.5);
      await service.writeString(stringKey, 'y');
      await pumpEventQueue();

      expect(c.read(intSettingProvider(intKey, 1)), 5);
      expect(c.read(doubleSettingProvider(doubleKey, 1)), 2.5);
      expect(c.read(stringSettingProvider(stringKey, 'x')), 'y');
    });

    test('stringListSetting follows the box', () async {
      final c = ProviderContainer.test();
      c.listen(stringListSettingProvider(key, []), (_, _) {});

      await service.write(key, ['a']);
      await pumpEventQueue();

      expect(c.read(stringListSettingProvider(key, [])), ['a']);
    });

    test('a change of another key does not rebuild', () async {
      final c = ProviderContainer.test();
      var builds = 0;
      c.listen(boolSettingProvider(key), (_, _) => builds++);

      await service.writeBool(CompositeKey.keyWithString(UtilityKeys.gCodeIndex, 'other'), true);
      await pumpEventQueue();

      expect(builds, 0);
    });
  });
}
