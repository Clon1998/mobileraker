/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:math';

import 'package:common/data/model/macro_prompt.dart';
import 'package:common/service/moonraker/macro_prompt_service.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/ui/dialog/mobileraker_dialog.dart';
import 'package:common/ui/theme/theme_pack.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Shows the macro prompt (`// action:prompt_*`) of the machine in [DialogRequest.data].
///
/// Follows the prompt while it is open: a new prompt replaces the content, and the dialog closes itself once the
/// printer closed the prompt or the user selected another printer.
class MacroPromptDialog extends HookConsumerWidget {
  const MacroPromptDialog({
    super.key,
    required this.request,
    required this.completer,
  });

  final DialogRequest request;
  final DialogCompleter completer;

  String get machineUUID => request.data as String;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(macroPromptProvider(machineUUID));
    final service = ref.watch(macroPromptServiceProvider(machineUUID));

    final completed = useRef(false);
    void complete() {
      if (completed.value) return;
      completed.value = true;
      // Not synchronously: the completer pops the dialog route, which must not happen while a provider notifies
      Future.microtask(() => completer(DialogResponse()));
    }

    ref.listen(macroPromptProvider(machineUUID), (_, next) {
      if (next == null) complete();
    });
    // The prompt stays open on the printer, the watcher shows it again once the user switches back
    ref.listen(selectedMachineProvider, (_, next) {
      final selected = next.value;
      if (selected != null && selected.uuid != machineUUID) complete();
    });

    // Keeps the last prompt on screen while the dialog animates out
    final lastPrompt = useRef(current);
    if (current != null) lastPrompt.value = current;
    final prompt = lastPrompt.value;
    if (prompt == null) return const SizedBox.shrink();

    final closeLabel = MaterialLocalizations.of(context).closeButtonLabel;
    // No second close button if the macro brings its own
    final showClose =
        !prompt.buttons.any((b) => b.closesPrompt) &&
        !prompt.footerButtons.any(
          (b) => b.label.toLowerCase() == closeLabel.toLowerCase(),
        );

    final themeData = Theme.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) service.close(prompt);
      },
      child: MobilerakerDialog(
        footer: OverflowBar(
          spacing: 4,
          overflowSpacing: 4,
          alignment: MainAxisAlignment.end,
          overflowAlignment: OverflowBarAlignment.end,
          children: [
            if (showClose)
              TextButton(
                onPressed: () => service.close(prompt),
                child: Text(closeLabel),
              ),
            for (final button in prompt.footerButtons)
              _PromptButton(
                button: button,
                onPressed: () => service.press(button),
              ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              prompt.title.isNotEmpty
                  ? prompt.title
                  : tr('dialogs.macro_prompt.fallback_title'),
              style: themeData.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    for (final item in prompt.items)
                      switch (item) {
                        MacroPromptText(:final text) => Text(text),
                        MacroPromptSingleButton(:final button) => _PromptButton(
                          button: button,
                          onPressed: () => service.press(button),
                        ),
                        MacroPromptButtonGroup(:final buttons) =>
                          _PromptButtonGroup(
                            buttons: buttons,
                            onPressed: service.press,
                          ),
                      },
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row of buttons that share the width equally and wrap if they do not fit (like Mainsail/Fluidd).
class _PromptButtonGroup extends StatelessWidget {
  const _PromptButtonGroup({required this.buttons, required this.onPressed});

  static const double _spacing = 8;
  static const double _minButtonWidth = 110;

  final List<MacroPromptButton> buttons;
  final void Function(MacroPromptButton) onPressed;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final perRow = max(
          1,
          min(
            buttons.length,
            ((maxWidth + _spacing) / (_minButtonWidth + _spacing)).floor(),
          ),
        );
        final width = (maxWidth - (perRow - 1) * _spacing) / perRow;

        return Wrap(
          spacing: _spacing,
          runSpacing: _spacing,
          children: [
            for (final button in buttons)
              SizedBox(
                width: width,
                child: _PromptButton(
                  button: button,
                  onPressed: () => onPressed(button),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PromptButton extends StatelessWidget {
  const _PromptButton({required this.button, required this.onPressed});

  final MacroPromptButton button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = _resolveColors(Theme.of(context), button.color);
    final child = Text(button.label, textAlign: TextAlign.center);

    if (colors == null) {
      return FilledButton.tonal(onPressed: onPressed, child: child);
    }
    final (background, foreground) = colors;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
      ),
      child: child,
    );
  }

  /// The background and foreground color for [color], or null for the default style.
  static (Color, Color)? _resolveColors(
    ThemeData themeData,
    MacroPromptColor color,
  ) {
    final colorScheme = themeData.colorScheme;
    final customColors = themeData.extension<CustomColors>();

    return switch (color) {
      MacroPromptColorNone() => null,
      MacroPromptColorTheme(color: MacroPromptThemeColor.primary) => (
        colorScheme.primary,
        colorScheme.onPrimary,
      ),
      MacroPromptColorTheme(color: MacroPromptThemeColor.secondary) => (
        colorScheme.secondary,
        colorScheme.onSecondary,
      ),
      MacroPromptColorTheme(color: MacroPromptThemeColor.info) => _withFallback(
        customColors?.info,
        customColors?.onInfo,
        Colors.lightBlue,
      ),
      MacroPromptColorTheme(color: MacroPromptThemeColor.warning) =>
        _withFallback(
          customColors?.warning,
          customColors?.onWarning,
          Colors.orange,
        ),
      MacroPromptColorTheme(color: MacroPromptThemeColor.error) => (
        customColors?.danger ?? colorScheme.error,
        customColors?.onDanger ?? colorScheme.onError,
      ),
      MacroPromptColorCustom(:final argb) => _withFallback(
        null,
        null,
        Color(argb),
      ),
    };
  }

  static (Color, Color) _withFallback(
    Color? background,
    Color? foreground,
    Color fallback,
  ) {
    final bg = background ?? fallback;
    return (bg, foreground ?? _readableOn(bg));
  }

  /// Dark text on light colors, white text on dark ones (like Mainsail does for custom colors).
  static Color _readableOn(Color background) {
    return background.computeLuminance() > 0.5
        ? const Color(0xFF212121)
        : Colors.white;
  }
}
