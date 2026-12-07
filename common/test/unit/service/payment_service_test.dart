/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:common/service/demo/demo_printer.dart';
import 'package:common/service/firebase/auth.dart';
import 'package:common/service/firebase/firestore.dart';
import 'package:common/service/misc_providers.dart';
import 'package:common/service/notification_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_crashlytics_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:test_support/test_support.dart';

// PaymentService talks to RevenueCat through the static `Purchases` API. The tests answer its method channel, fake
// Crashlytics through its pigeon host API and override every other dependency with Riverpod.
//
// Not covered: `isSupporter`/`isSupporterAsync` themselves. They return true in debug builds (and tests run in debug),
// so everything depending on them overrides them instead.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakePurchases purchases;
  late _FakeCrashlytics crashlytics;
  late FakeSnackBarService snacks;

  setUpAll(() async {
    setUpTestLogger();
    await openTestHiveBoxes();
    TestFirebaseCoreHostApi.setUp(_FirebaseCoreWithCrashlytics());
    await Firebase.initializeApp();
  });

  setUp(() {
    purchases = _FakePurchases()..install();
    crashlytics = _FakeCrashlytics();
    TestFirebaseCrashlyticsHostApi.setUp(crashlytics);
    snacks = FakeSnackBarService();
  });

  tearDown(() async {
    purchases.uninstall();
    await clearTestHiveBoxes();
  });

  group('customerInfoProvider', () {
    test('is the customer info from RevenueCat', () async {
      purchases.customerInfo = _customerInfoJson(active: [_supporter()]);
      final c = ProviderContainer.test();

      final info = await c.read(customerInfoProvider.future);

      expect(info.entitlements.active.keys, ['Supporter']);
      expect(info.originalAppUserId, 'rc-user');
    });

    test('a RevenueCat error gives an empty customer info instead of an error', () async {
      purchases.on('getCustomerInfo', (_) => throw PlatformException(code: '10', message: 'network'));
      final c = ProviderContainer.test();

      final info = await c.read(customerInfoProvider.future);

      expect(info.entitlements.active, isEmpty);
      expect(info.originalAppUserId, isEmpty);
    });

    test('a new listener refetches with a cleared cache when an active entitlement has expired', () async {
      purchases.customerInfo = _customerInfoJson(active: [_supporter(expirationDate: '2020-01-01T00:00:00Z')]);
      final c = ProviderContainer.test();
      c.listen(customerInfoProvider, (_, _) {});
      await c.read(customerInfoProvider.future);
      expect(purchases.count('getCustomerInfo'), 1);

      purchases.customerInfo = _customerInfoJson();
      c.listen(customerInfoProvider, (_, _) {});
      await pumpEventQueue();

      expect(purchases.count('invalidateCustomerInfoCache'), 1);
      expect(purchases.count('getCustomerInfo'), 2);
      expect(c.read(customerInfoProvider).requireValue.entitlements.active, isEmpty);
    });

    test('an entitlement that is still valid is not refetched', () async {
      purchases.customerInfo = _customerInfoJson(active: [_supporter(expirationDate: _inDays(10))]);
      final c = ProviderContainer.test();
      c.listen(customerInfoProvider, (_, _) {});
      await c.read(customerInfoProvider.future);

      c.listen(customerInfoProvider, (_, _) {});
      await pumpEventQueue();

      expect(purchases.count('invalidateCustomerInfoCache'), 0);
      expect(purchases.count('getCustomerInfo'), 1);
    });
  });

  group('supportBoughtOnThisPlatform', () {
    ProviderContainer containerWith(Map<String, dynamic> info) => ProviderContainer.test(
      overrides: [customerInfoProvider.overrideWith(() => _FixedCustomerInfo(CustomerInfo.fromJson(info)))],
    );

    test('is null without the Supporter entitlement', () async {
      final c = containerWith(_customerInfoJson(active: [_supporter(id: 'supporter_subscription')]));
      await c.read(customerInfoProvider.future);

      expect(c.read(supportBoughtOnThisPlatformProvider), isNull);
    });

    test('is true when bought in the store of this platform', () async {
      final c = containerWith(_customerInfoJson(active: [_supporter(store: _hostStoreJson)]));
      await c.read(customerInfoProvider.future);

      expect(c.read(supportBoughtOnThisPlatformProvider), isTrue);
    });

    test('is false when bought in another store', () async {
      final c = containerWith(_customerInfoJson(active: [_supporter(store: 'STRIPE')]));
      await c.read(customerInfoProvider.future);

      expect(c.read(supportBoughtOnThisPlatformProvider), isFalse);
    });
  });

  group('hasSubscriptionAndLifetime', () {
    Future<bool> evaluate(List<Map<String, dynamic>> active) async {
      final c = ProviderContainer.test(
        overrides: [
          customerInfoProvider.overrideWith(
            () => _FixedCustomerInfo(CustomerInfo.fromJson(_customerInfoJson(active: active))),
          ),
        ],
      );
      await c.read(customerInfoProvider.future);
      return c.read(hasSubscriptionAndLifetimeProvider);
    }

    test('is true for an active subscription next to a lifetime purchase', () async {
      expect(
        await evaluate([_supporter(product: 'lifetime'), _supporter(id: 'supporter_subscription', product: 'monthly')]),
        isTrue,
      );
    });

    test('is false when both entitlements come from the same product', () async {
      expect(
        await evaluate([_supporter(product: 'monthly'), _supporter(id: 'supporter_subscription', product: 'monthly')]),
        isFalse,
      );
    });

    test('is false with only one of them', () async {
      expect(await evaluate([_supporter(product: 'lifetime')]), isFalse);
      expect(await evaluate([_supporter(id: 'supporter_subscription', product: 'monthly')]), isFalse);
    });

    test('is false while the customer info is loading', () {
      final c = ProviderContainer.test(
        overrides: [customerInfoProvider.overrideWith(() => _FixedCustomerInfo(Completer<CustomerInfo>().future))],
      );

      expect(c.read(hasSubscriptionAndLifetimeProvider), isFalse);
    });
  });

  group('Pro features', () {
    test('the demo printer unlocks them for everyone, other printers follow the supporter status', () {
      final nonSupporter = ProviderContainer.test(overrides: [isSupporterProvider.overrideWith((ref) => false)]);
      final supporter = ProviderContainer.test(overrides: [isSupporterProvider.overrideWith((ref) => true)]);

      expect(nonSupporter.read(canUseProFeaturesProvider(demoMachineUuid)), isTrue);
      expect(nonSupporter.read(canUseProFeaturesProvider('real-printer')), isFalse);
      expect(supporter.read(canUseProFeaturesProvider('real-printer')), isTrue);
    });

    test('the async variant waits for the supporter status', () async {
      final status = Completer<bool>();
      final c = ProviderContainer.test(overrides: [isSupporterAsyncProvider.overrideWith((ref) => status.future)]);

      expect(await c.read(canUseProFeaturesAsyncProvider(demoMachineUuid).future), isTrue);

      final realPrinter = c.read(canUseProFeaturesAsyncProvider('real-printer').future);
      status.complete(false);
      expect(await realPrinter, isFalse);
    });

    test('on the selected printer: unlocked on the demo printer, otherwise the supporter status', () {
      ProviderContainer containerWith({required bool demo, required bool supporter}) => ProviderContainer.test(
        overrides: [
          isDemoSelectedProvider.overrideWith((ref) => demo),
          isSupporterProvider.overrideWith((ref) => supporter),
        ],
      );

      expect(containerWith(demo: true, supporter: false).read(canUseProFeaturesOnSelectedProvider), isTrue);
      expect(containerWith(demo: false, supporter: false).read(canUseProFeaturesOnSelectedProvider), isFalse);
      expect(containerWith(demo: false, supporter: true).read(canUseProFeaturesOnSelectedProvider), isTrue);
    });
  });

  group('restorePurchases', () {
    ProviderContainer container() =>
        ProviderContainer.test(overrides: [snackBarServiceProvider.overrideWithValue(snacks)]);

    test('restored entitlements: success snackbar and the customer info is fetched again', () async {
      purchases.customerInfo = _customerInfoJson();
      final c = container();
      c.listen(customerInfoProvider, (_, _) {});
      await c.read(customerInfoProvider.future);
      purchases.restoredInfo = _customerInfoJson(active: [_supporter()]);
      purchases.customerInfo = _customerInfoJson(active: [_supporter()]);

      await c.read(paymentServiceProvider).restorePurchases();
      await c.read(customerInfoProvider.future);

      expect(purchases.count('restorePurchases'), 1);
      expect(purchases.count('getCustomerInfo'), 2);
      expect(c.read(customerInfoProvider).requireValue.entitlements.active.keys, ['Supporter']);
      expect(snacks.shown.single.type, SnackbarType.info);
      expect(snacks.shown.single.title, 'Purchases restored');
    });

    test('nothing to restore: warning snackbar', () async {
      purchases.restoredInfo = _customerInfoJson();

      await container().read(paymentServiceProvider).restorePurchases();

      expect(snacks.shown.single.type, SnackbarType.warning);
      expect(snacks.shown.single.title, 'No purchases found');
    });

    test('showSnacks: false restores without a snackbar', () async {
      purchases.restoredInfo = _customerInfoJson(active: [_supporter()]);

      await container().read(paymentServiceProvider).restorePurchases(showSnacks: false);

      expect(purchases.count('restorePurchases'), 1);
      expect(snacks.shown, isEmpty);
    });

    test('an error shows an error snackbar with the RevenueCat error', () async {
      purchases.on('restorePurchases', (_) => throw _purchasesError(PurchasesErrorCode.networkError));

      await container().read(paymentServiceProvider).restorePurchases();

      expect(snacks.shown.single.type, SnackbarType.error);
      expect(snacks.shown.single.title, 'Error during restore');
      expect(snacks.shown.single.message, 'NetworkError');
    });

    test('passErrors: the error is rethrown, no snackbar', () async {
      purchases.on('restorePurchases', (_) => throw _purchasesError(PurchasesErrorCode.networkError));

      await expectLater(
        container().read(paymentServiceProvider).restorePurchases(passErrors: true),
        throwsA(isA<PlatformException>()),
      );
      expect(snacks.shown, isEmpty);
    });
  });

  group('purchasePackage', () {
    ProviderContainer container() =>
        ProviderContainer.test(overrides: [snackBarServiceProvider.overrideWithValue(snacks)]);

    test('a purchase fetches the customer info again', () async {
      purchases.customerInfo = _customerInfoJson();
      final c = container();
      c.listen(customerInfoProvider, (_, _) {});
      await c.read(customerInfoProvider.future);
      purchases.customerInfo = _customerInfoJson(active: [_supporter()]);

      await c.read(paymentServiceProvider).purchasePackage(_package);

      final purchase = purchases.calls.singleWhere((call) => call.method == 'purchasePackage');
      expect((purchase.arguments as Map)['packageIdentifier'], r'$rc_monthly');
      expect(c.read(customerInfoProvider).requireValue.entitlements.active.keys, ['Supporter']);
      expect(snacks.shown, isEmpty);
      expect(crashlytics.errors, isEmpty);
    });

    test('an already owned product restores the purchases instead of showing an error', () async {
      purchases.on('purchasePackage', (_) => throw _purchasesError(PurchasesErrorCode.productAlreadyPurchasedError));
      purchases.restoredInfo = _customerInfoJson(active: [_supporter()]);

      await container().read(paymentServiceProvider).purchasePackage(_package);

      expect(purchases.count('restorePurchases'), 1);
      expect(snacks.shown.single.title, 'Purchases restored');
      expect(crashlytics.errors, isEmpty);
    });

    test('a cancelled purchase shows nothing and reports nothing', () async {
      purchases.on('purchasePackage', (_) => throw _purchasesError(PurchasesErrorCode.purchaseCancelledError));

      await container().read(paymentServiceProvider).purchasePackage(_package);
      await pumpEventQueue();

      expect(snacks.shown, isEmpty);
      expect(crashlytics.errors, isEmpty);
    });

    test('a network error is reported as non-fatal and shown', () async {
      purchases.on('purchasePackage', (_) => throw _purchasesError(PurchasesErrorCode.networkError));

      await container().read(paymentServiceProvider).purchasePackage(_package);
      await pumpEventQueue();

      expect(crashlytics.errors.single.fatal, isFalse);
      expect(crashlytics.errors.single.reason, 'Recoverable error while trying to purchase');
      expect(snacks.shown.single.type, SnackbarType.error);
      expect(snacks.shown.single.message, 'NetworkError');
    });

    test('a generic error caused by a timeout is reported as non-fatal', () async {
      purchases.on(
        'purchasePackage',
        (_) => throw _purchasesError(
          PurchasesErrorCode.purchaseInvalidError,
          details: {'underlyingErrorMessage': 'Request Timed Out'},
        ),
      );

      await container().read(paymentServiceProvider).purchasePackage(_package);
      await pumpEventQueue();

      expect(crashlytics.errors.single.fatal, isFalse);
      expect(snacks.shown.single.type, SnackbarType.error);
    });

    test('any other error is reported as fatal and shown', () async {
      purchases.on(
        'purchasePackage',
        (_) => throw _purchasesError(
          PurchasesErrorCode.purchaseInvalidError,
          details: {'underlyingErrorMessage': 'Invalid product'},
        ),
      );

      await container().read(paymentServiceProvider).purchasePackage(_package);
      await pumpEventQueue();

      expect(crashlytics.errors.single.fatal, isTrue);
      expect(crashlytics.errors.single.reason, 'Error while trying to purchase');
      expect(snacks.shown.single.message, 'PurchaseInvalidError');
    });
  });

  group('listeners', () {
    late _FakeFirestore firestore;
    late StreamController<User?> users;

    setUp(() {
      firestore = _FakeFirestore();
      users = StreamController<User?>.broadcast();
    });

    tearDown(() => users.close());

    String supporterKey(String token) => CompositeKey.keyWithString(UtilityKeys.supporterTokenDate, token).key;

    Future<ProviderContainer> start({
      required bool supporter,
      Map<String, dynamic>? info,
      String token = 'fcm-token',
    }) async {
      purchases.customerInfo = info ?? _customerInfoJson(active: [_supporter(expirationDate: _inDays(20))]);
      final c = ProviderContainer.test(
        overrides: [
          isSupporterProvider.overrideWith((ref) => supporter),
          fcmTokenProvider.overrideWith((ref) async => token),
          firestoreProvider.overrideWith((ref) => firestore),
          firebaseUserProvider.overrideWith(() => _FakeFirebaseUser(users.stream)),
          versionInfoProvider.overrideWith(
            (ref) async => PackageInfo(
              appName: 'Mobileraker',
              packageName: 'com.mobileraker',
              version: '2.9.16',
              buildNumber: '783',
            ),
          ),
          snackBarServiceProvider.overrideWithValue(snacks),
        ],
      );
      // The app always has widgets listening to the customer info; without a listener an invalidated provider is not
      // rebuilt and `customerInfoProvider.future` never completes.
      c.listen(customerInfoProvider, (_, _) {});
      c.read(paymentServiceProvider).setupListeners();
      await pumpEventQueue();
      return c;
    }

    test('a supporter is registered in Firestore under the FCM token and remembered locally', () async {
      final expiration = _inDays(20);
      await start(
        supporter: true,
        info: _customerInfoJson(active: [_supporter(expirationDate: expiration)]),
      );

      expect(firestore.writes.keys, ['sup/fcm-token']);
      final doc = firestore.writes['sup/fcm-token']!;
      expect(doc['fcmToken'], 'fcm-token');
      expect(doc['accountId'], 'rc-user');
      expect((doc['expirationDate'] as Timestamp).toDate().isAtSameMomentAs(DateTime.parse(expiration)), isTrue);
      expect(testSettingsBox.containsKey(supporterKey('fcm-token')), isTrue);
    });

    test('a lifetime supporter (no expiration) is registered for 30 days', () async {
      await start(supporter: true, info: _customerInfoJson(active: [_supporter()]));

      final expiration = (firestore.writes['sup/fcm-token']!['expirationDate'] as Timestamp).toDate();
      expect(expiration.difference(DateTime.now()).inDays, inInclusiveRange(29, 30));
    });

    test('a still valid local record for the same token skips the Firestore write', () async {
      testSettingsBox.put(supporterKey('fcm-token'), {
        'fcmToken': 'fcm-token',
        'accountId': 'rc-user',
        'expirationDate': _inDays(5),
      });

      await start(supporter: true);

      expect(firestore.writes, isEmpty);
    });

    test('an expired local record is written again', () async {
      testSettingsBox.put(supporterKey('fcm-token'), {
        'fcmToken': 'fcm-token',
        'accountId': 'rc-user',
        'expirationDate': '2020-01-01T00:00:00.000Z',
      });

      await start(supporter: true);

      expect(firestore.writes.keys, ['sup/fcm-token']);
    });

    test('non-supporters and missing FCM tokens are not registered', () async {
      await start(supporter: false);
      expect(firestore.writes, isEmpty);

      await start(supporter: true, token: '');
      expect(firestore.writes, isEmpty);
    });

    test('a failed Firestore write is not remembered locally, so it is tried again', () async {
      firestore.error = FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');

      await start(supporter: true);

      expect(testSettingsBox.containsKey(supporterKey('fcm-token')), isFalse);
    });

    test('signing in logs into RevenueCat with the Firebase uid, signing out logs out', () async {
      final c = await start(supporter: false);
      c.listen(firebaseUserProvider, (_, _) {});
      await pumpEventQueue();

      users.add(_FakeUser('anon-uid', isAnonymous: true));
      await pumpEventQueue();
      users.add(_FakeUser('account-uid'));
      await pumpEventQueue();
      users.add(_FakeUser('new-anon-uid', isAnonymous: true));
      await pumpEventQueue();

      final logIns = purchases.calls.where((call) => call.method == 'logIn').map((call) => call.arguments['appUserID']);
      expect(logIns, ['anon-uid', 'account-uid']);
      expect(purchases.count('logOut'), 1);
    });

    test('the FCM token and the app version are passed to RevenueCat', () async {
      await start(supporter: false);

      final pushToken = purchases.calls.singleWhere((call) => call.method == 'setPushToken');
      expect(pushToken.arguments['pushToken'], 'fcm-token');
      final attributes = purchases.calls.singleWhere((call) => call.method == 'setAttributes');
      expect((attributes.arguments['attributes'] as Map)[r'$deviceVersion'], contains('2.9.16'));
    });
  });
}

