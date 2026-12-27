/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/moonraker_db/webcam_info.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/moonraker/webcam_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../components/printer_edit_form.dart';
import '../components/printer_edit_empty_state.dart';
import '../components/printer_edit_item_list.dart';
import '../printer_edit_section.dart';
import 'printer_settings_section_form.dart';
import 'webcam_page.dart';

/// The webcams stored in Moonraker: one row per webcam, each edited on its own page. This page saves their order.
class WebcamsSection extends HookConsumerWidget {
  const WebcamsSection({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final machine = ref.watch(machineProvider(machineUUID)).value;
    final webcams = ref.watch(allWebcamInfosProvider(machineUUID));
    // Kept loaded: saving writes the webcam order into them.
    final settings = ref.watch(machineSettingsProvider(machineUUID));
    final clientState = ref.watch(jrpcClientStateProvider(machineUUID)).value;
    final connected = clientState == ClientState.connected;
    final offline = clientState != null && !connected && clientState != ClientState.connecting;
    // The provider is empty while the printer is offline: the list keeps what it showed last.
    final last = useRef<List<WebcamInfo>?>(null);
    if (connected && webcams.hasValue && !webcams.isLoading) last.value = webcams.value;
    final block = watchPrinterSaveBlock(ref, machineUUID, PrinterEditSection.webcams, machine?.name ?? '');

    final cams = last.value;
    if (machine == null || cams == null) {
      return PrinterEditLoadingPage(
        section: PrinterEditSection.webcams,
        error: webcams.error,
        offline: offline,
        onRetry: () => ref.invalidate(allWebcamInfosProvider(machineUUID)),
      );
    }
    // The order is stored in the settings: without them there is nothing this page could save.
    if (!settings.hasValue && settings.hasError) {
      return PrinterEditLoadingPage(
        section: PrinterEditSection.webcams,
        error: settings.error,
        offline: offline,
        onRetry: () => ref.invalidate(machineSettingsProvider(machineUUID)),
      );
    }

    void addCam() => openPrinterEditItem(context, machineUUID, PrinterEditSection.webcams, newPrinterEditItem);

    return PrinterEditForm(
      section: PrinterEditSection.webcams,
      machineUUID: machine.uuid,
      machineName: machine.name,
      trackedFields: const [printerEditValueField],
      saveBlockedReason: block?.reason,
      notices: [if (block != null) block.notice],
      onSave: (values) async {
        final stored = ref.read(machineSettingsProvider(machineUUID)).value;
        // Throwing keeps the page and the edit, and says that saving failed.
        if (stored == null) throw StateError('The printer settings of ${machine.name} are not loaded');
        final order = mergeItemOrder(values[printerEditValueField] as List<String>?, [for (final c in cams) webcamKey(c)]);
        await ref.read(machineServiceProvider).updateSettings(machine, stored.copyWith(webcamOrdering: order));
      },
      children: [
        PrinterEditItemList(
          name: printerEditValueField,
          addLabel: tr('pages.printer_edit.cams.add'),
          rows: [for (final cam in cams) webcamRow(cam)],
          onAdd: addCam,
          empty: PrinterEditEmptyState(
            section: PrinterEditSection.webcams,
            title: tr('pages.printer_edit.cams.empty_title'),
            body: tr('pages.printer_edit.cams.empty_body'),
            actionLabel: tr('pages.printer_edit.cams.add'),
            onAction: addCam,
          ),
          onOpen: (id) => openPrinterEditItem(context, machineUUID, PrinterEditSection.webcams, id),
        ),
      ],
    );
  }
}

/// How a webcam is named in the stored order and in its page's route. Old Moonraker versions have no uid.
String webcamKey(WebcamInfo cam) => cam.uid ?? cam.name;

/// A webcam's row: its service and stream address, or why it can't be shown.
PrinterEditItemRow webcamRow(WebcamInfo cam) => PrinterEditItemRow(
  id: webcamKey(cam),
  title: cam.name,
  subtitle: [
    webcamServiceLabel(cam.service),
    if (cam.isReadOnly) tr('pages.printer_edit.cams.from_config') else cam.streamUrl.toString(),
  ].join(' · '),
  problem: cam.service.supported ? null : tr('pages.printer_edit.cams.service_unsupported'),
);
