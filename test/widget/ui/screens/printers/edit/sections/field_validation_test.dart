/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/webcam_service_type.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/data/model/moonraker_db/settings/macro_group.dart';
import 'package:common/data/model/moonraker_db/settings/temperature_preset.dart';
import 'package:common/data/model/moonraker_db/webcam_info.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

/// Every validated field of the printer edit pages: each rule rejects bad and unexpected values (error under the
/// field, Save blocked, nothing written) and a good value is accepted and saved.
void main() {
  setUpWidgetTests();

  final pla = TemperaturePreset(uuid: 'pla', name: 'PLA', extruderTemp: 210, bedTemp: 60);
  final prep = MacroGroup(uuid: 'prep', name: 'Prep');
  final settings = MachineSettings(
    speedXY: 100,
    speedZ: 20,
    moveSteps: [1, 10],
    babySteps: [0.05, 0.1],
    extrudeFeedrate: 5,
    extrudeSteps: [5, 10],
    nozzleExtruderDistance: 100,
    loadingSpeed: 5,
    purgeLength: 5,
    purgeSpeed: 2.5,
    macroGroups: [prep],
    temperaturePresets: [pla],
  );

  WebcamInfo cam(String uid, String name, [WebcamServiceType service = WebcamServiceType.mjpegStreamer]) => WebcamInfo(
    uid: uid,
    name: name,
    service: service,
    streamUrl: Uri.parse('/webcam/?action=stream'),
    snapshotUrl: Uri.parse('/webcam/?action=snapshot'),
  );
  final cams = [cam('a', 'Front'), cam('b', 'Nozzle')];

  Finder field(String label) => textField(label).first;

  String? errorOf(WidgetTester tester, String label) => tester.widget<TextField>(field(label)).decoration?.errorText;

  /// Enters [input] into [label] and checks that it is rejected and blocks saving.
  Future<void> expectRejected(WidgetTester tester, PrinterEditHarness h, String label, String input) async {
    await tester.enterText(field(label), input);
    await tester.pumpAndSettle();

    expect(errorOf(tester, label), isNotNull, reason: '"$input" in $label');
    expect(find.text('Fix the marked fields to save'), findsOneWidget, reason: '"$input" in $label');
    await tapSave(tester);
    expect(h.machines.updated, isEmpty, reason: '"$input" in $label');
    expect(h.machines.settingsUpdates, isEmpty, reason: '"$input" in $label');
    expect(h.webcams.saved, isEmpty, reason: '"$input" in $label');
    h.snackBars.shown.clear();
  }

  /// A text field: every value in [rejected] is refused, then [accepted] is saved.
  void textFieldCases({
    required String page,
    required PrinterEditSection section,
    String? item,
    required String label,
    required List<String> rejected,
    required String accepted,
    required void Function(PrinterEditHarness h) expectSaved,
    List<WebcamInfo> webcams = const [],
  }) {
    testWidgets('$page · $label rejects ${rejected.map((v) => '"$v"').join(', ')} and saves "$accepted"', (
      tester,
    ) async {
      final h = PrinterEditHarness(settings: settings, webcams: webcams);
      await h.open(tester, section: section, item: item);
      await tester.ensureVisible(field(label));
      await tester.pumpAndSettle();

      for (final input in rejected) {
        await expectRejected(tester, h, label, input);
      }
      await tester.enterText(field(label), accepted);
      await tester.pumpAndSettle();
      expect(errorOf(tester, label), isNull, reason: '"$accepted" in $label');
      expect(find.text('Fix the marked fields to save'), findsNothing);
      await tapSave(tester);

      expectSaved(h);
    });
  }

  MachineSettings savedSettings(PrinterEditHarness h) => h.machines.settingsUpdates.single.$2;

  // Too big for an int: must be refused, not saved as 0.
  const huge = '99999999999999999999999';

  group('Connection', () {
    textFieldCases(
      page: 'Connection',
      section: PrinterEditSection.connection,
      label: 'Displayname',
      rejected: [''],
      accepted: 'V',
      expectSaved: (h) => expect(h.machines.updated.single.name, 'V'),
    );
    textFieldCases(
      page: 'Connection',
      section: PrinterEditSection.connection,
      label: 'Printer - Address',
      rejected: ['', 'not an address !', 'http://'],
      accepted: '192.168.1.42:7125',
      expectSaved: (h) => expect(h.machines.updated.single.httpUri, Uri.parse('http://192.168.1.42:7125')),
    );
    textFieldCases(
      page: 'Connection',
      section: PrinterEditSection.connection,
      label: 'Client timeout',
      rejected: ['', 'abc', '1.5', '-1', '601', huge],
      accepted: '600',
      expectSaved: (h) => expect(h.machines.updated.single.timeout, 600),
    );

    testWidgets('Connection · Client timeout accepts 0', (tester) async {
      final h = PrinterEditHarness();
      await h.open(tester, section: PrinterEditSection.connection);

      await tester.enterText(field('Client timeout'), '0');
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(h.machines.updated.single.timeout, 0);
    });

    testWidgets('Connection · an IPv6 address is accepted', (tester) async {
      final h = PrinterEditHarness();
      await h.open(tester, section: PrinterEditSection.connection);

      await tester.enterText(field('Printer - Address'), '[2001:db8::1]:7125');
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(h.machines.updated.single.httpUri.host, '2001:db8::1');
    });
  });

  group('Motion', () {
    for (final (label, read) in [('X/Y', (MachineSettings s) => s.speedXY), ('Z', (MachineSettings s) => s.speedZ)]) {
      textFieldCases(
        page: 'Motion',
        section: PrinterEditSection.motion,
        label: label,
        rejected: ['', '0', '-5', '1.5', 'abc', '1e3', huge],
        accepted: '1',
        expectSaved: (h) => expect(read(savedSettings(h)), 1),
      );
    }
  });

  group('Extruder & filament', () {
    textFieldCases(
      page: 'Extruder',
      section: PrinterEditSection.extruder,
      label: 'Feedrate',
      rejected: ['', '0', 'abc', '1.5', huge],
      accepted: '1',
      expectSaved: (h) => expect(savedSettings(h).extrudeFeedrate, 1),
    );
    textFieldCases(
      page: 'Extruder',
      section: PrinterEditSection.extruder,
      label: 'Distance',
      rejected: ['', '0', '1.5', 'abc', huge],
      accepted: '1',
      expectSaved: (h) => expect(savedSettings(h).nozzleExtruderDistance, 1),
    );
    textFieldCases(
      page: 'Extruder',
      section: PrinterEditSection.extruder,
      label: 'Speed',
      rejected: ['', '0.5', 'abc'],
      accepted: '1.5',
      expectSaved: (h) => expect(savedSettings(h).loadingSpeed, 1.5),
    );
    textFieldCases(
      page: 'Extruder',
      section: PrinterEditSection.extruder,
      label: 'Purge',
      rejected: ['', '0', '2.5', 'abc'],
      accepted: '1',
      expectSaved: (h) => expect(savedSettings(h).purgeLength, 1),
    );
    textFieldCases(
      page: 'Extruder',
      section: PrinterEditSection.extruder,
      label: 'Purge speed',
      rejected: ['', '0.5', 'abc'],
      accepted: '1.5',
      expectSaved: (h) => expect(savedSettings(h).purgeSpeed, 1.5),
    );
  });

  testWidgets('an invalid entry that falls back to the stored value still counts as an edit', (tester) async {
    final h = PrinterEditHarness(settings: settings, dialogResponse: DialogResponse.aborted());
    await h.open(tester, section: PrinterEditSection.extruder);

    // An emptied purge length falls back to 5, which is also the stored value.
    await tester.ensureVisible(field('Purge'));
    await tester.enterText(field('Purge'), '');
    await tester.pumpAndSettle();

    expect(saveBar, findsOneWidget);
    expect(find.text('Fix the marked fields to save'), findsOneWidget);
    await pressBack(tester);
    expect(h.dialogs.confirms, ['Discard changes?']);
    expect(h.popped, isEmpty);
  });

  group('Step chips', () {
    Finder addChip(int index) => find.widgetWithText(ActionChip, 'Add').at(index);

    /// The confirm button next to the new value; it only works for a valid value.
    IconButton doneButton(WidgetTester tester) =>
        tester.widget<IconButton>(find.ancestor(of: find.byIcon(Icons.done), matching: find.byType(IconButton)));

    for (final (page, section, chip, label, rejected, accepted, read) in [
      (
        'Motion',
        PrinterEditSection.motion,
        0,
        'Move steps',
        ['abc', '0', '-1', '1e', '10'],
        '0.5',
        (MachineSettings s) => s.moveSteps,
      ),
      (
        'Motion',
        PrinterEditSection.motion,
        1,
        'Z-Offset steps',
        ['abc', '0', '0.0001', '0.1'],
        '0.01',
        (MachineSettings s) => s.babySteps,
      ),
      (
        'Extruder',
        PrinterEditSection.extruder,
        0,
        'Extrude steps',
        ['abc', '0', '1.5', '10'],
        '25',
        (MachineSettings s) => s.extrudeSteps,
      ),
    ]) {
      testWidgets('$page · $label rejects ${rejected.map((v) => '"$v"').join(', ')} and saves "$accepted"', (
        tester,
      ) async {
        final h = PrinterEditHarness(settings: settings);
        await h.open(tester, section: section);
        await tester.ensureVisible(addChip(chip));
        await tester.tap(addChip(chip));
        await tester.pumpAndSettle();

        for (final input in rejected) {
          await tester.enterText(field(label), input);
          await tester.pumpAndSettle();
          expect(errorOf(tester, label), isNotNull, reason: '"$input" in $label');
          expect(doneButton(tester).onPressed, isNull, reason: '"$input" in $label');
        }
        // The last rejected value is one of the existing chips.
        expect(find.text('Value already present.'), findsOneWidget);

        await tester.enterText(field(label), accepted);
        await tester.pumpAndSettle();
        expect(errorOf(tester, label), isNull);
        await tester.tap(find.byIcon(Icons.done));
        await tester.pumpAndSettle();
        await tapSave(tester);

        expect(read(savedSettings(h)), contains(num.parse(accepted)));
      });
    }

    testWidgets('Enter only adds a valid value', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.motion);
      await tester.tap(addChip(0));
      await tester.pumpAndSettle();

      // Not a number, too small, empty and an existing chip stay in the input with their error.
      for (final input in ['abc', '0', '', '10']) {
        await tester.enterText(field('Move steps'), input);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: '"$input"');
        expect(errorOf(tester, 'Move steps'), isNotNull, reason: '"$input"');
      }

      await tester.enterText(field('Move steps'), '0.5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(savedSettings(h).moveSteps, [0.5, 1, 10]);
    });

    testWidgets('an error does not move the ✓ button', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.motion);
      await tester.tap(addChip(0));
      await tester.pumpAndSettle();

      await tester.enterText(field('Move steps'), '5');
      await tester.pumpAndSettle();
      final before = tester.getCenter(find.byIcon(Icons.done));

      await tester.enterText(field('Move steps'), '10');
      await tester.pumpAndSettle();
      expect(errorOf(tester, 'Move steps'), isNotNull);
      expect(tester.getCenter(find.byIcon(Icons.done)), before);
    });
  });

  group('Temperature preset page', () {
    textFieldCases(
      page: 'Preset',
      section: PrinterEditSection.presets,
      item: 'pla',
      label: 'Displayname',
      rejected: ['', '   '],
      accepted: 'PETG',
      expectSaved: (h) => expect(savedSettings(h).temperaturePresets.single.name, 'PETG'),
    );
    // The test printer has no heater config, so the defaults apply: 0-500 °C hotend, 0-120 °C bed.
    textFieldCases(
      page: 'Preset',
      section: PrinterEditSection.presets,
      item: 'pla',
      label: 'Hotend Temperature',
      rejected: ['', 'abc', '-1', '501', '210.5', huge],
      accepted: '500',
      expectSaved: (h) => expect(savedSettings(h).temperaturePresets.single.extruderTemp, 500),
    );
    textFieldCases(
      page: 'Preset',
      section: PrinterEditSection.presets,
      item: 'pla',
      label: 'Bed Temperature',
      rejected: ['', 'abc', '-1', '121', '60.5'],
      accepted: '0',
      expectSaved: (h) => expect(savedSettings(h).temperaturePresets.single.bedTemp, 0),
    );

    testWidgets('Preset · a too hot temperature names the limit', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.presets, item: 'pla');

      await tester.enterText(field('Bed Temperature'), '121');
      await tester.pumpAndSettle();

      expect(find.text('Value is above the maximum allowed temperature of 120°C'), findsOneWidget);
    });
  });

  group('Macro group page', () {
    textFieldCases(
      page: 'Macro group',
      section: PrinterEditSection.macros,
      item: 'prep',
      label: 'Displayname',
      rejected: ['', '   '],
      accepted: 'Start',
      expectSaved: (h) => expect(savedSettings(h).macroGroups.single.name, 'Start'),
    );
  });

  group('Webcam page', () {
    WebcamInfo savedCam(PrinterEditHarness h) => h.webcams.saved.single;

    textFieldCases(
      page: 'Webcam',
      section: PrinterEditSection.webcams,
      item: 'a',
      label: 'Displayname',
      webcams: cams,
      // A taken name, also with spaces around it.
      rejected: ['', '   ', 'Nozzle', ' Nozzle '],
      accepted: 'Chamber',
      expectSaved: (h) => expect(savedCam(h).name, 'Chamber'),
    );
    textFieldCases(
      page: 'Webcam',
      section: PrinterEditSection.webcams,
      item: 'a',
      label: 'Stream URL',
      webcams: cams,
      rejected: ['', 'not a url', 'ftp://cam.local/stream'],
      accepted: '/stream',
      expectSaved: (h) => expect(savedCam(h).streamUrl, Uri.parse('/stream')),
    );
    textFieldCases(
      page: 'Webcam',
      section: PrinterEditSection.webcams,
      item: 'a',
      label: 'Snapshot URL',
      webcams: cams,
      rejected: ['', '   ', 'snap shot'],
      accepted: 'http://cam.local:8080/snapshot',
      expectSaved: (h) => expect(savedCam(h).snapshotUrl, Uri.parse('http://cam.local:8080/snapshot')),
    );
    textFieldCases(
      page: 'Webcam',
      section: PrinterEditSection.webcams,
      item: 'a',
      label: 'Target FPS',
      webcams: [cam('a', 'Front', WebcamServiceType.mjpegStreamerAdaptive)],
      rejected: ['', '-1', 'abc', '1.5', huge],
      accepted: '0',
      expectSaved: (h) => expect(savedCam(h).targetFps, 0),
    );

    testWidgets('Webcam · a taken name says so', (tester) async {
      final h = PrinterEditHarness(webcams: cams);
      await h.open(tester, section: PrinterEditSection.webcams, item: 'a');

      await tester.enterText(field('Displayname'), 'Nozzle');
      await tester.pumpAndSettle();

      expect(find.text('A webcam with this name already exists!'), findsOneWidget);
    });

    testWidgets('Webcam · its own name is not taken', (tester) async {
      final h = PrinterEditHarness(webcams: cams);
      await h.open(tester, section: PrinterEditSection.webcams, item: 'a');

      await tester.enterText(field('Displayname'), 'Fron');
      await tester.pumpAndSettle();
      await tester.enterText(field('Displayname'), 'Front');
      await tester.pumpAndSettle();

      expect(errorOf(tester, 'Displayname'), isNull);
      expect(saveBar, findsNothing);
    });
  });

  /// Scrolls [finder] into view and taps it.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('HTTP headers', () {
    Future<PrinterEditHarness> openHeaders(WidgetTester tester) async {
      final h = PrinterEditHarness(machine: testMachine.copyWith(httpHeaders: {'X-Api-Key': 'abc'}));
      await h.open(tester, section: PrinterEditSection.connection);
      await tester.ensureVisible(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      return h;
    }

    testWidgets('a header name must be given, without spaces or colons, and not twice', (tester) async {
      final h = await openHeaders(tester);

      for (final (input, error) in [
        ('', 'This field cannot be empty.'),
        ('   ', 'This field cannot be empty.'),
        ('X Token', 'Use letters, digits and - only, no spaces or colons.'),
        ('X:Token', 'Use letters, digits and - only, no spaces or colons.'),
        ('Bäd', 'Use letters, digits and - only, no spaces or colons.'),
        // Header names don't care about case.
        ('x-api-key', 'This header is already set.'),
      ]) {
        await tester.enterText(field('Header'), input);
        await tapVisible(tester, find.widgetWithText(FilledButton, 'Apply'));
        expect(find.text(error), findsOneWidget, reason: '"$input"');
      }
      expect(saveBar, findsNothing);

      // An empty value is fine; spaces around the name are dropped.
      await tester.enterText(field('Header'), ' X-Token ');
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Apply'));
      await tapSave(tester);

      expect(h.machines.updated.single.httpHeaders, {'X-Api-Key': 'abc', 'X-Token': ''});
    });

    testWidgets('an existing header can be edited, renamed in another case, and removed', (tester) async {
      final h = PrinterEditHarness(machine: testMachine.copyWith(httpHeaders: {'X-Api-Key': 'abc', 'X-Other': '1'}));
      await h.open(tester, section: PrinterEditSection.connection);
      await tester.ensureVisible(find.text('X-Api-Key'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('X-Api-Key'));
      await tester.pumpAndSettle();
      // Its own name in another case is no duplicate.
      await tester.enterText(field('Header'), 'x-api-key');
      await tester.enterText(field('Header-Value'), 'xyz');
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Apply'));
      // Renamed in place.
      expect(tester.getTopLeft(find.text('x-api-key')).dy, lessThan(tester.getTopLeft(find.text('X-Other')).dy));
      await tapVisible(
        tester,
        find.descendant(of: find.widgetWithText(ListTile, 'X-Other'), matching: find.byTooltip('Remove')),
      );
      await tapSave(tester);

      expect(h.machines.updated.single.httpHeaders, {'x-api-key': 'xyz'});
    });

    testWidgets('Cancel adds nothing', (tester) async {
      await openHeaders(tester);

      await tester.enterText(field('Header'), 'X-Token');
      await tapVisible(tester, find.text('Cancel'));

      expect(find.text('X-Token'), findsNothing);
      expect(saveBar, findsNothing);
    });
  });

  group('Home Wi-Fi names', () {
    Future<PrinterEditHarness> openWifi(WidgetTester tester) async {
      final h = PrinterEditHarness(machine: testMachine.copyWith(localSsids: ['HomeNet']));
      await h.open(tester, section: PrinterEditSection.remote);
      await tester.tap(find.text('Enter name'));
      await tester.pumpAndSettle();
      return h;
    }

    testWidgets('a name must be given, fit Wi-Fi\'s 32 bytes and not be in the list yet', (tester) async {
      final h = await openWifi(tester);

      for (final (input, error) in [
        ('', 'This field cannot be empty.'),
        ('   ', 'This field cannot be empty.'),
        ('HomeNet', '"HomeNet" is already in the list.'),
        ('A' * 33, 'Wi-Fi names have at most 32 bytes.'),
        // 17 umlauts are 34 bytes.
        ('ä' * 17, 'Wi-Fi names have at most 32 bytes.'),
      ]) {
        await tester.enterText(field('WiFi Name (SSID)'), input);
        await tapVisible(tester, find.widgetWithText(FilledButton, 'Add'));
        expect(find.text(error), findsOneWidget, reason: '"$input"');
      }
      expect(saveBar, findsNothing);

      // 15 umlauts and two spaces are exactly 32 bytes; names keep their spaces.
      await tester.enterText(field('WiFi Name (SSID)'), ' ${'ä' * 15} ');
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Add'));
      await tapSave(tester);

      expect(h.machines.updated.single.localSsids, ['HomeNet', ' ${'ä' * 15} ']);
    });
  });
}
