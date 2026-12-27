/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:collection/collection.dart';
import 'package:common/data/dto/config/config_file_object_identifiers_enum.dart';
import 'package:common/data/dto/machine/fans/temperature_fan.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/data/model/moonraker_db/settings/reordable_element.dart';
import 'package:common/service/moonraker/klippy_service.dart';
import 'package:common/service/moonraker/power_service.dart';
import 'package:common/ui/animation/animated_size_and_fade.dart';
import 'package:common/util/extensions/double_extension.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:common/util/misc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/ui/components/bottomsheet/power_devices_bottom_sheet.dart';
import 'package:mobileraker/ui/screens/printers/components/segment_form_field.dart';

import '../edit/components/printer_edit_fields.dart';
import '../edit/components/printer_edit_empty_state.dart';
import '../edit/printer_edit_section.dart';
import 'printer_element_ordering_widget.dart';
import 'section_header.dart';

enum RemoteMachineSettingsFormFieldInternalFields {
  motionSystemSpeedXY,
  motionSystemSpeedZ,
  motionSystemMoveSteps,
  motionSystemBabySteps,
  extruderFeedrate,
  extruderSteps,
  extruderFilamentUnloadGCode,
  extruderFilamentLoadGCode,
  extruderNozzleExtruderDistance,
  extruderLoadingSpeed,
  extruderPurgeLength,
  extruderPurgeSpeed,
  macroGroups,
  temperaturePresets,
  tempSensorOrdering,
  fansOrdering,
  miscOrdering;

  String get formFieldName => '__internal_$name';
}

/// Inverted axes, jog speeds and the step buttons of the move and Z-offset cards.
class MotionSystemSettings extends StatelessWidget {
  const MotionSystemSettings({super.key, required this.field});

  final FormFieldState<MachineSettings> field;

  MachineSettings get machineSettings => field.value!;

  @override
  Widget build(BuildContext context) {
    final enabled = field.widget.enabled && (FormBuilder.of(context)?.enabled ?? true);
    final inverts = machineSettings.inverts;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.motion_system.invert_title'),
          note: tr('pages.printer_edit.motion_system.invert_note'),
          children: [
            SegmentedButton<int>(
              multiSelectionEnabled: true,
              emptySelectionAllowed: true,
              segments: [
                for (final (i, axis) in const ['X', 'Y', 'Z'].indexed)
                  ButtonSegment(
                    value: i,
                    label: Text(axis),
                    tooltip: tr('pages.printer_edit.motion_system.invert_${axis.toLowerCase()}'),
                  ),
              ],
              selected: {
                for (var i = 0; i < 3; i++)
                  if (inverts.elementAtOrNull(i) == true) i,
              },
              onSelectionChanged: enabled
                  ? (selected) => field.didChange(
                      machineSettings.copyWith(inverts: [for (var i = 0; i < 3; i++) selected.contains(i)]),
                    )
                  : null,
            ),
          ],
        ),
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.motion_system.speed_title'),
          children: [
            PrinterEditFieldPair(
              first: FormBuilderTextField(
                name: RemoteMachineSettingsFormFieldInternalFields.motionSystemSpeedXY.formFieldName,
                initialValue: machineSettings.speedXY.toString(),
                onChanged: (value) =>
                    field.didChange(machineSettings.copyWith(speedXY: value?.let(int.tryParse) ?? 0)),
                decoration: printerEditInputDecoration(label: 'X/Y', suffix: 'mm/s'),
                keyboardType: const TextInputType.numberWithOptions(signed: false, decimal: false),
                validator: FormBuilderValidators.compose([
                  FormBuilderValidators.required(),
                  FormBuilderValidators.integer(),
                  FormBuilderValidators.min(1),
                ]),
              ),
              second: FormBuilderTextField(
                name: RemoteMachineSettingsFormFieldInternalFields.motionSystemSpeedZ.formFieldName,
                initialValue: machineSettings.speedZ.toString(),
                onChanged: (value) =>
                    field.didChange(machineSettings.copyWith(speedZ: value?.let(int.tryParse) ?? 0)),
                decoration: printerEditInputDecoration(label: 'Z', suffix: 'mm/s'),
                keyboardType: const TextInputType.numberWithOptions(signed: false, decimal: false),
                validator: FormBuilderValidators.compose([
                  FormBuilderValidators.required(),
                  FormBuilderValidators.integer(),
                  FormBuilderValidators.min(1),
                ]),
              ),
            ),
          ],
        ),
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.motion_system.steps_move_title'),
          note: tr('pages.printer_edit.motion_system.steps_move_note', args: ['5']),
          children: [
            SegmentFormField(
              name: RemoteMachineSettingsFormFieldInternalFields.motionSystemMoveSteps.formFieldName,
              label: tr('pages.printer_edit.motion_system.steps_move'),
              unit: 'mm',
              initialValue: machineSettings.moveSteps,
              onChanged: (value) =>
                  field.didChange(machineSettings.copyWith(moveSteps: [for (num v in value ?? []) v.toDouble()])),
              validator: FormBuilderValidators.compose([
                FormBuilderValidators.required(),
                FormBuilderValidators.numeric(),
                FormBuilderValidators.min(0.001),
              ]),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
          ],
        ),
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.motion_system.steps_baby_title'),
          note: tr('pages.printer_edit.motion_system.steps_baby_note', args: ['5']),
          children: [
            SegmentFormField(
              name: RemoteMachineSettingsFormFieldInternalFields.motionSystemBabySteps.formFieldName,
              label: tr('pages.printer_edit.motion_system.steps_baby'),
              unit: 'mm',
              initialValue: machineSettings.babySteps,
              onChanged: (value) =>
                  field.didChange(machineSettings.copyWith(babySteps: [for (num v in value ?? []) v.toDouble()])),
              validator: FormBuilderValidators.compose([
                FormBuilderValidators.required(),
                FormBuilderValidators.numeric(),
                FormBuilderValidators.min(0.001),
              ]),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
          ],
        ),
      ],
    );
  }
}

