/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

void main() {
  setUpWidgetTests();

  RadioListTile<int> radio(WidgetTester tester, String title) =>
      tester.widget<RadioListTile<int>>(find.widgetWithText(RadioListTile<int>, title));

  testWidgets('picking a theme previews it and Save stores it', (tester) async {
    final h = PrinterEditHarness(machine: testMachine.copyWith(name: 'Ender'));
    await h.open(tester, section: PrinterEditSection.theme);

    await tester.tap(find.text('Voron'));
    await tester.pumpAndSettle();
    expect(h.themes.selections, ['Voron']);
    await tapSave(tester);

    expect(h.machines.updated.single.printerThemePack, 1);
  });

  testWidgets('Discard drops the preview', (tester) async {
    final h = PrinterEditHarness(machine: testMachine.copyWith(name: 'Ender'));
    await h.open(tester, section: PrinterEditSection.theme);

    await tester.tap(find.text('Voron'));
    await tester.pumpAndSettle();
    await tapDiscard(tester);

    // The selected printer (this one) uses the app's theme.
    expect(h.themes.selections, ['Voron', 'system']);
    expect(tester.widget<RadioGroup<int>>(find.byType(RadioGroup<int>)).groupValue, -1);
    expect(saveBar, findsNothing);
    expect(h.machines.updated, isEmpty);
  });

  testWidgets('leaving without saving drops the preview', (tester) async {
    final h = PrinterEditHarness(
      machine: testMachine.copyWith(name: 'Ender'),
      dialogResponse: DialogResponse.confirmed(),
    );
    await h.open(tester, section: PrinterEditSection.theme);

    await tester.tap(find.text('Voron'));
    await tester.pumpAndSettle();
    await pressBack(tester);

    expect(find.text('open'), findsOneWidget);
    expect(h.themes.selections.last, 'system');
  });

  testWidgets('non-Supporters see the themes but can\'t pick one', (tester) async {
    final h = PrinterEditHarness(machine: testMachine.copyWith(name: 'Ender'), supporter: false);
    await h.open(tester, section: PrinterEditSection.theme);

    expect(find.text('A Supporter feature'), findsOneWidget);
    expect(radio(tester, 'Voron').enabled, isFalse);
    await tester.tap(find.text('Voron'));
    await tester.pumpAndSettle();
    expect(saveBar, findsNothing);

    await tester.tap(find.text('Learn more'));
    await tester.pumpAndSettle();
    expect(h.dialogs.requests.single.type, CommonDialogs.supporterOnlyFeature);
  });
}
