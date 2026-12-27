/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/server/klipper.dart';
import 'package:common/data/model/moonraker_db/settings/gcode_macro.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/data/model/moonraker_db/settings/macro_group.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/components/bottomsheet/macro_group/macro_settings_bottom_sheet.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:mobileraker/ui/screens/printers/edit/sections/macro_group_page.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

/// The macro group list (order only), the page of one group, and how its edit is merged with the stored groups.
void main() {
  setUpWidgetTests();

  final start = GCodeMacro(uuid: 'm-start', name: 'PRINT_START');
  final purge = GCodeMacro(uuid: 'm-purge', name: 'PURGE_LINE');
  final park = GCodeMacro(uuid: 'm-park', name: 'PARK', visible: false);
  final load = GCodeMacro(uuid: 'm-load', name: 'LOAD');
  final old = GCodeMacro(uuid: 'm-old', name: 'OLD_MACRO', forRemoval: DateTime(2026));

  MacroGroup prepGroup([List<GCodeMacro>? macros]) =>
      MacroGroup(uuid: 'prep', name: 'Prep', macros: macros ?? [start, purge, park, old]);
  MacroGroup filamentGroup([List<GCodeMacro>? macros]) =>
      MacroGroup(uuid: 'filament', name: 'Filament', macros: macros ?? [load]);
  MacroGroup defaultGroup([List<GCodeMacro> macros = const []]) =>
      MacroGroup.defaultGroup(name: 'Default', macros: macros);

  MachineSettings settingsWith(List<MacroGroup> groups) => MachineSettings(speedXY: 77, macroGroups: groups);
  final settings = settingsWith([prepGroup(), filamentGroup(), defaultGroup()]);

  MachineSettings saved(PrinterEditHarness h) => h.machines.settingsUpdates.single.$2;
  MacroGroup savedGroup(PrinterEditHarness h, String uuid) => saved(h).macroGroups.firstWhere((g) => g.uuid == uuid);

  group('list', () {
    testWidgets('shows each group with its counts and gone macros', (tester) async {
      await PrinterEditHarness(settings: settings).open(tester, section: PrinterEditSection.macros);

      expect(find.text('Prep'), findsOneWidget);
      expect(find.text('1 macro is gone from the printer config'), findsOneWidget);
      expect(find.text('Filament'), findsOneWidget);
      expect(find.text('1 macro'), findsOneWidget);
      expect(saveBar, findsNothing);
    });

    testWidgets('dragging a group changes only the order', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.macros);

      await dragRow(tester, 0, 100);
      await tapSave(tester);

      expect(saved(h).macroGroups.map((g) => g.uuid), ['filament', 'prep', 'default']);
      expect(saved(h).speedXY, 77);
    });
  });

  group('group page', () {
    Future<PrinterEditHarness> openPrep(WidgetTester tester, {MachineSettings? s, DialogResponse? dialog}) async {
      final h = PrinterEditHarness(settings: s ?? settings, dialogResponse: dialog);
      await h.open(tester, section: PrinterEditSection.macros, item: 'prep');
      return h;
    }

    testWidgets('shows the macros with hidden, gone and state hints', (tester) async {
      await openPrep(tester);

      expect(textOf(tester, 'Displayname'), 'Prep');
      expect(find.text('PRINT START'), findsOneWidget);
      expect(find.text('Hidden'), findsOneWidget);
      expect(find.text('Gone from the printer config'), findsOneWidget);
      expect(find.byTooltip('Remove'), findsOneWidget);
    });

    testWidgets('renaming saves the trimmed name; the other groups stay', (tester) async {
      final h = await openPrep(tester);

      await tester.enterText(textField('Displayname'), '  Start  ');
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(savedGroup(h, 'prep').name, 'Start');
      expect(savedGroup(h, 'filament'), filamentGroup());
      expect(saved(h).speedXY, 77);
    });

    testWidgets('the eye hides and shows a macro; both ways back is no edit', (tester) async {
      final h = await openPrep(tester);

      await tester.tap(find.byTooltip('Hide').first);
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tester.tap(find.byTooltip('Show').first);
      await tester.pumpAndSettle();
      expect(saveBar, findsNothing);

      await tester.tap(find.byTooltip('Show'));
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(savedGroup(h, 'prep').macros.firstWhere((m) => m.uuid == 'm-park').visible, isTrue);
    });

    testWidgets('hiding a macro grows its row and moves its title without a jump', (tester) async {
      await openPrep(tester);
      final row = find.byKey(const ValueKey('m-start'));
      final title = find.descendant(of: row, matching: find.text(start.beautifiedName));
      ({double height, double titleTop}) measure() =>
          (height: tester.getSize(row).height, titleTop: tester.getTopLeft(title).dy - tester.getTopLeft(row).dy);

      final frames = [measure()];
      await tester.tap(find.descendant(of: row, matching: find.byTooltip('Hide')));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        frames.add(measure());
      }

      expect(frames.last.height, greaterThan(frames.first.height));
      // ListTile's own subtitle would change both in a single frame.
      for (var i = 1; i < frames.length; i++) {
        expect((frames[i].height - frames[i - 1].height).abs(), lessThan(4), reason: 'height, frame $i');
        expect((frames[i].titleTop - frames[i - 1].titleTop).abs(), lessThan(3), reason: 'title, frame $i');
      }
    });

    testWidgets('a gone macro can be removed', (tester) async {
      final h = await openPrep(tester);

      await tester.tap(find.byTooltip('Remove'));
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(savedGroup(h, 'prep').macros.map((m) => m.uuid), ['m-start', 'm-purge', 'm-park']);
    });

    testWidgets('dragging a macro reorders it', (tester) async {
      final h = await openPrep(tester);

      await dragRow(tester, 0, 70);
      await tapSave(tester);

      expect(savedGroup(h, 'prep').macros.first.uuid, 'm-purge');
    });

    testWidgets('a macro tapped opens its sheet; its changes stay in the draft until Save', (tester) async {
      final h = await openPrep(tester);
      h.sheets.result = BottomSheetResult.confirmed((macro: start.copyWith(showForState: {}), groupUuid: 'prep'));

      await tester.tap(find.text('PRINT START'));
      await tester.pumpAndSettle();

      final args = h.sheets.shown.single.data as MacroSettingsSheetArgs;
      expect(args.macro, start);
      expect(args.groupUuid, 'prep');
      expect(find.text('Shown in no print state'), findsOneWidget);
      expect(h.machines.settingsUpdates, isEmpty);
      await tapSave(tester);

      expect(savedGroup(h, 'prep').macros.first.showForState, isEmpty);
    });

    testWidgets('a dismissed macro sheet changes nothing', (tester) async {
      final h = await openPrep(tester);

      await tester.tap(find.text('PRINT START'));
      await tester.pumpAndSettle();

      expect(h.sheets.shown, hasLength(1));
      expect(saveBar, findsNothing);
    });

    testWidgets('moving a macro to another group through its sheet', (tester) async {
      final h = await openPrep(tester);
      h.sheets.result = BottomSheetResult.confirmed((macro: start, groupUuid: 'filament'));

      await tester.tap(find.text('PRINT START'));
      await tester.pumpAndSettle();
      expect(find.text('PRINT START'), findsNothing);
      await tapSave(tester);

      expect(savedGroup(h, 'prep').macros.map((m) => m.uuid), isNot(contains('m-start')));
      expect(savedGroup(h, 'filament').macros.map((m) => m.uuid), ['m-load', 'm-start']);
    });

    testWidgets('Add macros takes the sheet\'s list and pulls the macros out of their old group', (tester) async {
      final h = await openPrep(tester);
      h.sheets.result = BottomSheetResult.confirmed([start, purge, park, old, load]);

      await tester.tap(find.text('Add macros'));
      await tester.pumpAndSettle();
      expect(find.text('LOAD'), findsOneWidget);
      await tapSave(tester);

      expect(savedGroup(h, 'prep').macros.last.uuid, 'm-load');
      expect(savedGroup(h, 'filament').macros, isEmpty);
    });

    testWidgets('an emptied group asks for its first macro and can be saved', (tester) async {
      final h = await openPrep(
        tester,
        s: settingsWith([
          prepGroup([old]),
          defaultGroup(),
        ]),
      );

      await tester.tap(find.byTooltip('Remove'));
      await tester.pumpAndSettle();

      expect(find.text('Add your first macro'), findsOneWidget);
      expect(find.text('Add macros'), findsNothing);
      await tapSave(tester);
      expect(savedGroup(h, 'prep').macros, isEmpty);
    });

    testWidgets('Delete moves the macros to the default group and says so', (tester) async {
      final h = await openPrep(tester, dialog: DialogResponse.confirmed());

      await tester.ensureVisible(find.text('Delete group'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete group'));
      await tester.pumpAndSettle();

      expect(h.dialogs.confirms, ['Delete group?']);
      expect(saved(h).macroGroups.map((g) => g.uuid), ['filament', 'default']);
      expect(savedGroup(h, 'default').macros.map((m) => m.uuid), ['m-start', 'm-purge', 'm-park', 'm-old']);
      expect(h.snackBars.shown.single.title, 'Deleted group Prep');
      expect(h.popped, [true]);
    });

    testWidgets('the default group has no name field and no Delete', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.macros, item: 'default');

      expect(textField('Displayname'), findsNothing);
      expect(find.text('Delete group'), findsNothing);
      expect(find.textContaining('can\'t be renamed or deleted'), findsOneWidget);
    });

    testWidgets('a new group needs a name, then goes last', (tester) async {
      final h = PrinterEditHarness(settings: settings, dialogResponse: DialogResponse.aborted());
      await h.open(tester, section: PrinterEditSection.macros);
      await tester.tap(find.text('Add group'));
      await tester.pumpAndSettle();

      expect(find.text('New Macro - Group'), findsOneWidget);
      // Untouched, back doesn't ask.
      expect(saveBar, findsNothing);
      await tester.enterText(textField('Displayname'), '   ');
      await tester.pumpAndSettle();
      expect(find.text('Fix the marked fields to save'), findsOneWidget);

      await tester.enterText(textField('Displayname'), 'End');
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(saved(h).macroGroups.map((g) => g.name), ['Prep', 'Filament', 'Default', 'End']);
    });

    testWidgets('an unknown group shows that it is gone', (tester) async {
      final h = PrinterEditHarness(settings: settings);
      await h.open(tester, section: PrinterEditSection.macros, item: 'nope');

      expect(find.text('This group no longer exists'), findsOneWidget);
    });

    testWidgets('offline keeps the edit and blocks Save; Klipper not ready blocks it too', (tester) async {
      final h = await openPrep(tester);
      await tester.enterText(textField('Displayname'), 'Start');
      await tester.pumpAndSettle();

      h.clientState.value = ClientState.error;
      await tester.pumpAndSettle();
      expect(saveButton(tester).onPressed, isNull);
      expect(textOf(tester, 'Displayname'), 'Start');

      h.clientState.value = ClientState.connected;
      await tester.pumpAndSettle();
      await tapSave(tester);
      expect(savedGroup(h, 'prep').name, 'Start');
    });

    testWidgets('needs Klipper to save', (tester) async {
      final h = PrinterEditHarness(settings: settings, klippy: KlipperState.error);
      await h.open(tester, section: PrinterEditSection.macros, item: 'prep');
      await tester.enterText(textField('Displayname'), 'Start');
      await tester.pumpAndSettle();

      expect(find.text('Waiting for Klipper'), findsOneWidget);
      expect(saveButton(tester).onPressed, isNull);
    });
  });

  group('applyMacroGroupEdit', () {
    test('only this group is replaced; groups added meanwhile stay', () {
      final initial = [prepGroup(), filamentGroup()];
      final draft = [
        prepGroup([purge, start]),
        filamentGroup(),
      ];
      final extra = MacroGroup(uuid: 'extra', name: 'Extra');
      final latest = settingsWith([prepGroup(), filamentGroup(), extra]);

      final result = applyMacroGroupEdit(latest, initial, draft, 'prep');

      expect(result.macroGroups.map((g) => g.uuid), ['prep', 'filament', 'extra']);
      expect(result.macroGroups.first.macros, [purge, start]);
    });

    test('a macro taken into this group leaves its old group, even one edited meanwhile', () {
      final initial = [
        prepGroup([start]),
        filamentGroup([load]),
      ];
      final draft = [
        prepGroup([start, load]),
        filamentGroup([]),
      ];
      // Another device renamed Filament and added a macro to it.
      final latest = settingsWith([
        prepGroup([start]),
        filamentGroup([load, purge]).copyWith(name: 'Fil'),
      ]);

      final result = applyMacroGroupEdit(latest, initial, draft, 'prep');

      expect(result.macroGroups[1].name, 'Fil');
      expect(result.macroGroups[1].macros, [purge]);
      expect(result.macroGroups[0].macros, [start, load]);
    });

    test('a macro moved out goes to its target group, once', () {
      final initial = [
        prepGroup([start, purge]),
        filamentGroup([load]),
      ];
      final draft = [
        prepGroup([purge]),
        filamentGroup([load, start]),
      ];
      final latest = settingsWith([
        prepGroup([start, purge]),
        filamentGroup([load]),
      ]);

      final result = applyMacroGroupEdit(latest, initial, draft, 'prep');
      expect(result.macroGroups[1].macros, [load, start]);

      // Already there, e.g. moved on another device too: not added twice.
      final again = applyMacroGroupEdit(
        settingsWith([
          prepGroup([start, purge]),
          filamentGroup([load, start]),
        ]),
        initial,
        draft,
        'prep',
      );
      expect(again.macroGroups[1].macros, [load, start]);
    });

    test('a removed macro without a target just leaves', () {
      final initial = [
        prepGroup([start, old]),
      ];
      final draft = [
        prepGroup([start]),
      ];

      final result = applyMacroGroupEdit(settingsWith(initial), initial, draft, 'prep');

      expect(result.macroGroups.single.macros, [start]);
    });

    test('a new group is added at the end; a group deleted meanwhile is stored again', () {
      final fresh = MacroGroup(uuid: 'new', name: 'End', macros: [load]);
      final initial = [filamentGroup(), fresh];
      final latest = settingsWith([filamentGroup()]);

      final added = applyMacroGroupEdit(latest, initial, initial, 'new');
      expect(added.macroGroups.map((g) => g.uuid), ['filament', 'new']);
      // LOAD now belongs to the new group only.
      expect(added.macroGroups.first.macros, isEmpty);

      final restored = applyMacroGroupEdit(settingsWith([]), [prepGroup()], [prepGroup()], 'prep');
      expect(restored.macroGroups.single.uuid, 'prep');
    });

    test('a draft without the group changes nothing', () {
      final latest = settingsWith([filamentGroup()]);
      expect(applyMacroGroupEdit(latest, [], [], 'prep'), latest);
    });
  });
}