/// Extrusion feedrate and steps, and how filament is loaded and unloaded.
class ExtruderSettings extends StatelessWidget {
  const ExtruderSettings({super.key, required this.field});

  final FormFieldState<MachineSettings> field;

  MachineSettings get machineSettings => field.value!;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.extruders.extrusion_title'),
          children: [
            FormBuilderTextField(
              name: RemoteMachineSettingsFormFieldInternalFields.extruderFeedrate.formFieldName,
              initialValue: machineSettings.extrudeFeedrate.toString(),
              onChanged: (value) =>
                  field.didChange(machineSettings.copyWith(extrudeFeedrate: value?.let(int.tryParse) ?? 0)),
              decoration: printerEditInputDecoration(
                label: tr('pages.printer_edit.extruders.feedrate_short'),
                suffix: 'mm/s',
              ),
              keyboardType: const TextInputType.numberWithOptions(signed: false, decimal: false),
              validator: FormBuilderValidators.compose([
                FormBuilderValidators.required(),
                FormBuilderValidators.integer(),
                FormBuilderValidators.min(1),
              ]),
            ),
            PrinterEditFieldLabel(tr('pages.printer_edit.extruders.steps_extrude_title')),
            SegmentFormField(
              name: RemoteMachineSettingsFormFieldInternalFields.extruderSteps.formFieldName,
              label: tr('pages.printer_edit.extruders.steps_extrude'),
              unit: 'mm',
              initialValue: machineSettings.extrudeSteps,
              onChanged: (value) =>
                  field.didChange(machineSettings.copyWith(extrudeSteps: [for (num v in value ?? []) v.toInt()])),
              validator: FormBuilderValidators.compose([
                FormBuilderValidators.required(),
                FormBuilderValidators.numeric(),
                FormBuilderValidators.integer(),
                FormBuilderValidators.min(1),
              ]),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        _ExtruderFilamentOperations(field: field),
      ],
    );
  }
}

class _ExtruderFilamentOperations extends HookConsumerWidget {
  const _ExtruderFilamentOperations({required this.field});

  final FormFieldState<MachineSettings> field;

  MachineSettings get machineSettings => field.value!;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = field.widget.enabled && (FormBuilder.of(context)?.enabled ?? true);
    final custom = machineSettings.useCustomFilamentGCode;
    final themeData = Theme.of(context);

