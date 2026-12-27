/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:flutter/widgets.dart';

/// Present when a section is shown next to the hub (list-detail layout) instead of as its own page.
class PrinterEditScope extends InheritedWidget {
  const PrinterEditScope({super.key, required this.dirty, required this.onSaved, required super.child});

  /// Whether the shown section has unsaved changes. Set by the section's form.
  final ValueNotifier<bool> dirty;

  /// Called after the section saved, so the pane can start over from the saved values.
  final VoidCallback onSaved;

  static PrinterEditScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PrinterEditScope>();

  @override
  bool updateShouldNotify(PrinterEditScope oldWidget) => dirty != oldWidget.dirty || onSaved != oldWidget.onSaved;
}
