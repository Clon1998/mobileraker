/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:io';

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/ui/components/nav/nav_drawer_view.dart';
import 'package:common/ui/components/nav/nav_rail_view.dart';
import 'package:common/ui/components/responsive_limit.dart';
import 'package:common/util/extensions/async_ext.dart';
import 'package:common/util/extensions/build_context_extension.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:common/util/misc.dart';
import 'package:common/util/svg/gray_scale_color_mapper.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:loader_overlay/loader_overlay.dart';
import 'package:mobileraker/ui/screens/paywall/paywall_page_controller.dart';
import 'package:progress_indicators/progress_indicators.dart';

import 'components/feature_showcase.dart';
import 'components/supporter_benefits.dart';
import 'components/supporter_offerings.dart';
import 'components/supporter_tipping.dart';

class PaywallPage extends HookConsumerWidget {
  const PaywallPage({super.key, this.perk});

  /// The locked feature that opened the paywall. The paywall then leads with it instead of the logo.
  final SupporterPerk? perk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSupporter = ref.watch(isSupporterProvider);
    useEffect(() {
      if (!isSupporter) ref.read(paywallPageControllerProvider.notifier).trackOpened(perk);
      return null;
    }, [perk]);

    // The feature showcase pushes the plans below the fold on phones: a button scrolls down to them, and hides once
    // they are on screen.
    final scrollController = useScrollController();
    final plansKey = useMemoized(GlobalKey.new);
    final showPlansButton = useState(perk != null);
    void updatePlansButton() {
      if (perk == null) return;
      final box = plansKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) return;
      showPlansButton.value = box.localToGlobal(Offset.zero).dy > MediaQuery.sizeOf(context).height * 0.75;
    }

    useEffect(() {
      scrollController.addListener(updatePlansButton);
      return () => scrollController.removeListener(updatePlansButton);
    }, [perk]);
    Widget body = LayoutBuilder(
      builder: (context, constraints) {
        // Two columns on wide layouts (tablets, foldables), the logo then heads the intro column.
        final wide = constraints.maxWidth >= _twoColumnMinWidth;
        // Also when the content changes size, e.g. once the plans are loaded, not only on scrolling.
        return NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            updatePlansButton();
            return false;
          },
          child: CustomScrollView(
      controller: scrollController,
      physics: const ClampingScrollPhysics().only(context.isCompact),
      slivers: [
        if (context.isCompact && perk != null)
          SliverAppBar(pinned: true, title: Text(tr('pages.paywall.title'))),
        if (context.isCompact && perk == null)
          SliverAppBar(
            expandedHeight: 210,
            floating: false,
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: SvgPicture.asset(alignment: Alignment.topCenter, 'assets/vector/mr_logo.svg', colorMapper: GrayScaleColorMapper().unless(isSupporter),),
            ),
          ),
        if (context.isLargerThanCompact && !wide && perk == null)
          SliverToBoxAdapter(child: SvgPicture.asset(height: 210, 'assets/vector/mr_logo.svg', colorMapper: GrayScaleColorMapper().unless(isSupporter),)),
        SliverSafeArea(
          top: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) => SliverToBoxAdapter(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.remainingPaintExtent),
                  child: ResponsiveLimit(child: _PaywallPage(wide: wide, perk: perk, plansKey: plansKey)),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
        );
      },
    );
    return RailScaffold(
      appBar: AppBar(title: Text(tr('pages.paywall.title'))).unless(context.isCompact),
      drawer: const NavigationDrawerWidget(),
      floatingActionButton: perk == null || isSupporter || MediaQuery.sizeOf(context).width >= _twoColumnMinWidth
          ? null
          : AnimatedScale(
              scale: showPlansButton.value ? 1 : 0,
              duration: kThemeAnimationDuration,
              child: FloatingActionButton.extended(
                onPressed: () {
                  final plans = plansKey.currentContext;
                  if (plans != null) {
                    Scrollable.ensureVisible(plans, duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
                  }
                },
                icon: const Icon(Icons.keyboard_double_arrow_down),
                label: const Text('pages.paywall.feature_view.see_plans').tr(),
              ),
            ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      body: LoaderOverlay(
        overlayWidgetBuilder: (_) => Center(
          child: Column(
            key: UniqueKey(),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SpinKitFadingCube(color: Theme.of(context).colorScheme.secondary),
              const SizedBox(height: 30),
              FadingText(tr('pages.paywall.calling_store')),
            ],
          ),
        ),
        child: body,
      ),
    );
  }
}

