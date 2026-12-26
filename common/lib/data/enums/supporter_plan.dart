/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

/// How someone became a Supporter. See `SupporterStatus`.
enum SupporterPlan {
  lifetime,
  monthly,
  yearly,

  /// A subscription whose period could not be told from its dates.
  subscription,

  /// Granted by the developer in RevenueCat, not bought.
  promotional;

  bool get isSubscription => this == monthly || this == yearly || this == subscription;
}
