/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';

import '../../components/machine_settings_sections.dart';
import '../printer_edit_section.dart';
import 'printer_settings_section_form.dart';

/// The order of the temperature sensors, fans, outputs and power devices on the dashboard.
class DashboardOrderSection extends StatelessWidget {
  const DashboardOrderSection({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context) {
    return PrinterSettingsSectionForm<MachineSettings>(
      machineUUID: machineUUID,
      section: PrinterEditSection.order,
      valueOf: (s) => s,
      apply: (latest, v) => latest.copyWith(
        tempOrdering: v.tempOrdering,
        fanOrdering: v.fanOrdering,
        miscOrdering: v.miscOrdering,
        powerOrdering: v.powerOrdering,
      ),
      fieldBuilder: (context, initial) => FormBuilderField<MachineSettings>(
        name: printerEditValueField,
        initialValue: initial,
        builder: (field) => _OrderTabs(machineUUID: machineUUID, field: field),
      ),
    );
  }
}

class _OrderTabs extends HookWidget {
  const _OrderTabs({required this.machineUUID, required this.field});

  final String machineUUID;
  final FormFieldState<MachineSettings> field;

  @override
  Widget build(BuildContext context) {
    final tab = useState(0);
    final tabs = [
      (icon: Icons.thermostat_outlined, label: tr('pages.printer_edit.hub.order_sensors')),
      (icon: MaterialCommunityIcons.fan, label: tr('pages.printer_edit.hub.order_fans')),
      (icon: Icons.toggle_on_outlined, label: tr('pages.printer_edit.hub.order_outputs')),
      (icon: Icons.power_settings_new, label: tr('pages.printer_edit.hub.order_power')),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Segments share the width evenly and never scroll: on narrow phones or with long labels only the icons
        // show, and the label becomes the tooltip.
        LayoutBuilder(
          builder: (context, constraints) {
            final showLabels = orderTabsFitLabels(context, [for (final t in tabs) t.label], constraints.maxWidth);
            return SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (final (i, t) in tabs.indexed)
                  ButtonSegment(
                    value: i,
                    icon: showLabels ? null : Icon(t.icon),
                    label: showLabels ? Text(t.label, maxLines: 1) : null,
                    tooltip: showLabels ? null : t.label,
                  ),
              ],
              selected: {tab.value},
              onSelectionChanged: (s) => tab.value = s.first,
            );
          },
        ),
        // All tabs stay built, so their order fields keep their values while another tab is shown.
        IndexedStack(
          index: tab.value,
          children: [
            TempSensorOrdering(machineUUID: machineUUID, field: field),
            FansOrdering(machineUUID: machineUUID, field: field),
            MiscOrdering(machineUUID: machineUUID, field: field),
            PowerOrdering(machineUUID: machineUUID, field: field),
          ],
        ),
      ],
    );
  }
}

/// Whether every label fits into its share of [width] in a [SegmentedButton], with the button's own padding.
@visibleForTesting
bool orderTabsFitLabels(BuildContext context, List<String> labels, double width) {
  final style = Theme.of(context).textTheme.labelLarge;
  final scale = MediaQuery.textScalerOf(context);
  // Horizontal padding of a segment (12 each side) plus its border.
  const chrome = 26.0;
  final share = width / labels.length;
  for (final label in labels) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: scale,
      maxLines: 1,
    )..layout();
    final needed = painter.width + chrome;
    painter.dispose();
    if (needed > share) return false;
  }
  return true;
}
