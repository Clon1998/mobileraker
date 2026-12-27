/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:math' as math;

import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/dto/server/klipper.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/app_router.dart';
import 'package:common/service/date_format_service.dart';
import 'package:common/service/device_fcm_settings_service.dart';
import 'package:common/service/machine_last_seen_service.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/misc_providers.dart';
import 'package:common/service/moonraker/klippy_service.dart';
import 'package:common/service/moonraker/webcam_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:common/service/ui/theme_service.dart';
import 'package:common/ui/components/nav/nav_rail_view.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/ui/components/responsive_limit.dart';
import 'package:common/ui/theme/theme_pack.dart';
import 'package:common/util/extensions/build_context_extension.dart';
import 'package:common/util/extensions/klippy_extension.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/routing/app_router.dart';
import 'package:mobileraker/service/ui/dialog_service_impl.dart';
import 'package:mobileraker/ui/components/dialog/import_settings/import_settings_dialog.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../setting/components/settings_category_avatar.dart';
import '../../setting/components/settings_tiles.dart';
import 'components/printer_edit_scope.dart';
import 'printer_edit_section.dart';
import 'sections/remote_access_section.dart';

/// Min. width for showing the selected section next to the list, like the settings page.
const double _listDetailMinWidth = 720;
const double _maxListWidth = 400;

