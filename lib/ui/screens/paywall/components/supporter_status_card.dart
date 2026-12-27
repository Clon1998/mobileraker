/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:io';

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/data/model/supporter_status.dart';
import 'package:common/data/model/supporter_subscription.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/util/extensions/async_ext.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../paywall_page_controller.dart';
import 'supporter_perks_overview.dart';

/// Stores that sell the in-app purchases. Lifetime sales only exist there.
const _iapStores = {Store.appStore, Store.macAppStore, Store.playStore};

/// Dev only: pretends lifetime is on sale for 30% off, to review the sale on the Debug page. Buying it fails.
final paywallDebugFakeSaleProvider = Provider<bool>((ref) => false);

/// Since when and until when [status] lasts, one line each. Empty for non-Supporters.
List<String> supporterStatusLines(BuildContext context, SupporterStatus? status) {
  if (status == null) return const [];
  final since = status.since;
  return [
    if (since != null) 'pages.paywall.status.since'.tr(args: [_formatDate(context, since)]),
    _renewalLine(context, expiresAt: status.expiresAt, trial: status.trial, willRenew: status.willRenew),
  ];
}

String _formatDate(BuildContext context, DateTime date) =>
    DateFormat.yMMMd(context.locale.toLanguageTag()).format(date.toLocal());

String _renewalLine(BuildContext context, {DateTime? expiresAt, required bool trial, required bool willRenew}) {
  if (expiresAt == null) return 'pages.paywall.status.no_expiry'.tr();
  final date = _formatDate(context, expiresAt);
  if (trial) return 'pages.paywall.status.trial_until'.tr(args: [date]);
  if (willRenew) return 'pages.paywall.status.renews_on'.tr(args: [date]);
  return 'pages.paywall.status.ends_on'.tr(args: [date]);
}

/// The store this app buys from on this device.
Store get _thisStore => Platform.isAndroid
    ? Store.playStore
    : Platform.isMacOS
    ? Store.macAppStore
    : Store.appStore;

/// The store's name for the user, or null if there is none to show.
String? _storeName(Store store) => switch (store) {
  Store.appStore => 'pages.paywall.status.store.app_store'.tr(),
  Store.macAppStore => 'pages.paywall.status.store.mac_app_store'.tr(),
  Store.playStore => 'pages.paywall.status.store.play_store'.tr(),
  Store.amazon => 'pages.paywall.status.store.amazon'.tr(),
  Store.stripe || Store.rcBilling || Store.paddle => 'pages.paywall.status.store.web'.tr(),
  _ => null,
};

/// The Supporter's own status at the top of the paywall: plan, since when, renewal, a billing problem, and a running
/// lifetime sale for subscribers.
class SupporterStatusCard extends ConsumerWidget {
  const SupporterStatusCard({
    super.key,
    this.paywallPackages = const [],
    this.iapPromos = const [],
    this.onPurchase,
    this.newPerkCount = 0,
  });

  /// The plans of the current offering, to find the lifetime plan.
  final List<Package> paywallPackages;

  /// The offering with the sale prices of in-app purchases (`<productId>_promo`).
  final List<Package> iapPromos;

  final void Function(Package package)? onPurchase;

  /// Perks the Supporter sees for the first time, shown as a chip.
  final int newPerkCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(supporterStatusProvider);
    final hasManagementUrl =
        ref.watch(customerInfoProvider.selectAs((info) => info.managementURL != null)).value == true;
    final fakeSale = kDebugMode && ref.watch(paywallDebugFakeSaleProvider);
    final themeData = Theme.of(context);
    final scheme = themeData.colorScheme;
    final textTheme = themeData.textTheme;

    final plan = status?.plan;
    final hidden = unlockedForEveryone(ref);
    final activePerks = SupporterPerk.values.where((p) => !hidden.contains(p)).length;
    final sale = status != null ? _lifetimeSale(status, fakeSale) : null;
    // Without RevenueCat's link, the store's own subscription page opens.
    final canManage = hasManagementUrl || _iapStores.contains(status?.store);
    // The billing notice has its own button.
    final showManage = canManage && plan?.isSubscription == true && status?.billingIssue != true;

