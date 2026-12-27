/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';
import 'dart:io';

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/data/enums/supporter_plan.dart';
import 'package:common/data/model/supporter_status.dart';
import 'package:common/data/model/supporter_subscription.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/perk_preview_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobileraker/ui/screens/paywall/paywall_page.dart';
import 'package:mobileraker/ui/screens/paywall/paywall_page_controller.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:test_support/test_support.dart';

class _FakePaywall extends PaywallPageController {
  _FakePaywall([this._state = const PaywallPageState()]);

  final PaywallPageState _state;

  @override
  FutureOr<PaywallPageState> build() => _state;
}

Package _package(String id, PackageType type, ProductCategory category, double price) => Package(
  id,
  type,
  StoreProduct(id, '', id, price, '€$price', 'EUR', productCategory: category),
  const PresentedOfferingContext('default', null, null),
);

final _plans = PaywallPageState(
  paywallOfferings: [
    _package(r'$rc_monthly', PackageType.monthly, ProductCategory.subscription, 2.99),
    _package(r'$rc_annual', PackageType.annual, ProductCategory.subscription, 29.99),
    _package(r'$rc_lifetime', PackageType.lifetime, ProductCategory.nonSubscription, 34.99),
  ],
);

class _NoCustomerInfo extends CustomerInfoNotifier {
  @override
  Future<CustomerInfo> build() => Completer<CustomerInfo>().future;
}

void main() {
  setUpWidgetTests();

  Future<void> pumpSupporterView(
    WidgetTester tester,
    SupporterStatus status, {
    PaywallPageState paywall = const PaywallPageState(),
  }) async {
    await tester.pumpRouterApp(
      GoRouter(
        routes: [GoRoute(path: '/', builder: (_, _) => const PaywallPage())],
      ),
      device: TestDevice.phone,
      overrides: [
        ...remoteConfigOverrides(),
        isSupporterProvider.overrideWithValue(true),
        supporterStatusProvider.overrideWithValue(status),
        customerInfoProvider.overrideWith(_NoCustomerInfo.new),
        paywallPageControllerProvider.overrideWith(() => _FakePaywall(paywall)),
        perkPreviewsProvider.overrideWith((_) async => const {}),
      ],
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  final monthly = SupporterStatus(
    plan: SupporterPlan.monthly,
    since: DateTime(2025, 3, 14),
    expiresAt: DateTime(2027, 1, 10),
    willRenew: true,
    store: Store.playStore,
  );

  testWidgets('shows the plan, its renewal and a way to manage it', (tester) async {
    await pumpSupporterView(tester, monthly);

    expect(find.text('Monthly Supporter'), findsOneWidget);
    expect(find.textContaining('Renews on'), findsOneWidget);
    expect(find.text('Manage subscription'), findsOneWidget);
  });

  testWidgets('lifetime has no renewal and nothing to manage', (tester) async {
    await pumpSupporterView(tester, SupporterStatus(plan: SupporterPlan.lifetime, since: DateTime(2025, 3, 14)));

    expect(find.text('Lifetime Supporter'), findsOneWidget);
    expect(find.text('Never expires'), findsOneWidget);
    expect(find.text('Manage subscription'), findsNothing);
  });

  testWidgets('lifetime with a running subscription shows the subscription and a way to manage it', (tester) async {
    await pumpSupporterView(
      tester,
      SupporterStatus(
        plan: SupporterPlan.lifetime,
        since: DateTime(2025, 3, 14),
        extraSubscription: SupporterSubscription(
          plan: SupporterPlan.monthly,
          expiresAt: DateTime(2027, 1, 10),
          willRenew: true,
          // Tests run on the host, so this is the store of this device.
          store: Platform.isMacOS ? Store.macAppStore : Store.playStore,
        ),
      ),
    );

    expect(find.text('Lifetime Supporter'), findsOneWidget);
    expect(find.text('Never expires'), findsOneWidget);
    expect(find.text('Monthly subscription still active'), findsOneWidget);
    expect(find.textContaining('Renews on'), findsOneWidget);
    expect(find.text('Manage subscription'), findsOneWidget);
  });

  testWidgets('a subscription from another store cannot be managed here', (tester) async {
    await pumpSupporterView(
      tester,
      SupporterStatus(
        plan: SupporterPlan.lifetime,
        extraSubscription: SupporterSubscription(
          plan: SupporterPlan.yearly,
          expiresAt: DateTime(2027, 6, 1),
          willRenew: true,
          store: Platform.isAndroid ? Store.appStore : Store.playStore,
        ),
      ),
    );

    expect(find.text('Yearly subscription still active'), findsOneWidget);
    expect(find.textContaining('Manage it on a device'), findsOneWidget);
    expect(find.text('Manage subscription'), findsNothing);
  });

  testWidgets('lifetime Supporters can add a subscription that unlocks nothing new', (tester) async {
    await pumpSupporterView(tester, SupporterStatus(plan: SupporterPlan.lifetime), paywall: _plans);

    final tile = find.text('Support monthly or yearly');
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    expect(find.text('Unlocks nothing new, you already have every feature'), findsOneWidget);
    expect(find.text('All plans'), findsNothing);
    expect(find.text('Switch to Lifetime'), findsNothing);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.textContaining('extra support for ongoing development'), findsOneWidget);
    expect(find.textContaining('€2.99'), findsWidgets);
    expect(find.textContaining('€29.99'), findsWidgets);
    expect(find.textContaining('€34.99'), findsNothing);
  });

  testWidgets('a running subscription besides lifetime is not offered again', (tester) async {
    await pumpSupporterView(
      tester,
      SupporterStatus(
        plan: SupporterPlan.lifetime,
        extraSubscription: SupporterSubscription(plan: SupporterPlan.monthly, store: Store.appStore),
      ),
      paywall: _plans,
    );

    expect(find.text('Support monthly or yearly', skipOffstage: false), findsNothing);
  });

  testWidgets('before the first visit only the perks of this version are new, then none', (tester) async {
    await pumpSupporterView(tester, monthly);

    expect(find.text('New for you'), findsOneWidget);
    expect(find.text('NEW'), findsOneWidget);
    expect(
      testSettingsBox.get(UtilityKeys.seenSupporterPerks.key),
      containsAll([for (final p in SupporterPerk.values) p.id]),
    );

    await tester.pumpWidget(const SizedBox());
    await pumpSupporterView(tester, monthly);
    expect(find.text('New for you'), findsNothing);
  });

  testWidgets('a perk missing from the seen list is new', (tester) async {
    await testSettingsBox.put(UtilityKeys.seenSupporterPerks.key, [
      for (final p in SupporterPerk.values)
        if (p != SupporterPerk.themeEditor) p.id,
    ]);
    await pumpSupporterView(tester, monthly);

    expect(find.text('New for you'), findsOneWidget);
    expect(find.text('1 new'), findsOneWidget);
  });
}