    return PrinterEditFieldGroup(
      title: tr('pages.printer_edit.extruders.filament.title'),
      children: [
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: const Text('pages.printer_edit.extruders.filament.mode_builtin').tr()),
            ButtonSegment(
              value: true,
              label: const Text('pages.printer_edit.extruders.filament.mode_custom_gcode').tr(),
            ),
          ],
          selected: {custom},
          onSelectionChanged: enabled
              ? (selected) => field.didChange(machineSettings.copyWith(useCustomFilamentGCode: selected.first))
              : null,
        ),
        AnimatedSizeAndFade(
          fadeDuration: kThemeAnimationDuration,
          sizeDuration: kThemeAnimationDuration,
          child: Column(
            key: ValueKey(custom),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Text(
                tr(custom
                    ? 'pages.printer_edit.extruders.filament.custom_note'
                    : 'pages.printer_edit.extruders.filament.builtin_note'),
                style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
              ),
              ...(custom ? customOps(context) : defaultOps()),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> customOps(BuildContext context) => [
    FormBuilderTextField(
      name: RemoteMachineSettingsFormFieldInternalFields.extruderFilamentLoadGCode.formFieldName,
      decoration: printerEditInputDecoration(
        label: tr('pages.printer_edit.extruders.filament.load_gcode_short'),
        hint: 'LOAD_FILAMENT',
      ),
      style: printerEditGCodeStyle(context),
      initialValue: machineSettings.filamentLoadGCode,
      onChanged: (v) => field.didChange(machineSettings.copyWith(filamentLoadGCode: v?.trim())),
      keyboardType: TextInputType.multiline,
      minLines: 1,
      maxLines: 5,
    ),
    FormBuilderTextField(
      name: RemoteMachineSettingsFormFieldInternalFields.extruderFilamentUnloadGCode.formFieldName,
      decoration: printerEditInputDecoration(
        label: tr('pages.printer_edit.extruders.filament.unload_gcode_short'),
        hint: 'UNLOAD_FILAMENT',
      ),
      style: printerEditGCodeStyle(context),
      initialValue: machineSettings.filamentUnloadGCode,
      onChanged: (v) => field.didChange(machineSettings.copyWith(filamentUnloadGCode: v?.trim())),
      keyboardType: TextInputType.multiline,
      minLines: 1,
      maxLines: 5,
    ),
  ];

  List<Widget> defaultOps() => [
    PrinterEditFieldPair(
      first: FormBuilderTextField(
        name: RemoteMachineSettingsFormFieldInternalFields.extruderNozzleExtruderDistance.formFieldName,
        initialValue: machineSettings.nozzleExtruderDistance.toString(),
        onChanged: (v) =>
            field.didChange(machineSettings.copyWith(nozzleExtruderDistance: v?.let(int.tryParse) ?? 100)),
        decoration: printerEditInputDecoration(
          label: tr('pages.printer_edit.extruders.filament.distance'),
          suffix: 'mm',
        ),
        keyboardType: const TextInputType.numberWithOptions(signed: false, decimal: false),
        validator: FormBuilderValidators.compose([
          FormBuilderValidators.required(),
          FormBuilderValidators.min(1),
          FormBuilderValidators.integer(),
          FormBuilderValidators.numeric(),
        ]),
      ),
      second: FormBuilderTextField(
        name: RemoteMachineSettingsFormFieldInternalFields.extruderLoadingSpeed.formFieldName,
        initialValue: machineSettings.loadingSpeed.toString(),
        onChanged: (v) =>
            field.didChange(machineSettings.copyWith(loadingSpeed: v?.let(double.tryParse)?.toPrecision(1) ?? 5.0)),
        decoration: printerEditInputDecoration(
          label: tr('pages.printer_edit.extruders.filament.speed'),
          suffix: 'mm/s',
        ),
        //TODO: Can not use "decimal: true" because localization of decimal separator is not working properly in that case (e.g. german locale expects "," as decimal separator but TextInputType.numberWithOptions with decimal: true always uses "." as decimal separator)
        // keyboardType: const TextInputType.numberWithOptions(signed: false, decimal: true),
        validator: FormBuilderValidators.compose([
          FormBuilderValidators.required(),
          FormBuilderValidators.min(1),
          FormBuilderValidators.numeric(),
        ]),
      ),
    ),
    PrinterEditFieldPair(
      first: FormBuilderTextField(
        name: RemoteMachineSettingsFormFieldInternalFields.extruderPurgeLength.formFieldName,
        initialValue: machineSettings.purgeLength.toString(),
        onChanged: (v) => field.didChange(machineSettings.copyWith(purgeLength: v?.let(int.tryParse) ?? 5)),
        decoration: printerEditInputDecoration(
          label: tr('pages.printer_edit.extruders.filament.purge'),
          suffix: 'mm',
        ),
        keyboardType: const TextInputType.numberWithOptions(signed: false, decimal: false),
        validator: FormBuilderValidators.compose([
          FormBuilderValidators.required(),
          FormBuilderValidators.min(1),
          FormBuilderValidators.numeric(),
          FormBuilderValidators.integer(),
        ]),
      ),
      second: FormBuilderTextField(
        name: RemoteMachineSettingsFormFieldInternalFields.extruderPurgeSpeed.formFieldName,
        onChanged: (v) =>
            field.didChange(machineSettings.copyWith(purgeSpeed: v?.let(double.tryParse)?.toPrecision(1) ?? 2.5)),
        initialValue: machineSettings.purgeSpeed.toString(),
        decoration: printerEditInputDecoration(
          label: tr('pages.printer_edit.extruders.filament.purge_speed_short'),
          suffix: 'mm/s',
        ),
        //TODO: Can not use "decimal: true" because localization of decimal separator is not working properly in that case (e.g. german locale expects "," as decimal separator but TextInputType.numberWithOptions with decimal: true always uses "." as decimal separator)
        // keyboardType: const TextInputType.numberWithOptions(signed: false, decimal: true),
        validator: FormBuilderValidators.compose([
          FormBuilderValidators.required(),
          FormBuilderValidators.min(1),
          FormBuilderValidators.numeric(),
        ]),
      ),
    ),
  ];
}

class TempSensorOrdering extends StatelessWidget {
  const TempSensorOrdering({super.key, required this.machineUUID, required this.field});

  final String machineUUID;
  final FormFieldState<MachineSettings> field;

  MachineSettings get machineSettings => field.value!;

  @override
  Widget build(BuildContext context) {
    return PrinterElementOrderingWidget(
      machineUUID: machineUUID,
      initialOrdering: machineSettings.tempOrdering,
      title: tr('pages.printer_edit.temp_ordering.title'),
      helperText: tr('pages.printer_edit.temp_ordering.helper'),
      emptyTitle: tr('pages.printer_edit.temp_ordering.empty_title'),
      emptyBody: tr('pages.printer_edit.temp_ordering.empty_body'),
      emptyIcon: Icons.thermostat_outlined,
      formFieldName: RemoteMachineSettingsFormFieldInternalFields.tempSensorOrdering.formFieldName,
      elementsFinder: (printer) {
        var availableElements = <ReordableElement>[];

        for (var element in printer.extruders) {
          availableElements.add(ReordableElement(name: element.name, kind: ConfigFileObjectIdentifiers.extruder));
        }

        if (printer.heaterBed != null) {
          availableElements.add(
            ReordableElement(name: printer.heaterBed!.name, kind: ConfigFileObjectIdentifiers.heater_bed),
          );
        }

        for (var element in printer.genericHeaters.values) {
          availableElements.add(ReordableElement(name: element.name, kind: ConfigFileObjectIdentifiers.heater_generic));
        }

        for (var element in printer.temperatureSensors.values) {
          availableElements.add(
            ReordableElement(name: element.name, kind: ConfigFileObjectIdentifiers.temperature_sensor),
          );
        }

        for (var element in printer.fans.values.whereType<TemperatureFan>()) {
          availableElements.add(
            ReordableElement(name: element.name, kind: ConfigFileObjectIdentifiers.temperature_fan),
          );
        }

        // The temperature card shows it too; without it here it always ended up last.
        if (printer.zThermalAdjust case final zThermal?) {
          availableElements.add(ReordableElement(name: zThermal.name, kind: zThermal.kind));
        }

        return availableElements;
      },
      onOrderingChanged: (ordering) => field.didChange(machineSettings.copyWith(tempOrdering: ordering)),
    );
  }
}

class FansOrdering extends StatelessWidget {
  const FansOrdering({super.key, required this.machineUUID, required this.field});

  final String machineUUID;
  final FormFieldState<MachineSettings> field;

  MachineSettings get machineSettings => field.value!;

  @override
  Widget build(BuildContext context) {
    return PrinterElementOrderingWidget(
      machineUUID: machineUUID,
      initialOrdering: machineSettings.fanOrdering,
      title: tr('pages.printer_edit.fan_ordering.title'),
      helperText: tr('pages.printer_edit.fan_ordering.helper'),
      emptyTitle: tr('pages.printer_edit.fan_ordering.empty_title'),
      emptyBody: tr('pages.printer_edit.fan_ordering.empty_body'),
      emptyIcon: MaterialCommunityIcons.fan,
      formFieldName: RemoteMachineSettingsFormFieldInternalFields.fansOrdering.formFieldName,
      elementsFinder: (printer) {
        final availableElements = <ReordableElement>[];

        if (printer.printFan != null) {
          availableElements.add(ReordableElement(name: 'print_fan', kind: ConfigFileObjectIdentifiers.fan));
        }

        for (var fan in printer.fans.values) {
          availableElements.add(ReordableElement(name: fan.name, kind: fan.kind));
        }

        return availableElements;
      },
      onOrderingChanged: (ordering) => field.didChange(machineSettings.copyWith(fanOrdering: ordering)),
    );
  }
}

class MiscOrdering extends StatelessWidget {
  const MiscOrdering({super.key, required this.machineUUID, required this.field});

  final String machineUUID;
  final FormFieldState<MachineSettings> field;

  MachineSettings get machineSettings => field.value!;

  @override
  Widget build(BuildContext context) {
    return PrinterElementOrderingWidget(
      machineUUID: machineUUID,
      initialOrdering: machineSettings.miscOrdering,
      title: tr('pages.printer_edit.misc_ordering.title'),
      helperText: tr('pages.printer_edit.misc_ordering.helper'),
      emptyTitle: tr('pages.printer_edit.misc_ordering.empty_title'),
      emptyBody: tr('pages.printer_edit.misc_ordering.empty_body'),
      emptyIcon: Icons.toggle_on_outlined,
      formFieldName: RemoteMachineSettingsFormFieldInternalFields.miscOrdering.formFieldName,
      elementsFinder: (printer) {
        final availableElements = <ReordableElement>[];

        for (var led in printer.leds.values) {
          availableElements.add(ReordableElement(kind: led.kind, name: led.name));
        }

        for (var pin in printer.outputPins.values) {
          availableElements.add(ReordableElement(kind: pin.kind, name: pin.name));
        }

        for (var sensor in printer.filamentSensors.values) {
          availableElements.add(ReordableElement(kind: sensor.kind, name: sensor.name));
        }

        return availableElements;
      },
      onOrderingChanged: (ordering) => field.didChange(machineSettings.copyWith(miscOrdering: ordering)),
    );
  }
}

/// The order of the power card's devices. They come from Moonraker, not from the Klipper config, so this tab works
/// with device names instead of config objects.
class PowerOrdering extends ConsumerWidget {
  const PowerOrdering({super.key, required this.machineUUID, required this.field});

  final String machineUUID;
  final FormFieldState<MachineSettings> field;

  MachineSettings get machineSettings => field.value!;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasPower = ref.watch(klipperProvider(machineUUID).select((k) => k.value?.hasPowerComponent));
    final devices = hasPower == true ? ref.watch(powerDevicesProvider(machineUUID)) : null;
    final enabled = field.widget.enabled && (FormBuilder.of(context)?.enabled ?? true);
    final disabledColor = Theme.of(context).disabledColor;

    final names = [
      for (final d in visiblePowerDevices(devices?.value ?? const [], machineSettings.powerOrdering)) d.name,
    ];

    void onReorder(int oldIndex, int newIndex) {
      final next = [...names];
      next.insert(newIndex, next.removeAt(oldIndex));
      field.didChange(machineSettings.copyWith(powerOrdering: next));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: tr('pages.printer_edit.power_ordering.title')),
        if (hasPower == null || (devices != null && devices.isLoading && !devices.hasValue))
          const Padding(padding: EdgeInsets.all(8), child: Center(child: CircularProgressIndicator.adaptive()))
        else if (names.isEmpty)
          PrinterEditEmptyState(
            section: PrinterEditSection.order,
            icon: Icons.power_settings_new,
            title: tr('pages.printer_edit.power_ordering.empty_title'),
            body: tr('pages.printer_edit.power_ordering.empty_body'),
          )
        else
          ReorderableListView(
            buildDefaultDragHandles: false,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            onReorderItem: onReorder,
            children: [
              for (final (index, name) in names.indexed)
                Card(
                  key: ValueKey(name),
                  child: ListTile(
                    leading: ReorderableDragStartListener(
                      index: index,
                      enabled: enabled,
                      child: Icon(Icons.drag_handle, color: enabled ? null : disabledColor),
                    ),
                    title: Text(beautifyName(name), style: enabled ? null : TextStyle(color: disabledColor)),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