    return Card.filled(
      margin: EdgeInsets.zero,
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: scheme.onPrimaryContainer),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    child: const Icon(Icons.volunteer_activism_outlined),
                  ),
                  const Gap(12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'pages.paywall.status.plan.${plan?.name ?? 'unknown'}'.tr(),
                          style: textTheme.titleMedium?.copyWith(color: scheme.onPrimaryContainer),
                        ),
                        for (final line in supporterStatusLines(context, status))
                          Text(
                            line,
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const Gap(12),
              Text(
                'pages.paywall.status.thanks',
                style: textTheme.bodyMedium?.copyWith(color: scheme.onPrimaryContainer),
              ).tr(),
              const Gap(12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(
                    avatar: Icon(Icons.check_circle_outline, color: scheme.onSecondaryContainer),
                    label: const Text('pages.paywall.status.perks_active').plural(activePerks),
                    backgroundColor: scheme.secondaryContainer,
                    labelStyle: textTheme.labelMedium?.copyWith(color: scheme.onSecondaryContainer),
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                  ),
                  if (newPerkCount > 0)
                    Chip(
                      avatar: Icon(Icons.auto_awesome_outlined, color: scheme.onTertiaryContainer),
                      label: const Text('pages.paywall.status.new_perks').plural(newPerkCount),
                      backgroundColor: scheme.tertiaryContainer,
                      labelStyle: textTheme.labelMedium?.copyWith(color: scheme.onTertiaryContainer),
                      side: BorderSide.none,
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (status?.billingIssue == true) ...[
                const Gap(12),
                NoticeCard(
                  severity: NoticeSeverity.error,
                  icon: const Icon(Icons.credit_card_off_outlined),
                  title: const Text('pages.paywall.status.billing_issue.title').tr(),
                  body: const Text('pages.paywall.status.billing_issue.body').tr(),
                  actionLabel: canManage ? const Text('pages.paywall.status.manage').tr() : null,
                  onTap: canManage ? ref.read(paywallPageControllerProvider.notifier).openManagement : null,
                ),
              ],
              if (status?.extraSubscription case final subscription?) ...[
                const Gap(12),
                _ExtraSubscription(subscription: subscription, hasManagementUrl: hasManagementUrl),
              ],
              if (sale != null) ...[const Gap(12), _LifetimeSale(sale: sale, onPurchase: onPurchase)],
              if (showManage)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: scheme.onPrimaryContainer),
                    onPressed: ref.read(paywallPageControllerProvider.notifier).openManagement,
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('pages.paywall.status.manage').tr(),
                  ),
                )
              else
                const Gap(8),
            ],
          ),
        ),
      ),
    );
  }

  /// The lifetime plan on sale, for subscribers who bought in a store. Sales only exist for in-app purchases.
  ({Package regular, Package promo})? _lifetimeSale(SupporterStatus status, bool fake) {
    if (!status.plan.isSubscription || !_iapStores.contains(status.store)) return null;
    final lifetime = paywallPackages.firstWhereOrNull((p) => p.packageType == PackageType.lifetime);
    if (lifetime == null) return null;
    final promo =
        iapPromos.firstWhereOrNull((p) => p.storeProduct.identifier == '${lifetime.storeProduct.identifier}_promo') ??
        (fake ? _fakePromo(lifetime) : null);
    if (promo == null) return null;
    return (regular: lifetime, promo: promo);
  }
}

/// A subscription that still renews besides lifetime: its plan, renewal, store and a way to manage it. Makes clear
/// that it adds nothing, so nobody pays twice without knowing.
class _ExtraSubscription extends ConsumerWidget {
  const _ExtraSubscription({required this.subscription, required this.hasManagementUrl});

  final SupporterSubscription subscription;