// ---------------------------------------------------------------------------------------------------------------------
// Fixtures

const _package = Package(
  r'$rc_monthly',
  PackageType.monthly,
  StoreProduct('mobileraker_monthly', 'Monthly support', 'Monthly', 2.99, '2,99 €', 'EUR'),
  PresentedOfferingContext('default', null, null),
);

String get _hostStoreJson => Platform.isAndroid
    ? 'PLAY_STORE'
    : Platform.isMacOS
    ? 'MAC_APP_STORE'
    : 'APP_STORE';

String _inDays(int days) => DateTime.now().toUtc().add(Duration(days: days)).toIso8601String();

Map<String, dynamic> _supporter({
  String id = 'Supporter',
  String product = 'mobileraker_supporter',
  String? expirationDate,
  String store = 'PLAY_STORE',
}) => {
  'identifier': id,
  'isActive': true,
  'willRenew': expirationDate != null,
  'latestPurchaseDate': '2026-01-01T00:00:00Z',
  'originalPurchaseDate': '2026-01-01T00:00:00Z',
  'productIdentifier': product,
  'isSandbox': false,
  'store': store,
  'expirationDate': ?expirationDate,
};

Map<String, dynamic> _customerInfoJson({List<Map<String, dynamic>> active = const []}) {
  final entitlements = {for (final e in active) e['identifier'] as String: e};
  return {
    'entitlements': {'all': entitlements, 'active': entitlements, 'verification': 'NOT_REQUESTED'},
    'allPurchaseDates': {},
    'activeSubscriptions': [],
    'allPurchasedProductIdentifiers': [],
    'nonSubscriptionTransactions': [],
    'firstSeen': '2026-01-01T00:00:00Z',
    'originalAppUserId': 'rc-user',
    'allExpirationDates': {},
    'requestDate': '2026-01-01T00:00:00Z',
  };
}

