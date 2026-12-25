/*
 * Copyright (c) 2025-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/machine_service.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/util/extensions/async_ext.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/ui/screens/setting/setting_controller.dart';

/// Whether the warning below is shown. Watches, so call it during build.
bool companionMissing(WidgetRef ref) =>
    ref.watch(machinesWithoutCompanionProvider.selectAs((machines) => machines.isNotEmpty)).value == true;

class CompanionMissingWarning extends ConsumerWidget {
  const CompanionMissingWarning({super.key, this.margin = EdgeInsets.zero, this.machineUuid});

  final EdgeInsets margin;

  /// Limits the warning to this printer, e.g. on its own notification settings page.
  final String? machineUuid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Joined to a String, so the select compares by value.
    final names = ref
        .watch(
          machinesWithoutCompanionProvider.selectAs(
            (m) => m.where((e) => machineUuid == null || e.uuid == machineUuid).map((e) => e.name).join(', '),
          ),
        )
        .value;
    return NoticeCard(
      severity: NoticeSeverity.error,
      show: names?.isNotEmpty == true,
      margin: margin,
      onTap: ref.read(settingPageControllerProvider.notifier).openCompanion,
      icon: const Icon(Entypo.uninstall),
      title: const Text('pages.setting.notification.missing_companion_title').tr(),
      body: machineUuid == null
          ? Text('pages.setting.notification.missing_companion_body').tr(args: [names ?? ''])
          : const Text('pages.setting.notification.printer.missing_companion_body').tr(),
      actionLabel: const Text('pages.setting.notification.companion_setup').tr(),
    );
  }
}
