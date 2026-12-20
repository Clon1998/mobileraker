/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Back button for the header of a sheet that is stacked on another one, like an AppBar's implied back button.
/// A sheet at the root is closed by dragging it down or tapping outside, so it gets none.
class SheetBackButton extends StatelessWidget {
  const SheetBackButton({super.key});

  /// A [SheetBackButton] if the current sheet was pushed on top of another one, else null.
  static Widget? maybe(BuildContext context) =>
      ModalRoute.of(context)?.impliesAppBarDismissal == true ? const SheetBackButton() : null;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const BackButtonIcon(),
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: context.pop,
    );
  }
}