PlatformException _purchasesError(PurchasesErrorCode code, {Object? details}) =>
    PlatformException(code: '${code.index}', message: code.name, details: details);

// ---------------------------------------------------------------------------------------------------------------------
// Fakes

/// Answers RevenueCat's method channel and records every call.
class _FakePurchases {
  static const _channel = MethodChannel('purchases_flutter');

  final List<MethodCall> calls = [];
  final Map<String, Object? Function(MethodCall)> _handlers = {};

  Map<String, dynamic> customerInfo = _customerInfoJson();
  Map<String, dynamic> restoredInfo = _customerInfoJson();

  void on(String method, Object? Function(MethodCall) handler) => _handlers[method] = handler;

  int count(String method) => calls.where((call) => call.method == method).length;

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      final handler = _handlers[call.method];
      if (handler != null) return handler(call);
      return switch (call.method) {
        'getCustomerInfo' => customerInfo,
        'restorePurchases' => restoredInfo,
        'purchasePackage' => {
          'customerInfo': customerInfo,
          'transaction': {
            'transactionIdentifier': 'tx',
            'productIdentifier': 'mobileraker_monthly',
            'purchaseDate': '2026-01-01T00:00:00Z',
          },
        },
        'logIn' => {'customerInfo': customerInfo, 'created': false},
        'logOut' => customerInfo,
        _ => null,
      };
    });
  }

  void uninstall() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null);
}

