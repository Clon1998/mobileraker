/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:ui';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';

import '../../../setting/components/settings_tiles.dart';

/// One item in a [PrinterEditItemList]: a webcam, a preset or a macro group.
class PrinterEditItemRow {
  const PrinterEditItemRow({required this.id, required this.title, this.subtitle, this.problem});

  final String id;
  final String title;

  /// A one-line summary, e.g. "210 °C / 60 °C".
  final String? subtitle;

  /// What keeps the item from working, e.g. "Needs a stream URL". Shown instead of [subtitle], marked as an error.
  final String? problem;
}

/// [draft] ids in their order, then the [live] ids it doesn't know yet. Ids no longer in [live] are dropped.
List<String> mergeItemOrder(List<String>? draft, List<String> live) {
  if (draft == null) return live;
  final kept = draft.where(live.contains).toSet().toList();
  return [...kept, ...live.whereNot(kept.contains)];
}

/// The items of a printer edit page as rows that open a page per item, with drag to reorder and an Add row.
///
/// Items are edited and saved on their own pages, so the list always shows what is stored. Only the order is a draft:
/// the form field [name] holds the reordered ids, or null while the order is the stored one. Items added or removed
/// meanwhile join or leave the draft order, see [mergeItemOrder].
class PrinterEditItemList extends StatelessWidget {
  const PrinterEditItemList({
    super.key,
    required this.name,
    required this.rows,
    required this.onOpen,
    required this.addLabel,
    this.onAdd,
    this.title,
    this.note,
    this.empty,
  });

  final String name;

  /// The items in their stored order.
  final List<PrinterEditItemRow> rows;
  final ValueChanged<String> onOpen;
  final String addLabel;

  /// Null when nothing can be added, e.g. while the printer is offline.
  final VoidCallback? onAdd;
  final String? title;
  final String? note;

  /// Shown in place of the list and the add row while there are no items, see [PrinterEditEmptyState]. It brings its
  /// own add button.
  final Widget? empty;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final liveIds = [for (final row in rows) row.id];

    return FormBuilderField<List<String>>(
      name: name,
      builder: (field) {
        final enabled = field.widget.enabled && (FormBuilder.of(context)?.enabled ?? true);
        final order = mergeItemOrder(field.value, liveIds);
        final byId = {for (final row in rows) row.id: row};

        void onReorder(int oldIndex, int newIndex) {
          if (oldIndex < newIndex) newIndex -= 1;
          final next = [...order];
          next.insert(newIndex, next.removeAt(oldIndex));
          // Back to the stored order is no change.
          field.didChange(const ListEquality<String>().equals(next, liveIds) ? null : next);
        }

        if (rows.isEmpty && empty != null) {
          return SettingsGroup(title: title, note: note, children: [empty!]);
        }

        return SettingsGroup(
          title: title,
          note: note,
          children: [
            ReorderableListView(
              buildDefaultDragHandles: false,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              onReorder: onReorder,
              onReorderStart: (_) => FocusScope.of(context).unfocus(),
              proxyDecorator: (child, _, animation) => AnimatedBuilder(
                animation: animation,
                builder: (context, c) => Material(
                  elevation: lerpDouble(0, 6, Curves.easeInOut.transform(animation.value))!,
                  color: themeData.colorScheme.surfaceContainerHigh,
                  child: c,
                ),
                child: child,
              ),
              children: [
                for (final (index, id) in order.indexed)
                  _Row(
                    key: ValueKey(id),
                    index: index,
                    row: byId[id]!,
                    reorderable: enabled && order.length > 1,
                    onTap: () => onOpen(id),
                  ),
              ],
            ),
            ListTile(
              enabled: enabled && onAdd != null,
              leading: const Icon(Icons.add),
              title: Text(addLabel),
              onTap: onAdd,
            ),
          ],
        );
      },
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.index, required this.row, required this.reorderable, required this.onTap});

  final int index;
  final PrinterEditItemRow row;
  final bool reorderable;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final problem = row.problem;
    return ListTile(
      leading: ReorderableDragStartListener(
        index: index,
        enabled: reorderable,
        child: Icon(Icons.drag_handle, color: reorderable ? null : themeData.disabledColor),
      ),
      title: Text(row.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: problem != null
          ? Row(
              spacing: 4,
              children: [
                Icon(Icons.error_outline, size: 16, color: themeData.colorScheme.error),
                Flexible(
                  child: Text(problem, style: TextStyle(color: themeData.colorScheme.error)),
                ),
              ],
            )
          : row.subtitle == null
          ? null
          : Text(row.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// [items] in the [order] of a [PrinterEditItemList] (null keeps them as they are).
List<T> applyItemOrder<T>(List<T> items, List<String>? order, String Function(T) idOf) {
  if (order == null) return items;
  final byId = {for (final item in items) idOf(item): item};
  return [for (final id in mergeItemOrder(order, byId.keys.toList())) byId[id] as T];
}
