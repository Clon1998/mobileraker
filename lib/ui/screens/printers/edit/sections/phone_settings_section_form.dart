/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/hive/machine.dart';
import 'package:common/service/machine_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../components/printer_edit_form.dart';
import '../printer_edit_section.dart';
import 'printer_settings_section_form.dart';

/// A page of settings stored on this phone (part of the [Machine]).
///
/// The form starts from the printer as it was when the page opened. Saving writes only this page's fields ([apply])
/// onto the latest stored printer.
class PhoneSettingsSectionForm extends HookConsumerWidget {
  const PhoneSettingsSectionForm({
    super.key,
    required this.machineUUID,
    required this.section,
    required this.trackedFields,
    required this.apply,
    required this.childrenBuilder,
    this.notices = const [],
    this.onDiscarded,
    this.onSaved,
  });

  final String machineUUID;
  final PrinterEditSection section;
  final List<String> trackedFields;

  /// [latest] with this page's fields replaced by the saved form [values].
  final Machine Function(Machine latest, Map<String, dynamic> values) apply;

  final List<Widget> Function(BuildContext context, Machine initial) childrenBuilder;
  final List<Widget> notices;
  final VoidCallback? onDiscarded;

  /// Called with the stored printer after saving.
  final void Function(Machine saved)? onSaved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final machine = ref.watch(machineProvider(machineUUID));
    final start = useRef<Machine?>(null);
    start.value ??= machine.value;

    final initial = start.value;
    if (initial == null) {
      return PrinterEditLoadingPage(
        section: section,
        error: machine.error,
        onRetry: () => ref.invalidate(machineProvider(machineUUID)),
      );
    }

    return PrinterEditForm(
      section: section,
      machineUUID: initial.uuid,
      machineName: machine.value?.name ?? initial.name,
      trackedFields: trackedFields,
      notices: notices,
      onDiscarded: onDiscarded,
      onSave: (values) async {
        final latest = ref.read(machineProvider(machineUUID)).value ?? initial;
        final updated = apply(latest, values);
        await ref.read(machineServiceProvider).updateMachine(updated);
        onSaved?.call(updated);
      },
      children: childrenBuilder(context, initial),
    );
  }
}
