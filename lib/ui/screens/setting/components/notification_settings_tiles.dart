/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/machine/print_state_enum.dart';
import 'package:common/data/enums/live_activity_style.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/hive/progress_notification_mode.dart';
import 'package:common/data/repository/fcm/device_fcm_settings_repository_impl.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/live_activity_service_v2.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/ui/animation/animated_size_and_fade.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/ui/components/simple_error_widget.dart';
import 'package:common/ui/components/skeletons/skeleton_box.dart';
import 'package:common/util/extensions/async_ext.dart';
import 'package:common/util/extensions/uri_extension.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../routing/app_router.dart';
import 'live_activity_style_preview.dart';
import 'settings_tiles.dart';

class ProgressIntervalSettingTile extends ConsumerWidget {
  const ProgressIntervalSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(intSettingProvider(AppSettingKeys.progressNotificationMode));
    final mode = index < 0 || index >= ProgressNotificationMode.values.length
        ? ProgressNotificationMode.TWENTY_FIVE
        : ProgressNotificationMode.values[index];
    return SettingsPickerTile<ProgressNotificationMode>(
      title: 'pages.setting.notification.progress_label'.tr(),
      helper: 'pages.setting.notification.progress_helper'.tr(),
      value: mode,
      options: ProgressNotificationMode.values,
      labelBuilder: (m) => m.progressNotificationModeStr(),
      onChanged: (m) => ref.read(settingServiceProvider).writeInt(AppSettingKeys.progressNotificationMode, m.index),
    );
  }
}

class PrintStatesSettingTile extends ConsumerWidget {
  const PrintStatesSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final states = ref
        .watch(listSettingProvider(AppSettingKeys.statesTriggeringNotification, null, PrintState.fromJson))
        .cast<PrintState>()
        .toSet();
    return ChipsSettingTile<PrintState>(
      title: 'pages.setting.notification.state_label'.tr(),
      subtitle: 'pages.setting.notification.state_helper'.tr(),
      options: PrintState.values,
      selected: states,
      labelBuilder: (s) => s.displayName,
      onChanged: (next) => ref
          .read(settingServiceProvider)
          .writeList(AppSettingKeys.statesTriggeringNotification, next.toList(), (e) => e.toJson()),
    );
  }
}

/// Live Activity style picker and its preview, only while Live Activities are on (iOS).
class LiveActivityStyleSettingTile extends ConsumerWidget {
  const LiveActivityStyleSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(liveActivitiesEnabledProvider).value == true;
    final style = LiveActivityStyle.fromName(ref.watch(stringSettingProvider(AppSettingKeys.liveActivityStyle)));

    return AnimatedSizeAndFade(
      alignment: Alignment.topCenter,
      child: enabled
          ? Column(
              key: const Key('liveActivityStyle'),
              mainAxisSize: MainAxisSize.min,
              children: [
                SettingsPickerTile<LiveActivityStyle>(
                  title: 'pages.setting.notification.live_activity_style'.tr(),
                  helper: 'pages.setting.notification.live_activity_style_helper'.tr(),
                  value: style,
                  options: LiveActivityStyle.values,
                  labelBuilder: (s) => 'pages.setting.notification.live_activity_styles.${s.name}'.tr(),
                  onChanged: (s) =>
                      ref.read(settingServiceProvider).writeString(AppSettingKeys.liveActivityStyle, s.name),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: LiveActivityStylePreview(style: style),
                ),
              ],
            )
          : const SizedBox(key: Key('liveActivityStyleHidden'), width: double.infinity),
    );
  }
}

/// One row per printer, linking to its own notification settings.
class NotificationDeviceList extends ConsumerWidget {
  const NotificationDeviceList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final machines = ref.watch(allMachinesProvider);
    return switch (machines) {
      AsyncData(value: final list) when list.isEmpty => ListTile(
        title: Text('pages.setting.notification.no_devices_found'.tr()),
      ),
      AsyncData(value: final list) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [for (final machine in list) _DeviceTile(machine: machine)],
      ),
      AsyncError(:final error) => Padding(
        padding: const EdgeInsets.all(16),
        child: SimpleErrorWidget(
          title: Text('pages.setting.notification.error_loading_printers_title'.tr()),
          body: Text('${'pages.setting.notification.error_loading_printers_body'.tr()}\n\n$error'),
        ),
      ),
      _ => const _DeviceListSkeleton(),
    };
  }
}

class _DeviceTile extends ConsumerWidget {
  const _DeviceTile({required this.machine});

  final Machine machine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected = ref.watch(jrpcClientStateProvider(machine.uuid).select((v) => v.value == ClientState.connected));
    final fcmReady = ref.watch(deviceFcmSettingsProvider(machine.uuid).select((v) => v.hasValue));
    final inherits = ref.watch(
      deviceFcmSettingsProvider(machine.uuid).select((v) => v.value?.settings.inheritGlobalSettings == true),
    );
    final noCompanion =
        ref
            .watch(machinesWithoutCompanionProvider.selectAs((machines) => machines.any((m) => m.uuid == machine.uuid)))
            .value ==
        true;
    final canConfigure = connected && fcmReady;

    final status = switch ((canConfigure, noCompanion, inherits)) {
      (false, _, _) => 'pages.setting.notification.not_connected_btn',
      (_, true, _) => 'pages.setting.notification.printer.status_no_companion',
      (_, _, true) => 'pages.setting.notification.printer.status_follows',
      _ => 'pages.setting.notification.printer.status_own',
    };

    return SettingsLinkTile(
      enabled: canConfigure,
      title: machine.name,
      subtitle: machine.httpUri.displayHost,
      trailingText: status.tr(),
      trailingTextColor: canConfigure && noCompanion ? noticeAccentColor(context, NoticeSeverity.error) : null,
      onTap: () => context.pushNamed(AppRoute.settings_notification_device.name, extra: machine),
    );
  }
}

class _DeviceListSkeleton extends StatelessWidget {
  const _DeviceListSkeleton();

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return Shimmer.fromColors(
      baseColor: Colors.grey,
      highlightColor: themeData.colorScheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 2; i++)
            const ListTile(
              title: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: 0.4,
                child: SkeletonBox(height: 14),
              ),
              subtitle: Padding(
                padding: EdgeInsets.only(top: 8),
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: 0.7,
                  child: SkeletonBox(height: 10),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
