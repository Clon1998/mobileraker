/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:flutter/widgets.dart';

/// Present when a section is shown next to the hub (list-detail layout) instead of as its own page.
class PrinterEditScope extends InheritedWidget {
  const PrinterEditScope({
    super.key,
    required this.dirty,
    required this.onSaved,
    required this.rememberSaved,
    this.saved,
    required super.child,
  });

  /// Whether the shown section has unsaved changes. Set by the section's form.
  final ValueNotifier<bool> dirty;

  /// Called after the section saved, so the pane can start over from the saved values.
  final VoidCallback onSaved;

  /// Stores what the section just wrote, before [onSaved]. The providers may still hold the old value while they
  /// reload, so the new pane starts from this one ([saved]) instead.
  final ValueSetter<Object> rememberSaved;

  /// What the shown section wrote with its last save, if it saved since it was selected.
  final Object? saved;

  static PrinterEditScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PrinterEditScope>();

  @override
  bool updateShouldNotify(PrinterEditScope oldWidget) =>
      dirty != oldWidget.dirty ||
      onSaved != oldWidget.onSaved ||
      rememberSaved != oldWidget.rememberSaved ||
      saved != oldWidget.saved;
}
