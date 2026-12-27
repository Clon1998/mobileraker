/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/moonraker/printer_service.dart';
import 'package:common/ui/mobileraker_icons.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../routing/app_router.dart';
import 'sections/connection_section.dart';
import 'sections/dashboard_order_section.dart';
import 'sections/extruder_section.dart';
import 'sections/macro_group_page.dart';
import 'sections/macro_groups_section.dart';
import 'sections/motion_section.dart';
import 'sections/printer_theme_section.dart';
import 'sections/remote_access_section.dart';
import 'sections/remote_connection_page.dart';
import 'sections/temperature_preset_page.dart';
import 'sections/temperature_presets_section.dart';
import 'sections/webcam_page.dart';
import 'sections/webcams_section.dart';

/// The pages of the printer settings, in the order the hub lists them.
enum PrinterEditSection {
  connection(onPrinter: false, icon: Icons.link, seedColor: Colors.blue),
  remote(onPrinter: false, icon: Icons.cloud_outlined, seedColor: Colors.teal),
  theme(onPrinter: false, icon: Icons.palette_outlined, seedColor: Colors.purple),
  webcams(onPrinter: true, icon: Icons.videocam_outlined, seedColor: Colors.indigo),
  motion(onPrinter: true, icon: Icons.open_with, seedColor: Colors.lightBlue),
  extruder(onPrinter: true, icon: MaterialCommunityIcons.printer_3d_nozzle_outline, seedColor: Colors.amber),
  macros(onPrinter: true, needsKlipper: true, icon: Icons.code, seedColor: Colors.green),
  presets(onPrinter: true, needsKlipper: true, icon: Icons.thermostat_outlined, seedColor: Colors.deepOrange),
  order(onPrinter: true, needsKlipper: true, icon: Icons.low_priority);

  const PrinterEditSection({required this.onPrinter, this.needsKlipper = false, required this.icon, this.seedColor});

  /// Stored on the printer (Moonraker's database, shared by every device) instead of on this phone.
  final bool onPrinter;

  /// Needs Klipper's printer objects (macros, heaters, fans), not only Moonraker.
  final bool needsKlipper;

  final IconData icon;

  /// Seed of the round icon on the hub, like the settings categories. Null uses the neutral surface colors.
  final Color? seedColor;

  String get title => tr('pages.printer_edit.sections.$name');

  /// Where the page saves to, with the printer name as argument.
  String get scopeKey => onPrinter ? 'pages.printer_edit.hub.scope_printer' : 'pages.printer_edit.hub.scope_phone';

  Widget build(String machineUUID) => switch (this) {
    connection => ConnectionSection(machineUUID: machineUUID),
    remote => RemoteAccessSection(machineUUID: machineUUID),
    theme => PrinterThemeSection(machineUUID: machineUUID),
    webcams => WebcamsSection(machineUUID: machineUUID),
    motion => MotionSection(machineUUID: machineUUID),
    extruder => ExtruderSection(machineUUID: machineUUID),
    macros => MacroGroupsSection(machineUUID: machineUUID),
    presets => TemperaturePresetsSection(machineUUID: machineUUID),
    order => DashboardOrderSection(machineUUID: machineUUID),
  };
}

/// A section as its own page (phones), opened from the hub.
/// Id of the item page that adds an item.
const newPrinterEditItem = 'new';

/// Opens the page of one item of [section] ([newPrinterEditItem] for a new one). Returns true when it saved.
Future<bool?> openPrinterEditItem(BuildContext context, String machineUUID, PrinterEditSection section, String id) =>
    context.pushNamed<bool>(
      AppRoute.printerEdit_item.name,
      pathParameters: {'machineUUID': machineUUID, 'section': section.name, 'item': id},
    );

/// The page of one webcam, preset or macro group.
class PrinterEditItemPage extends StatelessWidget {
  const PrinterEditItemPage({super.key, required this.machineUUID, required this.section, required this.itemId});

  final String machineUUID;
  final PrinterEditSection section;
  final String itemId;

  @override
  Widget build(BuildContext context) {
    final id = itemId == newPrinterEditItem ? null : itemId;
    return switch (section) {
      PrinterEditSection.webcams => WebcamPage(machineUUID: machineUUID, webcamId: id),
      PrinterEditSection.presets => TemperaturePresetPage(machineUUID: machineUUID, presetId: id),
      PrinterEditSection.macros => MacroGroupPage(machineUUID: machineUUID, groupId: id),
      PrinterEditSection.remote when id != null => RemoteConnectionPage(
        machineUUID: machineUUID,
        provider: RemoteProvider.values.byName(id),
      ),
      _ => section.build(machineUUID),
    };
  }
}

class PrinterEditSectionPage extends StatelessWidget {
  const PrinterEditSectionPage({super.key, required this.machineUUID, required this.section});

  final String machineUUID;
  final PrinterEditSection section;

  @override
  Widget build(BuildContext context) => section.build(machineUUID);
}

/// A printer icon that matches how the printer moves. Falls back to the enclosed cube while the config is unknown.
IconData printerKinematicsIcon(String? kinematics) => switch (kinematics) {
  'cartesian' || 'limited_cartesian' => MobilerakerIcons.bedslinger_outline,
  'delta' || 'rotary_delta' => MobilerakerIcons.delta_outline,
  _ => MobilerakerIcons.cube_outline,
};

/// Watches the printer's kinematics and returns its icon, see [printerKinematicsIcon].
IconData watchPrinterIcon(WidgetRef ref, String machineUUID) => printerKinematicsIcon(
  ref.watch(printerProvider(machineUUID).select((printer) => printer.value?.configFile.configPrinter?.kinematics)),
);
