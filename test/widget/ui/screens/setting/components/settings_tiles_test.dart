/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/ui/bottomsheet/selection_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/setting/components/settings_tiles.dart';
import 'package:test_support/test_support.dart';

void main() {
  setUpWidgetTests();

  Future<FakeBottomSheetService> pumpTile(WidgetTester tester, Widget tile, {BottomSheetResult? result}) async {
    final sheets = FakeBottomSheetService(result: result);
    await tester.pumpApp(
      Material(child: tile),
      overrides: uiServiceOverrides(bottomSheets: sheets),
    );
    await tester.pumpAndSettle();
    return sheets;
  }

  Color? textColor(WidgetTester tester, String text) => tester.widget<Text>(find.text(text)).style?.color;

  group('SettingsPickerTile', () {
    SettingsPickerTile<String> picker({
      required ValueChanged<String> onChanged,
      bool enabled = true,
      VoidCallback? onLockedTap,
      String? helper = 'How often',
    }) => SettingsPickerTile<String>(
      title: 'Interval',
      helper: helper,
      value: '25%',
      options: const ['10%', '25%', '50%'],
      labelBuilder: (v) => v,
      optionSubtitleBuilder: (v) => 'every $v',
      optionEnabledBuilder: (v) => v != '50%',
      enabled: enabled,
      onLockedTap: onLockedTap,
      onChanged: onChanged,
    );

    testWidgets('shows the description as subtitle and the value on the right in primary', (tester) async {
      await pumpTile(tester, picker(onChanged: (_) {}));

      final tile = tester.widget<ListTile>(find.byType(ListTile));
      expect((tile.subtitle as Text).data, 'How often');
      expect(find.descendant(of: find.byWidget(tile.trailing!), matching: find.text('25%')), findsOneWidget);
      final context = tester.element(find.text('25%'));
      expect(textColor(tester, '25%'), Theme.of(context).colorScheme.primary);
    });

    testWidgets('without a description there is no subtitle', (tester) async {
      await pumpTile(tester, picker(onChanged: (_) {}, helper: null));

      expect(tester.widget<ListTile>(find.byType(ListTile)).subtitle, isNull);
    });

    testWidgets('opens the selection sheet with descriptions and disabled options, and reports the pick', (
      tester,
    ) async {
      String? picked;
      final sheets = await pumpTile(
        tester,
        picker(onChanged: (v) => picked = v),
        result: BottomSheetResult.confirmed('10%'),
      );

      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();

      final args = sheets.shown.single.data as SelectionBottomSheetArgs<String>;
      final options = await args.options;
      expect(options.map((o) => o.subtitle), ['every 10%', 'every 25%', 'every 50%']);
      expect(options.map((o) => o.enabled), [true, true, false]);
      expect(options.singleWhere((o) => o.selected).value, '25%');
      expect(picked, '10%');
    });

    testWidgets('picking the current value again does not report a change', (tester) async {
      var calls = 0;
      await pumpTile(tester, picker(onChanged: (_) => calls++), result: BottomSheetResult.confirmed('25%'));

      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();

      expect(calls, 0);
    });

    testWidgets('a locked picker shows a lock and calls onLockedTap instead of opening the sheet', (tester) async {
      var lockedTaps = 0;
      final sheets = await pumpTile(tester, picker(onChanged: (_) {}, onLockedTap: () => lockedTaps++));

      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();

      expect(lockedTaps, 1);
      expect(sheets.shown, isEmpty);
    });

    testWidgets('a disabled picker greys out its value and does not open the sheet', (tester) async {
      final sheets = await pumpTile(tester, picker(onChanged: (_) {}, enabled: false));

      final context = tester.element(find.text('25%'));
      expect(textColor(tester, '25%'), Theme.of(context).disabledColor);
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(sheets.shown, isEmpty);
    });

    testWidgets('cuts a long value so the title keeps its room', (tester) async {
      const long = 'Living Room Webcam Pointing At The Front Door';
      await pumpTile(
        tester,
        SettingsPickerTile<String>(
          title: 'Snapshot Webcam',
          value: long,
          options: const [long],
          labelBuilder: (v) => v,
          onChanged: (_) {},
        ),
      );

      final text = tester.widget<Text>(find.text(long));
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });
  });

  group('SettingsLinkTile', () {
    testWidgets('shows the status in the given color while enabled', (tester) async {
      await pumpTile(
        tester,
        SettingsLinkTile(title: 'Snappy', trailingText: 'No companion', trailingTextColor: Colors.red, onTap: () {}),
      );

      expect(textColor(tester, 'No companion'), Colors.red);
    });

    testWidgets('greys out the status like the rest of the row while disabled', (tester) async {
      await pumpTile(
        tester,
        SettingsLinkTile(
          title: 'HH Sim',
          trailingText: 'Not connected',
          trailingTextColor: Colors.red,
          enabled: false,
          onTap: () {},
        ),
      );

      final context = tester.element(find.text('Not connected'));
      expect(textColor(tester, 'Not connected'), Theme.of(context).disabledColor);
    });
  });

  group('ChipsSettingTile', () {
    ChipsSettingTile<String> chips({
      List<String> options = const ['A', 'B'],
      Set<String> selected = const {'A'},
      required ValueChanged<Set<String>> onChanged,
      bool enabled = true,
      int minSelected = 0,
    }) => ChipsSettingTile<String>(
      title: 'States',
      options: options,
      selected: selected,
      labelBuilder: (v) => v,
      onChanged: onChanged,
      enabled: enabled,
      minSelected: minSelected,
      emptyText: 'Nothing here',
    );

    testWidgets('reports the new selection when a chip is tapped', (tester) async {
      Set<String>? next;
      await pumpTile(tester, chips(onChanged: (v) => next = v));

      await tester.tap(find.text('B'));
      expect(next, {'A', 'B'});
    });

    testWidgets('keeps the minimum number of chips selected', (tester) async {
      Set<String>? next;
      await pumpTile(tester, chips(minSelected: 1, onChanged: (v) => next = v));

      await tester.tap(find.text('A'));
      expect(next, isNull);
    });

    testWidgets('disabled chips cannot be changed', (tester) async {
      Set<String>? next;
      await pumpTile(tester, chips(enabled: false, onChanged: (v) => next = v));

      await tester.tap(find.text('B'));
      expect(next, isNull);
      expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'B')).onSelected, isNull);
    });

    testWidgets('shows the empty text instead of chips without options', (tester) async {
      await pumpTile(tester, chips(options: const [], selected: const {}, onChanged: (_) {}));

      expect(find.text('Nothing here'), findsOneWidget);
      expect(find.byType(FilterChip), findsNothing);
    });
  });
}
