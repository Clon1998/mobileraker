/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// Leading button of a sheet header, like an AppBar's implied leading: back to the sheet below while stacked on
/// another one, close at the root.
class SheetBackButton extends StatelessWidget {
  const SheetBackButton({super.key, required this.close});

  /// Shows a close icon: the sheet is the first one, popping it closes the modal.
  final bool close;

  /// The button for the current sheet page, null outside of a sheet (e.g. a header reused in a page).
  static Widget? maybe(BuildContext context) {
    if (context.findAncestorWidgetOfExactType<PagedSheet>() == null) return null;
    return SheetBackButton(close: ModalRoute.of(context)?.impliesAppBarDismissal != true);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return IconButton(
      icon: close ? const Icon(Icons.close) : const BackButtonIcon(),
      tooltip: close ? localizations.closeButtonTooltip : localizations.backButtonTooltip,
      onPressed: context.pop,
    );
  }
}
