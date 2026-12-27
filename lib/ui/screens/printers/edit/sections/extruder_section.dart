/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';

import '../../components/machine_settings_sections.dart';
import '../printer_edit_section.dart';
import 'printer_settings_section_form.dart';

/// Extruder feedrate and steps, and how filament is loaded and unloaded.
class ExtruderSection extends StatelessWidget {
  const ExtruderSection({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context) {
    return PrinterSettingsSectionForm<MachineSettings>(
      machineUUID: machineUUID,
      section: PrinterEditSection.extruder,
      valueOf: (s) => s,
      apply: (latest, v) => latest.copyWith(
        extrudeFeedrate: v.extrudeFeedrate,
        extrudeSteps: v.extrudeSteps,
        useCustomFilamentGCode: v.useCustomFilamentGCode,
        filamentLoadGCode: v.filamentLoadGCode,
        filamentUnloadGCode: v.filamentUnloadGCode,
        nozzleExtruderDistance: v.nozzleExtruderDistance,
        loadingSpeed: v.loadingSpeed,
        purgeLength: v.purgeLength,
        purgeSpeed: v.purgeSpeed,
      ),
      fieldBuilder: (context, initial) => FormBuilderField<MachineSettings>(
        name: printerEditValueField,
        initialValue: initial,
        builder: (field) => ExtruderSettings(field: field),
      ),
    );
  }
}
