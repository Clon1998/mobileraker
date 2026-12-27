/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/octoeverywhere/app_portal_result.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/hive/octoeverywhere.dart';
import 'package:common/data/model/hive/remote_interface.dart';
import 'package:common/service/firebase/remote_config.dart';
import 'package:common/service/misc_providers.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/service/ui/bottom_sheet_service_impl.dart';
import 'package:mobileraker/ui/components/bottomsheet/remote_connection/add_remote_connection_bottom_sheet_controller.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../components/home_network_list_form_field.dart';
import '../../../setting/components/settings_tiles.dart';
import '../printer_edit_section.dart';
import 'phone_settings_section_form.dart';

/// OctoEverywhere, a custom remote interface or an Obico tunnel. At most one of them is set.
typedef RemoteConnections = (OctoEverywhere?, RemoteInterface?, Uri?);

/// Form field names of the remote access page.
abstract final class RemoteAccessFields {
  static const remote = 'remote';
  static const homeSsids = 'homeSsids';

  static const all = [remote, homeSsids];
}

/// Whether the app can't read the Wi-Fi name, which home Wi-Fi switching needs. False while unknown.
bool locationPermissionMissing(PermissionStatus? status) => status != null && !status.isGranted;

/// The remote connection and the home Wi-Fi names that decide whether it is used.
class RemoteAccessSection extends ConsumerWidget {
  const RemoteAccessSection({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permission = ref.watch(permissionStatusProvider(Permission.location)).value;

    return PhoneSettingsSectionForm(
      machineUUID: machineUUID,
      section: PrinterEditSection.remote,
      trackedFields: RemoteAccessFields.all,
      notices: [
        if (locationPermissionMissing(permission))
          NoticeCard(
            severity: NoticeSeverity.warning,
            icon: const Icon(Icons.wifi_off_outlined),
            title: const Text('pages.printer_edit.wifi_access_warning.title').tr(),
            body: const Text('pages.printer_edit.wifi_access_warning.subtitle').tr(),
            actionLabel: const Text('general.grant_permission').tr(),
            onTap: () => _requestPermission(ref, permission),
          ),
      ],
      apply: (latest, values) {
        final (oe, ri, obico) = values[RemoteAccessFields.remote] as RemoteConnections;
        return latest.copyWith(
          octoEverywhere: oe,
          remoteInterface: ri,
          obicoTunnel: obico,
          localSsids: values[RemoteAccessFields.homeSsids] as List<String>? ?? latest.localSsids,
        );
      },
      childrenBuilder: (context, initial) => [
        SettingsGroup(
          title: tr('pages.printer_edit.hub.remote_connection'),
          children: [_RemoteConnectionField(machine: initial)],
        ),
        SettingsGroup(
          title: tr('pages.printer_edit.local_ssid.section_header'),
          note: tr('pages.printer_edit.local_ssid.group_note'),
          children: [HomeNetworkListFormField(name: RemoteAccessFields.homeSsids, initialValue: initial.localSsids)],
        ),
      ],
    );
  }

  Future<void> _requestPermission(WidgetRef ref, PermissionStatus? status) async {
    var last = status;
    talker.info('[RemoteAccessSection] Location permission is $last, requesting it');
    if (last == PermissionStatus.denied) last = await Permission.location.request();
    if (last?.isGranted != true) await openAppSettings();
    ref.invalidate(permissionStatusProvider(Permission.location));
  }
}

/// Shows the linked remote connection and opens the sheet to link or remove one.
class _RemoteConnectionField extends ConsumerWidget {
  const _RemoteConnectionField({required this.machine});

  final Machine machine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeData = Theme.of(context);
    return FormBuilderField<RemoteConnections>(
      name: RemoteAccessFields.remote,
      initialValue: (machine.octoEverywhere, machine.remoteInterface, machine.obicoTunnel),
      builder: (field) {
        final enabled = field.widget.enabled && (FormBuilder.of(context)?.enabled ?? true);
        final summary = remoteConnectionSummary(field.value);
        return Material(
          type: MaterialType.transparency,
          child: ListTile(
            enabled: enabled,
            leading: Icon(summary == null ? Icons.cloud_off_outlined : Icons.cloud_done_outlined),
            title: Text(summary ?? tr('pages.printer_edit.hub.no_remote')),
            subtitle: Text(
              tr(summary == null ? 'pages.printer_edit.hub.no_remote_hint' : 'pages.printer_edit.hub.remote_hint'),
              style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _configure(ref, field),
          ),
        );
      },
    );
  }

  Future<void> _configure(WidgetRef ref, FormFieldState<RemoteConnections> field) async {
    final sheetService = ref.read(bottomSheetServiceProvider);
    final snackBarService = ref.read(snackBarServiceProvider);
    final obicoEnabled = ref.read(remoteConfigBoolProvider('obico_remote_connection'));
    final current = field.value ?? (null, null, null);

    final res = await sheetService.show(
      BottomSheetConfig(
        type: SheetType.addRemoteCon,
        data: AddRemoteConnectionSheetArgs(
          machine: machine,
          octoEverywhere: current.$1,
          remoteInterface: current.$2,
          obicoTunnel: current.$3,
        ),
      ),
    );
    if (!res.confirmed) return;

    if (res.data == null) {
      field.didChange((null, null, null));
      snackBarService.show(SnackBarConfig(title: tr('pages.printer_edit.remote_interface_removed.title')));
      return;
    }

    if (!canAddRemoteConnection(current, res.data, obicoEnabled)) {
      final gender = switch (current) {
        (final _?, _, _) => 'oe',
        (_, _, final _?) => 'obico',
        _ => 'other',
      };
      snackBarService.show(
        SnackBarConfig(
          type: SnackbarType.error,
          duration: const Duration(seconds: 10),
          title: tr('pages.printer_edit.remote_interface_exists.title'),
          message: tr('pages.printer_edit.remote_interface_exists.body', gender: gender),
        ),
      );
      return;
    }

    final (RemoteConnections? next, String? gender) = switch (res.data) {
      AppPortalResult() => ((OctoEverywhere.fromDto(res.data), null, null), 'oe'),
      Uri() => ((null, null, res.data as Uri), 'obico'),
      RemoteInterface() => ((null, res.data as RemoteInterface, null), 'other'),
      _ => (null, null),
    };
    if (next == null) return;
    field.didChange(next);
    snackBarService.show(
      SnackBarConfig(
        type: SnackbarType.info,
        title: tr('pages.printer_edit.remote_interface_added.title', gender: gender),
      ),
    );
  }
}

/// Short text for the linked remote connection, null if none.
String? remoteConnectionSummary(RemoteConnections? value) => switch (value) {
  (final OctoEverywhere oe, _, _) =>
    'OctoEverywhere${oe.url.isNotEmpty ? ' · ${Uri.tryParse(oe.url)?.host ?? oe.url}' : ''}',
  (_, final RemoteInterface ri, _) => ri.remoteUri.host,
  (_, _, final Uri obico) => 'Obico · ${obico.host}',
  _ => null,
};

/// Only one remote service at a time. Obico only counts if it is enabled in the remote config.
bool canAddRemoteConnection(RemoteConnections current, dynamic sheetResult, bool obicoEnabled) {
  final (oe, ri, obico) = current;
  return switch (sheetResult) {
    AppPortalResult() => ri == null && (obico == null || !obicoEnabled),
    RemoteInterface() => oe == null && (obico == null || !obicoEnabled),
    Uri() => ri == null && oe == null,
    _ => false,
  };
}
