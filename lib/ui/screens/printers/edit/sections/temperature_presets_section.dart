/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/moonraker_db/settings/temperature_preset.dart';
import 'package:common/service/machine_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../components/printer_edit_empty_state.dart';
import '../components/printer_edit_item_list.dart';
import '../printer_edit_section.dart';
import 'printer_settings_section_form.dart';

/// The temperature presets of the temperature card: one row per preset, each edited on its own page.
class TemperaturePresetsSection extends StatelessWidget {
  const TemperaturePresetsSection({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context) {
    return PrinterSettingsSectionForm<List<String>?>(
      machineUUID: machineUUID,
      section: PrinterEditSection.presets,
      valueOf: (_) => null,
      apply: (latest, order) =>
          latest.copyWith(temperaturePresets: applyItemOrder(latest.temperaturePresets, order, (p) => p.uuid)),
      fieldBuilder: (context, _) => _PresetList(machineUUID: machineUUID),
    );
  }
}

class _PresetList extends HookConsumerWidget {
  const _PresetList({required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // What is stored now, so a preset saved on its page shows up here. Offline, the last known list stays.
    final live = ref.watch(machineSettingsProvider(machineUUID).select((s) => s.value?.temperaturePresets));
    final last = useRef<List<TemperaturePreset>>(const []);
    if (live != null) last.value = live;

    void addPreset() => openPrinterEditItem(context, machineUUID, PrinterEditSection.presets, newPrinterEditItem);

    return PrinterEditItemList(
      name: printerEditValueField,
      note: tr('pages.printer_edit.presets.list_note'),
      addLabel: tr('pages.printer_edit.presets.add'),
      rows: [for (final preset in last.value) presetRow(preset)],
      onAdd: addPreset,
      empty: PrinterEditEmptyState(
        section: PrinterEditSection.presets,
        title: tr('pages.printer_edit.presets.empty_title'),
        body: tr('pages.printer_edit.presets.empty_body'),
        actionLabel: tr('pages.printer_edit.presets.add'),
        onAction: addPreset,
      ),
      onOpen: (id) => openPrinterEditItem(context, machineUUID, PrinterEditSection.presets, id),
    );
  }
}

/// A preset's row: its name, temperatures and whether it runs G-code.
PrinterEditItemRow presetRow(TemperaturePreset preset) => PrinterEditItemRow(
  id: preset.uuid,
  title: preset.name.isEmpty ? tr('pages.printer_edit.presets.new_preset') : preset.name,
  subtitle: [
    '${preset.extruderTemp} °C / ${preset.bedTemp} °C',
    if (preset.customGCode?.isNotEmpty == true) 'G-code',
  ].join(' · '),
);
