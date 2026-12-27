/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Deletes the item of an item page, after asking, and goes back to the list. Deleting doesn't wait for the save bar:
/// it is its own, confirmed change, and unsaved edits of the item go with it.
class PrinterEditDeleteButton extends HookConsumerWidget {
  const PrinterEditDeleteButton({
    super.key,
    required this.label,
    required this.confirmTitle,
    required this.confirmBody,
    required this.onDelete,
    this.enabled = true,
  });

  final String label;
  final String confirmTitle;
  final String confirmBody;
  final Future<void> Function() onDelete;

  /// Off while the printer can't be written to.
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deleting = useState(false);
    final themeData = Theme.of(context);

    Future<void> delete() async {
      final res = await ref
          .read(dialogServiceProvider)
          .showDangerConfirm(title: confirmTitle, body: confirmBody, actionLabel: tr('general.delete'));
      if (res?.confirmed != true || !context.mounted) return;
      final snackBarService = ref.read(snackBarServiceProvider);
      final dialogService = ref.read(dialogServiceProvider);
      deleting.value = true;
      try {
        await onDelete();
        if (context.mounted) Navigator.of(context).pop(true);
      } catch (e, s) {
        talker.error('[PrinterEditDeleteButton] Deleting failed', e, s);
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
        if (context.mounted) deleting.value = false;
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: themeData.colorScheme.error,
          side: BorderSide(color: themeData.colorScheme.error.withValues(alpha: 0.5)),
          minimumSize: const Size.fromHeight(48),
        ),
        onPressed: enabled && !deleting.value ? delete : null,
        icon: deleting.value
            ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.delete_outline),
        label: Text(label),
      ),
    );
  }
}
