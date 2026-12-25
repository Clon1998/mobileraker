/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/setting_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/setting/settings_category_page.dart';
import 'package:test_support/test_support.dart';

void main() {
  setUpWidgetTests();

  Future<void> pumpGeneral(WidgetTester tester, {Locale locale = const Locale('en'), String? focus}) async {
    await tester.pumpApp(
      SettingsCategoryPage(categoryId: 'general', focusEntryId: focus),
      overrides: uiServiceOverrides(),
      locale: locale,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the sections and rows of the category', (tester) async {
    await pumpGeneral(tester);

    expect(find.text('General'), findsOneWidget);
    expect(find.text('Region'), findsOneWidget);
    expect(find.text('Start Page'), findsOneWidget);
    expect(find.text('The page the app opens with'), findsOneWidget);
    expect(find.text('Keep Screen Awake'), findsOneWidget);
  });

  testWidgets('a row reflects and writes its stored setting', (tester) async {
    testSettingsBox.put(AppSettingKeys.overviewIsHomescreen.key, true);
    await pumpGeneral(tester);

    expect(find.text('Overview'), findsOneWidget);
    await tester.tap(find.text('Keep Screen Awake'));
    await tester.pumpAndSettle();
    expect(testSettingsBox.get(AppSettingKeys.keepScreenOn.key), isTrue);
  });

  testWidgets('every row switches to the new language right away', (tester) async {
    await pumpGeneral(tester, locale: const Locale('de'));
    expect(find.text('Startseite'), findsOneWidget);
    expect(find.text('Bildschirm aktiviert lassen'), findsOneWidget);

    await tester.element(find.byType(SettingsCategoryPage)).setLocale(const Locale('en'));
    await tester.pumpAndSettle();

    // Before the fix only the language row followed; the const rows kept their German texts.
    expect(find.text('Start Page'), findsOneWidget);
    expect(find.text('Keep Screen Awake'), findsOneWidget);
    expect(find.text('Startseite'), findsNothing);
    expect(find.text('General'), findsOneWidget);
  });

  testWidgets('a search result opens the category with its row highlighted', (tester) async {
    await pumpGeneral(tester, focus: 'start_page');

    final highlight = find.ancestor(of: find.text('Start Page'), matching: find.byType(AnimatedContainer));
    Color? tint() => (tester.widget<AnimatedContainer>(highlight).decoration as BoxDecoration?)?.color;
    expect(highlight, findsOneWidget);
    expect(tint(), isNot(Colors.transparent));

    // The tint fades after a moment.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(tint(), Colors.transparent);
  });
}
