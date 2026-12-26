/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/payment_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../routing/app_router.dart';
import '../../paywall/components/supporter_perks_overview.dart';
import '../../paywall/components/supporter_status_card.dart';

/// First row of the settings hub: the Supporter status, or an invitation to become one. Opens the paywall.
class SupporterSettingsTile extends ConsumerWidget {
  const SupporterSettingsTile({super.key, this.margin = EdgeInsets.zero});

  final EdgeInsets margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSupporter = ref.watch(isSupporterProvider);
    final status = ref.watch(supporterStatusProvider);
    final unseen = unseenSupporterPerks(ref);
    final scheme = Theme.of(context).colorScheme;

    final String title;
    final String subtitle;
    if (isSupporter) {
      title = 'pages.paywall.status.plan.${status?.plan.name ?? 'unknown'}'.tr();
      final lines = supporterStatusLines(context, status);
      // The end or renewal says more than the start date here.
      final state = lines.isEmpty ? 'pages.setting.supporter.active'.tr() : lines.last;
      subtitle = unseen.isEmpty ? state : '$state · ${plural('pages.paywall.status.new_perks', unseen.length)}';
    } else {
      title = 'pages.setting.supporter.become'.tr();
      subtitle = 'pages.setting.supporter.become_subtitle'.tr();
    }

    return Card.filled(
      margin: margin,
      color: scheme.primaryContainer,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        textColor: scheme.onPrimaryContainer,
        iconColor: scheme.onPrimaryContainer,
        leading: CircleAvatar(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          child: const Icon(Icons.volunteer_activism_outlined),
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.pushNamed(AppRoute.supportDev.name),
      ),
    );
  }
}
