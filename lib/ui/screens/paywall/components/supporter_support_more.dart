/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_plan.dart';
import 'package:common/service/payment_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../paywall_page_controller.dart';
import 'supporter_offerings.dart';
import 'supporter_tipping.dart';

/// Bottom of the Supporter view: switching to lifetime, the other plans and tips. Lifetime Supporters can add a
/// monthly or yearly subscription on top, worded so that nobody expects new features from it.
class SupporterSupportMore extends ConsumerWidget {
  const SupporterSupportMore({super.key, required this.model});

  final PaywallPageState model;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(supporterStatusProvider.select((s) => s?.plan));
    final hasExtraSubscription = ref.watch(supporterStatusProvider.select((s) => s?.extraSubscription != null));
    final controller = ref.read(paywallPageControllerProvider.notifier);
    final themeData = Theme.of(context);

    final isLifetime = plan == SupporterPlan.lifetime;
    final lifetime = model.paywallOfferings.firstWhereOrNull((p) => p.packageType == PackageType.lifetime);
    final onSale =
        lifetime != null &&
        model.iapPromos.any((p) => p.storeProduct.identifier == '${lifetime.storeProduct.identifier}_promo');
    // A running sale is offered in the status card at the top already.
    final showSwitch = plan?.isSubscription == true && lifetime != null && !onSale;
    final showPlans = !isLifetime && model.paywallOfferings.isNotEmpty;
    // Lifetime (or a promotional status) already unlocks everything; a subscription on top is only extra support.
    // One that already runs, from any store, is shown in the status card and not offered again.
    final neverEnds = plan == SupporterPlan.lifetime || plan == SupporterPlan.promotional;
    final subscriptions = neverEnds && !hasExtraSubscription
        ? model.paywallOfferings.where((p) => p.storeProduct.productCategory == ProductCategory.subscription).toList()
        : const <Package>[];
    final showSupportSubscription = subscriptions.isNotEmpty;

    if (!showSwitch && !showPlans && !showSupportSubscription && !model.tipAvailable) return const SizedBox.shrink();

    return Card.filled(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('pages.paywall.support_more.title', style: themeData.textTheme.titleMedium).tr(),
            ),
            if (showSwitch)
              ListTile(
                leading: const Icon(Icons.all_inclusive),
                title: const Text('pages.paywall.support_more.switch_title').tr(),
                subtitle: const Text('pages.paywall.support_more.switch_subtitle').tr(),
                trailing: Text(
                  lifetime.storeProduct.priceString,
                  style: themeData.textTheme.titleSmall?.copyWith(color: themeData.colorScheme.primary),
                ),
                onTap: () => controller.makePurchase(lifetime),
              ),
            if (showPlans)
              ExpansionTile(
                leading: const Icon(Icons.swap_horiz),
                title: const Text('pages.paywall.support_more.all_plans').tr(),
                shape: const Border(),
                collapsedShape: const Border(),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                children: [
                  // The plans paint with Ink on the nearest Material; without their own, that is the card, outside
                  // the expansion's clip, so they would show through the header while it opens.
                  Material(
                    type: MaterialType.transparency,
                    child: SupporterOfferings(
                      packets: model.paywallOfferings,
                      iapPromos: model.iapPromos,
                      purchasePackage: controller.makePurchase,
                    ),
                  ),
                ],
              ),
            if (showSupportSubscription)
              ExpansionTile(
                leading: const Icon(Icons.autorenew),
                title: const Text('pages.paywall.support_more.subscription_title').tr(),
                subtitle: const Text('pages.paywall.support_more.subscription_subtitle').tr(),
                shape: const Border(),
                collapsedShape: const Border(),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                    child: Text(
                      'pages.paywall.support_more.subscription_hint',
                      style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
                    ).tr(),
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: SupporterOfferings(packets: subscriptions, purchasePackage: controller.makePurchase),
                  ),
                ],
              ),
            if (model.tipAvailable) ...[
              const Gap(8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TippingCard(
                  tipOffering: model.tipsOffering!,
                  onTipSelected: controller.makePurchase,
                  onMoreTipOptionsSelected: controller.onTippingPressed,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
