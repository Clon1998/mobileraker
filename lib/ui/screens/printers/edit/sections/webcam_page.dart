/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:collection/collection.dart';
import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/data/enums/webcam_service_type.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/moonraker_db/webcam_info.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/moonraker/klipper_system_service.dart';
import 'package:common/service/moonraker/webcam_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/ui/animation/animated_size_and_fade.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/ui/components/supporter_only_feature.dart';
import 'package:common/util/extensions/klipper_system_info_extension.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:common/util/misc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:stringr/stringr.dart';

import '../../../../../service/ui/dialog_service_impl.dart';
import '../../../../components/dialog/webcam_preview_dialog.dart';
import '../../../setting/components/settings_tiles.dart';
import '../components/printer_edit_delete_button.dart';
import '../components/printer_edit_fields.dart';
import '../components/printer_edit_form.dart';
import '../printer_edit_section.dart';
import 'printer_settings_section_form.dart';
import 'webcams_section.dart';

/// The name of a webcam service as people know it.
String webcamServiceLabel(WebcamServiceType service) => switch (service) {
  WebcamServiceType.mjpegStreamer => 'MJPEG streamer',
  WebcamServiceType.mjpegStreamerAdaptive => tr('pages.printer_edit.cams.service_mjpeg_adaptive'),
  WebcamServiceType.uv4lMjpeg => 'UV4L MJPEG',
  WebcamServiceType.webRtcCamStreamer => 'WebRTC (camera-streamer)',
  WebcamServiceType.webRtcGo2Rtc => 'WebRTC (go2rtc)',
  WebcamServiceType.webRtcMediaMtx => 'WebRTC (MediaMTX)',
  WebcamServiceType.webRtcCreality => 'WebRTC (Creality)',
  WebcamServiceType.hlsStream => 'HLS stream',
  WebcamServiceType.ipStream => 'IP stream',
  _ => beautifyName(service.name),
};

/// One webcam: where its stream comes from, which service plays it, and how its picture is turned. [webcamId] (uid,
/// or name on old Moonraker versions) null adds a new one. Webcams set in moonraker.conf can only be looked at.
class WebcamPage extends HookConsumerWidget {
  const WebcamPage({super.key, required this.machineUUID, this.webcamId});

  final String machineUUID;
  final String? webcamId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final machine = ref.watch(machineProvider(machineUUID)).value;
    final webcams = ref.watch(allWebcamInfosProvider(machineUUID));
    ref.watch(machineSettingsProvider(machineUUID));
    final isSnapmakerU1 = ref.watch(
      klippySystemInfoProvider(machineUUID).select((v) => v.value?.isSnapmakerU1 ?? false),
    );
    final clientState = ref.watch(jrpcClientStateProvider(machineUUID)).value;
    final connected = clientState == ClientState.connected;
    final offline = clientState != null && !connected && clientState != ClientState.connecting;
    // The other webcams, for the unique name check, and the webcam as the page opened.
    final start = useRef<(List<WebcamInfo>, WebcamInfo?)?>(null);
    if (start.value == null && connected && webcams.hasValue && !webcams.isLoading) {
      final all = webcams.value!;
      final cam = webcamId == null
          // The U1 can't announce its camera to Moonraker, so a new webcam starts with what it needs.
          ? (isSnapmakerU1 ? WebcamInfo.fallbackSnapmakerU1() : WebcamInfo.mjpegDefault()).copyWith(name: '')
          : all.firstWhereOrNull((c) => webcamKey(c) == webcamId);
      start.value = (all.where((c) => webcamKey(c) != webcamId).toList(), cam);
    }
    final block = watchPrinterSaveBlock(ref, machineUUID, PrinterEditSection.webcams, machine?.name ?? '');

    final loaded = start.value;
    if (machine == null || loaded == null) {
      return PrinterEditLoadingPage(
        section: PrinterEditSection.webcams,
        error: webcams.error,
        offline: offline,
        onRetry: () => ref.invalidate(allWebcamInfosProvider(machineUUID)),
      );
    }
    final (others, initial) = loaded;
    final title = webcamId == null
        ? tr('pages.printer_edit.cams.new_cam')
        : (initial?.name ?? PrinterEditSection.webcams.title);

