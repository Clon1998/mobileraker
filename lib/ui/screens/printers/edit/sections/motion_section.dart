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

/// Inverted axes, jog speeds and the step buttons of the move and Z-offset cards.
class MotionSection extends StatelessWidget {
  const MotionSection({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context) {
    return PrinterSettingsSectionForm<MachineSettings>(
      machineUUID: machineUUID,
      section: PrinterEditSection.motion,
      valueOf: (s) => s,
      apply: (latest, v) => latest.copyWith(
        inverts: v.inverts,
        speedXY: v.speedXY,
        speedZ: v.speedZ,
        moveSteps: v.moveSteps,
        babySteps: v.babySteps,
      ),
      fieldBuilder: (context, initial) => FormBuilderField<MachineSettings>(
        name: printerEditValueField,
        initialValue: initial,
        builder: (field) => MotionSystemSettings(field: field),
      ),
    );
  }
}
