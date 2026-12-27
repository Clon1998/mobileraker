/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/moonraker_db/settings/macro_group.dart';
import 'package:common/service/machine_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../components/printer_edit_empty_state.dart';
import '../components/printer_edit_item_list.dart';
import '../printer_edit_section.dart';
import 'printer_settings_section_form.dart';

/// The macro groups shown as tabs on the macro card: one row per group, each edited on its own page.
class MacroGroupsSection extends StatelessWidget {
  const MacroGroupsSection({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context) {
    return PrinterSettingsSectionForm<List<String>?>(
      machineUUID: machineUUID,
      section: PrinterEditSection.macros,
      valueOf: (_) => null,
      apply: (latest, order) => latest.copyWith(macroGroups: applyItemOrder(latest.macroGroups, order, (g) => g.uuid)),
      fieldBuilder: (context, _) => _GroupList(machineUUID: machineUUID),
    );
  }
}

class _GroupList extends HookConsumerWidget {
  const _GroupList({required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(machineSettingsProvider(machineUUID).select((s) => s.value?.macroGroups));
    final last = useRef<List<MacroGroup>>(const []);
    if (live != null) last.value = live;
    final machineName = ref.watch(machineProvider(machineUUID).select((m) => m.value?.name)) ?? '';

    return PrinterEditItemList(
      name: printerEditValueField,
      note: tr('pages.printer_edit.macros.list_note'),
      // Groups only exist once the printer has macros: there is nothing to add yet.
      empty: PrinterEditEmptyState(
        section: PrinterEditSection.macros,
        title: tr('pages.printer_edit.macros.empty_title', args: [machineName]),
        body: tr('pages.printer_edit.macros.empty_body'),
      ),
      addLabel: tr('pages.printer_edit.macros.add_group'),
      rows: [for (final group in last.value) macroGroupRow(group)],
      onAdd: () => openPrinterEditItem(context, machineUUID, PrinterEditSection.macros, newPrinterEditItem),
      onOpen: (id) => openPrinterEditItem(context, machineUUID, PrinterEditSection.macros, id),
    );
  }
}

/// A group's row: how many macros, how many hidden, and whether some are gone from the printer.
PrinterEditItemRow macroGroupRow(MacroGroup group) {
  final gone = group.macros.where((m) => m.forRemoval != null).length;
  final hidden = group.macros.where((m) => m.forRemoval == null && !m.visible).length;
  return PrinterEditItemRow(
    id: group.uuid,
    title: group.name.isEmpty ? tr('pages.printer_edit.macros.new_macro_grp') : group.name,
    subtitle: [
      plural('pages.printer_edit.macros.count', group.macros.length - gone),
      if (hidden > 0) plural('pages.printer_edit.macros.hidden_count', hidden),
    ].join(' · '),
    problem: gone > 0 ? plural('pages.printer_edit.macros.gone_count', gone) : null,
  );
}
