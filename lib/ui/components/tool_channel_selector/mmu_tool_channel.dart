/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/ui/components/async_guard.dart';
import 'package:common/util/extensions/async_ext.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/ui/components/tool_channel_selector/active_tool_channel.dart';
import 'package:mobileraker/ui/components/tool_channel_selector/skeleton_tool_channel.dart';
import 'package:mobileraker_pro/mmu/service/mmu_providers.dart';
import 'package:mobileraker_pro/mmu/ui/mmu_sheets.dart';
import 'package:mobileraker_pro/mmu/ui/mmu_texts.dart';

/// The Extruder card's toolhead row on a printer whose single extruder is fed by an MMU: the active MMU tool, its gate
/// and filament. A tap opens the MMU tool picker; without a supporter subscription it opens the supporter dialog.
class MmuToolChannel extends ConsumerWidget {
  const MmuToolChannel({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncGuard(
      toGuard: mmuSystemProvider(machineUUID).selectAs((s) => s != null),
      childOnData: _MmuToolChannel(machineUUID: machineUUID),
      childOnLoading: SkeletonToolChannel(),
    );
  }
}

class _MmuToolChannel extends ConsumerWidget {
  const _MmuToolChannel({required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(mmuSystemProvider(machineUUID).selectLoaded(mmuToolSummary));
    final canPick = ref.watch(mmuSystemProvider(machineUUID).selectLoaded((s) => s.enabled && !s.isBusy));
    final supporter = ref.watch(canUseProFeaturesProvider(machineUUID));
    // Keeps the controller alive for the tool change picked in the sheet.
    ref.watch(mmuControllerProvider(machineUUID));

    void onTap() {
      if (!supporter) {
        ref
            .read(dialogServiceProvider)
            .show(
              DialogRequest(
                type: CommonDialogs.supporterOnlyFeature, data: SupporterPerk.mmu,
                body: tr('components.supporter_only_feature.mmu'),
              ),
            );
        return;
      }
      MmuSheets(ref, machineUUID).selectTool(context);
    }

    return ActiveToolChannel(
      label: tr('components.tool_channel_selector.active_mmu_tool'),
      prefix: summary.prefix,
      name: summary.title,
      subtitle: summary.detail,
      color: summary.color,
      isChannel: true,
      onTap: canPick || !supporter ? onTap : null,
    );
  }
}
