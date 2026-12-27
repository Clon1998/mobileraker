/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

/// The step chips of the move, Z-offset and extrude cards: removing with Undo, adding, and the limit of five.
void main() {
  setUpWidgetTests();

  Finder chip(String label) => find.widgetWithText(InputChip, label);
  Finder removeButtonOf(String label) => find.descendant(of: chip(label), matching: find.byTooltip('Remove'));
  Finder addChip(int index) => find.widgetWithText(ActionChip, 'Add').at(index);

  Future<PrinterEditHarness> openMotion(WidgetTester tester, {List<double> moveSteps = const [1, 10, 25]}) async {
    final h = PrinterEditHarness(
      settings: MachineSettings(moveSteps: moveSteps, babySteps: [0.05, 0.1]),
    );
    await h.open(tester, section: PrinterEditSection.motion);
    return h;
  }

  testWidgets('removing a chip offers Undo and is saved with Save', (tester) async {
    final h = await openMotion(tester);

    await tester.tap(removeButtonOf('10'));
    await tester.pumpAndSettle();

    expect(chip('10'), findsNothing);
    expect(find.text('Unsaved changes'), findsOneWidget);
    final snack = h.snackBars.shown.single;
    expect(snack.title, 'Removed 10');
    expect(snack.mainButtonTitle, 'Undo');
    await tapSave(tester);

    expect(h.machines.settingsUpdates.single.$2.moveSteps, [1, 25]);
  });

  testWidgets('Undo puts the chip back in its place, and the page has no edit left', (tester) async {
    final h = await openMotion(tester);
    await tester.tap(removeButtonOf('10'));
    await tester.pumpAndSettle();

    h.snackBars.shown.single.onMainButtonTapped!();
    await tester.pumpAndSettle();

    expect(chip('10'), findsOneWidget);
    expect(saveBar, findsNothing);
  });

  testWidgets('Undo after the value was added again does not add it twice', (tester) async {
    final h = await openMotion(tester);
    await tester.tap(removeButtonOf('10'));
    await tester.pumpAndSettle();
    await tester.tap(addChip(0));
    await tester.pumpAndSettle();
    await tester.enterText(textField('Move steps'), '10');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    h.snackBars.shown.single.onMainButtonTapped!();
    await tester.pumpAndSettle();

    expect(chip('10'), findsOneWidget);
  });

  testWidgets('Undo after Discard changes nothing', (tester) async {
    final h = await openMotion(tester);
    await tester.tap(removeButtonOf('10'));
    await tester.pumpAndSettle();
    await tapDiscard(tester);

    // The form was rebuilt; the old chips field is gone.
    h.snackBars.shown.single.onMainButtonTapped!();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(chip('10'), findsOneWidget);
    expect(saveBar, findsNothing);
  });

  testWidgets('five chips hide Add; removing one brings it back', (tester) async {
    await openMotion(tester, moveSteps: [1, 5, 10, 25, 50]);

    // Only the Z-offset card can still add.
    expect(find.widgetWithText(ActionChip, 'Add'), findsOneWidget);
    await tester.tap(removeButtonOf('50'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ActionChip, 'Add'), findsNWidgets(2));
  });

  testWidgets('new values are sorted in, and the field closes with ✕ without adding', (tester) async {
    final h = await openMotion(tester);

    await tester.tap(addChip(0));
    await tester.pumpAndSettle();
    await tester.enterText(textField('Move steps'), '5');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.done));
    await tester.pumpAndSettle();

    await tester.tap(addChip(0));
    await tester.pumpAndSettle();
    // An empty field shows ✕, which closes it.
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(textField('Move steps'), findsNothing);
    await tapSave(tester);

    expect(h.machines.settingsUpdates.single.$2.moveSteps, [1, 5, 10, 25]);
  });

  testWidgets('a decimal comma is not a number here', (tester) async {
    await openMotion(tester);
    await tester.tap(addChip(0));
    await tester.pumpAndSettle();

    await tester.enterText(textField('Move steps'), '0,5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(textField('Move steps')).decoration?.errorText, isNotNull);
    expect(chip('0.5'), findsNothing);
  });
}
