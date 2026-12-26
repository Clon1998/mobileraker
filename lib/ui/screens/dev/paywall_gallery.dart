/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/service/perk_preview_service.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../routing/app_router.dart';

/// Dev only: opens the paywall as a non-Supporter, once without a feature and once for each locked feature, and the
/// list of all perks. Debug builds always count as Supporter, see `paywallDebugAsNonSupporterParam`.
class PaywallGallery extends ConsumerWidget {
  const PaywallGallery({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void open(SupporterPerk? perk) => context.pushNamed(
      AppRoute.supportDev.name,
      queryParameters: {...?perk?.paywallQuery, paywallDebugAsNonSupporterParam: 'true'},
    );

    return ExpansionTile(
      title: const Text('Paywall variants'),
      subtitle: const Text('Opens the paywall as a non-Supporter'),
      initiallyExpanded: true,
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(Icons.refresh),
              label: const Text('Reload images'),
              // The manifest may be cached for an hour; this fetches it and the images again.
              onPressed: () async {
                await ref.read(perkPreviewCacheManagerProvider).emptyCache();
                ref.invalidate(perkPreviewsProvider);
              },
            ),
            ActionChip(label: const Text('No feature'), onPressed: () => open(null)),
            ActionChip(
              avatar: const Icon(Icons.list),
              label: const Text('All perks'),
              onPressed: () => context.pushNamed(AppRoute.supportDev_benefits.name),
            ),
            for (final perk in SupporterPerk.values)
              if (perk != SupporterPerk.contact)
                ActionChip(
                  avatar: Icon(perk.icon, color: perk.color),
                  label: Text(perk.id),
                  onPressed: () => open(perk),
                ),
          ],
        ),
      ],
    );
  }
}
