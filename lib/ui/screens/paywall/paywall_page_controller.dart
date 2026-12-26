/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:io';

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/service/firebase/analytics.dart';
import 'package:common/service/firebase/remote_config.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/util/extensions/async_ext.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:mobileraker/service/ui/dialog_service_impl.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../../../service/ui/bottom_sheet_service_impl.dart';

part 'paywall_page_controller.freezed.dart';
part 'paywall_page_controller.g.dart';

@riverpod
class PaywallPageController extends _$PaywallPageController {
  @override
  FutureOr<PaywallPageState> build() async {
    try {
      return _fetchPaywallState();
    } on PlatformException catch (e, s) {
      talker.error('Error while trying to fetch offerings from revenue cat!', e, s);
      rethrow;
    }
  }

  Future<PaywallPageState> _fetchPaywallState() async {
    Offerings offerings = await ref.watch(paymentServiceProvider).getOfferings();
    talker.info('Got offerings:${offerings.all.keys}');
    talker.verbose('Got offerings detailed:$offerings');

    Offering? activeOffering = offerings.current;
    // if (kDebugMode) activeOffering = offerings.getOffering('default_v2');
    final offerMetadata = activeOffering?.metadata ?? {};
    final excludeFromPaywall = (offerMetadata['exclude_package'] as String? ?? '').split(',').map((e) => e.trim());

    // final iapOffers = offerMetadata.
    final List<Package> packetsToOffer = activeOffering?.availablePackages
            .where((p) => !excludeFromPaywall.contains(p.identifier))
            .toList(growable: false) ??
        [];

    // Due to the lack of ability to buy things multiple times, I need to put this into a seperate offer group
    final Offering? tipsOffering = offerings.getOffering('tip');

    // Due to lack of support in the stores to offer IAP discouts I created a new offer group that is used to detect offers for IAP
    final List<Package> iapOffers = offerings.getOffering('iap_promos')?.availablePackages ?? [];

    return PaywallPageState(
      paywallOfferings: packetsToOffer,
      tipsOffering: tipsOffering,
      iapPromos: iapOffers,
    );
  }

  openGithub() async {
    const String url = 'https://github.com/Clon1998/mobileraker';
    if (await canLaunchUrlString(url)) {
      await launchUrlString(url, mode: LaunchMode.externalApplication);
    } else {
      throw 'Could not launch $url';
    }
  }

  openTermsOfUse() async {
    final String url = ref.read(eulaUrlProvider);
    if (await canLaunchUrlString(url)) {
      await launchUrlString(url, mode: LaunchMode.externalApplication);
    } else {
      throw 'Could not launch $url';
    }
  }

  openPrivacyPolicy() async {
    const String url = 'https://privacy.mobileraker.com/';
    if (await canLaunchUrlString(url)) {
      await launchUrlString(url, mode: LaunchMode.externalApplication);
    } else {
      throw 'Could not launch $url';
    }
  }

  onTippingPressed() async {
    // var tipPacket = state.value?.tipPackage;
    if (state.value?.tipAvailable != true) {
      talker.warning('Tip package is not available');
      return;
    }

    var dialogResponse = await ref.read(dialogServiceProvider).show(
          DialogRequest(
            type: DialogType.tipping,
            data: state.value?.tipPackages ?? [],
          ),
        );
    if (dialogResponse?.confirmed == true) {
      talker.info('User selected tip package: ${dialogResponse?.data}');
      makePurchase(dialogResponse!.data as Package);
    }
  }

  /// Records which locked feature opened the paywall (`none` for other entry points): a Firebase event to count the
  /// openings, and a RevenueCat attribute so a purchase can be traced back to the feature.
  Future<void> trackOpened(SupporterPerk? perk) async {
    final feature = perk?.id ?? 'none';
    try {
      await ref.read(analyticsProvider).logEvent(name: 'paywall_open', parameters: {'feature': feature});
      if (perk != null) await Purchases.setAttributes({'paywall_feature': feature});
    } catch (e) {
      talker.warning('[Paywall] Could not track the paywall opening', e);
    }
  }

  copyRCatIdToClipboard() {
    var customerInfo = ref.read(customerInfoProvider).value;
    Clipboard.setData(
      ClipboardData(text: customerInfo?.originalAppUserId ?? ''),
    );
  }

  makePurchase(Package packageToBuy) async {
    // state = const AsyncLoading();
    state = state.whenData((value) => value.copyWith(makingPurchase: true));
    CustomerInfo customerInfo = await ref.read(customerInfoProvider.future);

    GoogleProductChangeInfo? googleProductChangeInfo;
    if (Platform.isAndroid &&
        customerInfo.activeSubscriptions.isNotEmpty &&
        packageToBuy.storeProduct.productCategory == ProductCategory.subscription) {
      EntitlementInfo? activeEnt = customerInfo.entitlements.active['supporter_subscription'];
      if (activeEnt?.willRenew == true) {
        googleProductChangeInfo = GoogleProductChangeInfo(activeEnt!.productIdentifier);
      }
    }

    await ref.read(paymentServiceProvider).purchasePackage(packageToBuy, googleProductChangeInfo);
    state = state.whenData((value) => value.copyWith(makingPurchase: false));
  }

  void userSignIn() {
    ref
        .read(bottomSheetServiceProvider)
        .show(BottomSheetConfig(type: SheetType.userManagement));
  }

  openManagement() async {
    // RevenueCat has no link for every purchase; the store's subscription page lists them all.
    final managementUrl =
        ref.read(customerInfoProvider.selectAs((data) => data.managementURL)).value ??
        (Platform.isAndroid
            ? 'https://play.google.com/store/account/subscriptions'
            : Platform.isIOS || Platform.isMacOS
            ? 'https://apps.apple.com/account/subscriptions'
            : null);
    if (managementUrl == null) return;

    if (await canLaunchUrlString(managementUrl)) {
      await launchUrlString(
        managementUrl,
        mode: LaunchMode.externalApplication,
      );
    } else {
      throw 'Could not launch $managementUrl';
    }
  }

  openDevContact() {
    var discord = tr('pages.paywall.contact_dialog.via_discord', args: []);

    ref.read(dialogServiceProvider).show(DialogRequest(
          type: DialogType.info,
          title: 'pages.paywall.contact_dialog.title'.tr(),
          body: 'pages.paywall.contact_dialog.body'.tr(args: ['dev@mobileraker.com', 'pad_sch']),
        ));
  }
}

@freezed
sealed class PaywallPageState with _$PaywallPageState {
  const PaywallPageState._();

  const factory PaywallPageState({
    @Default(false) bool makingPurchase,
    @Default([]) List<Package> paywallOfferings,
    @Default([]) List<Package> iapPromos,
    Offering? tipsOffering,
  }) = _PaywallPageState;

  List<Package> get tipPackages => tipsOffering?.availablePackages ?? [];

  bool get tipAvailable => tipPackages.length >= 3;
}
