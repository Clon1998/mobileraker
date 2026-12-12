/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/console/gcode_store_entry.dart';
import 'package:common/data/enums/console_entry_type_enum.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/util/macro_prompt_parser.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'console_filter.g.dart';

/// The user-defined console filters (regex patterns) shared by the machine and group console.
@riverpod
ConsoleFilter consoleFilter(Ref ref) {
  return ConsoleFilter(
    ref.watch(stringListSettingProvider(AppSettingKeys.consoleFilters)),
    // Macro prompts are shown as a dialog, their protocol lines are noise in the console
    hideMacroPrompts: ref.watch(boolSettingProvider(AppSettingKeys.macroPromptDialog, true)),
  );
}

/// Hides console responses matching any of the user's regex [patterns], like the console filters
/// of Mainsail/Fluidd. Commands are never hidden, so what the user sent stays visible.
///
/// Patterns are case-insensitive and multi-line, so `^// pressure_advance` matches every line of a
/// multi-line response. Invalid patterns are ignored.
@immutable
class ConsoleFilter {
  ConsoleFilter(List<String> patterns, {this.hideMacroPrompts = false})
    : patterns = List.unmodifiable(patterns),
      _regExps = patterns.map(tryParse).nonNulls.toList(growable: false);

  final List<String> patterns;

  /// Hides the `// action:prompt_*` lines of macro prompts.
  final bool hideMacroPrompts;

  final List<RegExp> _regExps;

  bool get isEmpty => _regExps.isEmpty && !hideMacroPrompts;

  bool hides(GCodeStoreEntry entry) {
    return switch (entry.type) {
      ConsoleEntryType.command || ConsoleEntryType.batchCommand => false,
      _ when hideMacroPrompts && MacroPromptParser.isPromptLine(entry.message) => true,
      _ => _regExps.any((r) => r.hasMatch(entry.message)),
    };
  }

  static RegExp? tryParse(String pattern) {
    if (pattern.isEmpty) return null;
    try {
      return RegExp(pattern, caseSensitive: false, multiLine: true);
    } on FormatException {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ConsoleFilter && hideMacroPrompts == other.hideMacroPrompts && listEquals(patterns, other.patterns);

  @override
  int get hashCode => Object.hash(hideMacroPrompts, Object.hashAll(patterns));
}