/// Firebase core with the plugin constants Crashlytics expects.
class _FirebaseCoreWithCrashlytics implements TestFirebaseCoreHostApi {
  static final _options = CoreFirebaseOptions(apiKey: '123', projectId: '123', appId: '123', messagingSenderId: '123');
  static final _constants = <String?, Object?>{
    'plugins.flutter.io/firebase_crashlytics': {'isCrashlyticsCollectionEnabled': true},
  };

  @override
  Future<CoreInitializeResponse> initializeApp(String appName, CoreFirebaseOptions initializeAppRequest) async =>
      CoreInitializeResponse(name: appName, options: _options, pluginConstants: _constants);

  @override
  Future<List<CoreInitializeResponse>> initializeCore() async => [
    CoreInitializeResponse(name: defaultFirebaseAppName, options: _options, pluginConstants: _constants),
  ];

  @override
  Future<CoreFirebaseOptions> optionsFromResource() async => _options;
}

/// Records the errors sent to Crashlytics.
class _FakeCrashlytics implements TestFirebaseCrashlyticsHostApi {
  final List<RecordErrorRequest> errors = [];

  @override
  Future<void> recordError(RecordErrorRequest request) async => errors.add(request);

  @override
  Future<bool> checkForUnsentReports() async => false;

  @override
  Future<void> crash() async {}

