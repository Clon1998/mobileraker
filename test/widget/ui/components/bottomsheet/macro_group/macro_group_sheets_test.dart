/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/machine/print_state_enum.dart';
import 'package:common/data/model/moonraker_db/settings/gcode_macro.dart';
import 'package:common/data/model/moonraker_db/settings/macro_group.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/ui/components/sheet_search_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/service/ui/bottom_sheet_service_impl.dart';
import 'package:mobileraker/ui/components/bottomsheet/macro_group/macro_settings_bottom_sheet.dart';
import 'package:mobileraker/ui/components/bottomsheet/macro_group/manage_macro_group_macros_bottom_sheet.dart';
import 'package:mobileraker/ui/components/title_with_animated_subtitle.dart';
import 'package:test_support/test_support.dart';

import '../../../../../helpers/sheet_router.dart';

void main() {
  setUpWidgetTests();

  final start = GCodeMacro(uuid: 'm-start', name: 'PRINT_START');
  final purge = GCodeMacro(uuid: 'm-purge', name: 'PURGE_LINE');
  final load = GCodeMacro(uuid: 'm-load', name: 'LOAD_FILAMENT');
  final unload = GCodeMacro(uuid: 'm-unload', name: 'UNLOAD_FILAMENT');
  final park = GCodeMacro(uuid: 'm-park', name: 'PARK');
  final old = GCodeMacro(uuid: 'm-old', name: 'OLD_MACRO', forRemoval: DateTime(2026));

  final prep = MacroGroup(uuid: 'prep', name: 'Prep', macros: [start]);
  final filament = MacroGroup(uuid: 'filament', name: 'Filament', macros: [unload, load]);
  final defaults = MacroGroup.defaultGroup(name: 'Default', macros: [purge, park, old]);
  final all = [prep, filament, defaults];

  late List<BottomSheetResult> popped;

  Future<void> open(WidgetTester tester, SheetType type, Object args) async {
    popped = [];
    final result = await tester.openSheet(BottomSheetConfig(type: type, data: args));
    result.then(popped.add).ignore();
  }

  group('Add macros', () {
    Future<void> openFor(WidgetTester tester, MacroGroup target, [List<MacroGroup>? groups]) => open(
      tester,
      SheetType.manageMacroGroupMacros,
      ManageMacroGroupMacrosBottomSheetArguments(targetMacroGroup: target, allMacroGroups: groups ?? all),
    );

    Future<void> search(WidgetTester tester, String term) async {
      await tester.enterText(find.byType(TextField), term);
      // The first frame starts the debounce, the second one runs after it.
      await tester.pump();
      await tester.pump(kSheetSearchDebounce);
      await tester.pumpAndSettle();
    }

    testWidgets('a group without a name yet gets a plain title', (tester) async {
      await openFor(tester, MacroGroup(name: '  '));

      expect(find.text('Add macros'), findsOneWidget);
      expect(find.textContaining('Add to'), findsNothing);
    });

    testWidgets('the sheet keeps its height while a search shows fewer or no macros', (tester) async {
      await openFor(tester, prep);
      final fieldTop = tester.getTopLeft(find.byType(TextField)).dy;

      await search(tester, 'filament');
      expect(tester.getTopLeft(find.byType(TextField)).dy, fieldTop);
      await search(tester, 'zzz');
      expect(tester.getTopLeft(find.byType(TextField)).dy, fieldTop, reason: 'the search field must not jump down');

      // Cleared: the sheet follows its list again.
      await tester.tap(find.byTooltip('Clear'));
      await tester.pump();
      await tester.pump(kSheetSearchDebounce);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(TextField)).dy, fieldTop);
    });

    testWidgets('the list waits for a short typing pause before it filters', (tester) async {
      await openFor(tester, prep);

      await tester.enterText(find.byType(TextField), 'filament');
      await tester.pump();
      await tester.pump(kSheetSearchDebounce ~/ 2);
      expect(find.text('PARK'), findsOneWidget, reason: 'not filtered mid-word');

      await tester.pump(kSheetSearchDebounce);
      await tester.pumpAndSettle();
      expect(find.text('PARK'), findsNothing);
    });

    testWidgets('lists the other groups\' macros, sorted, without gone ones or this group\'s', (tester) async {
      await openFor(tester, prep);

      expect(find.text('Add to Prep'), findsOneWidget);
      expect(find.text('Search 4 macros'), findsOneWidget);
      expect(find.text('PRINT START'), findsNothing);
      expect(find.text('OLD MACRO'), findsNothing);
      final names = tester
          .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
          .map((t) => ((t.title as TitleWithAnimatedSubtitle).title as Text).data)
          .toList();
      // Filament comes first like in the list of groups, each sorted by name.
      expect(names, ['LOAD FILAMENT', 'UNLOAD FILAMENT', 'PARK', 'PURGE LINE']);
      expect(find.text('Add'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add')).onPressed, isNull);
    });

    testWidgets('picking counts and says what moves; Add returns this group\'s macros plus the picked', (tester) async {
      await openFor(tester, prep);

      await tester.tap(find.text('LOAD FILAMENT'));
      await tester.tap(find.text('PARK'));
      await tester.pumpAndSettle();

      expect(find.text('Moves from Filament'), findsOneWidget);
      expect(find.textContaining('2 selected'), findsOneWidget);
      expect(find.textContaining('1 moves'), findsOneWidget);
      await tester.tap(find.text('Add 2'));
      await tester.pumpAndSettle();

      expect(popped.single.confirmed, isTrue);
      expect(popped.single.data, [start, load, park]);
    });

    testWidgets('unpicking takes a macro out again', (tester) async {
      await openFor(tester, prep);

      await tester.tap(find.text('PARK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PARK'));
      await tester.pumpAndSettle();

      expect(find.text('None selected'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add')).onPressed, isNull);
    });

    testWidgets('search filters by name, ignoring case and spaces around it, and keeps picks', (tester) async {
      await openFor(tester, prep);
      await tester.tap(find.text('PARK'));
      await tester.pumpAndSettle();

      await search(tester, '  filament ');
      expect(find.text('LOAD FILAMENT'), findsOneWidget);
      expect(find.text('PARK'), findsNothing);

      await search(tester, 'zzz');
      expect(find.text('No macro matches "zzz".'), findsOneWidget);
      expect(find.text('Search finds display names and Klipper names, like LOAD_FILAMENT.'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear'));
      await tester.pump();
      await tester.pump(kSheetSearchDebounce);
      await tester.pumpAndSettle();
      expect(find.text('PARK'), findsOneWidget);
      expect(find.text('Add 1'), findsOneWidget);
    });

    testWidgets('a search for a name with an underscore finds the macro', (tester) async {
      await openFor(tester, prep);

      // People type the Klipper name; the list shows it beautified.
      await search(tester, 'LOAD_FIL');

      expect(find.text('LOAD FILAMENT'), findsWidgets);
    });

    testWidgets('nothing left to add says so', (tester) async {
      await openFor(tester, prep, [
        prep,
        MacroGroup.defaultGroup(name: 'Default', macros: [old]),
      ]);

      expect(find.text('All macros are in this group already.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('Cancel returns nothing', (tester) async {
      await openFor(tester, prep);
      await tester.tap(find.text('PARK'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(popped.single.confirmed, isFalse);
    });
  });

  group('Macro settings', () {
    Future<void> openMacro(WidgetTester tester, GCodeMacro macro, {List<MacroGroup>? groups}) => open(
      tester,
      SheetType.macroSettings,
      MacroSettingsSheetArgs(macro: macro, groups: groups ?? all, groupUuid: 'prep'),
    );

    ({GCodeMacro macro, String groupUuid}) result() => popped.single.data as MacroSettingsSheetResult;

    testWidgets('shows the macro with all print states picked', (tester) async {
      await openMacro(tester, start);

      expect(find.text('PRINT START'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
      for (final chip in tester.widgetList<FilterChip>(find.byType(FilterChip))) {
        expect(chip.selected, isTrue);
      }
      expect(find.byType(RadioListTile<String>), findsNWidgets(3));
    });

    testWidgets('states, visibility and group are returned on Apply', (tester) async {
      await openMacro(tester, start);

      await tester.tap(find.text('Printing'));
      await tester.tap(find.text('Paused'));
      await tester.tap(find.text('Filament'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(result().groupUuid, 'filament');
      expect(
        result().macro.showForState,
        PrintState.values.toSet()..removeAll([PrintState.printing, PrintState.paused]),
      );
      expect(result().macro.uuid, start.uuid);
    });

    testWidgets('no state picked warns; a hidden macro can\'t pick states', (tester) async {
      await openMacro(tester, start.copyWith(showForState: {PrintState.standby}));

      await tester.tap(find.text('Standby'));
      await tester.pumpAndSettle();
      expect(find.text('Pick at least one state, or the macro never shows.'), findsOneWidget);

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      // Hidden: the warning doesn't matter, and the chips are off.
      expect(find.text('Pick at least one state, or the macro never shows.'), findsNothing);
      expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Printing')).onSelected, isNull);

      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(result().macro.visible, isFalse);
    });

    testWidgets('with only one group there is nothing to move to', (tester) async {
      await openMacro(tester, start, groups: [prep]);

      expect(find.text('Group'), findsNothing);
      expect(find.byType(RadioListTile<String>), findsNothing);
    });

    testWidgets('Cancel returns nothing', (tester) async {
      await openMacro(tester, start);
      await tester.tap(find.text('Printing'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(popped.single.confirmed, isFalse);
    });
  });
}