    return PrinterEditForm(
      section: PrinterEditSection.webcams,
      title: title,
      machineUUID: machine.uuid,
      machineName: machine.name,
      trackedFields: const [printerEditValueField],
      saveBlockedReason: block?.reason,
      notices: [if (block != null) block.notice],
      onSave: (values) => saveWebcam(ref, machine, initial!, values[printerEditValueField] as WebcamInfo),
      children: [
        if (initial == null)
          NoticeCard(
            icon: const Icon(Icons.search_off),
            title: const Text('pages.printer_edit.cams.gone').tr(),
            body: const Text('pages.printer_edit.item_gone_body').tr(),
          )
        else
          FormBuilderField<WebcamInfo>(
            name: printerEditValueField,
            initialValue: initial,
            enabled: !initial.isReadOnly,
            builder: (field) => _WebcamFields(
              machine: machine,
              field: field,
              otherNames: {for (final c in others) c.name},
              isNew: webcamId == null,
              deleteEnabled: block == null,
            ),
          ),
      ],
    );
  }
}

/// Stores [cam] and keeps the webcam order: a new webcam goes last, a renamed one (no uid) keeps its place.
Future<void> saveWebcam(WidgetRef ref, Machine machine, WebcamInfo initial, WebcamInfo cam) async {
  final webcamService = ref.read(webcamServiceProvider(machine.uuid));
  final machineService = ref.read(machineServiceProvider);
  // Read before the first await: the page may be gone afterwards.
  final settings = ref.read(machineSettingsProvider(machine.uuid)).value;
  final stored = await webcamService.addOrModifyWebcamInfo(cam);
  if (settings == null) return;
  final oldKey = initial.uid == null && initial.name.isEmpty ? null : webcamKey(initial);
  final newKey = webcamKey(stored);
  final ordering = settings.webcamOrdering;
  final next = oldKey != null && ordering.contains(oldKey)
      ? [for (final k in ordering) k == oldKey ? newKey : k]
      : [...ordering.whereNot((k) => k == newKey), newKey];
  if (!const ListEquality<String>().equals(next, ordering)) {
    await machineService.updateSettings(machine, settings.copyWith(webcamOrdering: next));
  }
}

class _WebcamFields extends ConsumerWidget {
  const _WebcamFields({
    required this.machine,
    required this.field,
    required this.otherNames,
    required this.isNew,
    required this.deleteEnabled,
  });

  final Machine machine;
  final FormFieldState<WebcamInfo> field;
  final Set<String> otherNames;
  final bool isNew;
  final bool deleteEnabled;

  WebcamInfo get cam => field.value!;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeData = Theme.of(context);
    final readOnly = cam.isReadOnly;
    final enabled = field.widget.enabled && (FormBuilder.of(context)?.enabled ?? true);
    final service = cam.service;
    final canUsePro = ref.watch(canUseProFeaturesProvider(machine.uuid));

