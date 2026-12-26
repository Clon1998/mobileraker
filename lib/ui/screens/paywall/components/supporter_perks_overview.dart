/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/util/extensions/go_router_extension.dart';
import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/service/firebase/remote_config.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/ui/components/nav/nav_rail_view.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../service/ui/bottom_sheet_service_impl.dart';
import '../paywall_page_controller.dart';

/// Perks added in the coming release. Before the first visit of the Supporter view (nothing stored under
/// [UtilityKeys.seenSupporterPerks]), only these count as new. Update it with each release.
const supporterPerksNewInThisVersion = [SupporterPerk.mmu];

/// What [UtilityKeys.seenSupporterPerks] stands for before the first visit. One instance, as it is a provider argument.
final List<String> _seenBeforeFirstVisit = [
  for (final perk in SupporterPerk.values)
    if (!supporterPerksNewInThisVersion.contains(perk)) perk.id,
];

/// Perks the Supporter view hasn't shown yet, without those everyone has. Call at the top of `build`, it watches the
/// setting and the remote config.
List<SupporterPerk> unseenSupporterPerks(WidgetRef ref) {
  final hidden = unlockedForEveryone(ref);
  final seen = ref.watch(stringListSettingProvider(UtilityKeys.seenSupporterPerks, _seenBeforeFirstVisit));
  return [
    for (final perk in SupporterPerk.values)
      if (!hidden.contains(perk) && !seen.contains(perk.id)) perk,
  ];
}

/// Stores every perk as seen, so they are no longer new on the next visit.
Future<void> markSupporterPerksSeen(WidgetRef ref) => ref.read(settingServiceProvider).writeList(
  UtilityKeys.seenSupporterPerks,
  [for (final p in SupporterPerk.values) p.id],
);

/// The perk groups of the Supporter view, by translation key under `pages.paywall.perk_groups`.
const _groups = <(String, List<SupporterPerk>)>[
  ('monitoring', [SupporterPerk.notification, SupporterPerk.webrtc, SupporterPerk.graph]),
  (
    'printing',
    [
      SupporterPerk.gcodePreview,
      SupporterPerk.fullFileManagement,
      SupporterPerk.jobQueue,
      SupporterPerk.spoolman,
      SupporterPerk.mmu,
      SupporterPerk.updateManager,
    ],
  ),
  ('printers', [SupporterPerk.unlimitedPrinters, SupporterPerk.printerGroups, SupporterPerk.fleetPrint]),
  ('look', [SupporterPerk.customDashboard, SupporterPerk.theme, SupporterPerk.themeEditor, SupporterPerk.printerTheme]),
  ('extras', [SupporterPerk.adFree, SupporterPerk.contact]),
];

/// Perks that are only perks while the remote config locks them for everyone else (printer limit, ads, Spoolman,
/// temperature history). Call at the top of `build`, it watches the remote config.
Set<SupporterPerk> unlockedForEveryone(WidgetRef ref) {
  final maxNonSupporterMachines = ref.watch(remoteConfigIntProvider('non_suporters_max_printers'));
  final hasAds =
      ref.watch(remoteConfigBoolProvider('use_admobs')) ||
      ref.watch(remoteConfigStringProvider('ad_provider')) == 'coddy';
  final spoolmanPay = ref.watch(remoteConfigBoolProvider('spoolman_page_pay'));
  final graphPay = ref.watch(remoteConfigBoolProvider('graph_page_pay'));
  return {
    if (maxNonSupporterMachines < 0) SupporterPerk.unlimitedPrinters,
    if (!hasAds) SupporterPerk.adFree,
    if (!spoolmanPay) SupporterPerk.spoolman,
    if (!graphPay) SupporterPerk.graph,
  };
}

/// The perks a Supporter has, grouped, each opening its feature. Starts with the [newPerks].
class SupporterPerksOverview extends ConsumerWidget {
  const SupporterPerksOverview({super.key, this.newPerks = const []});

