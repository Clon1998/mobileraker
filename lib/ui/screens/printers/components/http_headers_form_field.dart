/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/util/extensions/object_extension.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:mobileraker/ui/screens/printers/components/section_header.dart';

import '../edit/components/printer_edit_fields.dart';

/// HTTP headers sent with every request to the printer. Headers are added and changed right in the list.
class HttpHeadersFormField extends HookWidget {
  const HttpHeadersFormField({super.key, this.initialValue = const {}, required this.name, this.showHeader = true});

  final String name;
  final Map<String, String> initialValue;

  /// The section header with its own Add button. Without it, Add sits below the list.
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    // The header being edited: '' for a new one.
    final editing = useState<String?>(null);

    return FormBuilderField<Map<String, String>>(
      name: name,
      initialValue: initialValue,
      builder: (FormFieldState<Map<String, String>> field) {
        final enabled = field.widget.enabled && (FormBuilder.of(context)?.enabled ?? true);
        final headers = field.value ?? {};

        void store(String? oldKey, MapEntry<String, String> entry) {
          // An edited header keeps its place, a new one goes last.
          final updated = oldKey == null || !headers.containsKey(oldKey)
              ? {...headers, entry.key: entry.value}
              : {
                  for (final e in headers.entries)
                    if (e.key == oldKey) entry.key: entry.value else e.key: e.value,
                };
          field.didChange(Map.unmodifiable(updated));
          editing.value = null;
        }

        final addButton = TextButton.icon(
          onPressed: (() => editing.value = '').only(enabled && editing.value == null),
          icon: const Icon(Icons.add),
          label: const Text('general.add').tr(),
        );

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showHeader)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SectionHeader(title: tr('pages.printer_add.advanced_form.section_headers')),
                  addButton,
                ],
              ),
            if (headers.isEmpty && editing.value != '')
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  tr('pages.printer_add.advanced_form.empty_headers'),
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            for (final MapEntry(:key, :value) in headers.entries)
              if (editing.value == key)
                _HeaderEditor(
                  key: ValueKey('edit-$key'),
                  initial: MapEntry(key, value),
                  taken: headers.keys.where((k) => k != key).toSet(),
                  onDone: (entry) => store(key, entry),
                  onCancel: () => editing.value = null,
                )
              else
                _HttpHeader(
                  header: key,
                  value: value,
                  onDelete: (() => field.didChange(Map.unmodifiable({...headers}..remove(key)))).only(enabled),
                  onTap: (() => editing.value = key).only(enabled && editing.value == null),
                ),
            if (editing.value == '')
              _HeaderEditor(
                key: const ValueKey('new'),
                taken: headers.keys.toSet(),
                onDone: (entry) => store(null, entry),
                onCancel: () => editing.value = null,
              ),
            if (!showHeader && editing.value == null) Align(alignment: AlignmentDirectional.centerStart, child: addButton),
          ],
        );
      },
    );
  }
}

/// Name and value of one header, checked before it goes into the list.
class _HeaderEditor extends HookWidget {
  const _HeaderEditor({super.key, this.initial, required this.taken, required this.onDone, required this.onCancel});

  final MapEntry<String, String>? initial;

  /// Names of the other headers.
  final Set<String> taken;
  final ValueChanged<MapEntry<String, String>> onDone;
  final VoidCallback onCancel;

  static final _invalidName = RegExp(r'''[\s:()<>@,;"/\[\]?={}\\]|[^\x21-\x7e]''');

  @override
  Widget build(BuildContext context) {
    final nameController = useTextEditingController(text: initial?.key);
    final valueController = useTextEditingController(text: initial?.value);
    final nameError = useState<String?>(null);

    String? validateName(String raw) {
      final name = raw.trim();
      if (name.isEmpty) return FormBuilderValidators.required<String>()(name);
      if (_invalidName.hasMatch(name)) return tr('components.http_headers.invalid_name');
      if (taken.any((k) => k.toLowerCase() == name.toLowerCase())) return tr('components.http_headers.duplicate');
      return null;
    }

    void submit() {
      final error = validateName(nameController.text);
      nameError.value = error;
      if (error != null) return;
      onDone(MapEntry(nameController.text.trim(), valueController.text.trim()));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          TextField(
            controller: nameController,
            autofocus: true,
            textInputAction: TextInputAction.next,
            onChanged: (v) {
              // A shown error follows every key; a new one waits for Done.
              if (nameError.value != null) nameError.value = validateName(v);
            },
            decoration: printerEditInputDecoration(
              label: tr('dialogs.http_header.header'),
              hint: 'X-Api-Token',
            ).copyWith(errorText: nameError.value),
          ),
          TextField(
            controller: valueController,
            onSubmitted: (_) => submit(),
            decoration: printerEditInputDecoration(label: tr('dialogs.http_header.value')),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: 8,
            children: [
              TextButton(onPressed: onCancel, child: const Text('general.cancel').tr()),
              FilledButton.tonal(onPressed: submit, child: const Text('general.apply').tr()),
            ],
          ),
        ],
      ),
    );
  }
}

class _HttpHeader extends StatelessWidget {
  const _HttpHeader({required this.header, required this.value, this.onTap, this.onDelete});

  final String header;
  final String value;
  final VoidCallback? onDelete;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      title: Text(header),
      subtitle: Text(
        value.isEmpty ? tr('components.http_headers.empty_value') : value,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: printerEditGCodeStyle(context)?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
      ),
      trailing: IconButton(
        tooltip: tr('general.remove'),
        onPressed: onDelete,
        icon: const Icon(Icons.delete_outline),
      ),
    );
  }
}