    void change(WebcamInfo updated) => field.didChange(updated);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (readOnly)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: NoticeCard(
              icon: const Icon(Icons.lock_outline),
              title: const Text('pages.printer_edit.cams.read_only').tr(),
              body: const Text('pages.printer_edit.cams.read_only_body').tr(),
            ),
          ),
        if (service.forSupporters && !canUsePro)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SupporterOnlyFeature(
              perk: SupporterPerk.webrtc,
              text: const Text('components.supporter_only_feature.webcam').tr(args: [service.name.titleCase()]),
            ),
          ),
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.cams.stream_group'),
          children: [
            FormBuilderTextField(
              name: '__internal_cam_name',
              enabled: enabled,
              autofocus: isNew,
              initialValue: cam.name,
              decoration: printerEditInputDecoration(
                label: tr('pages.printer_edit.general.displayname'),
                hint: tr('pages.printer_edit.cams.name_hint'),
              ),
              onChanged: (v) => change(cam.copyWith(name: v?.trim() ?? '')),
              validator: FormBuilderValidators.compose([
                FormBuilderValidators.required(),
                (String? v) {
                  final name = v?.trim() ?? '';
                  if (name.isEmpty) return FormBuilderValidators.required<String>()('');
                  if (otherNames.contains(name)) return tr('pages.printer_edit.cams.cam_name_already_present');
                  return null;
                },
              ]),
            ),
            FormBuilderTextField(
              name: '__internal_cam_streamUrl',
              enabled: enabled,
              keyboardType: TextInputType.url,
              style: printerEditGCodeStyle(context),
              initialValue: cam.streamUrl.toString(),
              decoration: printerEditInputDecoration(
                label: tr('pages.printer_edit.cams.stream_url'),
                hint: '/webcam/?action=stream',
              ),
              onChanged: (v) => change(cam.copyWith(streamUrl: v?.trim().let(Uri.tryParse) ?? cam.streamUrl)),
              validator: _urlValidator,
            ),
          ],
        ),
        SettingsGroup(
          children: [
            SettingsPickerTile<WebcamServiceType>(
              title: tr('pages.printer_edit.cams.cam_mode'),
              enabled: enabled,
              value: service,
              options: [
                ...{...WebcamServiceType.renderedValues(), service},
              ],
              labelBuilder: webcamServiceLabel,
              optionSubtitleBuilder: _serviceNote,
              optionEnabledBuilder: (s) => s.supported,
              onChanged: (s) => change(cam.copyWith(service: s)),
            ),
          ],
        ),
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.cams.snapshot_group'),
          children: [
            FormBuilderTextField(
              name: '__internal_cam_snapshotUrl',
              enabled: enabled,
              keyboardType: TextInputType.url,
              style: printerEditGCodeStyle(context),
              initialValue: cam.snapshotUrl.toString(),
              decoration: printerEditInputDecoration(
                label: tr('pages.printer_edit.cams.snapshot_url'),
                hint: '/webcam/?action=snapshot',
              ),
              onChanged: (v) => change(cam.copyWith(snapshotUrl: v?.trim().let(Uri.tryParse) ?? cam.snapshotUrl)),
              validator: _urlValidator,
            ),
            // Only the adaptive streamer has a frame rate. Switching away keeps the value for switching back.
            AnimatedSizeAndFade(
              fadeDuration: kThemeAnimationDuration,
              sizeDuration: kThemeAnimationDuration,
              child: service == WebcamServiceType.mjpegStreamerAdaptive
                  ? FormBuilderTextField(
                      key: const ValueKey('targetFps'),
                      name: '__internal_cam_targetFps',
                      enabled: enabled,
                      initialValue: cam.targetFps.toString(),
                      keyboardType: const TextInputType.numberWithOptions(signed: false, decimal: false),
                      decoration: printerEditInputDecoration(
                        label: tr('pages.printer_edit.cams.target_fps'),
                        suffix: 'FPS',
                      ),
                      onChanged: (v) => change(cam.copyWith(targetFps: v?.let(int.tryParse) ?? 0)),
                      // Reads the current service: the field stays in the tree while it fades out, and must not block
                      // Save once another service is picked.
                      validator: (v) => cam.service != WebcamServiceType.mjpegStreamerAdaptive
                          ? null
                          : FormBuilderValidators.compose<String>([
                              FormBuilderValidators.required(),
                              FormBuilderValidators.integer(),
                              FormBuilderValidators.min(0),
                            ])(v),
                    )
                  : const SizedBox(key: ValueKey('noFps'), width: double.infinity),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Icon(
                  service.companionSupported ? Icons.check_circle_outline : Icons.info_outline,
                  size: 18,
                  color: service.companionSupported
                      ? themeData.colorScheme.primary
                      : themeData.colorScheme.onSurfaceVariant,
                ),
                Expanded(
                  child: Text(
                    tr(
                      service.companionSupported
                          ? 'pages.printer_edit.cams.notification_pictures'
                          : 'pages.printer_edit.cams.no_notification_pictures',
                    ),
                    style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ],
        ),
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.cams.image_group'),
          children: [
            PrinterEditFieldLabel(tr('pages.printer_edit.cams.cam_rotate')),
            SegmentedButton<int>(
              segments: [
                for (final angle in const [0, 90, 180, 270]) ButtonSegment(value: angle, label: Text('$angle°')),
              ],
              selected: {cam.rotation},
              showSelectedIcon: false,
              onSelectionChanged: enabled ? (s) => change(cam.copyWith(rotation: s.first)) : null,
            ),
            PrinterEditFieldLabel(tr('pages.printer_edit.cams.flip')),
            SegmentedButton<String>(
              multiSelectionEnabled: true,
              emptySelectionAllowed: true,
              segments: [
                ButtonSegment(
                  value: 'h',
                  icon: const Icon(MaterialCommunityIcons.swap_horizontal),
                  label: const Text('pages.printer_edit.cams.flip_horizontal_short').tr(),
                ),
                ButtonSegment(
                  value: 'v',
                  icon: const Icon(MaterialCommunityIcons.swap_vertical),
                  label: const Text('pages.printer_edit.cams.flip_vertical_short').tr(),
                ),
              ],
              selected: {if (cam.flipHorizontal) 'h', if (cam.flipVertical) 'v'},
              onSelectionChanged: enabled
                  ? (s) => change(cam.copyWith(flipHorizontal: s.contains('h'), flipVertical: s.contains('v')))
                  : null,
            ),
          ],
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: const Icon(Icons.play_circle_outline),
          onPressed: service.supported
              ? () => ref
                    .read(dialogServiceProvider)
                    .show(
                      DialogRequest(
                        type: DialogType.webcamPreview,
                        data: WebcamPreviewDialogArguments(webcamInfo: cam, machine: machine),
                      ),
                    )
                    .ignore()
              : null,
          label: Text(service.supported ? tr('general.preview') : tr('pages.printer_edit.cams.service_unsupported')),
        ),
        if (!isNew && !readOnly)
          PrinterEditDeleteButton(
            label: tr('pages.printer_edit.cams.delete'),
            confirmTitle: tr('pages.printer_edit.cams.delete_title'),
            confirmBody: tr('pages.printer_edit.cams.delete_body', args: [cam.name]),
            enabled: deleteEnabled,
            onDelete: () => deleteWebcam(ref, machine, cam),
          ),
      ],
    );
  }

  static String? _urlValidator(String? v) {
    final raw = v?.trim() ?? '';
    if (raw.isEmpty) return FormBuilderValidators.required<String>()('');
    final uri = Uri.tryParse(raw);
    if (uri == null || raw.contains(' ')) return tr('pages.printer_edit.cams.invalid_url');
    if (uri.hasScheme && !const ['http', 'https', 'ws', 'wss', 'rtsp'].contains(uri.scheme)) {
      return tr('pages.printer_edit.cams.invalid_url');
    }
    return null;
  }

  static String _serviceNote(WebcamServiceType s) => switch (s) {
    _ when !s.supported => tr('pages.printer_edit.cams.service_unsupported'),
    _ when s.forSupporters => tr('pages.printer_edit.cams.service_note_webrtc'),
    _ when s.companionSupported => tr('pages.printer_edit.cams.notification_pictures_short'),
    _ => tr('pages.printer_edit.cams.no_notification_pictures_short'),
  };
}

/// Deletes [cam] and takes it out of the webcam order.
Future<void> deleteWebcam(WidgetRef ref, Machine machine, WebcamInfo cam) async {
  final settings = ref.read(machineSettingsProvider(machine.uuid)).value;
  final machineService = ref.read(machineServiceProvider);
  await ref.read(webcamServiceProvider(machine.uuid)).deleteWebcamInfo(cam);
  final key = webcamKey(cam);
  if (settings != null && settings.webcamOrdering.contains(key)) {
    await machineService.updateSettings(
      machine,
      settings.copyWith(webcamOrdering: settings.webcamOrdering.whereNot((k) => k == key).toList()),
    );
  }
}
