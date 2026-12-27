/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:math';

import 'package:common/service/firebase/remote_config.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/misc_providers.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../components/home_network_list_form_field.dart';
import '../../../setting/components/settings_tiles.dart';
import '../printer_edit_section.dart';
import 'phone_settings_section_form.dart';
import 'remote_connection_page.dart';

/// Form field names of the remote access page. The remote connection isn't one: its pages save it right away.
abstract final class RemoteAccessFields {
  static const homeSsids = 'homeSsids';

  static const all = [homeSsids];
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
      apply: (latest, values) =>
          latest.copyWith(localSsids: values[RemoteAccessFields.homeSsids] as List<String>? ?? latest.localSsids),
      childrenBuilder: (context, initial) => [
        _RemoteConnectionGroups(machineUUID: initial.uuid),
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

/// The linked remote connection, or the ways to add one. Each opens its own page, which saves right away.
class _RemoteConnectionGroups extends HookConsumerWidget {
  const _RemoteConnectionGroups({required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final machine = ref.watch(machineProvider(machineUUID)).value;
    final obicoEnabled = ref.watch(remoteConfigBoolProvider('obico_remote_connection'));
    final fairness = ref.watch(remoteConfigBoolProvider('third_party_fairness'));
    // Rolled once per visit, so the list doesn't reorder while the page is open.
    final obicoFirst = useMemoized(() => Random().nextBool());

    if (machine == null) return const SizedBox.shrink();
    final themeData = Theme.of(context);
    final linked = RemoteProvider.linkedOf(machine);
    final providers = RemoteProvider.listed(obicoEnabled: obicoEnabled, obicoFirst: fairness && obicoFirst);

    Widget footer(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(text, style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant)),
    );

    if (linked == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsGroup(
            title: tr('pages.printer_edit.hub.remote_connection'),
            note: tr('pages.printer_edit.remote.note'),
            children: [
              for (final p in providers) ...[
                if (p == RemoteProvider.manual && providers.length > 1)
                  const Divider(height: 1, indent: 16, endIndent: 16),
                _ProviderTile(machineUUID: machineUUID, provider: p, subtitle: p.subtitle),
              ],
            ],
          ),
          footer(
            [
              if (fairness && obicoEnabled) tr('pages.printer_edit.remote.random_order'),
              tr('pages.printer_edit.remote.not_affiliated'),
            ].join(' '),
          ),
        ],
      );
    }

    final others = providers.where((p) => p != linked).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: tr('pages.printer_edit.hub.remote_connection'),
          children: [
            _ProviderTile(
              machineUUID: machineUUID,
              provider: linked,
              subtitle: tr('pages.printer_edit.remote.in_use', args: [remoteConnectionHost(machine) ?? linked.title]),
            ),
          ],
        ),
        footer(tr('pages.printer_edit.remote.open_to_unlink')),
        if (others.isNotEmpty)
          SettingsGroup(
            title: tr('pages.printer_edit.remote.other_options'),
            children: [
              for (final p in others)
                _ProviderTile(
                  machineUUID: machineUUID,
                  provider: p,
                  subtitle: tr(
                    'pages.printer_edit.remote.unlink_first',
                    args: [linked.title],
                    gender: linked.removalGender,
                  ),
                  enabled: false,
                ),
            ],
          ),
      ],
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({required this.machineUUID, required this.provider, required this.subtitle, this.enabled = true});

  final String machineUUID;
  final RemoteProvider provider;
  final String subtitle;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      enabled: enabled,
      leading: Opacity(
        opacity: enabled ? 1 : 0.38,
        child: RemoteProviderAvatar(provider: provider),
      ),
      title: Text(provider.title),
      subtitle: Text(subtitle),
      trailing: enabled ? const Icon(Icons.chevron_right) : null,
      onTap: () => openPrinterEditItem(context, machineUUID, PrinterEditSection.remote, provider.name),
    );
  }
}
