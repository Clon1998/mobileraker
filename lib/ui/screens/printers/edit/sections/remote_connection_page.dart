/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/hive/octoeverywhere.dart';
import 'package:common/data/model/hive/remote_interface.dart';
import 'package:common/exceptions/mobileraker_exception.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/ui/components/responsive_limit.dart';
import 'package:common/util/extensions/logging_extension.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:common/util/logger.dart';
import 'package:common/util/misc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/util/validator/custom_form_builder_validators.dart';

import '../../../../components/obico_widgets.dart';
import '../../../../components/octo_widgets.dart';
import '../../../setting/components/settings_category_avatar.dart';
import '../../../setting/components/settings_tiles.dart';
import '../../components/http_headers_form_field.dart';
import '../components/connection_test_view.dart';
import '../components/connection_tester.dart';
import '../components/printer_edit_delete_button.dart';
import '../components/printer_edit_fields.dart';
import '../components/printer_edit_form.dart';
import '../printer_edit_section.dart';
import 'printer_settings_section_form.dart';

/// The ways to reach a printer away from home. A printer uses at most one of them.
enum RemoteProvider {
  octoeverywhere,
  obico,
  manual;

  /// The one [machine] uses, in the order the app picks its remote client, null if none.
  static RemoteProvider? linkedOf(Machine machine) => switch (machine) {
    Machine(remoteInterface: _?) => manual,
    Machine(octoEverywhere: _?) => octoeverywhere,
    Machine(obicoTunnel: _?) => obico,
    _ => null,
  };

  /// The order the Remote access page lists them in. With [obicoEnabled] off Obico is left out, and [obicoFirst]
  /// swaps the two services, so neither is always on top.
  static List<RemoteProvider> listed({required bool obicoEnabled, required bool obicoFirst}) => [
    if (obicoEnabled && obicoFirst) obico,
    octoeverywhere,
    if (obicoEnabled && !obicoFirst) obico,
    manual,
  ];

  String get title => switch (this) {
    octoeverywhere => tr('bottom_sheets.add_remote_con.octoeverywehre.service_name'),
    obico => tr('bottom_sheets.add_remote_con.obico.service_name'),
    manual => tr('pages.printer_edit.remote.manual_title'),
  };

  String get subtitle => switch (this) {
    octoeverywhere => tr('pages.printer_edit.remote.octo_subtitle'),
    obico => tr('pages.printer_edit.remote.obico_subtitle'),
    manual => tr('pages.printer_edit.remote.manual_subtitle'),
  };

  /// Services are unlinked, the own address is removed: the gender of the texts that say so.
  String get removalGender => this == manual ? 'other' : 'service';

  /// The gender of the remote connection texts (confirm, added, exists).
  String get gender => switch (this) {
    octoeverywhere => 'oe',
    obico => 'obico',
    manual => 'other',
  };
}

/// Where [machine]'s remote connection points to, null if it has none.
String? remoteConnectionHost(Machine machine) => switch (RemoteProvider.linkedOf(machine)) {
  RemoteProvider.octoeverywhere => machine.octoEverywhere!.url.let(
    (url) => url.isEmpty ? null : (Uri.tryParse(url)?.host ?? url),
  ),
  RemoteProvider.obico => machine.obicoTunnel!.host,
  RemoteProvider.manual => machine.remoteInterface!.remoteUri.host,
  null => null,
};

/// Short text for [machine]'s remote connection, null if none.
String? remoteConnectionSummary(Machine machine) {
  final provider = RemoteProvider.linkedOf(machine);
  if (provider == null) return null;
  final host = remoteConnectionHost(machine);
  if (provider == RemoteProvider.manual) return host;
  return [provider.title, ?host].join(' · ');
}

