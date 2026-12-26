/*
 * Copyright (c) 2025-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/service/firebase/remote_config.dart';
import 'package:common/service/perk_preview_service.dart';
import 'package:common/ui/components/responsive_limit.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/ui/screens/paywall/components/perk_preview_image.dart';

class SupporterBenefitsPage extends StatelessWidget {
  const SupporterBenefitsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: Center(child: ResponsiveLimit(child: _Content()))),
    );
  }
}

class _Content extends ConsumerWidget {
  const _Content({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeData = Theme.of(context);

    var maxNonSupporterMachines = ref.watch(remoteConfigIntProvider('non_suporters_max_printers'));
    final hasAds =
        ref.watch(remoteConfigBoolProvider('use_admobs')) ||
        ref.watch(remoteConfigStringProvider('ad_provider')) == 'coddy';
    // Spoolman and the temperature chart are only locked while these remote switches are on.
    final spoolmanPay = ref.watch(remoteConfigBoolProvider('spoolman_page_pay'));
    final graphPay = ref.watch(remoteConfigBoolProvider('graph_page_pay'));

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(8),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'pages.paywall.benefits.title',
                      style: themeData.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ).tr(),
                  ),
                  IconButton(
                    onPressed: context.pop,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                'pages.paywall.benefits.subtitle',
                style: themeData.textTheme.titleMedium?.copyWith(
                  color: themeData.colorScheme.tertiary,
                ),
              ).tr(),
              for (final perk in SupporterPerk.values)
                if (switch (perk) {
                  SupporterPerk.unlimitedPrinters => maxNonSupporterMachines >= 0,
                  SupporterPerk.adFree => hasAds,
                  SupporterPerk.spoolman => spoolmanPay,
                  SupporterPerk.graph => graphPay,
                  _ => true,
                })
                  _Tile(perk: perk),
            ],
          ),
        ),
        Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          child: FilledButton(
            onPressed: context.pop,
            style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
            child: Text('pages.paywall.benefits.become_supporter').tr(),
          ),
        ),
      ],
    );
  }
}

class _Tile extends ConsumerWidget {
  const _Tile({required this.perk});

  final SupporterPerk perk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preview = ref.watch(perkPreviewsProvider.select((d) => d.value?[perk.previewKey]));
    final themeData = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        childrenPadding: const EdgeInsets.only(left: 72, right: 8, bottom: 8),
        collapsedShape: RoundedRectangleBorder(
          side: BorderSide(color: themeData.disabledColor, width: 1),
          borderRadius: BorderRadius.circular(8),
        ),
        shape: RoundedRectangleBorder(
          side: BorderSide(color: perk.color, width: 1),
          borderRadius: BorderRadius.circular(8),
        ),
        leading: DecoratedBox(
          decoration: BoxDecoration(
            color: perk.color,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.all(9.0),
            child: Icon(perk.icon, size: 30, color: Colors.white),
          ),
        ),
        title: Text('${perk.translationPrefix}.title').tr(),
        subtitle: Text('${perk.translationPrefix}.subtitle').tr(),
        children: [
          Divider(
            thickness: 1,
            height: 1,
          ),
          Gap(4),
          Text('${perk.translationPrefix}.detail').tr(),
          if (preview != null)
            Padding(padding: const EdgeInsets.only(top: 8), child: PerkPreviewImage(preview: preview)),
        ],
      ),
    );
  }
}
