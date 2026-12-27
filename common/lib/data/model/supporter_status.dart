/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../util/extensions/object_extension.dart';
import '../enums/supporter_plan.dart';
import 'supporter_subscription.dart';

part 'supporter_status.freezed.dart';

/// What the app shows about someone's Supporter status, read from RevenueCat's customer info.
@freezed
sealed class SupporterStatus with _$SupporterStatus {
  const factory SupporterStatus({
    required SupporterPlan plan,

    /// When the Supporter status was first bought.
    DateTime? since,

    /// When a subscription renews or ends. Null for lifetime.
    DateTime? expiresAt,

    /// Whether a subscription renews at [expiresAt]. False once it was cancelled.
    @Default(false) bool willRenew,

    /// The store could not charge the last renewal.
    @Default(false) bool billingIssue,

    /// The subscription is still in its free trial.
    @Default(false) bool trial,

    /// Where it was bought.
    @Default(Store.unknownStore) Store store,

    /// A subscription that still runs besides a status that never ends (lifetime or promotional). Null otherwise.
    SupporterSubscription? extraSubscription,
  }) = _SupporterStatus;

  const SupporterStatus._();

  /// Entitlement every Supporter has.
  static const supporterEntitlement = 'Supporter';

  /// Entitlement only subscriptions have, besides [supporterEntitlement].
  static const subscriptionEntitlement = 'supporter_subscription';

  /// The status of [info], or null for non-Supporters.
  static SupporterStatus? fromCustomerInfo(CustomerInfo info) {
    final active = info.entitlements.active;
    final supporter = active[supporterEntitlement];
    if (supporter == null) return null;

    final subscription = active[subscriptionEntitlement];
    final expiresAt = supporter.expirationDate?.let(DateTime.tryParse);
    // Someone with lifetime and a subscription keeps the Supporter status for good, so lifetime wins. The
    // subscription still renews, so it is kept as [extraSubscription].
    final isLifetime = expiresAt == null;
    final source = isLifetime ? supporter : (subscription ?? supporter);
    final sourceExpiresAt = source.expirationDate?.let(DateTime.tryParse);

    final SupporterPlan plan;
    if (supporter.store == Store.promotional) {
      plan = SupporterPlan.promotional;
    } else if (isLifetime) {
      plan = SupporterPlan.lifetime;
    } else {
      plan = _periodOf(source, sourceExpiresAt);
    }

    return SupporterStatus(
      plan: plan,
      since: DateTime.tryParse(supporter.originalPurchaseDate),
      expiresAt: isLifetime ? null : sourceExpiresAt,
      willRenew: !isLifetime && source.willRenew,
      billingIssue: !isLifetime && source.billingIssueDetectedAt != null,
      trial: !isLifetime && source.periodType == PeriodType.trial,
      store: supporter.store,
      extraSubscription: isLifetime && subscription != null ? _subscriptionOf(subscription) : null,
    );
  }

  static SupporterSubscription _subscriptionOf(EntitlementInfo subscription) {
    final expiresAt = subscription.expirationDate?.let(DateTime.tryParse);
    return SupporterSubscription(
      plan: _periodOf(subscription, expiresAt),
      expiresAt: expiresAt,
      willRenew: subscription.willRenew,
      billingIssue: subscription.billingIssueDetectedAt != null,
      trial: subscription.periodType == PeriodType.trial,
      store: subscription.store,
    );
  }

  /// Monthly or yearly, from the time between the last payment and the next one. A trial says nothing about it.
  static SupporterPlan _periodOf(EntitlementInfo entitlement, DateTime? expiresAt) {
    final paidAt = DateTime.tryParse(entitlement.latestPurchaseDate);
    if (expiresAt == null || paidAt == null || entitlement.periodType == PeriodType.trial) {
      return SupporterPlan.subscription;
    }
    final days = expiresAt.difference(paidAt).inDays;
    if (days >= 300) return SupporterPlan.yearly;
    if (days >= 25 && days <= 35) return SupporterPlan.monthly;
    return SupporterPlan.subscription;
  }
}
