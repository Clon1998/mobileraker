/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/hive/machine.dart';
import 'package:common/service/app_router.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:common/util/misc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:mobileraker/routing/app_router.dart';
import 'package:mobileraker/util/validator/custom_form_builder_validators.dart';

import '../../components/http_headers_form_field.dart';
import '../../../setting/components/settings_tiles.dart';
import '../components/printer_edit_fields.dart';
import '../../components/ssl_settings_form_field.dart';
import '../components/connection_tester.dart';
import '../printer_edit_section.dart';
import 'phone_settings_section_form.dart';

/// Form field names of the connection page.
abstract final class ConnectionFields {
  static const name = 'name';
  static const address = 'address';
  static const apiKey = 'apiKey';
  static const timeout = 'timeout';
  static const ssl = 'ssl';
  static const headers = 'headers';

  static const all = [name, address, apiKey, timeout, ssl, headers];
}

/// Name, address, API key, timeout, SSL and HTTP headers, with a test of the entered values.
class ConnectionSection extends StatelessWidget {
  const ConnectionSection({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context) {
    return PhoneSettingsSectionForm(
      machineUUID: machineUUID,
      section: PrinterEditSection.connection,
      trackedFields: ConnectionFields.all,
      apply: (latest, values) => applyConnectionValues(latest, values),
      childrenBuilder: (context, initial) => [
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.general.group_printer'),
          children: [
            FormBuilderTextField(
              name: ConnectionFields.name,
              initialValue: initial.name,
              keyboardType: TextInputType.text,
              decoration: printerEditInputDecoration(label: tr('pages.printer_edit.general.displayname')),
              validator: FormBuilderValidators.required(),
            ),
            FormBuilderTextField(
              name: ConnectionFields.address,
              initialValue: initial.httpUri.toString(),
              keyboardType: TextInputType.url,
              decoration: printerEditInputDecoration(
                label: tr('pages.printer_edit.general.printer_addr'),
                hint: tr('pages.printer_edit.general.full_url'),
              ),
              validator: FormBuilderValidators.compose([
                FormBuilderValidators.required(),
                MobilerakerFormBuilderValidator.url(),
              ]),
            ),
          ],
        ),
        PrinterEditFieldGroup(
          title: tr('pages.printer_edit.general.group_access'),
          children: [
            _ApiKeyField(initialValue: initial.apiKey),
            FormBuilderTextField(
              name: ConnectionFields.timeout,
              initialValue: initial.timeout.toString(),
              keyboardType: const TextInputType.numberWithOptions(),
              decoration: printerEditInputDecoration(
                label: tr('pages.printer_edit.general.timeout_label'),
                helper: tr('pages.printer_edit.general.timeout_helper'),
                suffix: 's',
              ),
              valueTransformer: (String? text) => text?.let(int.tryParse) ?? 5,
              validator: FormBuilderValidators.compose([
                FormBuilderValidators.required(),
                FormBuilderValidators.integer(),
                FormBuilderValidators.min(0),
                FormBuilderValidators.max(600),
              ]),
            ),
            _TestConnection(initial: initial),
          ],
        ),
        _AdvancedGroup(initial: initial),
      ],
    );
  }
}

/// [machine] with the connection page's form [values].
Machine applyConnectionValues(Machine machine, Map<String, dynamic> values) {
  final ssl = values[ConnectionFields.ssl] as SslSettings?;
  return machine.copyWith(
    name: values[ConnectionFields.name] as String? ?? machine.name,
    httpUri: buildMoonrakerHttpUri(values[ConnectionFields.address] as String?) ?? machine.httpUri,
    apiKey: (values[ConnectionFields.apiKey] as String?)?.trim().let((it) => it.isEmpty ? null : it),
    timeout: values[ConnectionFields.timeout] as int? ?? machine.timeout,
    httpHeaders: values[ConnectionFields.headers] as Map<String, String>? ?? machine.httpHeaders,
    trustUntrustedCertificate: ssl?.trustSelfSigned ?? machine.trustUntrustedCertificate,
    pinnedCertificateDERBase64: ssl == null ? machine.pinnedCertificateDERBase64 : ssl.certificateDER,
  );
}

class _ApiKeyField extends ConsumerWidget {
  const _ApiKeyField({required this.initialValue});

  final String? initialValue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FormBuilderTextField(
      name: ConnectionFields.apiKey,
      initialValue: initialValue,
      keyboardType: TextInputType.text,
      decoration: printerEditInputDecoration(
        label: tr('pages.printer_edit.general.moonraker_api_key'),
        helper: tr('pages.printer_edit.general.moonraker_api_desc'),
      ).copyWith(
        suffixIcon: IconButton(
          tooltip: tr('pages.printer_edit.hub.scan_api_key'),
          icon: const Icon(Icons.qr_code_scanner),
          onPressed: () async {
            final form = FormBuilder.of(context);
            final res = await ref.read(goRouterProvider).pushNamed(AppRoute.qrScanner.name);
            if (res case Barcode(:final rawValue?)) form?.fields[ConnectionFields.apiKey]?.didChange(rawValue);
          },
        ),
      ),
    );
  }
}

