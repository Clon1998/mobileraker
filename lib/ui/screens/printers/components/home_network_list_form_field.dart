/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/misc_providers.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:common/util/logger.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../edit/components/printer_edit_fields.dart';

/// The Wi-Fi names of the printer's home network, edited right in the list. On one of them the app connects locally.
class HomeNetworkListFormField extends HookConsumerWidget {
  const HomeNetworkListFormField({super.key, required this.name, this.initialValue = const []});

  final String name;
  final List<String> initialValue;

  /// The longest name Wi-Fi allows, in bytes.
  static const maxSsidBytes = 32;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Index of the name being edited, -1 for a new one.
    final editing = useState<int?>(null);
    final fetching = useState(false);

    return FormBuilderField<List<String>>(
      name: name,
      initialValue: initialValue,
      builder: (field) {
        final enabled = field.widget.enabled && (FormBuilder.of(context)?.enabled ?? true);
        final ssids = field.value ?? [];
        final idle = enabled && editing.value == null && !fetching.value;

        void store(int? index, String ssid) {
          final updated = [...ssids];
          if (index == null) {
            updated.add(ssid);
          } else {
            updated[index] = ssid;
          }
          field.didChange(List.unmodifiable(updated));
          editing.value = null;
        }

        Future<void> addCurrent() async {
          fetching.value = true;
          String? wifiName;
          try {
            wifiName = await ref.read(networkInfoServiceProvider).getWifiName();
          } catch (e, s) {
            // E.g. no permission or no Wi-Fi hardware: the warning below explains it.
            talker.warning('[HomeNetworkListFormField] Reading the Wi-Fi name failed', e, s);
          }
          if (!context.mounted || !field.mounted) return;
          fetching.value = false;
          final current = field.value ?? [];
          if (wifiName?.isNotEmpty != true) {
            ref
                .read(snackBarServiceProvider)
                .show(
                  SnackBarConfig(
                    type: SnackbarType.warning,
                    title: tr('pages.printer_edit.local_ssid.error_fetching_snackbar.title'),
                    message: tr('pages.printer_edit.local_ssid.error_fetching_snackbar.body'),
                  ),
                );
          } else if (current.contains(wifiName)) {
            ref
                .read(snackBarServiceProvider)
                .show(SnackBarConfig(title: tr('pages.printer_edit.local_ssid.already_added', args: [wifiName!])));
          } else {
            field.didChange(List.unmodifiable([...current, wifiName!]));
          }
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ssids.isEmpty && editing.value != -1)
              ListTile(
                leading: const Icon(Icons.wifi_off_outlined),
                title: const Text('pages.printer_edit.local_ssid.no_ssids').tr(),
              ),
            for (final (index, ssid) in ssids.indexed)
              if (editing.value == index)
                _SsidEditor(
                  key: ValueKey('edit-$ssid'),
                  initial: ssid,
                  taken: {...ssids}..remove(ssid),
                  onDone: (v) => store(index, v),
                  onCancel: () => editing.value = null,
                )
              else
                ListTile(
                  enabled: enabled,
                  leading: const Icon(Icons.wifi),
                  title: Text(ssid),
                  onTap: (() => editing.value = index).only(idle),
                  trailing: IconButton(
                    tooltip: tr('general.remove'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: (() => field.didChange(List.unmodifiable([...ssids]..removeAt(index)))).only(enabled),
                  ),
                ),
            if (editing.value == -1)
              _SsidEditor(
                key: const ValueKey('new'),
                taken: ssids.toSet(),
                onDone: (v) => store(null, v),
                onCancel: () => editing.value = null,
              ),
            if (editing.value == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: addCurrent.only(idle),
                      icon: fetching.value
                          ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.wifi_find_outlined),
                      label: const Text('pages.printer_edit.local_ssid.add_current').tr(),
                    ),
                    TextButton.icon(
                      onPressed: (() => editing.value = -1).only(idle),
                      icon: const Icon(Icons.add),
                      label: const Text('pages.printer_edit.local_ssid.add_manually').tr(),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// One Wi-Fi name, checked before it goes into the list.
class _SsidEditor extends HookWidget {
  const _SsidEditor({super.key, this.initial, required this.taken, required this.onDone, required this.onCancel});

  final String? initial;
  final Set<String> taken;
  final ValueChanged<String> onDone;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final controller = useTextEditingController(text: initial);
    final error = useState<String?>(null);

    // Wi-Fi names may start or end with spaces, so they are kept as typed.
    String? validate(String ssid) {
      if (ssid.trim().isEmpty) return FormBuilderValidators.required<String>()('');
      if (utf8Length(ssid) > HomeNetworkListFormField.maxSsidBytes) {
        return tr('pages.printer_edit.local_ssid.too_long', args: ['${HomeNetworkListFormField.maxSsidBytes}']);
      }
      if (taken.contains(ssid)) return tr('pages.printer_edit.local_ssid.already_added', args: [ssid]);
      return null;
    }

    void submit() {
      error.value = validate(controller.text);
      if (error.value == null) onDone(controller.text);
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          TextField(
            controller: controller,
            autofocus: true,
            onSubmitted: (_) => submit(),
            onChanged: (v) {
              if (error.value != null) error.value = validate(v);
            },
            decoration: printerEditInputDecoration(
              label: tr('pages.printer_edit.local_ssid.dialog.label'),
            ).copyWith(errorText: error.value),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: 8,
            children: [
              TextButton(onPressed: onCancel, child: const Text('general.cancel').tr()),
              FilledButton.tonal(onPressed: submit, child: Text(tr(initial == null ? 'general.add' : 'general.apply'))),
            ],
          ),
        ],
      ),
    );
  }
}

int utf8Length(String s) => s.runes.fold(0, (n, r) => n + (r < 0x80 ? 1 : r < 0x800 ? 2 : r < 0x10000 ? 3 : 4));
