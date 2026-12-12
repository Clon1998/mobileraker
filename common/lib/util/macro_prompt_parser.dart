/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/console/gcode_store_entry.dart';
import 'package:common/data/enums/console_entry_type_enum.dart';
import 'package:common/data/model/macro_prompt.dart';

/// One parsed `// action:prompt_<type> <argument>` line.
typedef MacroPromptLine = ({String type, String argument});

/// Parses Klipper macro prompts (`// action:prompt_*`), following what Mainsail and Fluidd do:
///
/// * `prompt_begin <title>` starts a new prompt and replaces any previous one.
/// * `prompt_text`, `prompt_button`, `prompt_button_group_start/end` and `prompt_footer_button` add content.
/// * `prompt_show` shows everything sent since the begin. Content sent after a show only appears after the next show.
/// * `prompt_end` closes the prompt.
///
/// A new begin keeps the previous prompt visible until its own show, so a prompt that replaces another one swaps its
/// content instead of closing first. Unknown commands and malformed lines are ignored.
abstract final class MacroPromptParser {
  static const String linePrefix = '// action:prompt_';

  static final RegExp _lineExp = RegExp(r'^// action:prompt_(\S+)(?:\s(.*))?$');

  static final RegExp _hexExp = RegExp(
    r'^#?([0-9a-f]{3,4}|[0-9a-f]{6}|[0-9a-f]{8})$',
  );

  /// If [message] (a gcode response) is a macro prompt line.
  static bool isPromptLine(String message) => message.startsWith(linePrefix);

  /// Parses one line. Returns null if it is not a macro prompt line.
  static MacroPromptLine? parseLine(String line) {
    final match = _lineExp.firstMatch(line.trimRight());
    if (match == null) return null;
    return (type: match.group(1)!, argument: (match.group(2) ?? '').trim());
  }

  /// The prompt that is open after [entries] (oldest first, e.g. Moonraker's gcode store), or null if none is.
  ///
  /// Only scans back to the last prompt boundary, so it is cheap to call on every new entry.
  static MacroPrompt? fromHistory(List<GCodeStoreEntry> entries) {
    // Lines after the begin that is currently looked at, newest first
    var segment = <MacroPromptLine>[];

    for (var i = entries.length - 1; i >= 0; i--) {
      final entry = entries[i];
      if (entry.type == ConsoleEntryType.command ||
          entry.type == ConsoleEntryType.batchCommand) {
        continue;
      }
      if (!entry.message.contains(linePrefix)) continue;

      final lines = entry.message.split('\n');
      for (var j = lines.length - 1; j >= 0; j--) {
        final line = parseLine(lines[j]);
        if (line == null) continue;

        switch (line.type) {
          case 'end':
            return null;
          case 'begin':
            final prompt = _build(
              line.argument,
              entry.time,
              segment.reversed.toList(),
            );
            if (prompt != null) return prompt;
            // This begin was not shown yet, the previous prompt (if any) stays visible until it is
            segment = [];
          default:
            segment.add(line);
        }
      }
    }
    return null;
  }

  /// Builds the prompt from the [lines] after its begin (oldest first), up to the last show.
  static MacroPrompt? _build(
    String title,
    double openedAt,
    List<MacroPromptLine> lines,
  ) {
    final lastShow = lines.lastIndexWhere((l) => l.type == 'show');
    if (lastShow < 0) return null;

    final items = <MacroPromptItem>[];
    final footerButtons = <MacroPromptButton>[];
    List<MacroPromptButton>? group;

    for (final line in lines.take(lastShow)) {
      switch (line.type) {
        case 'text':
          items.add(MacroPromptItem.text(line.argument));
        case 'button':
          final button = parseButton(line.argument);
          if (button == null) break;
          if (group != null) {
            group.add(button);
          } else {
            items.add(MacroPromptItem.button(button));
          }
        case 'button_group_start':
          group ??= [];
        case 'button_group_end':
          if (group != null && group.isNotEmpty) {
            items.add(MacroPromptItem.group(List.unmodifiable(group)));
          }
          group = null;
        case 'footer_button':
          final button = parseButton(line.argument);
          if (button != null) footerButtons.add(button);
      }
    }
    // A group that was not closed before the show is shown as single buttons (like Mainsail)
    if (group != null) items.addAll(group.map(MacroPromptItem.button));

    return MacroPrompt(
      title: title,
      items: List.unmodifiable(items),
      footerButtons: List.unmodifiable(footerButtons),
      openedAt: openedAt,
    );
  }

  /// Parses `<label>|<gcode?>|<color?>`. The gcode defaults to the label. Returns null if both are empty.
  static MacroPromptButton? parseButton(String argument) {
    final parts = argument.split('|');
    final label = parts[0].trim();
    var gcode = parts.length > 1 ? parts[1].trim() : '';
    if (gcode.isEmpty) gcode = label;
    if (gcode.isEmpty) return null;

    return MacroPromptButton(
      label: label,
      gcode: gcode,
      color: parts.length > 2
          ? parseColor(parts[2])
          : const MacroPromptColor.none(),
    );
  }

  /// Parses a button color: a theme color name, a hex color (with or without `#`, 3/4/6/8 digits, CSS order with the
  /// alpha last) or a basic CSS color name. Anything else is [MacroPromptColor.none].
  static MacroPromptColor parseColor(String raw) {
    final value = raw.trim().toLowerCase();
    if (value.isEmpty) return const MacroPromptColor.none();

    for (final themeColor in MacroPromptThemeColor.values) {
      if (themeColor.name == value) return MacroPromptColor.theme(themeColor);
    }

    final named = _cssColors[value];
    if (named != null) return MacroPromptColor.custom(0xFF000000 | named);

    final hex = _hexExp.firstMatch(value)?.group(1);
    if (hex != null) {
      final digits = hex.length <= 4
          ? hex.split('').map((c) => '$c$c').join()
          : hex;
      final rgb = int.parse(digits.substring(0, 6), radix: 16);
      final alpha = digits.length == 8
          ? int.parse(digits.substring(6), radix: 16)
          : 0xFF;
      return MacroPromptColor.custom((alpha << 24) | rgb);
    }

    return const MacroPromptColor.none();
  }
}

// The basic CSS color names (plus a few common extended ones), as RGB
const Map<String, int> _cssColors = {
  'black': 0x000000,
  'silver': 0xC0C0C0,
  'gray': 0x808080,
  'grey': 0x808080,
  'white': 0xFFFFFF,
  'maroon': 0x800000,
  'red': 0xFF0000,
  'purple': 0x800080,
  'fuchsia': 0xFF00FF,
  'magenta': 0xFF00FF,
  'green': 0x008000,
  'lime': 0x00FF00,
  'olive': 0x808000,
  'yellow': 0xFFFF00,
  'navy': 0x000080,
  'blue': 0x0000FF,
  'teal': 0x008080,
  'aqua': 0x00FFFF,
  'cyan': 0x00FFFF,
  'orange': 0xFFA500,
  'pink': 0xFFC0CB,
  'brown': 0xA52A2A,
  'gold': 0xFFD700,
  'indigo': 0x4B0082,
  'violet': 0xEE82EE,
};