/// Min. width of the paywall for its two-column layout.
const double _twoColumnMinWidth = 720;

/// Lays out the paywall's [intro] (header, benefits) and its [purchase] section (offerings, tips, footer): one column,
/// or two columns side by side on [wide] layouts, so the offerings are visible without scrolling.
class _PaywallLayout extends ConsumerWidget {
  const _PaywallLayout({required this.wide, required this.intro, required this.purchase, this.showLogo = true});

  final bool wide;

  /// Whether the intro column starts with the logo on wide layouts.
  final bool showLogo;

  final List<Widget> intro;

  final List<Widget> purchase;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!wide) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [...intro, ...purchase],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [if (showLogo) const _Logo(height: 140), ...intro],
          ),
        ),
        const Gap(16),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: purchase,
            ),
          ),
        ),
      ],
    );
  }
}

/// The (grayscale for non-supporters) Mobileraker logo heading the paywall on wide layouts.
class _Logo extends ConsumerWidget {
  const _Logo({required this.height});

  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SvgPicture.asset(
      height: height,
      'assets/vector/mr_logo.svg',
      colorMapper: GrayScaleColorMapper().unless(ref.watch(isSupporterProvider)),
    );
  }
}

class _PaywallPage extends ConsumerWidget {
  const _PaywallPage({super.key, required this.wide, this.perk, this.plansKey});

  final bool wide;

  final SupporterPerk? perk;

  /// Marks the plans, so the page can scroll to them.
  final GlobalKey? plansKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(paywallPageControllerProvider.selectAs((value) => value.makingPurchase), (previous, next) {
      if (next.value == true) {
        context.loaderOverlay.show();
      } else {
        context.loaderOverlay.hide();
      }
    });

    var showsOfferings = false;
    final content = ref
        .watch(paywallPageControllerProvider)
        .when(
          data: (data) {
            showsOfferings = true;
            return _PaywallOfferingsContainer(model: data, wide: wide, perk: perk, plansKey: plansKey);
          },
          error: (e, s) {
            if (e is PlatformException && e.code == '3') {
              return _ServicesUnavailableWidget();
            }
            return _FetchErrorWidget();
          },
          loading: () => Column(
            spacing: 20,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SpinKitPumpingHeart(color: Theme.of(context).colorScheme.primary, size: 66),
              FadingText('pages.paywall.loading.title'.tr()),
            ],
          ),
        );

    // On wide layouts the logo is part of the offerings' two-column layout, the other states show it above them.
    if (!wide || showsOfferings || perk != null) return content;
    return Column(mainAxisSize: MainAxisSize.min, children: [const _Logo(height: 210), content]);
  }
}

class _ServicesUnavailableWidget extends ConsumerWidget {
  const _ServicesUnavailableWidget({super.key});

  String _getStoreDisplayName() {
    return tr(Platform.isAndroid ? 'general.google_play' : 'general.ios_store');
  }

