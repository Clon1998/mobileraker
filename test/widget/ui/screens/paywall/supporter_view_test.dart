/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/data/enums/supporter_plan.dart';
import 'package:common/data/model/supporter_status.dart';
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
  @override
  FutureOr<PaywallPageState> build() => const PaywallPageState();
}

class _NoCustomerInfo extends CustomerInfoNotifier {
  @override
  Future<CustomerInfo> build() => Completer<CustomerInfo>().future;
}

void main() {
  setUpWidgetTests();

  Future<void> pumpSupporterView(WidgetTester tester, SupporterStatus status) async {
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
        paywallPageControllerProvider.overrideWith(_FakePaywall.new),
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
