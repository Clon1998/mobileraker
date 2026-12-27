/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:collection/collection.dart';
import 'package:common/data/model/moonraker_db/settings/temperature_preset.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/moonraker/printer_service.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../components/printer_edit_delete_button.dart';
import '../components/printer_edit_fields.dart';
import '../printer_edit_section.dart';
import 'printer_settings_section_form.dart';

/// One temperature preset: name, temperatures and optional G-code. [presetId] null adds a new one.
class TemperaturePresetPage extends HookConsumerWidget {
  const TemperaturePresetPage({super.key, required this.machineUUID, this.presetId});

  final String machineUUID;
  final String? presetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fresh = useMemoized(() => TemperaturePreset(name: ''));
    final storedName = ref.watch(
      machineSettingsProvider(
        machineUUID,
      ).select((s) => s.value?.temperaturePresets.firstWhereOrNull((p) => p.uuid == presetId)?.name),
    );

    return PrinterSettingsSectionForm<TemperaturePreset?>(
      machineUUID: machineUUID,
      section: PrinterEditSection.presets,
      title: presetId == null ? tr('pages.printer_edit.presets.new_preset') : storedName,
      valueOf: (s) => presetId == null ? fresh : s.temperaturePresets.firstWhereOrNull((p) => p.uuid == presetId),
      apply: (latest, preset) => preset == null
          ? latest
          : latest.copyWith(temperaturePresets: upsertPreset(latest.temperaturePresets, preset)),
      fieldBuilder: (context, initial) => initial == null
          ? NoticeCard(
              icon: const Icon(Icons.search_off),
              title: const Text('pages.printer_edit.presets.gone').tr(),
              body: const Text('pages.printer_edit.item_gone_body').tr(),
            )
          : FormBuilderField<TemperaturePreset?>(
              name: printerEditValueField,
              initialValue: initial,
              builder: (field) => _PresetFields(machineUUID: machineUUID, field: field, isNew: presetId == null),
            ),
    );
  }
}

/// [presets] with [preset] in place of the stored one, or added at the end.
List<TemperaturePreset> upsertPreset(List<TemperaturePreset> presets, TemperaturePreset preset) {
  final index = presets.indexWhere((p) => p.uuid == preset.uuid);
  if (index < 0) return [...presets, preset];
  return [...presets]..[index] = preset;
}

class _PresetFields extends ConsumerWidget {
  const _PresetFields({required this.machineUUID, required this.field, required this.isNew});

  final String machineUUID;
  final FormFieldState<TemperaturePreset?> field;
  final bool isNew;

  TemperaturePreset get preset => field.value!;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (nozzleLimits, bedLimits) = ref.watch(
      printerProvider(machineUUID).select(
        (d) => (
          d.value?.configFile.primaryExtruder?.let((d) => (d.minTemp, d.maxTemp)) ?? (0.0, 500.0),
          d.value?.configFile.configHeaterBed?.let((d) => (d.minTemp, d.maxTemp)) ?? (0.0, 120.0),
        ),
      ),
    );
    final block = watchPrinterSaveBlock(ref, machineUUID, PrinterEditSection.presets, '');

    FormFieldValidator<String> tempValidator((num, num) limits) => FormBuilderValidators.compose([
      FormBuilderValidators.required(),
      FormBuilderValidators.integer(),
      FormBuilderValidators.min(
        limits.$1,
        errorText: tr('form_validators.heater_min', args: [limits.$1.toInt().toString()]),
      ),
      FormBuilderValidators.max(
        limits.$2,
        errorText: tr('form_validators.heater_max', args: [limits.$2.toInt().toString()]),
      ),
    ]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrinterEditFieldGroup(
          children: [
            FormBuilderTextField(
              name: '__internal_preset_name',
              autofocus: isNew,
              initialValue: preset.name,
              decoration: printerEditInputDecoration(label: tr('pages.printer_edit.general.displayname'), hint: 'PLA'),
              onChanged: (v) => field.didChange(preset.copyWith(name: v?.trim() ?? '')),
              validator: FormBuilderValidators.compose([
                FormBuilderValidators.required(),
                (String? v) => v != null && v.trim().isEmpty ? FormBuilderValidators.required<String>()('') : null,
              ]),
            ),
          ],
        ),
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.presets.temperatures'),
          note: tr(
            'pages.printer_edit.presets.temperatures_note',
            args: [nozzleLimits.$2.toInt().toString(), bedLimits.$2.toInt().toString()],
          ),
          children: [
            PrinterEditFieldPair(
              first: FormBuilderTextField(
                name: '__internal_preset_extruderTemp',
                initialValue: preset.extruderTemp.toString(),
                decoration: printerEditInputDecoration(
                  label: tr('pages.printer_edit.presets.hotend_temp'),
                  suffix: '°C',
                ),
                keyboardType: TextInputType.number,
                onChanged: (t) => field.didChange(preset.copyWith(extruderTemp: t?.let(int.tryParse) ?? 0)),
                validator: tempValidator(nozzleLimits),
              ),
              second: FormBuilderTextField(
                name: '__internal_preset_bedTemp',
                initialValue: preset.bedTemp.toString(),
                decoration: printerEditInputDecoration(label: tr('pages.printer_edit.presets.bed_temp'), suffix: '°C'),
                keyboardType: TextInputType.number,
                onChanged: (t) => field.didChange(preset.copyWith(bedTemp: t?.let(int.tryParse) ?? 0)),
                validator: tempValidator(bedLimits),
              ),
            ),
          ],
        ),
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.presets.custom_gcode'),
          note: tr('pages.printer_edit.presets.custom_gcode_helper'),
          children: [
            FormBuilderTextField(
              name: '__internal_preset_gcode',
              initialValue: preset.customGCode,
              style: printerEditGCodeStyle(context),
              decoration: printerEditInputDecoration(label: 'G-code', hint: 'M106 S255'),
              keyboardType: TextInputType.multiline,
              minLines: 1,
              maxLines: 5,
              onChanged: (t) =>
                  field.didChange(preset.copyWith(customGCode: t == null || t.trim().isEmpty ? null : t.trim())),
            ),
          ],
        ),
        if (!isNew)
          PrinterEditDeleteButton(
            label: tr('pages.printer_edit.presets.delete'),
            confirmTitle: tr('pages.printer_edit.presets.delete_title'),
            confirmBody: tr('pages.printer_edit.presets.delete_body', args: [preset.name]),
            enabled: block == null,
            onDelete: () async {
              final machine = ref.read(machineProvider(machineUUID)).value;
              final latest = ref.read(machineSettingsProvider(machineUUID)).value;
              if (machine == null || latest == null) return;
              await ref
                  .read(machineServiceProvider)
                  .updateSettings(
                    machine,
                    latest.copyWith(
                      temperaturePresets: latest.temperaturePresets.whereNot((p) => p.uuid == preset.uuid).toList(),
                    ),
                  );
            },
          ),
      ],
    );
  }
}
