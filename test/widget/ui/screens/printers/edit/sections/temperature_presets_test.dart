/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/server/klipper.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/data/model/moonraker_db/settings/temperature_preset.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

/// The preset list (order only) and the page of one preset.
void main() {
  setUpWidgetTests();

  final pla = TemperaturePreset(uuid: 'pla', name: 'PLA', extruderTemp: 210, bedTemp: 60);
  final petg = TemperaturePreset(uuid: 'petg', name: 'PETG', extruderTemp: 240, bedTemp: 80, customGCode: 'M106 S0');
  final settings = MachineSettings(speedXY: 123, temperaturePresets: [pla, petg]);

  MachineSettings saved(PrinterEditHarness h) => h.machines.settingsUpdates.single.$2;

  group('list', () {
    testWidgets('shows each preset with its temperatures, and no save bar', (tester) async {
      await PrinterEditHarness(settings: settings).open(tester, section: PrinterEditSection.presets);

      expect(find.text('PLA'), findsOneWidget);
      expect(find.text('210 °C / 60 °C'), findsOneWidget);
      expect(find.text('240 °C / 80 °C · G-code'), findsOneWidget);
      expect(find.text('Add preset'), findsOneWidget);
      expect(saveBar, findsNothing);
    });

    testWidgets('dragging a preset changes only the order, saved with Save', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.presets);

      await dragRow(tester, 0, 100);
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tapSave(tester);

      expect(saved(h).temperaturePresets, [petg, pla]);
      expect(saved(h).speedXY, 123);
    });

    testWidgets('a preset added on another device while reordering is kept', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.presets);
      await dragRow(tester, 0, 100);

      final abs = TemperaturePreset(uuid: 'abs', name: 'ABS', extruderTemp: 250, bedTemp: 100);
      h.settings.value = settings.copyWith(temperaturePresets: [pla, petg, abs]);
      await tester.pumpAndSettle();
      expect(find.text('ABS'), findsOneWidget);
      await tapSave(tester);

      expect(saved(h).temperaturePresets.map((p) => p.name), ['PETG', 'PLA', 'ABS']);
    });

    testWidgets('a row opens its preset', (tester) async {
      await PrinterEditHarness(settings: settings).open(tester, section: PrinterEditSection.presets);

      await tester.tap(find.text('PETG'));
      await tester.pumpAndSettle();

      expect(textOf(tester, 'Hotend Temperature'), '240');
      expect(textOf(tester, 'G-code'), 'M106 S0');
    });
  });

  group('preset page', () {
    testWidgets('editing a preset saves it in its place and keeps the other settings', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.presets, item: 'pla');

      expect(find.text('Saves to the printer for every device'), findsNothing);
      await tester.enterText(textField('Displayname'), '  PLA+  ');
      await tester.enterText(textField('Hotend Temperature'), '215');
      await tester.enterText(textField('G-code'), '  M117 PLA  ');
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(saved(h).temperaturePresets, [
        pla.copyWith(name: 'PLA+', extruderTemp: 215, customGCode: 'M117 PLA'),
        petg,
      ]);
      expect(saved(h).speedXY, 123);
      expect(h.popped, isNotEmpty);
    });

    testWidgets('emptying the G-code removes it', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.presets, item: 'petg');

      await tester.enterText(textField('G-code'), '   ');
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(saved(h).temperaturePresets.last.customGCode, isNull);
    });

    testWidgets('a new preset starts empty, so it can\'t be saved unnamed, and goes last', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.presets);
      await tester.tap(find.text('Add preset'));
      await tester.pumpAndSettle();

      expect(find.text('New Preset'), findsOneWidget);
      expect(find.text('Delete preset'), findsNothing);
      await tester.enterText(textField('Hotend Temperature'), '250');
      await tester.pumpAndSettle();
      await tapSave(tester);
      expect(h.machines.settingsUpdates, isEmpty);

      await tester.enterText(textField('Displayname'), 'ABS');
      await tester.pumpAndSettle();
      await tapSave(tester);

      final added = saved(h).temperaturePresets;
      expect(added.map((p) => p.name), ['PLA', 'PETG', 'ABS']);
      expect(added.last.extruderTemp, 250);
      expect(added.last.uuid, isNot(anyOf('pla', 'petg')));
    });

    testWidgets('back from a new, untouched preset leaves without asking', (tester) async {
      final h = PrinterEditHarness(settings: settings, dialogResponse: DialogResponse.aborted());
      await h.open(tester, section: PrinterEditSection.presets, item: newPrinterEditItem);

      await pressBack(tester);

      expect(h.dialogs.confirms, isEmpty);
      expect(h.machines.settingsUpdates, isEmpty);
    });

    testWidgets('Delete asks, removes only this preset and goes back', (tester) async {
      final h = PrinterEditHarness(settings: settings, dialogResponse: DialogResponse.confirmed());
      await h.open(tester, section: PrinterEditSection.presets, item: 'pla');

      await tester.ensureVisible(find.text('Delete preset'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete preset'));
      await tester.pumpAndSettle();

      expect(h.dialogs.confirms, ['Delete preset?']);
      expect(saved(h).temperaturePresets, [petg]);
      expect(h.popped, [true]);
    });

    testWidgets('Delete cancelled changes nothing', (tester) async {
      final h = PrinterEditHarness(settings: settings, dialogResponse: DialogResponse.aborted());
      await h.open(tester, section: PrinterEditSection.presets, item: 'pla');

      await tester.ensureVisible(find.text('Delete preset'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete preset'));
      await tester.pumpAndSettle();

      expect(h.machines.settingsUpdates, isEmpty);
      expect(find.text('Delete preset'), findsOneWidget);
    });

    testWidgets('a failed delete stays on the page and says so', (tester) async {
      final h = PrinterEditHarness(settings: settings, dialogResponse: DialogResponse.confirmed());
      h.machines.failSettings = Exception('nope');
      await h.open(tester, section: PrinterEditSection.presets, item: 'pla');

      await tester.ensureVisible(find.text('Delete preset'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete preset'));
      await tester.pumpAndSettle();

      expect(h.snackBars.shown, hasLength(1));
      expect(h.popped, isEmpty);
      expect(textOf(tester, 'Displayname'), 'PLA');
    });

    testWidgets('a preset deleted on another device while it is edited is stored again by Save', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.presets, item: 'pla');
      await tester.enterText(textField('Displayname'), 'PLA+');
      await tester.pumpAndSettle();

      h.settings.value = settings.copyWith(temperaturePresets: [petg]);
      await tester.pumpAndSettle();
      await tapSave(tester);

      // The edit wins: the preset is stored again, as the user explicitly saved it.
      expect(saved(h).temperaturePresets.map((p) => p.name), ['PETG', 'PLA+']);
    });

    testWidgets('an unknown preset id shows that it is gone', (tester) async {
      await PrinterEditHarness(settings: settings).open(tester, section: PrinterEditSection.presets, item: 'nope');

      expect(find.text('This preset no longer exists'), findsOneWidget);
      expect(saveBar, findsNothing);
    });

    testWidgets('offline: the edit is kept, Save and Delete wait for the printer', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.presets, item: 'pla');
      await tester.enterText(textField('Bed Temperature'), '65');
      await tester.pumpAndSettle();

      h.clientState.value = ClientState.error;
      await tester.pumpAndSettle();

      expect(textOf(tester, 'Bed Temperature'), '65');
      expect(saveButton(tester).onPressed, isNull);
      await tester.ensureVisible(find.text('Delete preset'));
      await tester.pumpAndSettle();
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Delete preset')).onPressed, isNull);

      h.clientState.value = ClientState.connected;
      await tester.pumpAndSettle();
      await tapSave(tester);
      expect(saved(h).temperaturePresets.first.bedTemp, 65);
    });

    testWidgets('needs Klipper to save', (tester) async {
      final h = PrinterEditHarness(settings: settings, klippy: KlipperState.startup);
      await h.open(tester, section: PrinterEditSection.presets, item: 'pla');

      await tester.enterText(textField('Bed Temperature'), '65');
      await tester.pumpAndSettle();

      expect(find.text('Waiting for Klipper'), findsOneWidget);
      expect(saveButton(tester).onPressed, isNull);
    });
  });
}