  final bool hasManagementUrl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeData = Theme.of(context);
    final scheme = themeData.colorScheme;
    final textTheme = themeData.textTheme;
    final store = subscription.store;
    final storeName = _storeName(store);
    // The store page of another platform can't be opened here; web purchases have RevenueCat's link.
    final otherStore = _iapStores.contains(store) && store != _thisStore;
    final canManage = store == _thisStore || (!otherStore && hasManagementUrl);

    final renewal = _renewalLine(
      context,
      expiresAt: subscription.expiresAt,
      trial: subscription.trial,
      willRenew: subscription.willRenew,
    );

    return Card.filled(
      margin: EdgeInsets.zero,
      color: scheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.autorenew, size: 20, color: scheme.primary),
                const Gap(8),
                Expanded(
                  child: Text(
                    'pages.paywall.status.extra_subscription.plan.${subscription.plan.name}',
                    style: textTheme.titleSmall,
                  ).tr(),
                ),
              ],
            ),
            const Gap(4),
            Text(
              storeName == null ? renewal : '$renewal · $storeName',
              style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            if (subscription.billingIssue) ...[
              const Gap(4),
              Text(
                'pages.paywall.status.extra_subscription.billing_issue',
                style: textTheme.bodySmall?.copyWith(color: scheme.error),
              ).tr(),
            ],
            const Gap(6),
            Text('pages.paywall.status.extra_subscription.body', style: textTheme.bodySmall).tr(),
            if (otherStore && storeName != null) ...[
              const Gap(6),
              Text(
                'pages.paywall.status.extra_subscription.other_store',
                style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ).tr(args: [storeName]),
            ],
            if (canManage)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: ref.read(paywallPageControllerProvider.notifier).openManagement,
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('pages.paywall.status.manage').tr(),
                ),
              )
            else
              const Gap(8),
          ],
        ),
      ),
    );
  }
}

Package _fakePromo(Package lifetime) {
  final product = lifetime.storeProduct;
  final price = (product.price * 70).round() / 100;
  return Package(
    '${lifetime.identifier}_promo',
    PackageType.lifetime,
    StoreProduct(
      '${product.identifier}_promo',
      product.description,
      product.title,
      price,
      NumberFormat.simpleCurrency(name: product.currencyCode).format(price),
      product.currencyCode,
    ),
    lifetime.presentedOfferingContext,
  );
}

class _LifetimeSale extends StatelessWidget {
  const _LifetimeSale({required this.sale, this.onPurchase});

  final ({Package regular, Package promo}) sale;

  final void Function(Package package)? onPurchase;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final scheme = themeData.colorScheme;
    final textTheme = themeData.textTheme;
    final regular = sale.regular.storeProduct;
    final promo = sale.promo.storeProduct;
    final discount = regular.price > 0 ? 1 - promo.price / regular.price : 0.0;

    return Card.filled(
      margin: EdgeInsets.zero,
      color: scheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.local_offer_outlined, size: 20, color: scheme.tertiary),
                const Gap(8),
                Expanded(child: Text('pages.paywall.status.sale.title', style: textTheme.titleSmall).tr()),
                Text(
                  NumberFormat.percentPattern(context.locale.toLanguageTag()).format(-discount),
                  style: textTheme.labelLarge?.copyWith(color: scheme.tertiary, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const Gap(6),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: promo.priceString,
                    style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const TextSpan(text: '  '),
                  TextSpan(
                    text: regular.priceString,
                    style: textTheme.bodyMedium?.copyWith(
                      decoration: TextDecoration.lineThrough,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Gap(4),
            Text(
              'pages.paywall.status.sale.body',
              style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ).tr(),
            const Gap(12),
            FilledButton(
              onPressed: onPurchase == null ? null : () => onPurchase!(sale.promo),
              child: const Text('pages.paywall.status.sale.button').tr(args: [promo.priceString]),
            ),
          ],
        ),
      ),
    );
  }
}