/// Tests the values as entered, before they are saved.
class _TestConnection extends HookConsumerWidget {
  const _TestConnection({required this.initial});

  final Machine initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = useState(false);
    final result = useState<ConnectionTestResult?>(null);

    Future<void> run() async {
      final form = FormBuilder.of(context);
      if (form == null) return;
      final fieldsOk = [
        ConnectionFields.address,
        ConnectionFields.timeout,
      ].map((f) => form.fields[f]?.validate() ?? true).every((ok) => ok);
      if (!fieldsOk) return;
      final draft = applyConnectionValues(initial, {
        for (final f in ConnectionFields.all) f: form.fields[f]?.transformedValue,
      });
      running.value = true;
      result.value = null;
      final res = await ref.read(connectionTesterProvider).test(draft);
      if (!context.mounted) return;
      running.value = false;
      result.value = res;
    }

    return Padding(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: running.value ? null : run,
              icon: running.value
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.network_check),
              label: Text(
                tr(running.value ? 'pages.printer_edit.hub.testing' : 'pages.printer_edit.hub.test_connection'),
              ),
            ),
          ),
          AnimatedSize(
            duration: kThemeAnimationDuration,
            alignment: Alignment.topCenter,
            child: switch (result.value) {
              null => const SizedBox(width: double.infinity),
              ConnectionTestPassed(:final uri, :final latency, :final moonrakerVersion, :final klippyState) =>
                NoticeCard(
                  severity: NoticeSeverity.info,
                  icon: const Icon(Icons.check_circle_outline),
                  title: Text(
                    tr('pages.printer_edit.hub.test_passed', args: [uri.toString(), '${latency.inMilliseconds}']),
                  ),
                  body: Text(
                    [
                      if (moonrakerVersion != null)
                        tr('pages.printer_edit.hub.test_moonraker', args: [moonrakerVersion]),
                      if (klippyState != null) tr('pages.printer_edit.hub.test_klipper', args: [klippyState]),
                    ].join('\n'),
                  ),
                ),
              ConnectionTestUnauthorized() => NoticeCard(
                icon: const Icon(Icons.key_off_outlined),
                title: const Text('pages.printer_edit.hub.test_unauthorized').tr(),
                body: const Text('pages.printer_edit.hub.test_unauthorized_body').tr(),
              ),
              ConnectionTestFailed(:final uri, :final reason, :final timedOut, :final timeout) => NoticeCard(
                icon: const Icon(Icons.portable_wifi_off),
                title: Text(tr('pages.printer_edit.hub.test_failed', args: [uri.toString()])),
                body: Text(
                  timedOut
                      ? tr('pages.printer_edit.hub.test_timeout', args: ['${timeout.inSeconds}'])
                      : tr('pages.printer_edit.hub.test_failed_body', args: [reason]),
                ),
              ),
            },
          ),
        ],
      ),
    );
  }
}

/// SSL and HTTP headers, which few printers need: closed until opened, or open when something is set.
class _AdvancedGroup extends StatelessWidget {
  const _AdvancedGroup({required this.initial});

  final Machine initial;

  @override
  Widget build(BuildContext context) {
    final inUse =
        initial.httpHeaders.isNotEmpty || initial.trustUntrustedCertificate || initial.pinnedCertificateDERBase64 != null;
    return SettingsGroup(
      title: tr('pages.printer_edit.general.group_advanced'),
      children: [
        ExpansionTile(
          // Closed, the fields stay in the form, so their values are still saved.
          maintainState: true,
          initiallyExpanded: inUse,
          shape: const Border(),
          collapsedShape: const Border(),
          title: Text(tr('pages.printer_edit.general.advanced_title')),
          subtitle: Text(tr('pages.printer_edit.general.advanced_note')),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PrinterEditFieldLabel(tr('pages.printer_edit.ssl.title')),
            SslSettingsFormField(
              name: ConnectionFields.ssl,
              initialCertificateDER: initial.pinnedCertificateDERBase64,
              initialTrustSelfSigned: initial.trustUntrustedCertificate,
              showHeader: false,
            ),
            const SizedBox(height: 16),
            PrinterEditFieldLabel(tr('pages.printer_add.advanced_form.section_headers')),
            HttpHeadersFormField(name: ConnectionFields.headers, initialValue: initial.httpHeaders, showHeader: false),
          ],
        ),
      ],
    );
  }
}
