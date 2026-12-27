/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/consent_entry_type.dart';
import 'package:common/data/model/firestore/consent_entry.dart';
import 'package:common/service/consent_service.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/misc_providers.dart';
import 'package:common/service/notification_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/service/ui/theme_service.dart';
import 'package:common/ui/theme/theme_pack.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/setting/components/ad_push_notifications_setting.dart';
import 'package:mobileraker/ui/screens/setting/settings_catalog.dart';
import 'package:mobileraker/ui/screens/setting/settings_category_page.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:test_support/test_support.dart';

class _FakeConsentService extends Fake implements ConsentService {}

final _marketingConsent = ConsentEntry(
  type: ConsentEntryType.marketingNotifications,
  version: 1,
  lastUpdate: DateTime(2026),
);

/// The theme picker lists the service's packs.
class _ThemeService extends FakeThemeService {
  @override
  List<ThemePack> get themePacks => testThemePacks();
}

class _FakeNotificationService extends Fake implements NotificationService {
  @override
  Future<bool> hasNotificationPermission() async => true;

  @override
  Future<bool> isFirebaseAvailable() async => true;
}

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

  group('every category page', () {
    // Only General and (on tablets) Tool Settings are opened by the other tests; this catches a row that breaks the
    // page of another category.
    for (final id in ['general', 'appearance', 'printer', 'notifications', 'tools', 'data', 'privacy', 'about']) {
      for (final device in [TestDevice.phone, TestDevice.tablet]) {
        testWidgets(
          '$id opens with all its sections on a ${device.name}',
          // Privacy's crash reports row (CrashReportsSettingTile) reads FirebaseCrashlytics.instance directly, which needs
          // a Firebase app.
          skip: id == 'privacy',
          (tester) async {
            await tester.pumpApp(
              SettingsCategoryPage(categoryId: id),
              device: device,
              overrides: [
                ...uiServiceOverrides(),
                ...remoteConfigOverrides(),
                notificationServiceProvider.overrideWithValue(_FakeNotificationService()),
                machinesWithoutCompanionProvider.overrideWith((_) async => const []),
                allMachinesProvider.overrideWith(() => FakeAllMachines(const [])),
                themePackProvider.overrideWithValue(testThemePacks()),
                themeServiceProvider.overrideWithValue(_ThemeService()),
                activeThemeProvider.overrideWith((_) => const Stream.empty()),
                isSupporterProvider.overrideWithValue(false),
                consentServiceProvider.overrideWithValue(_FakeConsentService()),
                consentEntryProvider(
                  ConsentEntryType.marketingNotifications,
                ).overrideWith((_) async => _marketingConsent),
                versionInfoProvider.overrideWith(
                  (_) async =>
                      PackageInfo(appName: 'Mobileraker', packageName: 'test', version: '1.0.0', buildNumber: '1'),
                ),
              ],
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            final category = settingsCatalog().singleWhere((c) => c.id == id);
            expect(find.text(category.title), findsWidgets);
            // Every section with a header is shown, scrolled to if needed.
            for (final title in category.sections.map((s) => s.titleKey?.tr()).nonNulls.toSet()) {
              await tester.scrollUntilVisible(find.text(title).first, 200, scrollable: find.byType(Scrollable).last);
              expect(find.text(title), findsWidgets, reason: title);
            }
          },
        );
      }
    }
  });

  testWidgets('the marketing row survives a consent without a marketing entry', (tester) async {
    await tester.pumpApp(
      const Material(child: AdPushNotificationsSetting()),
      overrides: [
        ...uiServiceOverrides(),
        consentServiceProvider.overrideWithValue(_FakeConsentService()),
        consentEntryProvider(ConsentEntryType.marketingNotifications).overrideWith((_) async => null),
      ],
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Counts as not granted, and can still be switched.
    final tile = tester.widget<ListTile>(find.byType(ListTile));
    expect(tile.enabled, isTrue);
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