/// Stores the remote connection of printer [machineUUID]: the one given, the others removed. Nothing given removes it.
Future<void> saveRemoteConnection(
  WidgetRef ref,
  String machineUUID, {
  OctoEverywhere? octoEverywhere,
  RemoteInterface? remoteInterface,
  Uri? obicoTunnel,
}) async {
  final machineService = ref.read(machineServiceProvider);
  final latest = await machineService.fetchMachine(machineUUID);
  if (latest == null) throw MobilerakerException('Printer $machineUUID was removed');
  await machineService.updateMachine(
    latest.copyWith(octoEverywhere: octoEverywhere, remoteInterface: remoteInterface, obicoTunnel: obicoTunnel),
  );
}

/// The logo of a service, or a server icon for the own address.
class RemoteProviderAvatar extends StatelessWidget {
  const RemoteProviderAvatar({super.key, required this.provider, this.radius = 20});

  final RemoteProvider provider;
  final double radius;

  @override
  Widget build(BuildContext context) => switch (provider) {
    RemoteProvider.octoeverywhere => SvgPicture.asset(
      'assets/vector/oe_logo.svg',
      width: radius * 2,
      height: radius * 2,
    ),
    RemoteProvider.obico => SvgPicture.asset('assets/vector/obico_logo.svg', width: radius * 2, height: radius * 2),
    RemoteProvider.manual => SettingsCategoryAvatar(icon: Icons.dns_outlined, radius: radius),
  };
}

/// The page of one remote connection [provider], opened from the Remote access page.
class RemoteConnectionPage extends StatelessWidget {
  const RemoteConnectionPage({super.key, required this.machineUUID, required this.provider});

  final String machineUUID;
  final RemoteProvider provider;

  @override
  Widget build(BuildContext context) => switch (provider) {
    RemoteProvider.manual => _ManualPage(machineUUID: machineUUID),
    _ => _ServicePage(machineUUID: machineUUID, provider: provider),
  };
}

/// Notice that another remote connection is in use, null if [other] is.
Widget? _otherInUseNotice(RemoteProvider? other) => other?.let(
  (it) => NoticeCard(
    severity: NoticeSeverity.warning,
    icon: const Icon(Icons.info_outline),
    title: Text(tr('pages.printer_edit.remote.other_in_use_title', args: [it.title])),
    body: Text(tr('pages.printer_edit.remote.other_in_use_body', args: [it.title], gender: it.removalGender)),
  ),
);

/// OctoEverywhere or Obico. Linking and unlinking are saved right away: the service already knows about the link, so
/// a link that only lived in an unsaved form would be lost.
class _ServicePage extends HookConsumerWidget {
  const _ServicePage({required this.machineUUID, required this.provider});

  static const _obicoUrlField = 'obicoUrl';

  final String machineUUID;
  final RemoteProvider provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final machine = ref.watch(machineProvider(machineUUID));
    final formKey = useMemoized(GlobalKey<FormBuilderState>.new);
    final busy = useState(false);

    final m = machine.value;
    if (m == null) {
      return PrinterEditLoadingPage(
        section: PrinterEditSection.remote,
        error: machine.error,
        onRetry: () => ref.invalidate(machineProvider(machineUUID)),
      );
    }

    final linked = RemoteProvider.linkedOf(m);
    final isLinked = linked == provider;
    final other = linked != null && !isLinked ? linked : null;
    final themeData = Theme.of(context);

