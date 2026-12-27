/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/data/enums/supporter_plan.dart';
import 'package:common/data/model/supporter_status.dart';
import 'package:common/data/model/supporter_subscription.dart';
import 'package:common/service/perk_preview_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../../routing/app_router.dart';

/// Dev only: Supporter statuses the paywall can show, by the value of `paywallDebugSupporterParam`. 'sale' also
/// pretends lifetime is on sale.
final Map<String, SupporterStatus> debugSupporterStatuses = () {
  final now = DateTime.now();
  final since = DateTime(2025, 3, 14);
  const store = Store.playStore;
  final monthly = SupporterStatus(
    plan: SupporterPlan.monthly,
    since: since,
    expiresAt: now.add(const Duration(days: 12)),
    willRenew: true,
    store: store,
  );
  return {
    'lifetime': SupporterStatus(plan: SupporterPlan.lifetime, since: since, store: store),
    'lifetime+sub': SupporterStatus(
      plan: SupporterPlan.lifetime,
      since: since,
      store: store,
      extraSubscription: SupporterSubscription(
        plan: SupporterPlan.monthly,
        expiresAt: now.add(const Duration(days: 12)),
        willRenew: true,
        store: store,
      ),
    ),
    'monthly': monthly,
    'yearly': monthly.copyWith(plan: SupporterPlan.yearly, expiresAt: now.add(const Duration(days: 200))),
    'cancelled': monthly.copyWith(willRenew: false, expiresAt: now.add(const Duration(days: 5))),
    'trial': monthly.copyWith(
      plan: SupporterPlan.subscription,
      trial: true,
      since: now.subtract(const Duration(days: 1)),
    ),
    'billing': monthly.copyWith(billingIssue: true, expiresAt: now.add(const Duration(days: 2))),
    'sale': monthly,
  };
}();

/// Dev only: opens the paywall as a non-Supporter, once without a feature and once for each locked feature, and the
/// list of all perks. Debug builds always count as Supporter, see `paywallDebugAsNonSupporterParam`.
class PaywallGallery extends ConsumerWidget {
  const PaywallGallery({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void open(SupporterPerk? perk) => context.pushNamed(
      AppRoute.supportDev.name,
      queryParameters: {...?perk?.paywallQuery, paywallDebugAsNonSupporterParam: 'true'},
    );

    return ExpansionTile(
      title: const Text('Paywall variants'),
      subtitle: const Text('Opens the paywall as a non-Supporter or with a Supporter status'),
      initiallyExpanded: true,
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(Icons.refresh),
              label: const Text('Reload images'),
              // The manifest may be cached for an hour; this fetches it and the images again.
              onPressed: () async {
                await ref.read(perkPreviewCacheManagerProvider).emptyCache();
                ref.invalidate(perkPreviewsProvider);
              },
            ),
            ActionChip(
              avatar: const Icon(Icons.auto_awesome_outlined),
              label: const Text('Reset new perks'),
              // Back to the state before the first visit of the Supporter view.
              onPressed: () => ref.read(settingServiceProvider).delete(UtilityKeys.seenSupporterPerks),
            ),
            ActionChip(label: const Text('No feature'), onPressed: () => open(null)),
            ActionChip(
              avatar: const Icon(Icons.list),
              label: const Text('All perks'),
              onPressed: () => context.pushNamed(AppRoute.supportDev_benefits.name),
            ),
            for (final status in debugSupporterStatuses.keys)
              ActionChip(
                avatar: const Icon(Icons.volunteer_activism_outlined),
                label: Text('Supporter: $status'),
                onPressed: () =>
                    context.pushNamed(AppRoute.supportDev.name, queryParameters: {paywallDebugSupporterParam: status}),
              ),
            for (final perk in SupporterPerk.values)
              if (perk != SupporterPerk.contact)
                ActionChip(
                  avatar: Icon(perk.icon, color: perk.color),
                  label: Text(perk.id),
                  onPressed: () => open(perk),
                ),
          ],
        ),
      ],
    );
  }
}