/// The printer settings hub: what is stored on this phone, what is stored on the printer, and actions.
///
/// Each row opens a page with its own form and save bar (on large screens next to the list).
class PrinterEditPage extends HookConsumerWidget {
  const PrinterEditPage({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final machine = ref.watch(machineProvider(machineUUID));
    final selection = useValueNotifier(PrinterEditSection.connection);
    final detailDirty = useValueNotifier(false);
    final detailGeneration = useState(0);
    // What the shown section saved last, so its restarted pane doesn't start from a provider that is still reloading.
    final lastSaved = useRef<({PrinterEditSection section, Object value})?>(null);

    final value = machine.value;
    return RailScaffold(
      appBar: AppBar(
        title: Text(value?.name ?? tr('pages.printer_edit.hub.title'), maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: switch (machine) {
        AsyncValue(value: final m?) => LayoutBuilder(
          builder: (context, constraints) {
            if (!context.isLargerThanCompact || constraints.maxWidth < _listDetailMinWidth) {
              return Center(
                child: ResponsiveLimit(child: _HubList(machine: m)),
              );
            }
            return _HubSelection(
              notifier: selection,
              dirty: detailDirty,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: math.min(_maxListWidth, constraints.maxWidth * 0.4),
                    child: _HubList(machine: m),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: ValueListenableBuilder(
                      valueListenable: selection,
                      builder: (context, selected, _) => PrinterEditScope(
                        dirty: detailDirty,
                        onSaved: () => detailGeneration.value++,
                        rememberSaved: (value) => lastSaved.value = (section: selected, value: value),
                        saved: lastSaved.value?.section == selected ? lastSaved.value?.value : null,
                        child: KeyedSubtree(
                          // A new selection, or a save, starts the section over from the stored values.
                          key: ValueKey((selected, detailGeneration.value)),
                          child: selected.build(machineUUID),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        AsyncValue(hasError: true, :final error) => Center(child: Text(error.toString())),
        AsyncValue(isLoading: false) => Center(child: const Text('pages.printer_edit.hub.removed').tr()),
        _ => const Center(child: CircularProgressIndicator.adaptive()),
      },
    );
  }
}

/// The section shown next to the list on large screens, and whether it has unsaved changes.
/// The section shown next to the list. An [InheritedNotifier], so the list's highlight follows a new selection.
class _HubSelection extends InheritedNotifier<ValueNotifier<PrinterEditSection>> {
  const _HubSelection({
    required ValueNotifier<PrinterEditSection> super.notifier,
    required this.dirty,
    required super.child,
  });

  final ValueNotifier<bool> dirty;

  PrinterEditSection get selected => notifier!.value;

  set selected(PrinterEditSection section) => notifier!.value = section;

  static _HubSelection? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_HubSelection>();

  @override
  bool updateShouldNotify(_HubSelection oldWidget) => super.updateShouldNotify(oldWidget) || dirty != oldWidget.dirty;
}

class _HubList extends ConsumerWidget {
  const _HubList({required this.machine});

  final Machine machine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uuid = machine.uuid;
    final clientState = ref.watch(jrpcClientStateProvider(uuid)).value;
    final klipper = ref.watch(klipperProvider(uuid)).value;
    final settings = ref.watch(machineSettingsProvider(uuid));
    final webcams = ref.watch(allWebcamInfosProvider(uuid));
    final permission = ref.watch(permissionStatusProvider(Permission.location)).value;
    final themePacks = ref.watch(themePackProvider);
    final isSupporter = ref.watch(isSupporterProvider);

    final connected = clientState == ClientState.connected;
    final klippyReady = connected && (klipper?.klippyCanReceiveCommands ?? false);
    final connecting = clientState == null || clientState == ClientState.connecting;
    final settingsValue = connected ? settings.value : null;
    final remoteIssue = locationPermissionMissing(permission) && machine.localSsids.isNotEmpty;

    bool enabled(PrinterEditSection s) {
      if (!s.onPrinter) return true;
      if (!connected || settingsValue == null) return false;
      return !s.needsKlipper || klippyReady;
    }

    String? summary(PrinterEditSection s) => switch (s) {
      PrinterEditSection.connection => _connectionSummary(machine),
      PrinterEditSection.remote => [
        remoteConnectionSummary((machine.octoEverywhere, machine.remoteInterface, machine.obicoTunnel)) ??
            tr('pages.printer_edit.hub.no_remote'),
        if (machine.localSsids.isNotEmpty) plural('pages.printer_edit.hub.n_home_networks', machine.localSsids.length),
      ].join(' · '),
      PrinterEditSection.theme =>
        !isSupporter
            ? tr('pages.printer_edit.hub.supporter_feature')
            : (machine.printerThemePack >= 0 && machine.printerThemePack < themePacks.length)
            ? themePacks[machine.printerThemePack].name
            : tr('pages.printer_edit.general.app_theme'),
      PrinterEditSection.webcams =>
        connected && webcams.hasValue ? plural('pages.printer_edit.hub.n_webcams', webcams.value!.length) : null,
      _ when settingsValue == null => null,
      _ => _printerSummary(s, settingsValue),
    };

    Widget tile(PrinterEditSection s, {bool issue = false}) => _SectionTile(
      key: ValueKey(s),
      section: s,
      machineUUID: uuid,
      enabled: enabled(s),
      summary: summary(s),
      // Skeleton while the printer's data loads; disabled rows that won't load show why in the notice instead.
      loading: s.onPrinter && summary(s) == null && (connecting || (connected && settings.isLoading)),
      issue: issue,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
      children: [
        _HubHeader(machine: machine),
        const SizedBox(height: 12),
        SettingsGroup(
          title: tr('pages.printer_edit.hub.on_phone'),
          note: tr('pages.printer_edit.hub.on_phone_note'),
          children: [
            tile(PrinterEditSection.connection),
            tile(PrinterEditSection.remote, issue: remoteIssue),
            tile(PrinterEditSection.theme),
          ],
        ),
        SettingsGroup(
          title: tr('pages.printer_edit.hub.on_printer'),
          note: tr('pages.printer_edit.hub.on_printer_note'),
          notice: switch (()) {
            _ when !connecting && !connected => _OfflineNotice(machine: machine),
            _ when connected && settings.hasError && !settings.isLoading => _SettingsErrorNotice(machineUUID: uuid),
            _ when connected && klipper != null && !klippyReady => _KlipperNotice(message: klipper.statusMessage),
            _ => null,
          },
          children: [for (final s in PrinterEditSection.values.where((s) => s.onPrinter)) tile(s)],
        ),
        SettingsGroup(
          title: tr('pages.printer_edit.hub.actions'),
          children: [_HubActions(machine: machine, connected: connected, settings: settingsValue)],
        ),
      ],
    );
  }
}

String _connectionSummary(Machine machine) {
  final uri = machine.httpUri;
  final address = uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
  return [
    address,
    if (machine.apiKey?.isNotEmpty == true) tr('pages.printer_edit.hub.api_key_set'),
    if (uri.scheme == 'https') 'HTTPS',
  ].join(' · ');
}

String _printerSummary(PrinterEditSection s, MachineSettings settings) {
  final unit = tr('pages.printer_edit.hub.speed_unit');
  return switch (s) {
    PrinterEditSection.motion => [
      'X/Y ${settings.speedXY} $unit',
      'Z ${settings.speedZ} $unit',
      if (settings.inverts.any((e) => e)) tr('pages.printer_edit.hub.inverted'),
    ].join(' · '),
    PrinterEditSection.extruder => [
      '${settings.extrudeFeedrate} $unit',
      tr(
        settings.useCustomFilamentGCode
            ? 'pages.printer_edit.extruders.filament.mode_custom_gcode'
            : 'pages.printer_edit.extruders.filament.mode_builtin',
      ),
    ].join(' · '),
    PrinterEditSection.macros => plural('pages.printer_edit.hub.n_macro_groups', settings.macroGroups.length),
    PrinterEditSection.presets => plural('pages.printer_edit.hub.n_presets', settings.temperaturePresets.length),
    PrinterEditSection.order => tr('pages.printer_edit.hub.order_summary'),
    _ => '',
  };
}

class _SectionTile extends StatelessWidget {
  const _SectionTile({
    super.key,
    required this.section,
    required this.machineUUID,
    required this.enabled,
    required this.summary,
    required this.loading,
    this.issue = false,
  });

  final PrinterEditSection section;
  final String machineUUID;
  final bool enabled;
  final String? summary;
  final bool loading;
  final bool issue;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final hub = _HubSelection.maybeOf(context);
    final selected = hub != null && hub.selected == section;

    return ListTile(
      enabled: enabled,
      leading: Opacity(
        opacity: enabled ? 1 : 0.38,
        child: SettingsCategoryAvatar(icon: section.icon, seedColor: section.seedColor),
      ),
      title: Text(section.title),
      subtitle: AnimatedSwitcher(
        duration: kThemeAnimationDuration,
        // Start-aligned like a plain subtitle; the default centers it.
        layoutBuilder: (current, previous) => Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [...previous, ?current],
        ),
        child: loading
            ? Align(
                key: const ValueKey('loading'),
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: SizedBox(
                    width: 120,
                    height: 10,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: const StadiumBorder(),
                        color: themeData.colorScheme.onSurfaceVariant.withValues(alpha: 0.16),
                      ),
                    ),
                  ),
                ),
              )
            : Text(summary ?? '', key: ValueKey(summary), maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      trailing: issue
          ? Badge(
              backgroundColor: noticeTintColor(context, NoticeSeverity.error),
              textColor: noticeOnTintColor(context, NoticeSeverity.error),
              textStyle: themeData.textTheme.labelMedium,
              largeSize: 20,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              label: Text(plural('pages.setting.issues', 1)),
            )
          : null,
      selected: selected,
      selectedTileColor: themeData.colorScheme.primary.withValues(alpha: 0.12),
      onTap: () => _open(context, hub),
    );
  }

  Future<void> _open(BuildContext context, _HubSelection? hub) async {
    if (hub == null) {
      context.pushNamed(
        AppRoute.printerEdit_section.name,
        pathParameters: {'machineUUID': machineUUID, 'section': section.name},
      );
      return;
    }
    if (hub.selected == section) return;
    if (hub.dirty.value) {
      final container = ProviderScope.containerOf(context, listen: false);
      final res = await container
          .read(dialogServiceProvider)
          .showDangerConfirm(
            title: tr('pages.printer_edit.hub.discard_title'),
            body: tr('pages.printer_edit.hub.discard_body', args: [hub.selected.title]),
            actionLabel: tr('general.discard'),
            dismissLabel: tr('pages.printer_edit.hub.keep_editing'),
          );
      if (res?.confirmed != true) return;
    }
    hub.selected = section;
  }
}

/// Name, address and how the app reaches the printer, tinted in the printer's theme.
class _HubHeader extends ConsumerWidget {
  const _HubHeader({required this.machine});

  final Machine machine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeData = Theme.of(context);
    final themePacks = ref.watch(themePackProvider);
    final isSupporter = ref.watch(isSupporterProvider);
    final clientState = ref.watch(jrpcClientStateProvider(machine.uuid)).value;
    final clientType = ref.watch(jrpcClientTypeProvider(machine.uuid));
    final klipper = ref.watch(klipperProvider(machine.uuid)).value;
    final printerIcon = watchPrinterIcon(ref, machine.uuid);

    // The printer's own theme if it has one, so the header shows which printer this is at a glance.
    final pack = isSupporter && machine.printerThemePack >= 0 && machine.printerThemePack < themePacks.length
        ? themePacks[machine.printerThemePack]
        : null;
    final packTheme = pack == null
        ? themeData
        : (themeData.brightness == Brightness.dark ? pack.darkTheme ?? pack.lightTheme : pack.lightTheme);
    final scheme = packTheme.colorScheme;

    final connected = clientState == ClientState.connected;
    final version = klipper?.moonrakerVersion;
    // Klipper reports e.g. "v0.13.0-41-g1a2b3c4"; the commit suffix is noise here.
    final klipperVersion = klipper?.softwareVersion?.split('-').first;
    final lastSeen = ref.watch(machineLastSeenProvider(machine.uuid))?.let(ref.watch(dateFormatServiceProvider).formatRelativeHm());
    final textTheme = themeData.textTheme;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 6, color: scheme.primary),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Row(
                  spacing: 16,
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer,
                      child: Icon(printerIcon),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(machine.name, style: textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text(
                            machine.httpUri.toString(),
                            style: textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    _StatusPill(clientState: clientState, klippyState: klipper?.klippyState),
                  ],
                ),
                if (!connected && clientState != ClientState.connecting && lastSeen != null)
                  _HeaderChip(icon: Icons.history, label: '${tr('components.machine_card.last_seen')} $lastSeen'),
                if (connected)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _HeaderChip(
                        icon: Icons.cloud_done_outlined,
                        label: tr('pages.printer_edit.hub.route.${clientType.name}'),
                      ),
                      if (klipperVersion != null) _HeaderChip(icon: Icons.memory, label: 'Klipper $klipperVersion'),
                      if (version != null && version.major + version.minor + version.patch > 0)
                        _HeaderChip(
                          icon: Icons.dns_outlined,
                          label: 'Moonraker v${version.major}.${version.minor}.${version.patch}',
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The printer's overall state on the right of the header: connection first, then Klipper.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.clientState, required this.klippyState});

  final ClientState? clientState;
  final KlipperState? klippyState;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final colors = themeData.extension<CustomColors>();

    final (label, color) = switch (clientState) {
      ClientState.connected => switch (klippyState) {
        KlipperState.ready => (tr('pages.printer_edit.hub.status_ready'), colors?.success ?? Colors.green),
        KlipperState.error => (tr(KlipperState.error.displayName), colors?.danger ?? Colors.red),
        KlipperState.startup || null => (
          tr(KlipperState.startup.displayName),
          colors?.info ?? Colors.blueAccent,
        ),
        final other => (tr(other.displayName), colors?.warning ?? Colors.orange),
      },
      ClientState.connecting => (tr('pages.printer_edit.hub.connecting'), colors?.info ?? Colors.blueAccent),
      _ => (tr('pages.printer_edit.hub.status_unreachable'), colors?.danger ?? Colors.red),
    };

    return AnimatedContainer(
      duration: kThemeAnimationDuration,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(shape: const StadiumBorder(), color: color.withValues(alpha: 0.16)),
      child: Text(label, style: themeData.textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600)),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return DecoratedBox(
      decoration: ShapeDecoration(shape: const StadiumBorder(), color: themeData.colorScheme.surfaceContainerHighest),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(icon, size: 14, color: themeData.colorScheme.onSurfaceVariant),
            Text(label, style: themeData.textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _OfflineNotice extends ConsumerWidget {
  const _OfflineNotice({required this.machine});

  final Machine machine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return NoticeCard(
      icon: const Icon(Icons.cloud_off_outlined),
      title: const Text('pages.printer_edit.printer_not_reachable').tr(),
      body: const Text('pages.printer_edit.hub.offline_body').tr(),
      actionLabel: const Text('general.retry').tr(),
      onTap: () {
        ref.invalidate(klipperProvider(machine.uuid));
        ref.read(jrpcClientProvider(machine.uuid)).openChannel();
      },
    );
  }
}

class _SettingsErrorNotice extends ConsumerWidget {
  const _SettingsErrorNotice({required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return NoticeCard(
      icon: const Icon(Icons.error_outline),
      title: const Text('pages.printer_edit.could_not_fetch_additional').tr(),
      body: const Text('pages.printer_edit.fetch_error_hint').tr(),
      actionLabel: const Text('general.retry').tr(),
      onTap: () => ref.invalidate(machineSettingsProvider(machineUUID)),
    );
  }
}

class _KlipperNotice extends StatelessWidget {
  const _KlipperNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return NoticeCard(
      severity: NoticeSeverity.warning,
      icon: const Icon(Icons.warning_amber_outlined),
      title: const Text('pages.printer_edit.hub.klipper_not_ready_title').tr(),
      body: Text(
        [tr('pages.printer_edit.hub.klipper_not_ready_hub'), if (message.isNotEmpty) message.trim()].join('\n\n'),
      ),
    );
  }
}

/// Copy settings, reset notifications and remove the printer.
class _HubActions extends ConsumerWidget {
  const _HubActions({required this.machine, required this.connected, required this.settings});

  final Machine machine;
  final bool connected;
  final MachineSettings? settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeData = Theme.of(context);
    final danger = themeData.colorScheme.error;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          enabled: connected && settings != null,
          leading: const Icon(Icons.file_copy_outlined),
          title: const Text('pages.printer_edit.hub.copy_settings').tr(),
          subtitle: const Text('pages.printer_edit.hub.copy_settings_hint').tr(),
          onTap: () => _copySettings(ref),
        ),
        ListTile(
          enabled: connected,
          leading: const Icon(Icons.notifications_off_outlined),
          title: const Text('pages.printer_edit.reset_notifications').tr(),
          subtitle: const Text('pages.printer_edit.hub.reset_notifications_hint').tr(),
          onTap: () => _resetNotifications(ref),
        ),
        ListTile(
          iconColor: danger,
          textColor: danger,
          leading: const Icon(Icons.delete_outline),
          title: const Text('pages.printer_edit.remove_printer').tr(),
          subtitle: Text(
            tr('pages.printer_edit.hub.remove_hint'),
            style: TextStyle(color: themeData.colorScheme.onSurfaceVariant),
          ),
          onTap: () => _remove(ref),
        ),
      ],
    );
  }

  Future<void> _copySettings(WidgetRef ref) async {
    final dialogService = ref.read(dialogServiceProvider);
    final snackBarService = ref.read(snackBarServiceProvider);
    final machineService = ref.read(machineServiceProvider);
    final res = await dialogService.show(DialogRequest(type: DialogType.importSettings, data: machine));
    if (res?.confirmed != true) return;
    final toImport = res!.data as Map<SettingReference, dynamic>;
    if (toImport.isEmpty || !ref.context.mounted) return;
    final latest = ref.read(machineSettingsProvider(machine.uuid)).value ?? settings;
    if (latest == null) return;
    talker.info('[PrinterEditPage] Copying settings $toImport to ${machine.name}');
    try {
      await machineService.updateSettings(machine, applyImportedSettings(latest, toImport));
      snackBarService.show(
        SnackBarConfig(
          title: tr('pages.printer_edit.settings_imported.title'),
          message: tr('pages.printer_edit.hub.settings_copied', args: [machine.name]),
        ),
      );
    } catch (e, s) {
      talker.error('[PrinterEditPage] Copying settings failed', e, s);
      snackBarService.show(
        SnackBarConfig.stacktraceDialog(
          dialogService: dialogService,
          exception: e,
          stack: s,
          snackTitle: tr('pages.printer_edit.store_error.title'),
          snackMessage: tr('pages.printer_edit.store_error.unexpected_error'),
        ),
      );
    }
  }

  Future<void> _resetNotifications(WidgetRef ref) async {
    final dialogService = ref.read(dialogServiceProvider);
    final fcmService = ref.read(deviceFcmSettingsServiceProvider);
    final res = await dialogService.showDangerConfirm(
      title: tr('pages.printer_edit.confirm_fcm_reset.title', args: [machine.name]),
      body: tr('pages.printer_edit.confirm_fcm_reset.body', args: [machine.name, machine.httpUri.toString()]),
      actionLabel: tr('general.clear'),
    );
    if (res?.confirmed != true) return;
    await fcmService.clearAllDeviceFcm(machine);
    await fcmService.syncDeviceFcmToMachine(machine);
  }

  Future<void> _remove(WidgetRef ref) async {
    final dialogService = ref.read(dialogServiceProvider);
    final machineService = ref.read(machineServiceProvider);
    // Read before the awaits: once the machine is gone the hub shows "removed" instead, and this widget with it.
    final router = ref.read(goRouterProvider);
    final res = await dialogService.showDangerConfirm(
      title: tr('pages.printer_edit.confirm_deletion.title', args: [machine.name]),
      body: tr('pages.printer_edit.confirm_deletion.body', args: [machine.name, machine.httpUri.toString()]),
      actionLabel: tr('general.delete'),
    );
    if (res?.confirmed != true) return;
    talker.info('[PrinterEditPage] Removing machine ${machine.uuid}');
    await machineService.removeMachine(machine);
    router.pop();
  }
}
