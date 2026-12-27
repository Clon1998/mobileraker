/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:flutter/material.dart';

import '../../../setting/components/settings_tiles.dart';

/// A group of fields on a printer edit page: a title, an optional note and a card, like the groups on the settings
/// page, with room around the fields.
class PrinterEditFieldGroup extends StatelessWidget {
  const PrinterEditFieldGroup({super.key, this.title, this.note, this.notice, required this.children});

  final String? title;

  /// One short line on what the group is for, instead of a helper text under every field.
  final String? note;
  final Widget? notice;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SettingsGroup(
      title: title,
      note: note,
      notice: notice,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: children),
        ),
      ],
    );
  }
}

/// Two fields next to each other, e.g. a distance and its speed.
class PrinterEditFieldPair extends StatelessWidget {
  const PrinterEditFieldPair({super.key, required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Expanded(child: first),
        Expanded(child: second),
      ],
    );
  }
}

/// A small heading inside a field group, for a second set of inputs in the same card.
class PrinterEditFieldLabel extends StatelessWidget {
  const PrinterEditFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return Text(text, style: themeData.textTheme.labelLarge?.copyWith(color: themeData.colorScheme.onSurfaceVariant));
  }
}

/// The look of a text field on the printer edit pages: outlined, with the unit inside the field.
InputDecoration printerEditInputDecoration({String? label, String? suffix, String? hint, String? helper}) {
  return InputDecoration(
    labelText: label,
    suffixText: suffix,
    hintText: hint,
    helperText: helper,
    helperMaxLines: 3,
    errorMaxLines: 3,
    border: const OutlineInputBorder(),
  );
}

/// G-code is easier to read in a monospace font.
TextStyle? printerEditGCodeStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodyMedium?.copyWith(fontFamily: 'monospace');
