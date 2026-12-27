/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_plan.dart';
import 'package:common/data/model/supporter_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

EntitlementInfo _ent(
  String id, {
  required String purchased,
  String original = '2025-03-14T10:00:00Z',
  String? expires,
  bool willRenew = false,
  Store store = Store.playStore,
  PeriodType periodType = PeriodType.normal,
  String? billingIssue,
  String product = 'product',
}) => EntitlementInfo(
  id,
  true,
  willRenew,
  purchased,
  original,
  product,
  false,
  store: store,
  periodType: periodType,
  expirationDate: expires,
  billingIssueDetectedAt: billingIssue,
);

CustomerInfo _info(List<EntitlementInfo> active) {
  final map = {for (final e in active) e.identifier: e};
  return CustomerInfo(EntitlementInfos(map, map), const {}, const [], const [], const [], '', '', const {}, '');
}

void main() {
  test('non-Supporters have no status', () {
    expect(SupporterStatus.fromCustomerInfo(_info([])), isNull);
  });

  test('lifetime has no end date', () {
    final status = SupporterStatus.fromCustomerInfo(_info([_ent('Supporter', purchased: '2025-03-14T10:00:00Z')]))!;
    expect(status.plan, SupporterPlan.lifetime);
    expect(status.since, DateTime.utc(2025, 3, 14, 10));
    expect(status.expiresAt, isNull);
    expect(status.willRenew, isFalse);
  });

  test('a monthly subscription renews', () {
    final sub = _ent(
      'supporter_subscription',
      purchased: '2026-12-10T10:00:00Z',
      expires: '2027-01-10T10:00:00Z',
      willRenew: true,
    );
    final supporter = _ent('Supporter', purchased: '2026-12-10T10:00:00Z', expires: '2027-01-10T10:00:00Z');
    final status = SupporterStatus.fromCustomerInfo(_info([supporter, sub]))!;
    expect(status.plan, SupporterPlan.monthly);
    expect(status.expiresAt, DateTime.utc(2027, 1, 10, 10));
    expect(status.willRenew, isTrue);
    expect(status.billingIssue, isFalse);
    expect(status.extraSubscription, isNull);
  });

  test('a yearly subscription that was cancelled and has a billing issue', () {
    final sub = _ent(
      'supporter_subscription',
      purchased: '2026-06-01T00:00:00Z',
      expires: '2027-06-01T00:00:00Z',
      billingIssue: '2026-12-01T00:00:00Z',
    );
    final status = SupporterStatus.fromCustomerInfo(
      _info([_ent('Supporter', purchased: '2026-06-01T00:00:00Z', expires: '2027-06-01T00:00:00Z'), sub]),
    )!;
    expect(status.plan, SupporterPlan.yearly);
    expect(status.willRenew, isFalse);
    expect(status.billingIssue, isTrue);
  });

  test('a trial does not tell the period', () {
    final sub = _ent(
      'supporter_subscription',
      purchased: '2026-12-20T00:00:00Z',
      expires: '2026-12-27T00:00:00Z',
      willRenew: true,
      periodType: PeriodType.trial,
    );
    final status = SupporterStatus.fromCustomerInfo(
      _info([_ent('Supporter', purchased: '2026-12-20T00:00:00Z', expires: '2026-12-27T00:00:00Z'), sub]),
    )!;
    expect(status.plan, SupporterPlan.subscription);
    expect(status.trial, isTrue);
  });

  test('lifetime wins over a running subscription', () {
    final sub = _ent(
      'supporter_subscription',
      purchased: '2026-12-10T10:00:00Z',
      expires: '2027-01-10T10:00:00Z',
      willRenew: true,
    );
    final status = SupporterStatus.fromCustomerInfo(
      _info([_ent('Supporter', purchased: '2026-12-15T00:00:00Z'), sub]),
    )!;
    expect(status.plan, SupporterPlan.lifetime);
    expect(status.expiresAt, isNull);
    expect(status.extraSubscription?.plan, SupporterPlan.monthly);
    expect(status.extraSubscription?.expiresAt, DateTime.utc(2027, 1, 10, 10));
    expect(status.extraSubscription?.willRenew, isTrue);
  });

  test('the extra subscription keeps its own store and billing issue', () {
    final sub = _ent(
      'supporter_subscription',
      purchased: '2026-06-01T00:00:00Z',
      expires: '2027-06-01T00:00:00Z',
      store: Store.appStore,
      billingIssue: '2026-12-01T00:00:00Z',
    );
    final status = SupporterStatus.fromCustomerInfo(
      _info([_ent('Supporter', purchased: '2026-12-15T00:00:00Z'), sub]),
    )!;
    expect(status.store, Store.playStore);
    expect(status.extraSubscription?.store, Store.appStore);
    expect(status.extraSubscription?.plan, SupporterPlan.yearly);
    expect(status.extraSubscription?.willRenew, isFalse);
    expect(status.extraSubscription?.billingIssue, isTrue);
  });

  test('only lifetime has no extra subscription', () {
    final status = SupporterStatus.fromCustomerInfo(_info([_ent('Supporter', purchased: '2025-03-14T10:00:00Z')]))!;
    expect(status.extraSubscription, isNull);
  });

  test('a status granted in RevenueCat is promotional', () {
    final status = SupporterStatus.fromCustomerInfo(
      _info([_ent('Supporter', purchased: '2026-01-01T00:00:00Z', store: Store.promotional)]),
    )!;
    expect(status.plan, SupporterPlan.promotional);
  });
}
