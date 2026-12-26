/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';

/// A Supporter perk. A gate passes the perk it locks to the paywall, which then shows that perk first.
///
/// [id] matches the translation keys (`pages.paywall.benefits.<id>`) and the perk preview manifest.
enum SupporterPerk {
  customDashboard('custom_dashboard', Icons.space_dashboard_outlined, Colors.blue),
  unlimitedPrinters('unlimited_printers', MaterialCommunityIcons.printer_3d_nozzle_outline, Colors.green),
  adFree('ad_free', Icons.shield_outlined, Colors.red),
  notification('notification', Icons.notifications_outlined, Colors.amber),
  theme('theme', Icons.palette_outlined, Colors.purple),
  themeEditor('theme_editor', Icons.format_color_fill_sharp, Colors.cyan),
  printerTheme('printer_theme', Icons.dark_mode_outlined, Colors.deepPurple),
  webrtc('webrtc', Icons.videocam_outlined, Colors.indigo),
  jobQueue('job_queue', Entypo.database, Colors.orange),
  spoolman('spoolman', Icons.queue_outlined, Colors.teal),
  fullFileManagement('full_file_management', Icons.folder_special_outlined, Colors.cyan),
  fleetPrint('fleet_print', Icons.device_hub, Colors.deepOrange),
  printerGroups('printer_groups', Icons.workspaces_outline, Colors.blueGrey),
  gcodePreview('gcode_preview', Icons.layers_outlined, Colors.lightBlue),
  graph('graph', Icons.show_chart, Colors.redAccent),
  updateManager('update_manager', Icons.system_update_alt, Colors.lightGreen),
  mmu('mmu', Icons.view_week_outlined, Colors.brown),
  contact('contact', Icons.support_agent, Colors.pink);

  const SupporterPerk(this.id, this.icon, this.color);

  final String id;

  final IconData icon;

  /// Background of the perk's icon tile; the icon on it is white.
  final Color color;

  /// Key of the perk in the preview manifest.
  String get previewKey => '${id}_perk';

  String get translationPrefix => 'pages.paywall.benefits.${id}_perk';

  /// Query parameters that open the paywall with this perk's showcase.
  Map<String, String> get paywallQuery => {'feature': id};

  static SupporterPerk? tryParse(String? id) => SupporterPerk.values.firstWhereOrNull((e) => e.id == id);
}
