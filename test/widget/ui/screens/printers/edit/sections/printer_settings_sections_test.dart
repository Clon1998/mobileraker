/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/data/model/moonraker_db/settings/macro_group.dart';
import 'package:common/data/model/moonraker_db/settings/temperature_preset.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

/// Extruder, the invert toggles of Motion, and dashboard order. The rest of Motion, the shared form behavior and the
/// edge cases are covered in motion_section_test.dart.
void main() {
  setUpWidgetTests();

  final settings = MachineSettings(
    extrudeFeedrate: 5,
    speedXY: 100,
    inverts: [false, false, true],
    macroGroups: [MacroGroup(name: 'Prep')],
    temperaturePresets: [TemperaturePreset(name: 'PLA', extruderTemp: 210, bedTemp: 60)],
  );

  group('Extruder & filament', () {
    testWidgets('saving writes only the extruder fields', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.extruder);

      expect(textOf(tester, 'Feedrate'), '5');
      await tester.enterText(textField('Feedrate'), '8');
      await tester.pumpAndSettle();
      await tapSave(tester);

      final (_, saved) = h.machines.settingsUpdates.single;
      expect(saved.extrudeFeedrate, 8);
      expect(saved.speedXY, 100);
      expect(saved.macroGroups.single.name, 'Prep');
    });

    testWidgets('Custom G-code replaces the built-in fields; the G-code is saved trimmed', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.extruder);
      expect(textField('Distance'), findsOneWidget);
      expect(textField('Load'), findsNothing);

      await tester.ensureVisible(find.text('Custom G-code'));
      await tester.tap(find.text('Custom G-code'));
      await tester.pumpAndSettle();

      expect(textField('Distance'), findsNothing);
      expect(find.text('Runs your G-code instead of the built-in steps.'), findsOneWidget);
      await tester.enterText(textField('Load'), '  LOAD_FILAMENT TEMP=210\n');
      await tester.pumpAndSettle();
      await tapSave(tester);

      final (_, saved) = h.machines.settingsUpdates.single;
      expect(saved.useCustomFilamentGCode, isTrue);
      expect(saved.filamentLoadGCode, 'LOAD_FILAMENT TEMP=210');
    });

    testWidgets('switching the mode back is no change', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.extruder);

      await tester.ensureVisible(find.text('Custom G-code'));
      await tester.tap(find.text('Custom G-code'));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tester.tap(find.text('Built-in'));
      await tester.pumpAndSettle();

      expect(saveBar, findsNothing);
      expect(textField('Distance'), findsOneWidget);
    });
  });

  group('Motion · invert axes', () {
    // The Z speed field is labelled Z too.
    Finder axis(String name) => find.descendant(of: find.byType(SegmentedButton<int>), matching: find.text(name));

    testWidgets('each axis toggles on its own and is saved', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.motion);

      await tester.tap(axis('X'));
      await tester.pumpAndSettle();
      await tester.tap(axis('Z'));
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(h.machines.settingsUpdates.single.$2.inverts, [true, false, false]);
    });

    testWidgets('settings with fewer than three axes still work', (tester) async {
      final h = PrinterEditHarness(settings: MachineSettings(inverts: [true]));
      await h.open(tester, section: PrinterEditSection.motion);

      await tester.tap(axis('Y'));
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(h.machines.settingsUpdates.single.$2.inverts, [true, true, false]);
    });
  });

  group('Dashboard order', () {
    testWidgets('switches between sensors, fans and outputs', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.order);

      expect(find.text('TEMPERATURE SENSOR UI-ORDERING'), findsOneWidget);
      await tester.tap(find.text('Fans'));
      await tester.pumpAndSettle();
      expect(find.text('FAN UI-ORDERING'), findsOneWidget);
      expect(saveBar, findsNothing);
    });
  });

  testWidgets('a printer page opened while offline says so', (tester) async {
    final h = PrinterEditHarness(settings: settings, clientState: ClientState.error);
    await h.open(tester, section: PrinterEditSection.extruder);

    // The settings were cached before, so the page still opens, but Save waits for the printer.
    expect(find.text('Voron is offline'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });
}
