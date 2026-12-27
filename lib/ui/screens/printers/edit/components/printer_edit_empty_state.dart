/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';

import '../../../setting/components/settings_category_avatar.dart';
import '../printer_edit_section.dart';

/// What an empty list of [section] shows: the section's icon in its hub colors, a title, one line on what the list
/// is for and, if something can be added, one button for it.
class PrinterEditEmptyState extends StatelessWidget {
  const PrinterEditEmptyState({
    super.key,
    required this.section,
    required this.title,
    required this.body,
    this.icon,
    this.actionLabel,
    this.onAction,
  });

  final PrinterEditSection section;

  /// Defaults to the section's icon.
  final IconData? icon;
  final String title;
  final String body;

  /// Without a label there is no button. A label without [onAction] shows a disabled button, e.g. while offline.
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final label = actionLabel;
    // Like the add row it replaces, the button follows the form, e.g. while the printer is offline.
    final enabled = FormBuilder.of(context)?.enabled ?? true;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SettingsCategoryAvatar(icon: icon ?? section.icon, seedColor: section.seedColor, radius: 36),
          const SizedBox(height: 16),
          Text(title, style: themeData.textTheme.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            body,
            style: themeData.textTheme.bodyMedium?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          if (label != null) ...[
            const SizedBox(height: 20),
            FilledButton.tonalIcon(
              onPressed: enabled ? onAction : null,
              icon: const Icon(Icons.add),
              label: Text(label),
            ),
          ],
        ],
      ),
    );
  }
}