  @override
  Future<void> deleteUnsentReports() async {}

  @override
  Future<bool> didCrashOnPreviousExecution() async => false;

  @override
  Future<void> log(String message) async {}

  @override
  Future<void> sendUnsentReports() async {}

  @override
  Future<bool> setCrashlyticsCollectionEnabled(bool enabled) async => enabled;

  @override
  Future<void> setCustomKey(String key, String value) async {}

  @override
  Future<void> setUserIdentifier(String identifier) async {}
}

class _FixedCustomerInfo extends CustomerInfoNotifier {
  _FixedCustomerInfo(this._info);

  final FutureOr<CustomerInfo> _info;

  @override
  Future<CustomerInfo> build() async => _info;
}

class _FakeFirebaseUser extends FirebaseUser {
  _FakeFirebaseUser(this._users);

  final Stream<User?> _users;

  @override
  Stream<User?> build() => _users;
}

class _FakeUser extends Fake implements User {
  _FakeUser(this.uid, {this.isAnonymous = false});

  @override
  final String uid;

  @override
  final bool isAnonymous;
}

/// Records `collection(..).doc(..).set(..)` as `writes['collection/doc']`.
class _FakeFirestore extends Fake implements FirebaseFirestore {
  final Map<String, Map<String, dynamic>> writes = {};
  Object? error;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) => _FakeCollection(this, collectionPath);
}

// ignore: subtype_of_sealed_class
class _FakeCollection extends Fake implements CollectionReference<Map<String, dynamic>> {
  _FakeCollection(this._firestore, this._path);

  final _FakeFirestore _firestore;
  final String _path;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) => _FakeDocument(_firestore, '$_path/$path');
}

// ignore: subtype_of_sealed_class
class _FakeDocument extends Fake implements DocumentReference<Map<String, dynamic>> {
  _FakeDocument(this._firestore, this._path);

  final _FakeFirestore _firestore;
  final String _path;

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    if (_firestore.error case final error?) throw error;
    _firestore.writes[_path] = data;
  }
}
