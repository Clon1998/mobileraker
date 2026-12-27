/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/moonraker/klippy_service.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../components/printer_edit_form.dart';
import '../components/printer_edit_scope.dart';
import '../printer_edit_section.dart';

/// Name of the one tracked field of the printer pages.
const printerEditValueField = 'value';

/// Why a printer page can't save right now, with the card that explains it. Null if it can.
typedef PrinterSaveBlock = ({String reason, Widget notice});

/// Whether a page stored on the printer can save: it needs the connection, and [PrinterEditSection.needsKlipper]
/// pages also need Klipper.
PrinterSaveBlock? watchPrinterSaveBlock(WidgetRef ref, String machineUUID, PrinterEditSection section, String name) {
  final clientState = ref.watch(jrpcClientStateProvider(machineUUID)).value;
  final klippyReady = ref.watch(klipperProvider(machineUUID).select((v) => v.value?.klippyCanReceiveCommands ?? false));
  if (clientState != ClientState.connected) {
    return (
      reason: tr('pages.printer_edit.hub.waiting_for', args: [name]),
      notice: NoticeCard(
        icon: const Icon(Icons.cloud_off_outlined),
        title: const Text('pages.printer_edit.hub.connection_lost_title').tr(args: [name]),
        body: const Text('pages.printer_edit.hub.connection_lost_body').tr(args: [name]),
      ),
    );
  }
  if (section.needsKlipper && !klippyReady) {
    return (
      reason: tr('pages.printer_edit.hub.waiting_for_klipper'),
      notice: NoticeCard(
        severity: NoticeSeverity.warning,
        icon: const Icon(Icons.warning_amber_outlined),
        title: const Text('pages.printer_edit.hub.klipper_not_ready_title').tr(),
        body: const Text('pages.printer_edit.hub.klipper_not_ready_body').tr(),
      ),
    );
  }
  return null;
}

/// A page of settings stored on the printer (part of [MachineSettings]).
///
/// The form starts from the settings as they were when the page opened; later reloads (another device, the printer
/// reconnecting) don't reset it. Saving writes only this page's part ([apply]) onto the latest settings, so changes
/// made elsewhere meanwhile stay.
class PrinterSettingsSectionForm<T> extends HookConsumerWidget {
  const PrinterSettingsSectionForm({
    super.key,
    required this.machineUUID,
    required this.section,
    required this.valueOf,
    required this.apply,
    required this.fieldBuilder,
    this.title,
  });

  final String machineUUID;
  final PrinterEditSection section;

  /// See [PrinterEditForm.title].
  final String? title;

  /// This page's part of the settings.
  final T Function(MachineSettings settings) valueOf;

  /// [latest] with this page's part replaced by [value].
  final MachineSettings Function(MachineSettings latest, T value) apply;

  /// The page's form field, named [printerEditValueField], starting at [initial].
  final Widget Function(BuildContext context, T initial) fieldBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final machine = ref.watch(machineProvider(machineUUID)).value;
    final settings = ref.watch(machineSettingsProvider(machineUUID));
    final scope = PrinterEditScope.maybeOf(context);
    final start = useRef<MachineSettings?>(null);
    // Next to the hub a save restarts the pane while the settings still reload: start from what was saved.
    start.value ??= scope?.saved as MachineSettings? ?? settings.value;
    final block = watchPrinterSaveBlock(ref, machineUUID, section, machine?.name ?? '');

    final clientState = ref.watch(jrpcClientStateProvider(machineUUID)).value;
    final initial = start.value;
    if (machine == null || initial == null) {
      return PrinterEditLoadingPage(
        section: section,
        error: settings.error,
        offline: clientState == ClientState.error || clientState == ClientState.disconnected,
        onRetry: () => ref.invalidate(machineSettingsProvider(machineUUID)),
      );
    }

    return PrinterEditForm(
      section: section,
      title: title,
      machineUUID: machine.uuid,
      machineName: machine.name,
      trackedFields: const [printerEditValueField],
      saveBlockedReason: block?.reason,
      notices: [if (block != null) block.notice],
      onSave: (values) => _save(ref, scope, machine, initial, values[printerEditValueField] as T),
      children: [fieldBuilder(context, valueOf(initial))],
    );
  }

  Future<void> _save(WidgetRef ref, PrinterEditScope? scope, Machine machine, MachineSettings initial, T value) async {
    // While the settings reload (e.g. right after the last save) they still hold the old value; the page's start is
    // newer then.
    final stored = ref.read(machineSettingsProvider(machineUUID));
    final latest = (stored.isLoading ? null : stored.value) ?? initial;
    final updated = apply(latest, value);
    await ref.read(machineServiceProvider).updateSettings(machine, updated);
    scope?.rememberSaved(updated);
  }
}

/// A printer settings page while its data loads, or after loading failed.
class PrinterEditLoadingPage extends StatelessWidget {
  const PrinterEditLoadingPage({
    super.key,
    required this.section,
    this.error,
    this.offline = false,
    required this.onRetry,
  });

  final PrinterEditSection section;
  final Object? error;

  /// The printer can't be reached, so the data won't load.
  final bool offline;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(section.title), automaticallyImplyLeading: PrinterEditScope.maybeOf(context) == null),
      body: Center(
        child: switch ((offline, error)) {
          (true, _) => Padding(
            padding: const EdgeInsets.all(16),
            child: NoticeCard(
              icon: const Icon(Icons.cloud_off_outlined),
              title: const Text('pages.printer_edit.printer_not_reachable').tr(),
              body: const Text('pages.printer_edit.hub.offline_body').tr(),
              actionLabel: const Text('general.retry').tr(),
              onTap: onRetry,
            ),
          ),
          (_, null) => const CircularProgressIndicator.adaptive(),
          _ => Padding(
            padding: const EdgeInsets.all(16),
            child: NoticeCard(
              icon: const Icon(Icons.error_outline),
              title: const Text('pages.printer_edit.could_not_fetch_additional').tr(),
              body: const Text('pages.printer_edit.fetch_error_hint').tr(),
              actionLabel: const Text('general.retry').tr(),
              onTap: onRetry,
            ),
          ),
        },
      ),
    );
  }
}