  String _getServicesName() {
    return tr(Platform.isAndroid ? 'general.google_play_services' : 'general.apple_services');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeData = Theme.of(context);
    final colorScheme = themeData.colorScheme;
    final textTheme = themeData.textTheme;
    final controller = ref.read(paywallPageControllerProvider.notifier);

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Title
          Text(
            'pages.paywall.services_unavailable.title',
            style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ).tr(args: [_getStoreDisplayName()]),
          const Gap(12),
          Text(
            'pages.paywall.services_unavailable.description',
            style: textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ).tr(args: [_getServicesName()]),
          Gap(32),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'pages.paywall.services_unavailable.solutions_title',
                  style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: colorScheme.onSurface),
                ).tr(),
                const SizedBox(height: 16),

                // Step 1
                _buildTroubleshootStep(
                  context,
                  1,
                  'pages.paywall.services_unavailable.install_services',
                  args: [_getServicesName()],
                ),

                // Step 2
                _buildTroubleshootStep(
                  context,
                  2,
                  'pages.paywall.services_unavailable.update_services',
                  args: [_getServicesName()],
                ),

                // Step 3
                _buildTroubleshootStep(context, 3, 'pages.paywall.services_unavailable.manual_signin'),
              ],
            ),
          ),
          Gap(32),
          ElevatedButton(
            onPressed: controller.userSignIn,
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            child: Text('pages.paywall.services_unavailable.signin_btn').tr(),
          ),
          Gap(12),
          OutlinedButton(
            onPressed: () => ref.invalidate(paywallPageControllerProvider),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            child: Text('pages.paywall.services_unavailable.retry_btn').tr(),
          ),
          Gap(12),
          TextButton.icon(
            onPressed: controller.openGithub,
            icon: const Icon(FontAwesome5Brands.github),
            label: Text('pages.paywall.services_unavailable.github_btn').tr(),
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildTroubleshootStep(BuildContext context, int stepNumber, String stepTextKey, {List<String>? args}) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(color: colorScheme.primary, shape: BoxShape.circle),
            child: Center(
              child: Text(
                stepNumber.toString(),
                style: textTheme.labelSmall?.copyWith(color: colorScheme.onPrimary, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 0),
              child: Text(
                stepTextKey,
                style: textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant, height: 1.4),
              ).tr(args: args),
            ),
          ),
        ],
      ),
    );
  }
}

class _FetchErrorWidget extends ConsumerWidget {
  const _FetchErrorWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeData = Theme.of(context);
    final colorScheme = themeData.colorScheme;
    final textTheme = themeData.textTheme;
    final controller = ref.read(paywallPageControllerProvider.notifier);

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.cloud_off, size: 55, color: colorScheme.error),
          Gap(24),
          Text(
            'pages.paywall.fetch_error.title',
            style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ).tr(),
          Gap(12),

          Text(
            'pages.paywall.fetch_error.description',
            style: textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ).tr(),
          Gap(32),
          if (ref.watch(isSupporterProvider))
            _SubscriptionManagementNotice(),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'pages.paywall.fetch_error.what_to_try',
                  style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: colorScheme.onSurface),
                ).tr(),
                const SizedBox(height: 12),

                _buildSuggestion(context, '📶', 'pages.paywall.fetch_error.check_connection'),

                _buildSuggestion(context, '🔄', 'pages.paywall.fetch_error.wait_retry'),

                _buildSuggestion(context, '⏰', 'pages.paywall.fetch_error.try_later'),
              ],
            ),
          ),
          const SizedBox(height: 32),
          ElevatedButton.icon(
            onPressed: () => ref.invalidate(paywallPageControllerProvider),
            icon: const Icon(Icons.refresh),
            label: Text('pages.paywall.fetch_error.try_again_btn').tr(),
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          ),
          Gap(12),
          OutlinedButton(
            onPressed: controller.userSignIn,
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            child: Text('pages.paywall.services_unavailable.signin_btn').tr(),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestion(BuildContext context, String emoji, String textKey) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        spacing: 12,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 16)),
          Expanded(
            child: Text(textKey, style: textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant)).tr(),
          ),
        ],
      ),
    );
  }
}

class _PaywallOfferingsContainer extends ConsumerWidget {
  const _PaywallOfferingsContainer({super.key, required this.model, required this.wide, this.perk, this.plansKey});

  final PaywallPageState model;

  final bool wide;

  final SupporterPerk? perk;

  final GlobalKey? plansKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(isSupporterProvider)
        ? _ManagementView(model: model, wide: wide)
        : _SubscriptionView(model: model, wide: wide, perk: perk, plansKey: plansKey);
  }
}

class _SubscriptionView extends ConsumerWidget {
  const _SubscriptionView({super.key, required this.model, required this.wide, this.perk, this.plansKey});

  final PaywallPageState model;

  final bool wide;

  final SupporterPerk? perk;

  final GlobalKey? plansKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final controller = ref.read(paywallPageControllerProvider.notifier);