  /// Perks shown under "New", see [unseenSupporterPerks].
  final List<SupporterPerk> newPerks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = unlockedForEveryone(ref);
    final textTheme = Theme.of(context).textTheme;
    final fresh = newPerks;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (fresh.isNotEmpty) ...[
          _SectionTitle(text: 'pages.paywall.perk_groups.new'.tr(), style: textTheme.titleMedium),
          _rows([for (final perk in fresh) _NewPerkTile(perk: perk)], fresh.length == 1 ? 1 : 2),
          const Gap(16),
        ],
        for (final (key, perks) in _groups)
          if (perks.where((p) => !hidden.contains(p)).toList() case final visible when visible.isNotEmpty) ...[
            _SectionTitle(text: 'pages.paywall.perk_groups.$key'.tr()),
            _rows([for (final perk in visible) _PerkTile(perk: perk)], 2),
            const Gap(12),
          ],
      ],
    );
  }

  /// [children] in rows of [perRow], each row as tall as its tallest tile.
  Widget _rows(List<Widget> children, int perRow) {
    return Column(
      spacing: 8,
      children: [
        for (var i = 0; i < children.length; i += perRow)
          IntrinsicHeight(
            child: Row(
              spacing: 8,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = i; j < i + perRow; j++)
                  Expanded(child: j < children.length ? children[j] : const SizedBox()),
              ],
            ),
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.text, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Text(text, style: style ?? themeData.textTheme.titleSmall?.copyWith(color: themeData.colorScheme.primary)),
    );
  }
}

class _PerkAvatar extends StatelessWidget {
  const _PerkAvatar({required this.perk, this.radius = 18});

  final SupporterPerk perk;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: perk.color,
      foregroundColor: Colors.white,
      child: Icon(perk.icon, size: radius),
    );
  }
}

class _PerkTile extends ConsumerWidget {
  const _PerkTile({required this.perk});

  final SupporterPerk perk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onTap = _openAction(context, ref, perk);
    return Card.filled(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _PerkAvatar(perk: perk),
                  const Spacer(),
                  Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ],
              ),
              const Gap(8),
              Text('${perk.translationPrefix}.title', style: Theme.of(context).textTheme.titleSmall).tr(),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewPerkTile extends ConsumerWidget {
  const _NewPerkTile({required this.perk});

  final SupporterPerk perk;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeData = Theme.of(context);
    final scheme = themeData.colorScheme;
    return Card.filled(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _openAction(context, ref, perk),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PerkAvatar(perk: perk, radius: 22),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text('${perk.translationPrefix}.title', style: themeData.textTheme.titleSmall).tr(),
                        ),
                        const Gap(8),
                        Badge(
                          label: const Text('pages.paywall.perk_groups.new_badge').tr(),
                          backgroundColor: scheme.tertiary,
                          textColor: scheme.onTertiary,
                        ),
                      ],
                    ),
                    const Gap(4),
                    Text(
                      '${perk.translationPrefix}.subtitle',
                      style: themeData.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ).tr(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the sheet of [perk]: what it does, its preview screenshot and where to find it. Its button opens the
/// feature, or the closest place to it.
VoidCallback _openAction(BuildContext context, WidgetRef ref, SupporterPerk perk) {
  final open = _destination(context, ref, perk);
  return () async {
    final result = await ref
        .read(bottomSheetServiceProvider)
        .show(
          BottomSheetConfig(
            type: SheetType.supporterPerk,
            data: (perk: perk, openLabel: open == null ? null : 'pages.paywall.perk_sheet.open'.tr()),
          ),
        );
    if (result.confirmed && context.mounted) open?.call();
  };
}

/// The feature of [perk], or the page it is part of. Null for none (ad-free).
VoidCallback? _destination(BuildContext context, WidgetRef ref, SupporterPerk perk) {
  // A detour: the page shows a back button that returns to the perks. The paywall on the root navigator can't push
  // pages of the shell, there the page replaces the stack.
  void push(String location) {
    final uri = Uri.parse(location);
    GoRouter.of(context).pushOrGo(
      uri.replace(queryParameters: {...uri.queryParameters, RailScaffold.backButtonParam: 'true'}).toString(),
    );
  }

  return switch (perk) {
    SupporterPerk.spoolman => () => push('/spoolman'),
    SupporterPerk.fullFileManagement ||
    SupporterPerk.jobQueue ||
    SupporterPerk.gcodePreview ||
    SupporterPerk.fleetPrint => () => push('/files/gcodes'),
    SupporterPerk.updateManager => () => push('/updates'),
    SupporterPerk.printerGroups => () => push('/printer-groups'),
    SupporterPerk.themeEditor => () => push('/setting/appearance/themes'),
    SupporterPerk.theme || SupporterPerk.printerTheme => () => push('/setting/appearance'),
    SupporterPerk.unlimitedPrinters => () => push('/printer/add'),
    SupporterPerk.notification => () => push('/setting/notification'),
    SupporterPerk.customDashboard || SupporterPerk.webrtc || SupporterPerk.mmu => () => push('/'),
    SupporterPerk.graph => () {
      final uuid = ref.read(selectedMachineProvider).value?.uuid;
      push(uuid == null ? '/' : Uri(path: '/graph', queryParameters: {'machineUUID': uuid}).toString());
    },
    SupporterPerk.contact => ref.read(paywallPageControllerProvider.notifier).openDevContact,
    SupporterPerk.adFree => null,
  };
}
