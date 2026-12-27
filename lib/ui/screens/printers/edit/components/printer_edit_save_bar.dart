/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

/// "Unsaved changes · Discard · Save", slid in at the bottom of a printer settings page once something changed.
class PrinterEditSaveBar extends StatelessWidget {
  const PrinterEditSaveBar({
    super.key,
    required this.visible,
    required this.onPrinter,
    required this.saving,
    required this.hasErrors,
    required this.onDiscard,
    required this.onSave,
    this.blockedReason,
  });

  final bool visible;

  /// Whether the page saves to the printer (for every device) or on this phone.
  final bool onPrinter;
  final bool saving;
  final bool hasErrors;

  /// Why saving isn't possible right now. Disables Save.
  final String? blockedReason;
  final VoidCallback onDiscard;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: kThemeAnimationDuration,
      transitionBuilder: (child, animation) => SizeTransition(
        sizeFactor: animation,
        alignment: Alignment.topCenter,
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: visible ? _bar(context) : const SizedBox(width: double.infinity),
    );
  }

  Widget _bar(BuildContext context) {
    final themeData = Theme.of(context);
    final blocked = blockedReason != null;
    final title = switch ((blocked, hasErrors)) {
      (true, _) => blockedReason!,
      (_, true) => tr('pages.printer_edit.hub.fix_fields'),
      _ => tr('pages.printer_edit.hub.unsaved_changes'),
    };

    return Material(
      key: const ValueKey('printer-edit-save-bar'),
      color: themeData.colorScheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: themeData.textTheme.titleSmall),
                    Text(
                      tr(
                        onPrinter ? 'pages.printer_edit.hub.saves_on_printer' : 'pages.printer_edit.hub.saves_on_phone',
                      ),
                      style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              TextButton(onPressed: saving ? null : onDiscard, child: const Text('general.discard').tr()),
              FilledButton(
                onPressed: saving || blocked ? null : onSave,
                child: AnimatedSwitcher(
                  duration: kThemeAnimationDuration,
                  child: saving
                      ? SizedBox.square(
                          key: const ValueKey('saving'),
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: themeData.colorScheme.onSurface.withValues(alpha: 0.38),
                          ),
                        )
                      : const Text('general.save', key: ValueKey('save')).tr(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