    final perk = this.perk;
    return _PaywallLayout(
      wide: wide,
      showLogo: perk == null,
      intro: perk == null
          ? [_Header(), const SupporterBenefits(), Gap(16)]
          : [
              PaywallFeatureShowcase(perk: perk),
              Gap(16),
              PaywallOtherPerks(exclude: perk),
              _Header(compact: true),
              Gap(8),
            ],
      purchase: [
        Padding(
          key: plansKey,
          padding: const EdgeInsets.all(4.0),
          child: Text(
            'pages.paywall.subscribe_view.offering_title',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ).tr(),
        ),
        Gap(8),
        SupporterOfferings(
          packets: model.paywallOfferings,
          iapPromos: model.iapPromos,
          purchasePackage: controller.makePurchase,
        ),
        Gap(16),
        if (model.tipAvailable)
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                spacing: 8,
                children: <Widget>[
                  Expanded(child: Divider(thickness: 1)),
                  Text('pages.paywall.tipping.divider', style: textTheme.bodySmall).tr(),
                  Expanded(child: Divider(thickness: 1)),
                ],
              ),
              Gap(16),
              TippingCard(
                tipOffering: model.tipsOffering!,
                onTipSelected: controller.makePurchase,
                onMoreTipOptionsSelected: controller.onTippingPressed,
              ),
            ],
          ),
        _Footer(),
      ],
    );
  }
}

class _ManagementView extends ConsumerWidget {
  const _ManagementView({super.key, required this.model, required this.wide});

  final PaywallPageState model;

  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supOrigin = ref.watch(supportBoughtOnThisPlatformProvider);
    final hasSubAndLifetime = ref.watch(hasSubscriptionAndLifetimeProvider);

    var textTheme = Theme.of(context).textTheme;
    final controller = ref.read(paywallPageControllerProvider.notifier);
    return _PaywallLayout(
      wide: wide,
      intro: [
        _Header(),
        if (supOrigin == false) ...[const _SubscriptionManagementNotice(), Gap(8)],
        const SupporterBenefits(),
        if (hasSubAndLifetime) ...[Gap(8), const _SubLifetimeWarning()],
        Gap(16),
      ],
      purchase: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          child: Text(
            'pages.paywall.manage_view.offering_title',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ).tr(),
        ),
        Gap(8),
        SupporterOfferings(
          packets: model.paywallOfferings,
          iapPromos: model.iapPromos,
          purchasePackage: controller.makePurchase,
        ),
        Gap(16),
        if (model.tipAvailable)
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                spacing: 8,
                children: <Widget>[
                  Expanded(child: Divider(thickness: 1)),
                  Text('pages.paywall.tipping.divider', style: textTheme.bodySmall).tr(),
                  Expanded(child: Divider(thickness: 1)),
                ],
              ),
              Gap(16),
              TippingCard(
                tipOffering: model.tipsOffering!,
                onTipSelected: controller.makePurchase,
                onMoreTipOptionsSelected: controller.onTippingPressed,
              ),
            ],
          ),
        _Footer(),
      ],
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({super.key, this.compact = false});

  /// Only the rating and the stats, without title and subtitle.
  final bool compact;

  Widget _buildStatItem({
    required BuildContext context,
    required IconData icon,
    required String translationKey,
    List<String>? args,
    double iconSize = 15,
  }) {
    final themeData = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: iconSize, color: themeData.textTheme.bodySmall?.color),
        const Gap(4),
        Text(translationKey, style: themeData.textTheme.bodySmall).tr(args: args),
      ],
    );
  }

  Widget _buildHeader({required BuildContext context, required String titleKey, required String subtitleKey}) {
    final themeData = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(titleKey, style: themeData.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)).tr(),
          const Gap(4),
          Text(subtitleKey, style: themeData.textTheme.bodySmall).tr(),
        ],
      ),
    );
  }

  Widget _buildRatingBadge(BuildContext context) {
    final themeData = Theme.of(context);
    final name = storeName();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20.0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star, color: Colors.yellow[700], size: 20),
          const SizedBox(width: 6),
          Text(
            'pages.paywall.header.rating',
            style: themeData.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
          ).tr(args: ['4.8/5', name]),
        ],
      ),
    );
  }

  Widget _buildStatsRow(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildStatItem(
            context: context,
            icon: FontAwesome5Brands.github_alt,
            translationKey: 'pages.paywall.header.open_core',
          ),
          _buildStatItem(
            context: context,
            icon: Icons.group_outlined,
            translationKey: 'pages.paywall.header.amnt_users',
            args: ['20k+'],
          ),
          _buildStatItem(
            context: context,
            icon: MaterialCommunityIcons.console_line,
            translationKey: 'pages.paywall.header.active_dev',
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSup = ref.watch(isSupporterProvider);
    final key = isSup ? 'manage_view' : 'subscribe_view';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (!compact)
          _buildHeader(
            context: context,
            titleKey: 'pages.paywall.$key.title',
            subtitleKey: 'pages.paywall.$key.subtitle',
          ),
        _buildRatingBadge(context),
        _buildStatsRow(context),
      ],
    );
  }
}