    Future<void> run(Future<void> Function() action) async {
      final snackBarService = ref.read(snackBarServiceProvider);
      final dialogService = ref.read(dialogServiceProvider);
      busy.value = true;
      try {
        await action();
      } on MobilerakerException catch (e, s) {
        talker.warning('[RemoteConnectionPage] ${provider.name} of ${m.logName} failed', e, s);
        snackBarService.show(
          SnackBarConfig(
            type: SnackbarType.error,
            title: tr('pages.printer_edit.remote.link_failed', args: [provider.title]),
            message: e.message,
          ),
        );
      } catch (e, s) {
        talker.error('[RemoteConnectionPage] ${provider.name} of ${m.logName} failed', e, s);
        snackBarService.show(
          SnackBarConfig.stacktraceDialog(
            dialogService: dialogService,
            exception: e,
            stack: s,
            snackTitle: tr('pages.printer_edit.store_error.title'),
            snackMessage: tr('pages.printer_edit.store_error.unexpected_error'),
          ),
        );
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    Future<void> link() async {
      final form = formKey.currentState;
      if (form != null && !form.saveAndValidate()) return;
      final machineService = ref.read(machineServiceProvider);
      final snackBarService = ref.read(snackBarServiceProvider);
      await run(() async {
        if (provider == RemoteProvider.octoeverywhere) {
          final result = await machineService.linkOctoEverywhere(m);
          await saveRemoteConnection(ref, m.uuid, octoEverywhere: OctoEverywhere.fromDto(result));
        } else {
          final url = (form?.value[_obicoUrlField] as String?)?.trim();
          final tunnel = await machineService.linkObico(m, url == null || url.isEmpty ? null : Uri.parse(url));
          await saveRemoteConnection(ref, m.uuid, obicoTunnel: tunnel);
        }
        talker.info('[RemoteConnectionPage] Linked ${m.logName} with ${provider.name}');
        snackBarService.show(
          SnackBarConfig(title: tr('pages.printer_edit.remote_interface_added.title', gender: provider.gender)),
        );
        if (context.mounted) Navigator.of(context).pop(true);
      });
    }

    Future<void> unlink() async {
      final res = await ref
          .read(dialogServiceProvider)
          .showDangerConfirm(
            title: tr(
              'pages.printer_edit.confirm_remote_interface_removal.title',
              args: [m.name],
              gender: provider.gender,
            ),
            body: tr(
              'pages.printer_edit.confirm_remote_interface_removal.body',
              args: [m.name],
              gender: provider.gender,
            ),
            actionLabel: tr('pages.printer_edit.confirm_remote_interface_removal.button', gender: provider.gender),
          );
      if (res?.confirmed != true || !context.mounted) return;
      final snackBarService = ref.read(snackBarServiceProvider);
      await run(() async {
        await saveRemoteConnection(ref, m.uuid);
        talker.info('[RemoteConnectionPage] Unlinked ${m.logName} from ${provider.name}');
        snackBarService.show(SnackBarConfig(title: tr('pages.printer_edit.remote_interface_removed.title')));
        if (context.mounted) Navigator.of(context).pop(true);
      });
    }

    final (description, linkLabel, unlinkLabel) = switch (provider) {
      RemoteProvider.obico => (
        tr('bottom_sheets.add_remote_con.obico.description'),
        tr('bottom_sheets.add_remote_con.obico.link'),
        tr('bottom_sheets.add_remote_con.obico.unlink'),
      ),
      _ => (
        tr('bottom_sheets.add_remote_con.octoeverywehre.description'),
        tr('bottom_sheets.add_remote_con.octoeverywehre.link'),
        tr('bottom_sheets.add_remote_con.octoeverywehre.unlink'),
      ),
    };
    final onLink = other == null && !busy.value ? link : null;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(provider.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              m.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      body: Center(
        child: ResponsiveLimit(
          child: FormBuilder(
            key: formKey,
            enabled: !busy.value,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
              children: [
                PrinterEditScopeHint(section: PrinterEditSection.remote, machineUUID: m.uuid, machineName: m.name),
                if (isLinked)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: NoticeCard(
                      severity: NoticeSeverity.info,
                      icon: const Icon(Icons.check_circle_outline),
                      title: Text(tr('pages.printer_edit.remote.linked_title', args: [provider.title])),
                      body: Text(
                        tr('pages.printer_edit.remote.linked_body', args: [remoteConnectionHost(m) ?? provider.title]),
                      ),
                    ),
                  ),
                if (_otherInUseNotice(other) case final notice?)
                  Padding(padding: const EdgeInsets.only(bottom: 12), child: notice),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 16,
                      children: [
                        RemoteProviderAvatar(provider: provider, radius: 28),
                        Expanded(
                          child: Text(
                            description,
                            style: themeData.textTheme.bodyMedium?.copyWith(
                              color: themeData.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (linked == null)
                  SettingsGroup(
                    title: tr('pages.printer_edit.remote.how_it_works'),
                    children: [
                      for (final (i, step) in [
                        tr('pages.printer_edit.remote.step_sign_in', args: [provider.title]),
                        tr('pages.printer_edit.remote.step_pick'),
                        tr('pages.printer_edit.remote.step_saved'),
                      ].indexed)
                        ListTile(
                          leading: CircleAvatar(
                            radius: 14,
                            // Like the neutral settings icons: a tint of the text color shows on any card color.
                            backgroundColor: themeData.colorScheme.onSurfaceVariant.withValues(alpha: 0.12),
                            foregroundColor: themeData.colorScheme.onSurfaceVariant,
                            child: Text('${i + 1}', style: themeData.textTheme.labelLarge),
                          ),
                          title: Text(step),
                        ),
                    ],
                  ),
                if (provider == RemoteProvider.obico && linked == null)
                  PrinterEditFieldGroup(
                    title: tr('pages.printer_edit.remote.server'),
                    note: tr('pages.printer_edit.remote.server_note'),
                    children: [
                      FormBuilderTextField(
                        name: _obicoUrlField,
                        keyboardType: TextInputType.url,
                        decoration: printerEditInputDecoration(
                          label: tr('pages.printer_edit.remote.server_label'),
                          hint: 'https://app.obico.io',
                          helper: tr('pages.printer_edit.remote.server_helper'),
                        ),
                        validator: MobilerakerFormBuilderValidator.url(
                          protocols: ['http', 'https'],
                          checkNullOrEmpty: false,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Center(
          heightFactor: 1,
          child: ResponsiveLimit(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  if (isLinked)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: themeData.colorScheme.error,
                        side: BorderSide(color: themeData.colorScheme.error.withValues(alpha: 0.5)),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: busy.value ? null : unlink,
                      icon: const Icon(Icons.link_off),
                      label: Text(unlinkLabel),
                    )
                  else
                    SizedBox(
                      height: 48,
                      child: provider == RemoteProvider.obico
                          ? ObicoButton(title: linkLabel, onPressed: onLink)
                          : OctoEveryWhereBtn(title: linkLabel, onPressed: onLink),
                    ),
                  Text(
                    tr('bottom_sheets.add_remote_con.disclosure', namedArgs: {'service': provider.title}),
                    textAlign: TextAlign.center,
                    style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Form field names of the own address page.
abstract final class _ManualFields {
  static const address = 'address';
  static const timeout = 'timeout';
  static const headers = 'headers';

  static const all = [address, timeout, headers];
}

RemoteInterface _remoteInterfaceOf(Map<String, dynamic> values) => RemoteInterface(
  remoteUri: buildMoonrakerHttpUri(values[_ManualFields.address] as String?)!,
  timeout: values[_ManualFields.timeout] as int? ?? 10,
  httpHeaders: values[_ManualFields.headers] as Map<String, String>? ?? const {},
);

/// An address of the user's own, e.g. a reverse proxy. Saved with the page's save bar like the other pages.
class _ManualPage extends HookConsumerWidget {
  const _ManualPage({required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final machine = ref.watch(machineProvider(machineUUID));
    final start = useRef<Machine?>(null);
    start.value ??= machine.value;

    final initial = start.value;
    if (initial == null) {
      return PrinterEditLoadingPage(
        section: PrinterEditSection.remote,
        error: machine.error,
        onRetry: () => ref.invalidate(machineProvider(machineUUID)),
      );
    }

    final current = machine.value ?? initial;
    final linked = RemoteProvider.linkedOf(current);
    final other = linked != null && linked != RemoteProvider.manual ? linked : null;
    final ri = initial.remoteInterface;
    final otherNotice = _otherInUseNotice(other);

    return PrinterEditForm(
      section: PrinterEditSection.remote,
      title: RemoteProvider.manual.title,
      machineUUID: initial.uuid,
      machineName: current.name,
      trackedFields: _ManualFields.all,
      saveBlockedReason: other?.let(
        (it) => tr('pages.printer_edit.remote.unlink_first', args: [it.title], gender: it.removalGender),
      ),
      notices: [?otherNotice],
      onSave: (values) => saveRemoteConnection(ref, initial.uuid, remoteInterface: _remoteInterfaceOf(values)),
      children: [
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.remote.address'),
          note: tr('pages.printer_edit.remote.manual_note'),
          children: [
            FormBuilderTextField(
              name: _ManualFields.address,
              initialValue: ri?.remoteUri.toString(),
              keyboardType: TextInputType.url,
              decoration: printerEditInputDecoration(
                label: tr('bottom_sheets.add_remote_con.manual.address_label'),
                helper: tr('bottom_sheets.add_remote_con.manual.address_hint'),
              ),
              validator: FormBuilderValidators.compose([
                FormBuilderValidators.required(),
                MobilerakerFormBuilderValidator.url(protocols: ['http', 'https', 'ftp']),
              ]),
            ),
            FormBuilderTextField(
              name: _ManualFields.timeout,
              initialValue: (ri?.timeout ?? 10).toString(),
              keyboardType: const TextInputType.numberWithOptions(),
              decoration: printerEditInputDecoration(
                label: tr('pages.printer_edit.general.timeout_label'),
                helper: tr('pages.printer_edit.general.timeout_helper'),
                suffix: 's',
              ),
              valueTransformer: (String? text) => text?.let(int.tryParse) ?? 10,
              validator: FormBuilderValidators.compose([
                FormBuilderValidators.required(),
                FormBuilderValidators.integer(),
                FormBuilderValidators.min(0),
                FormBuilderValidators.max(600),
              ]),
            ),
            _TestRemote(machine: initial),
          ],
        ),
        SettingsGroup(
          title: tr('pages.printer_edit.general.group_advanced'),
          children: [
            ExpansionTile(
              // Closed, the field stays in the form, so its value is still saved.
              maintainState: true,
              initiallyExpanded: ri?.httpHeaders.isNotEmpty == true,
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(tr('pages.printer_add.advanced_form.section_headers')),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HttpHeadersFormField(
                  name: _ManualFields.headers,
                  initialValue: ri?.httpHeaders ?? const {},
                  showHeader: false,
                ),
              ],
            ),
          ],
        ),
        if (linked == RemoteProvider.manual)
          PrinterEditDeleteButton(
            label: tr('pages.printer_edit.remote.remove_manual'),
            confirmTitle: tr(
              'pages.printer_edit.confirm_remote_interface_removal.title',
              args: [current.name],
              gender: RemoteProvider.manual.gender,
            ),
            confirmBody: tr(
              'pages.printer_edit.confirm_remote_interface_removal.body',
              args: [current.name],
              gender: RemoteProvider.manual.gender,
            ),
            onDelete: () => saveRemoteConnection(ref, initial.uuid),
          ),
      ],
    );
  }
}

/// Tests the entered address before it is saved, with the printer's API key and headers like the app sends them.
class _TestRemote extends HookConsumerWidget {
  const _TestRemote({required this.machine});

  final Machine machine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = useState(false);
    final result = useState<ConnectionTestResult?>(null);

    Future<void> run() async {
      final form = FormBuilder.of(context);
      if (form == null) return;
      final ok = [
        _ManualFields.address,
        _ManualFields.timeout,
      ].map((f) => form.fields[f]?.validate() ?? true).every((it) => it);
      if (!ok) return;
      final ri = _remoteInterfaceOf({for (final f in _ManualFields.all) f: form.fields[f]?.transformedValue});
      final draft = machine.copyWith(
        httpUri: ri.remoteUri,
        timeout: ri.timeout,
        httpHeaders: {...machine.httpHeaders, ...ri.httpHeaders},
        trustUntrustedCertificate: false,
        pinnedCertificateDERBase64: null,
      );
      running.value = true;
      result.value = null;
      final res = await ref.read(connectionTesterProvider).test(draft);
      if (!context.mounted) return;
      running.value = false;
      result.value = res;
    }

    return ConnectionTestView(running: running.value, result: result.value, onTest: run);
  }
}
