/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/data/model/moonraker_db/settings/temperature_preset.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/components/dialog/import_settings/import_settings_dialog.dart';
import 'package:test_support/test_support.dart';

/// [applyImportedSettings] is what "Copy settings from another printer" on the printer edit hub writes to the printer.
void main() {
  setUpAll(setUpTestLogger);

  group('applyImportedSettings', () {
    test('copies the picked values and keeps the rest', () {
      final target = MachineSettings(speedXY: 100, speedZ: 20, moveSteps: [1.0, 10.0], purgeLength: 5);

      final result = applyImportedSettings(target, {
        (ImportableSettingType.speedXY, null): 300,
        (ImportableSettingType.moveSteps, null): [5.0, 50.0],
        (ImportableSettingType.loadingDistance, null): 420,
      });

      expect(result.speedXY, 300);
      expect(result.moveSteps, [5, 50]);
      expect(result.nozzleExtruderDistance, 420);
      expect(result.speedZ, 20);
      expect(result.purgeLength, 5);
    });

    test('nothing picked leaves the settings as they are', () {
      final target = MachineSettings(speedXY: 100);

      expect(applyImportedSettings(target, const {}), target);
    });

    test('each invert is copied to its own axis', () {
      final target = MachineSettings(inverts: [false, false, false]);

      expect(applyImportedSettings(target, {(ImportableSettingType.invertX, null): true}).inverts, [
        true,
        false,
        false,
      ]);
      expect(applyImportedSettings(target, {(ImportableSettingType.invertY, null): true}).inverts, [
        false,
        true,
        false,
      ]);
      expect(applyImportedSettings(target, {(ImportableSettingType.invertZ, null): true}).inverts, [
        false,
        false,
        true,
      ]);
    });

    // The Motion page accepts settings with fewer than three inverts (see printer_settings_sections_test.dart), so
    // copying onto such a printer has to work as well.
    test('inverts onto a printer with fewer than three axes are filled up', () {
      final target = MachineSettings(inverts: [true]);

      final result = applyImportedSettings(target, {
        (ImportableSettingType.invertY, null): true,
        (ImportableSettingType.invertZ, null): true,
      });

      expect(result.inverts, [true, true, true]);
    });

    test('inverts from a printer with fewer than three axes count as not inverted', () {
      // The dialog reads the source the same way; a missing axis must not throw there either.
      final result = applyImportedSettings(MachineSettings(inverts: [true]), {
        (ImportableSettingType.invertX, null): false,
      });

      expect(result.inverts, [false, false, false]);
    });

    test('a preset is added as a copy with its own id, after the existing ones', () {
      final existing = TemperaturePreset(name: 'PLA', bedTemp: 60, extruderTemp: 200);
      final source = TemperaturePreset(name: 'PETG', bedTemp: 80, extruderTemp: 240, customGCode: 'M106 S0');
      final target = MachineSettings(temperaturePresets: [existing]);

      final result = applyImportedSettings(target, {(ImportableSettingType.tempPreset, source.uuid): source});

      expect(result.temperaturePresets, hasLength(2));
      expect(result.temperaturePresets.first, existing);
      final copy = result.temperaturePresets.last;
      expect(copy.name, 'PETG');
      expect(copy.bedTemp, 80);
      expect(copy.extruderTemp, 240);
      expect(copy.customGCode, 'M106 S0');
      expect(copy.uuid, isNot(source.uuid));
    });

    test('two presets picked at once are both added', () {
      final a = TemperaturePreset(name: 'PETG');
      final b = TemperaturePreset(name: 'ABS');

      final result = applyImportedSettings(MachineSettings(), {
        (ImportableSettingType.tempPreset, a.uuid): a,
        (ImportableSettingType.tempPreset, b.uuid): b,
      });

      expect(result.temperaturePresets.map((p) => p.name), ['PETG', 'ABS']);
    });
  });
}
