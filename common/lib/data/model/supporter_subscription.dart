/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../enums/supporter_plan.dart';

part 'supporter_subscription.freezed.dart';

/// A subscription that keeps running besides a Supporter status that never ends (lifetime or promotional). It adds
/// no perks, but it still renews, so the Supporter sees it. See `SupporterStatus.extraSubscription`.
@freezed
sealed class SupporterSubscription with _$SupporterSubscription {
  const factory SupporterSubscription({
    /// Monthly, yearly or [SupporterPlan.subscription].
    required SupporterPlan plan,

    /// When it renews or ends.
    DateTime? expiresAt,

    /// Whether it renews at [expiresAt]. False once it was cancelled.
    @Default(false) bool willRenew,

    /// The store could not charge the last renewal.
    @Default(false) bool billingIssue,

    /// It is still in its free trial.
    @Default(false) bool trial,

    /// Where it was bought. Can differ from the store of the lifetime purchase.
    @Default(Store.unknownStore) Store store,
  }) = _SupporterSubscription;
}
