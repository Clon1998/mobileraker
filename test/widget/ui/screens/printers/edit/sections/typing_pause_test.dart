/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/printers/edit/components/printer_edit_form.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

/// While someone types, the save bar waits 400 ms and field errors 600 ms. Taps, leaving the field, back and Save never
/// wait.
void main() {
  setUpWidgetTests();

  const speedXY = 'X/Y';
  final settings = MachineSettings(speedXY: 100, speedZ: 20, moveSteps: [1, 10]);

  Future<PrinterEditHarness> openMotion(WidgetTester tester, {DialogResponse? dialogResponse}) async {
    final h = PrinterEditHarness(
      settings: settings,
      typingDelays: const PrinterEditTypingDelays(),
      dialogResponse: dialogResponse,
    );
    await h.open(tester, section: PrinterEditSection.motion);
    return h;
  }

  String? errorOf(WidgetTester tester, String label) =>
      tester.widget<TextField>(textField(label).first).decoration?.errorText;

  testWidgets('the save bar waits for a 400 ms typing pause', (tester) async {
    await openMotion(tester);

    await tester.enterText(textField(speedXY), '150');
    await tester.pump(const Duration(milliseconds: 300));
    expect(saveBar, findsNothing);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Unsaved changes'), findsOneWidget);
  });

  testWidgets('every key starts the pause again', (tester) async {
    await openMotion(tester);

    await tester.enterText(textField(speedXY), '1');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(textField(speedXY), '15');
    await tester.pump(const Duration(milliseconds: 300));
    expect(saveBar, findsNothing);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Unsaved changes'), findsOneWidget);
  });

  testWidgets('an error waits 600 ms, then the bar asks to fix it', (tester) async {
    await openMotion(tester);

    await tester.enterText(textField(speedXY), '0');
    await tester.pump(const Duration(milliseconds: 500));
    expect(errorOf(tester, speedXY), isNull);
    expect(find.text('Fix the marked fields to save'), findsNothing);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 400));
    expect(errorOf(tester, speedXY), isNotNull);
    expect(find.text('Fix the marked fields to save'), findsOneWidget);
  });

  testWidgets('a shown error clears with the next valid key', (tester) async {
    await openMotion(tester);
    await tester.enterText(textField(speedXY), '0');
    await tester.pump(const Duration(seconds: 1));
    expect(errorOf(tester, speedXY), isNotNull);

    await tester.enterText(textField(speedXY), '5');
    await tester.pump();

    expect(errorOf(tester, speedXY), isNull);
  });

  testWidgets('leaving the field shows the bar and the error at once', (tester) async {
    await openMotion(tester);

    await tester.enterText(textField(speedXY), '0');
    await tester.pump(const Duration(milliseconds: 100));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();

    expect(errorOf(tester, speedXY), isNotNull);
    expect(find.text('Fix the marked fields to save'), findsOneWidget);
  });

  testWidgets('a tap is a finished change: the bar shows at once', (tester) async {
    await openMotion(tester);

    await tester.tap(find.text('X'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Unsaved changes'), findsOneWidget);
  });

  testWidgets('back right after typing still asks first', (tester) async {
    final h = await openMotion(tester, dialogResponse: DialogResponse.aborted());

    await tester.enterText(textField(speedXY), '150');
    await tester.pump(const Duration(milliseconds: 100));
    final NavigatorState navigator = tester.state(find.byType(Navigator).last);
    await navigator.maybePop();
    await tester.pump();

    expect(h.dialogs.confirms, ['Discard changes?']);
    expect(h.popped, isEmpty);
  });

  testWidgets('Save right after typing an invalid value shows the error at once', (tester) async {
    final h = await openMotion(tester);
    await tester.enterText(textField(speedXY), '0');
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(textField(speedXY), '');
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.descendant(of: saveBar, matching: find.text('Save')));
    await tester.pump();

    expect(errorOf(tester, speedXY), isNotNull);
    expect(h.machines.settingsUpdates, isEmpty);
  });

  group('step chips', () {
    Finder addChip() => find.widgetWithText(ActionChip, 'Add').first;

    testWidgets('the new value\'s error waits for the pause; ✓ checks at once', (tester) async {
      final h = await openMotion(tester);
      await tester.ensureVisible(addChip());
      await tester.tap(addChip());
      await tester.pumpAndSettle();

      await tester.enterText(textField('Move steps'), 'abc');
      await tester.pump(const Duration(milliseconds: 300));
      expect(errorOf(tester, 'Move steps'), isNull);

      // Confirming before the pause neither adds nor crashes; the error shows right away.
      await tester.tap(find.byIcon(Icons.done));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(errorOf(tester, 'Move steps'), isNotNull);
      expect(h.machines.settingsUpdates, isEmpty);
    });
  });
}
