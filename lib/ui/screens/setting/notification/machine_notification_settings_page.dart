/*
 * Copyright (c) 2025-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:common/data/dto/config/config_file_object_identifiers_enum.dart';
import 'package:common/data/dto/machine/filament_sensors/filament_sensor.dart';
import 'package:common/data/dto/machine/print_state_enum.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/hive/progress_notification_mode.dart';
import 'package:common/data/model/moonraker_db/fcm/device_fcm_settings.dart';
import 'package:common/data/model/moonraker_db/webcam_info.dart';
import 'package:common/data/repository/fcm/device_fcm_settings_repository_impl.dart';
import 'package:common/service/machine_fcm_settings_service.dart';
import 'package:common/service/moonraker/printer_service.dart';
import 'package:common/service/moonraker/webcam_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/ui/components/responsive_limit.dart';
import 'package:common/ui/components/skeletons/skeleton_box.dart';
import 'package:common/util/extensions/async_ext.dart';
import 'package:common/util/extensions/ref_extension.dart';
import 'package:common/util/logger.dart';
import 'package:common/util/misc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shimmer/shimmer.dart';

import '../components/companion_missing_warning.dart';
import '../components/settings_tiles.dart';

part 'machine_notification_settings_page.freezed.dart';
part 'machine_notification_settings_page.g.dart';

class MachineNotificationSettingsPage extends ConsumerWidget {
  const MachineNotificationSettingsPage({super.key, required this.machine});

  final Machine machine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(_machineNotificationSettingsPageControllerProvider(machine));
    // .tr() doesn't make a widget depend on the language, so the rows (mostly const) kept the old texts after a
    // language change. Reading the locale rebuilds this page, and the key rebuilds the rows below it.
    final locale = context.locale;

    return Scaffold(
      appBar: AppBar(title: Text('pages.setting.notification.printer.title'.tr(args: [machine.name]))),
      body: SafeArea(
        // Top aligned like the other settings pages.
        child: Align(
          alignment: Alignment.topCenter,
          child: ResponsiveLimit(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
              child: KeyedSubtree(
                key: ValueKey(locale),
                child: switch (model) {
                  AsyncValue(hasValue: true, :final value) => _Settings(machine: machine, model: value!),
                  AsyncError(:final error) => Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: NoticeCard(
                      icon: const Icon(Icons.error_outline),
                      title: Text('pages.setting.notification.error_loading_printers_title'.tr()),
                      body: Text(error.toString()),
                    ),
                  ),
                  _ => const _SettingsSkeleton(),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Settings extends ConsumerWidget {
  const _Settings({required this.machine, required this.model});

  final Machine machine;
  final _Model model;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSupporter = ref.watch(isSupporterProvider);
    final controller = ref.read(_machineNotificationSettingsPageControllerProvider(machine).notifier);
    final settings = model.deviceFcmSettings.settings;
    final ownSettings = !settings.inheritGlobalSettings;

    // On older Moonraker versions the name was stored instead of the uid.
    final selectedWebcam =
        model.webcams.where((e) => e.uid == settings.snapshotWebcam).firstOrNull ??
        model.webcams.where((e) => e.name == settings.snapshotWebcam).firstOrNull;
    String sensorId(FilamentSensor sensor) => '${sensor.kind.name}#${sensor.name}';
    final sensors = model.sensors.sortedBy((e) => e.name);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CompanionMissingWarning(machineUuid: machine.uuid, margin: const EdgeInsets.only(top: 8)),
        SettingsGroup(
          title: 'pages.setting.notification.printer.section_general'.tr(),
          children: [
            SwitchListTile(
              title: Text('pages.setting.notification.printer.own'.tr()),
              subtitle: Text('pages.setting.notification.printer.own_hint'.tr()),
              value: ownSettings,
              onChanged: controller.onUseCustomChanged,
            ),
            if (Platform.isAndroid)
              SwitchListTile(
                title: const Text('pages.setting.notification.use_progressbar_notification').tr(),
                subtitle: const Text('pages.setting.notification.use_progressbar_notification_helper').tr(),
                value: settings.androidProgressbar,
                onChanged: ownSettings ? controller.onAndroidProgressbarChanged : null,
              ),
            SettingsPickerTile<ProgressNotificationMode>(
              enabled: ownSettings,
              title: 'pages.setting.notification.progress_label'.tr(),
              helper: 'pages.setting.notification.progress_helper'.tr(),
              value: ProgressNotificationMode.fromValue(settings.progress),
              options: ProgressNotificationMode.values,
              labelBuilder: (m) => m.progressNotificationModeStr(),
              onChanged: controller.onProgressNotificationModeChanged,
            ),
            ChipsSettingTile<PrintState>(
              enabled: ownSettings,
              title: 'pages.setting.notification.state_label'.tr(),
              subtitle: 'pages.setting.notification.state_helper'.tr(),
              options: PrintState.values,
              selected: settings.states,
              labelBuilder: (s) => s.displayName,
              onChanged: (next) {
                for (final state in PrintState.values) {
                  if (next.contains(state) != settings.states.contains(state)) {
                    controller.onPrintStateNotificationChanged(state, next.contains(state));
                  }
                }
              },
            ),
          ],
        ),
        SettingsGroup(
          title: 'pages.setting.notification.printer.section_printer'.tr(),
          note: 'pages.setting.notification.printer.section_printer_note'.tr(),
          children: [
            SettingsPickerTile<WebcamInfo?>(
              title: 'pages.setting.notification.snapshot_webcam_label'.tr(),
              helper: 'pages.setting.notification.snapshot_webcam_helper'.tr(),
              value: isSupporter ? selectedWebcam : null,
              options: [null, ...model.webcams],
              labelBuilder: (webcam) => webcam?.name ?? 'general.disabled'.tr(),
              optionSubtitleBuilder: (webcam) => switch (webcam) {
                null => 'pages.setting.notification.snapshot_webcam_disabled'.tr(),
                _ when !webcam.service.companionSupported =>
                  'pages.setting.notification.snapshot_webcam_type_unsupported'.tr(),
                _ => webcam.streamUrl.toString(),
              },
              optionEnabledBuilder: (webcam) => webcam?.service.companionSupported ?? true,
              onChanged: controller.onSnapshotWebcamChanged,
              onLockedTap: isSupporter
                  ? null
                  : () => ref
                        .read(dialogServiceProvider)
                        .show(
                          DialogRequest(
                            type: CommonDialogs.supporterOnlyFeature, data: SupporterPerk.notification,
                            body: tr('components.supporter_only_feature.snapshot_webcam'),
                          ),
                        ),
            ),
            ChipsSettingTile<FilamentSensor>(
              title: 'pages.setting.notification.printer.sensors'.tr(),
              subtitle: 'pages.setting.notification.printer.sensors_hint'.tr(),
              emptyText: 'pages.setting.notification.ignore_filament_sensors_empty'.tr(),
              options: sensors,
              selected: {
                for (final sensor in sensors)
                  if (!settings.excludeFilamentSensors.contains(sensorId(sensor))) sensor,
              },
              labelBuilder: (sensor) => beautifyName(sensor.name),
              onChanged: (next) {
                for (final sensor in sensors) {
                  final notify = next.contains(sensor);
                  if (notify == settings.excludeFilamentSensors.contains(sensorId(sensor))) {
                    controller.onIgnoreFilamentSensorChanged(sensor, notify);
                  }
                }
              },
            ),
          ],
        ),
      ],
    );
  }
}

/// Stand-in for the two groups while the printer's settings load.
class _SettingsSkeleton extends StatelessWidget {
  const _SettingsSkeleton();

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    Widget tile() => const ListTile(
      title: FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: 0.5, child: SkeletonBox(height: 14)),
      subtitle: Padding(
        padding: EdgeInsets.only(top: 8),
        child: FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: 0.8, child: SkeletonBox(height: 10)),
      ),
    );

    return Shimmer.fromColors(
      baseColor: Colors.grey,
      highlightColor: themeData.colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsGroup(
            title: 'pages.setting.notification.printer.section_general'.tr(),
            children: [tile(), tile(), tile()],
          ),
          SettingsGroup(title: 'pages.setting.notification.printer.section_printer'.tr(), children: [tile(), tile()]),
        ],
      ),
    );
  }
}

@riverpod
class _MachineNotificationSettingsPageController extends _$MachineNotificationSettingsPageController {
  MachineFcmSettingsService get _machineFcmSettingsService => ref.read(machineFcmSettingsServiceProvider(machine.uuid));

  @override
  FutureOr<_Model> build(Machine machine) {
    ref.keepAliveFor();
    ref.keepAliveExternally(machineFcmSettingsServiceProvider(machine.uuid));
    final deviceFcmAsync = ref.watch(deviceFcmSettingsProvider(machine.uuid));
    final webcamsAsync = ref.watch(allSupportedWebcamInfosProvider(machine.uuid));
    final sensorsAsync = ref.watch(printerProvider(machine.uuid).selectAs((printer) => _Hack(printer.filamentSensors)));

    // deviceFcm is null if the settings have not been synced to the printer yet (e.g. not yet connected,
    // or push notifications are unavailable on this device). Fall back to sensible defaults instead of
    // crashing; DeviceFcmService will correct the entry once a real sync succeeds.
    final deviceFcm = deviceFcmAsync.requireValue ?? DeviceFcmSettings.fallback('', machine.name, null, null);
    final webcams = webcamsAsync.requireValue;
    final hack = sensorsAsync.requireValue;

    return _Model(deviceFcmSettings: deviceFcm, webcams: webcams, sensors: hack.sensors.values.toList());
  }

  void onUseCustomChanged(bool value) {
    _machineFcmSettingsService
        .updateNotificationSettings(
          currentSettings: state.requireValue.deviceFcmSettings,
          inheritGlobalSettings: !value,
        )
        .ignore();
  }

  void onAndroidProgressbarChanged(bool value) {
    _machineFcmSettingsService
        .updateNotificationSettings(currentSettings: state.requireValue.deviceFcmSettings, androidProgressbar: value)
        .ignore();
  }

  void onProgressNotificationModeChanged(ProgressNotificationMode? value) {
    if (value == null) return;

    if (value.value == state.requireValue.deviceFcmSettings.settings.progress) return;
    _machineFcmSettingsService
        .updateNotificationSettings(currentSettings: state.requireValue.deviceFcmSettings, progress: value.value)
        .ignore();
  }

  void onPrintStateNotificationChanged(PrintState printState, bool value) {
    final states = state.requireValue.deviceFcmSettings.settings.states.toList();
    if (value) {
      states.add(printState);
    } else {
      states.remove(printState);
    }
    _machineFcmSettingsService
        .updateNotificationSettings(currentSettings: state.requireValue.deviceFcmSettings, states: states.toSet())
        .ignore();
  }

  void onSnapshotWebcamChanged(WebcamInfo? webcam) {
    if (webcam?.uid == state.requireValue.deviceFcmSettings.settings.snapshotWebcam) return;
    talker.info('Snapshot webcam changed to ${webcam?.uid}');
    _machineFcmSettingsService
        .updateNotificationSettings(
          currentSettings: state.requireValue.deviceFcmSettings,
          snapshotWebcam: webcam?.uid,
          removeSnapshotWebcam: webcam == null,
        )
        .ignore();
  }

  void onIgnoreFilamentSensorChanged(FilamentSensor sensor, bool ignore) {
    final excludedSensors = state.requireValue.deviceFcmSettings.settings.excludeFilamentSensors.toList();
    if (ignore) {
      excludedSensors.remove('${sensor.kind.name}#${sensor.name}');
    } else {
      excludedSensors.add('${sensor.kind.name}#${sensor.name}');
    }
    _machineFcmSettingsService
        .updateNotificationSettings(
          currentSettings: state.requireValue.deviceFcmSettings,
          excludeFilamentSensors: excludedSensors.toSet(),
        )
        .ignore();
  }
}

// Small hack because of the iterable so we can be sure to rebuild only if it changes due to how riverpod works with iterables!
@freezed
sealed class _Hack with _$Hack {
  const factory _Hack(Map<(ConfigFileObjectIdentifiers, String), FilamentSensor> sensors) = __Hack;
}

@freezed
sealed class _Model with _$Model {
  const factory _Model({
    required DeviceFcmSettings deviceFcmSettings,
    required List<WebcamInfo> webcams,
    required List<FilamentSensor> sensors,
  }) = __Model;
}
