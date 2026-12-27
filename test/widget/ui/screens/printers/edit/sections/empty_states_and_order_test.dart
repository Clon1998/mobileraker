/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/machine/printer_builder.dart';
import 'package:common/data/dto/machine/z_thermal_adjust.dart';
import 'package:common/data/dto/power/power_device.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/components/bottomsheet/power_devices_bottom_sheet.dart';
import 'package:mobileraker/ui/screens/printers/components/machine_settings_sections.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:mobileraker/ui/screens/printers/edit/sections/dashboard_order_section.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

/// Empty lists on the printer edit pages, and the Dashboard order page's Power tab and tab bar.
void main() {
  setUpWidgetTests();

  const devices = [
    {'device': 'printer', 'status': 'off', 'type': 'tplink_smartplug', 'locked_while_printing': true},
    {'device': 'chamber_light', 'status': 'on', 'type': 'gpio', 'locked_while_printing': false},
    {'device': '_hidden', 'status': 'on', 'type': 'gpio', 'locked_while_printing': false},
  ];

  group('Empty lists', () {
    testWidgets('no webcams: the empty state adds the first one', (tester) async {
      final h = PrinterEditHarness();
      await h.open(tester, section: PrinterEditSection.webcams);

      expect(find.text('No webcams yet'), findsOneWidget);
      // The button replaces the add row.
      expect(find.widgetWithText(ListTile, 'Add webcam'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Add webcam'));
      await tester.pumpAndSettle();

      expect(find.text('Stream URL'), findsWidgets);
    });

    testWidgets('no presets: the empty state adds the first one', (tester) async {
      final h = PrinterEditHarness(settings: MachineSettings(temperaturePresets: []));
      await h.open(tester, section: PrinterEditSection.presets);

      expect(find.text('No presets yet'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add preset'));
      await tester.pumpAndSettle();

      expect(find.text('Hotend Temperature'), findsOneWidget);
    });

    testWidgets('no macro groups: says the printer has no macros, nothing to add', (tester) async {
      final h = PrinterEditHarness(settings: MachineSettings(macroGroups: []));
      await h.open(tester, section: PrinterEditSection.macros);

      expect(find.text('No macros on Voron'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.text('Add group'), findsNothing);
    });

    testWidgets('step chips without values show the add chip and one line', (tester) async {
      final h = PrinterEditHarness(settings: MachineSettings(moveSteps: []));
      await h.open(tester, section: PrinterEditSection.motion);

      expect(find.text('None yet. Each value you add becomes a button.'), findsOneWidget);
      expect(find.text('No values Found!'), findsNothing);
    });
  });

  group('Power tab', () {
    Finder powerTab() => find.byType(PowerOrdering);
    Finder inPower(Finder f) => find.descendant(of: powerTab(), matching: f);

    Future<PrinterEditHarness> openPower(
      WidgetTester tester, {
      List<String> ordering = const [],
      bool power = true,
    }) async {
      final h = PrinterEditHarness(
        settings: MachineSettings(powerOrdering: ordering),
        powerDevices: power ? devices : null,
      );
      await h.open(tester, section: PrinterEditSection.order);
      await tester.tap(find.text('Power'));
      await tester.pumpAndSettle();
      return h;
    }

    List<String> shownNames(WidgetTester tester) => [
      for (final t in tester.widgetList<ListTile>(inPower(find.byType(ListTile)))) (t.title as Text).data!,
    ];

    testWidgets('lists the devices in the stored order, without hidden ones', (tester) async {
      await openPower(tester, ordering: ['chamber_light']);

      expect(shownNames(tester), ['Chamber Light', 'Printer']);
    });

    testWidgets('dragging a device and saving stores the order', (tester) async {
      final h = await openPower(tester);
      expect(shownNames(tester), ['Printer', 'Chamber Light']);

      final gesture = await tester.startGesture(tester.getCenter(inPower(find.byIcon(Icons.drag_handle)).first));
      await tester.pump(const Duration(milliseconds: 50));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, 9));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(h.machines.settingsUpdates.single.$2.powerOrdering, ['chamber_light', 'printer']);
    });

    testWidgets('without the power component: an empty state, no list', (tester) async {
      await openPower(tester, power: false);

      expect(find.text('No power devices'), findsOneWidget);
      expect(inPower(find.byType(ListTile)), findsNothing);
    });
  });

  testWidgets('the Sensors tab can sort z_thermal_adjust', (tester) async {
    final h = PrinterEditHarness(printer: (PrinterBuilder.preview()..zThermalAdjust = const ZThermalAdjust()).build());
    await h.open(tester, section: PrinterEditSection.order);

    expect(find.textContaining('Z Thermal Adjust'), findsOneWidget);
  });

  group('Order tabs', () {
    Future<BuildContext> contextOf(WidgetTester tester) async {
      late BuildContext captured;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              captured = context;
              return const SizedBox();
            },
          ),
        ),
      );
      return captured;
    }

    testWidgets('labels show while each fits its quarter', (tester) async {
      final context = await contextOf(tester);
      expect(orderTabsFitLabels(context, ['Sensors', 'Fans', 'Outputs', 'Power'], 380), isTrue);
    });

    testWidgets('long labels on a narrow phone switch to icons', (tester) async {
      final context = await contextOf(tester);
      expect(orderTabsFitLabels(context, ['Sensoren', 'Lüfter', 'Ausgänge', 'Strom'], 280), isFalse);
    });

    testWidgets('a narrow phone shows icons with the labels as tooltips', (tester) async {
      final h = PrinterEditHarness(settings: MachineSettings());
      await h.open(tester, section: PrinterEditSection.order, device: TestDevice.sized(300, 800));

      expect(find.text('Outputs'), findsNothing);
      expect(find.byTooltip('Outputs'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('visiblePowerDevices', () {
    PowerDevice device(String name) =>
        PowerDevice.fromJson({'device': name, 'status': 'off', 'type': 'gpio', 'locked_while_printing': false});

    final all = [device('a'), device('b'), device('_hidden'), device('c')];

    test('without an order: Moonraker\'s, hidden ones left out', () {
      expect(visiblePowerDevices(all).map((d) => d.name), ['a', 'b', 'c']);
    });

    test('stored names first, the rest after them in Moonraker\'s order', () {
      expect(visiblePowerDevices(all, ['c']).map((d) => d.name), ['c', 'a', 'b']);
    });

    test('names of removed devices are ignored', () {
      expect(visiblePowerDevices(all, ['gone', 'b', 'a']).map((d) => d.name), ['b', 'a', 'c']);
    });
  });
}
