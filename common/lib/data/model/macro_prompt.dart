/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:freezed_annotation/freezed_annotation.dart';

part 'macro_prompt.freezed.dart';

/// A Klipper macro prompt (`// action:prompt_*` host protocol), as shown by Mainsail and Fluidd.
///
/// Built by `MacroPromptParser` from the lines between `prompt_begin` and the last `prompt_show`.
@freezed
sealed class MacroPrompt with _$MacroPrompt {
  const factory MacroPrompt({
    /// The headline of `prompt_begin`, can be empty.
    required String title,

    /// Text, buttons and button groups, in the order they were sent.
    @Default([]) List<MacroPromptItem> items,

    /// The `prompt_footer_button`s, in the order they were sent.
    @Default([]) List<MacroPromptButton> footerButtons,

    /// Identifies this prompt: the gcode store time of its `prompt_begin` line.
    required double openedAt,
  }) = _MacroPrompt;

  const MacroPrompt._();

  /// All buttons of the prompt: body (also inside groups) and footer.
  Iterable<MacroPromptButton> get buttons sync* {
    for (final item in items) {
      switch (item) {
        case MacroPromptSingleButton(:final button):
          yield button;
        case MacroPromptButtonGroup(:final buttons):
          yield* buttons;
        case MacroPromptText():
          break;
      }
    }
    yield* footerButtons;
  }
}

@freezed
sealed class MacroPromptItem with _$MacroPromptItem {
  const factory MacroPromptItem.text(String text) = MacroPromptText;

  const factory MacroPromptItem.button(MacroPromptButton button) =
      MacroPromptSingleButton;

  const factory MacroPromptItem.group(List<MacroPromptButton> buttons) =
      MacroPromptButtonGroup;
}

@freezed
sealed class MacroPromptButton with _$MacroPromptButton {
  const factory MacroPromptButton({
    required String label,

    /// The gcode sent when the button is pressed. Falls back to the label, like the protocol defines.
    required String gcode,
    @Default(MacroPromptColor.none()) MacroPromptColor color,
  }) = _MacroPromptButton;

  const MacroPromptButton._();

  /// If the button closes the prompt itself, e.g. `RESPOND TYPE=command MSG="action:prompt_end"`.
  bool get closesPrompt => gcode.contains('action:prompt_end');
}

/// The theme colors the protocol names.
enum MacroPromptThemeColor { primary, secondary, info, warning, error }

@freezed
sealed class MacroPromptColor with _$MacroPromptColor {
  /// No (or an unknown) color: the default button style.
  const factory MacroPromptColor.none() = MacroPromptColorNone;

  /// One of the theme colors of the protocol.
  const factory MacroPromptColor.theme(MacroPromptThemeColor color) =
      MacroPromptColorTheme;

  /// Any other color the macro sent, e.g. `#ff8800`, `00aa55` or `purple`, as 32 bit ARGB.
  const factory MacroPromptColor.custom(int argb) = MacroPromptColorCustom;
}
