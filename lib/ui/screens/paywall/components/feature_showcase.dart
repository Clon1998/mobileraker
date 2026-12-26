/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/service/firebase/remote_config.dart';
import 'package:common/service/perk_preview_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/routing/app_router.dart';

import 'perk_preview_image.dart';

/// Heads the paywall when a locked feature opened it: what the user wanted, what it does, and how it looks.
class PaywallFeatureShowcase extends ConsumerWidget {
  const PaywallFeatureShowcase({super.key, required this.perk});

  static const _imageHeight = 260.0;

  final SupporterPerk perk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preview = ref.watch(perkPreviewsProvider.select((d) => d.value?[perk.previewKey]));
    // Holds the image's place while the manifest loads, so the plans below don't jump down once it is there.
    final loading = ref.watch(perkPreviewsProvider.select((d) => d.isLoading));
    final themeData = Theme.of(context);
    final textTheme = themeData.textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _PerkIcon(perk: perk, size: 26),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'pages.paywall.feature_view.eyebrow',
                      style: textTheme.labelMedium?.copyWith(color: themeData.colorScheme.primary),
                    ).tr(),
                    Text(
                      'pages.paywall.feature_view.title',
                      style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                    ).tr(args: [tr('${perk.translationPrefix}.title')]),
                  ],
                ),
              ),
            ],
          ),
          const Gap(12),
          Text(
            '${perk.translationPrefix}.detail',
            style: textTheme.bodyMedium?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
          ).tr(),
          if (preview != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: PerkPreviewImage.peek(preview: preview, maxHeight: _imageHeight),
            )
          else if (loading)
            const SizedBox(height: 16 + _imageHeight),
        ],
      ),
    );
  }
}

/// The other perks the user gets with the same purchase, as chips, and a link to the full list.
class PaywallOtherPerks extends ConsumerWidget {
  const PaywallOtherPerks({super.key, required this.exclude});

  final SupporterPerk exclude;

  static const _highlights = [
    SupporterPerk.customDashboard,
    SupporterPerk.unlimitedPrinters,
    SupporterPerk.notification,
    SupporterPerk.spoolman,
    SupporterPerk.webrtc,
    SupporterPerk.theme,
    SupporterPerk.fleetPrint,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final maxNonSupporterMachines = ref.watch(remoteConfigIntProvider('non_suporters_max_printers'));
    final spoolmanPay = ref.watch(remoteConfigBoolProvider('spoolman_page_pay'));
    final themeData = Theme.of(context);
    // Same rules as the list of all perks: only what is actually locked for non-Supporters.
    final perks = _highlights
        .where(
          (p) =>
              p != exclude &&
              switch (p) {
                SupporterPerk.unlimitedPrinters => maxNonSupporterMachines >= 0,
                SupporterPerk.spoolman => spoolmanPay,
                _ => true,
              },
        )
        .take(4);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'pages.paywall.feature_view.also_included',
            style: themeData.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
          ).tr(),
          const Gap(8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final perk in perks)
                Chip(
                  avatar: Icon(perk.icon, color: perk.color),
                  label: Text('${perk.translationPrefix}.title').tr(),
                ),
              ActionChip(
                avatar: const Icon(Icons.keyboard_arrow_right),
                label: const Text('pages.paywall.feature_view.see_all').tr(),
                onPressed: () => context.pushNamed(AppRoute.supportDev_benefits.name),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The perk's icon on its color, in the theme's card shape.
class _PerkIcon extends StatelessWidget {
  const _PerkIcon({required this.perk, required this.size});

  final SupporterPerk perk;

  final double size;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: perk.color,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Icon(perk.icon, size: size, color: Colors.white),
      ),
    );
  }
}
