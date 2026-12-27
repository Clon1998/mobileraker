/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/server/klipper.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

void main() {
  setUpWidgetTests();

  final settings = MachineSettings(speedXY: 100, speedZ: 20, macroGroups: const []);
  const speedXY = 'X/Y';

  testWidgets('shows the stored values without a save bar', (tester) async {
    final h = PrinterEditHarness(settings: settings);
    await h.open(tester, section: PrinterEditSection.motion);

    expect(find.text('Motion'), findsOneWidget);
    expect(find.text('Saved on Voron, for every device.'), findsOneWidget);
    expect(textOf(tester, speedXY), '100');
    expect(saveBar, findsNothing);
  });

  testWidgets('an edit shows the save bar, changing it back hides it', (tester) async {
    final h = PrinterEditHarness(settings: settings);
    await h.open(tester, section: PrinterEditSection.motion);

    await tester.enterText(textField(speedXY), '150');
    await tester.pumpAndSettle();
    expect(saveBar, findsOneWidget);
    expect(find.text('Unsaved changes'), findsOneWidget);
    expect(find.text('Saves to the printer for every device'), findsOneWidget);

    await tester.enterText(textField(speedXY), '100');
    await tester.pumpAndSettle();
    expect(saveBar, findsNothing);
  });

  testWidgets('saving writes only the motion fields and goes back', (tester) async {
    final h = PrinterEditHarness(settings: settings);
    await h.open(tester, section: PrinterEditSection.motion);

    await tester.enterText(textField(speedXY), '150');
    await tester.tap(find.text('X'));
    await tester.pumpAndSettle();
    await tapSave(tester);

    final (_, saved) = h.machines.settingsUpdates.single;
    expect(saved.speedXY, 150);
    expect(saved.inverts.first, isTrue);
    expect(saved.speedZ, 20);
    expect(h.popped, [true]);
    expect(h.snackBars.shown.single.title, 'Motion saved on Voron');
  });

  testWidgets('Discard puts the stored values back and stays', (tester) async {
    final h = PrinterEditHarness(settings: settings);
    await h.open(tester, section: PrinterEditSection.motion);

    await tester.enterText(textField(speedXY), '150');
    await tester.pumpAndSettle();
    await tapDiscard(tester);

    expect(textOf(tester, speedXY), '100');
    expect(saveBar, findsNothing);
    expect(find.text('Motion'), findsOneWidget);
    expect(h.machines.settingsUpdates, isEmpty);
  });

  testWidgets('an invalid value blocks saving', (tester) async {
    final h = PrinterEditHarness(settings: settings);
    await h.open(tester, section: PrinterEditSection.motion);

    await tester.enterText(textField(speedXY), '');
    await tester.pumpAndSettle();
    expect(find.text('Fix the marked fields to save'), findsOneWidget);
    await tapSave(tester);

    expect(h.machines.settingsUpdates, isEmpty);
    expect(h.snackBars.shown.single.title, 'Saving failed!');
    expect(find.text('Motion'), findsOneWidget);
  });

  group('back', () {
    testWidgets('without edits goes back right away', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.motion);

      await pressBack(tester);

      expect(h.dialogs.confirms, isEmpty);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('with edits asks; Keep editing stays with the edits', (tester) async {
      final h = PrinterEditHarness(settings: settings, dialogResponse: DialogResponse.aborted());
      await h.open(tester, section: PrinterEditSection.motion);

      await tester.enterText(textField(speedXY), '150');
      await tester.pumpAndSettle();
      await pressBack(tester);

      expect(h.dialogs.confirms, ['Discard changes?']);
      expect(textOf(tester, speedXY), '150');
      expect(saveBar, findsOneWidget);
    });

    testWidgets('with edits asks; Discard goes back without saving', (tester) async {
      final h = PrinterEditHarness(settings: settings, dialogResponse: DialogResponse.confirmed());
      await h.open(tester, section: PrinterEditSection.motion);

      await tester.enterText(textField(speedXY), '150');
      await tester.pumpAndSettle();
      await pressBack(tester);

      expect(find.text('open'), findsOneWidget);
      expect(h.machines.settingsUpdates, isEmpty);
    });
  });

  group('edge cases', () {
    testWidgets('the printer going offline keeps the edits and turns Save off until it is back', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.motion);

      await tester.enterText(textField(speedXY), '150');
      await tester.pumpAndSettle();
      h.clientState.value = ClientState.error;
      await tester.pumpAndSettle();

      expect(find.text('Voron is offline'), findsOneWidget);
      expect(find.text('Waiting for Voron'), findsOneWidget);
      expect(saveButton(tester).onPressed, isNull);
      expect(textOf(tester, speedXY), '150');

      h.clientState.value = ClientState.connected;
      await tester.pumpAndSettle();
      expect(find.text('Voron is offline'), findsNothing);
      expect(saveButton(tester).onPressed, isNotNull);
      await tapSave(tester);
      expect(h.machines.settingsUpdates.single.$2.speedXY, 150);
    });

    testWidgets('settings saved by another device meanwhile neither reset the form nor get overwritten', (
      tester,
    ) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.motion);

      await tester.enterText(textField(speedXY), '150');
      await tester.pumpAndSettle();
      // Another phone changes the presets and the Z speed while this one edits.
      h.settings.value = settings.copyWith(speedZ: 30, extrudeFeedrate: 9);
      await tester.pumpAndSettle();
      expect(textOf(tester, speedXY), '150');

      await tapSave(tester);
      final (_, saved) = h.machines.settingsUpdates.single;
      expect(saved.speedXY, 150);
      // This page's own fields win, the rest is what the other device stored.
      expect(saved.speedZ, 20);
      expect(saved.extrudeFeedrate, 9);
    });

    testWidgets('a failed save keeps the page and the edits', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      h.machines.failSettings = Exception('Moonraker said no');
      await h.open(tester, section: PrinterEditSection.motion);

      await tester.enterText(textField(speedXY), '150');
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(h.snackBars.shown.single.title, 'Saving failed!');
      expect(find.text('Motion'), findsOneWidget);
      expect(textOf(tester, speedXY), '150');
      expect(saveBar, findsOneWidget);
      expect(h.popped, isEmpty);
    });

    testWidgets('does not need Klipper', (tester) async {
      final h = PrinterEditHarness(settings: settings, klippy: KlipperState.startup);
      await h.open(tester, section: PrinterEditSection.motion);

      await tester.enterText(textField(speedXY), '150');
      await tester.pumpAndSettle();

      expect(saveButton(tester).onPressed, isNotNull);
    });
  });
}