class _Footer extends ConsumerWidget {
  const _Footer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(paywallPageControllerProvider.notifier);
    final isSupporter = ref.watch(isSupporterProvider);
    final canCancel =
        (ref.watch(customerInfoProvider.selectAs((data) => data.managementURL != null)).value == true);

    return Theme(
      data: Theme.of(context).copyWith(
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(textStyle: Theme.of(context).textTheme.bodySmall, iconSize: 10),
        ),
      ),
      child: OverflowBar(
        alignment: MainAxisAlignment.spaceEvenly,
        overflowAlignment: OverflowBarAlignment.center,
        children: [
          TextButton(
            onPressed: controller.userSignIn,
            onLongPress: controller.copyRCatIdToClipboard,
            child: Text('pages.paywall.restore_sign_in').tr(),
          ),
          TextButton(
            onPressed: controller.openTermsOfUse,
            child: Text('pages.paywall.terms_of_use').tr(),
          ),
          TextButton(
            onPressed: controller.openPrivacyPolicy,
            child: Text('pages.paywall.privacy_policy').tr(),
          ),
          if (isSupporter)
            TextButton(
              onPressed: controller.openDevContact,
              child: const Text('pages.paywall.contact_dialog.title').tr(),
            ),
          if (canCancel)
            TextButton(onPressed: controller.openManagement, child: Text('pages.paywall.manage_view.cancel_btn').tr()),
        ],
      ),
    );
  }
}

/// Card to show to let the user know that the supporter status was bought on a differnt platform
class _SubscriptionManagementNotice extends StatelessWidget {
  const _SubscriptionManagementNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final isDarkMode = themeData.brightness == Brightness.dark;

    return Card(
      elevation: 0,
      color: isDarkMode
          ? themeData.colorScheme.errorContainer.withValues(alpha: 0.4)
          : themeData.colorScheme.errorContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: themeData.colorScheme.error, width: 0.5),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: DefaultTextStyle(
          style: themeData.textTheme.bodySmall!,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(Icons.storefront_outlined, size: 20, color: themeData.colorScheme.error),
                  const Gap(4),
                  Text(
                    'pages.paywall.sup_origin_warning.title',
                    style: themeData.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ).tr(),
                ],
              ),
              const Gap(8),
              Text('pages.paywall.sup_origin_warning.subtitle').tr(),
              const Gap(16),
            ],
          ),
        ),
      ),
    );
  }
}

/// Card to show when the user has a subscription + lifetime supporter status to warn them
class _SubLifetimeWarning extends StatelessWidget {
  const _SubLifetimeWarning({super.key});

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);

    return Card(
      elevation: 0,
      color: themeData.colorScheme.errorContainer.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: themeData.colorScheme.error, width: 0.5),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: DefaultTextStyle(
          style: themeData.textTheme.bodySmall!,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(Icons.volunteer_activism_outlined, size: 20, color: themeData.colorScheme.error),
                  const Gap(4),
                  Text(
                    'pages.paywall.sup_lifetime_warning.title',
                    style: themeData.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ).tr(),
                ],
              ),
              const Gap(8),
              Text('pages.paywall.sup_lifetime_warning.subtitle').tr(),
              const Gap(16),
            ],
          ),
        ),
      ),
    );
  }
}

