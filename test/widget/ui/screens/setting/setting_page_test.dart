/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/hive/machine.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/misc_providers.dart';
import 'package:common/service/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/setting/setting_page.dart';
import 'package:mobileraker/ui/screens/setting/settings_category_page.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:test_support/test_support.dart';

class _FakeNotificationService extends Fake implements NotificationService {
  @override
  Future<bool> hasNotificationPermission() async => true;

  @override
  Future<bool> isFirebaseAvailable() async => true;
}

void main() {
  setUpWidgetTests();

  Future<void> pumpSettings(
    WidgetTester tester, {
    List<Machine> withoutCompanion = const [],
    TestDevice device = TestDevice.phone,
  }) async {
    await tester.pumpApp(
      const SettingPage(),
      device: device,
      overrides: [
        ...uiServiceOverrides(),
        ...remoteConfigOverrides(),
        notificationServiceProvider.overrideWithValue(_FakeNotificationService()),
        machinesWithoutCompanionProvider.overrideWith((_) async => withoutCompanion),
        versionInfoProvider.overrideWith(
          (_) async => PackageInfo(appName: 'Mobileraker', packageName: 'test', version: '1.0.0', buildNumber: '1'),
        ),
      ],
    );
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(SearchBar), query);
    await tester.pump();
  }

  testWidgets('shows every category', (tester) async {
    await pumpSettings(tester);

    for (final title in [
      'General',
      'Appearance',
      'Printer & Dashboard',
      'Notifications',
      'Tool Settings',
      'Backup & Transfer',
      'Privacy & Diagnostics',
      'About',
    ]) {
      // The search field has its own scrollable; scroll the page's list.
      await tester.scrollUntilVisible(
        find.text(title),
        200,
        scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first,
      );
      expect(find.text(title), findsOneWidget, reason: title);
    }
  });

  testWidgets('without problems there is no warning and no badge', (tester) async {
    await pumpSettings(tester);

    expect(find.byType(Badge), findsNothing);
    expect(find.text('Companion not found!'), findsNothing);
  });

  testWidgets('a printer without the companion shows the warning and an issue badge on Notifications', (tester) async {
    await pumpSettings(tester, withoutCompanion: [Fixtures.machine(name: 'Snappy')]);

    expect(find.text('Companion not found!'), findsOneWidget);
    expect(find.textContaining('Snappy'), findsOneWidget);
    expect(find.widgetWithText(Badge, '1 issue'), findsOneWidget);
    expect(
      find.ancestor(of: find.byType(Badge), matching: find.widgetWithText(ListTile, 'Notifications')),
      findsOneWidget,
    );
  });

  testWidgets('search waits until typing pauses, then shows the matching rows', (tester) async {
    await pumpSettings(tester);

    await search(tester, 'keep screen');
    // Still the categories while typing.
    expect(find.text('General'), findsOneWidget);
    expect(find.text('Keep Screen Awake'), findsNothing);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Keep Screen Awake'), findsOneWidget);
    expect(find.text('Backup & Transfer'), findsNothing);
  });

  testWidgets('search finds a row by one of its other words', (tester) async {
    await pumpSettings(tester);

    // "launch" is not in the title "Start Page", only in its search words.
    await search(tester, 'launch');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Start Page'), findsOneWidget);
  });

  testWidgets('search without a match says so', (tester) async {
    await pumpSettings(tester);

    await search(tester, 'qwertzuiop');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.textContaining('qwertzuiop'), findsWidgets);
    expect(find.text('General'), findsNothing);
  });

  testWidgets('clearing the search shows the categories again right away', (tester) async {
    await pumpSettings(tester);
    await search(tester, 'keep screen');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();

    expect(find.text('General'), findsOneWidget);
    expect(find.text('Keep Screen Awake'), findsNothing);
  });

  testWidgets('a switch in the results can be flipped without leaving the search', (tester) async {
    await pumpSettings(tester);
    await search(tester, 'keep screen');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    final toggle = find.widgetWithText(SwitchListTile, 'Keep Screen Awake');
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
  });

  group('on a tablet', () {
    Finder detail(Finder finder) => find.descendant(of: find.byType(SettingsCategoryBody), matching: finder);

    testWidgets('shows the first category next to the list, selected', (tester) async {
      await pumpSettings(tester, device: TestDevice.tablet);

      expect(find.byType(SettingsCategoryBody), findsOneWidget);
      expect(detail(find.text('Start Page')), findsOneWidget);
      expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'General')).selected, isTrue);
    });

    testWidgets('a category opens next to the list instead of as its own page', (tester) async {
      await pumpSettings(tester, device: TestDevice.tablet);

      await tester.tap(find.text('Tool Settings'));
      await tester.pumpAndSettle();

      expect(detail(find.text('Console')), findsOneWidget);
      expect(detail(find.text('Start Page')), findsNothing);
      expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'Tool Settings')).selected, isTrue);
      expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'General')).selected, isFalse);
    });

    testWidgets('a search result opens its category next to the results', (tester) async {
      await pumpSettings(tester, device: TestDevice.tablet);
      await tester.tap(find.text('Tool Settings'));
      await tester.pumpAndSettle();

      await search(tester, 'keep screen');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('General ›'));
      await tester.pump();

      expect(detail(find.text('Keep Screen Awake')), findsOneWidget);
      // The results stay.
      expect(find.byType(SearchBar), findsOneWidget);
      expect(find.textContaining('General ›'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    });
  });
}
