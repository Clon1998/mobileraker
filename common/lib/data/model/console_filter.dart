/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/console/gcode_store_entry.dart';
import 'package:common/data/enums/console_entry_type_enum.dart';
import 'package:common/service/setting_service.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'console_filter.g.dart';

/// The user-defined console filters (regex patterns) shared by the machine and group console.
@riverpod
ConsoleFilter consoleFilter(Ref ref) {
  return ConsoleFilter(
    ref.watch(stringListSettingProvider(AppSettingKeys.consoleFilters)),
  );
}

/// Hides console responses matching any of the user's regex [patterns], like the console filters
/// of Mainsail/Fluidd. Commands are never hidden, so what the user sent stays visible.
///
/// Patterns are case-insensitive and multi-line, so `^// pressure_advance` matches every line of a
/// multi-line response. Invalid patterns are ignored.
@immutable
class ConsoleFilter {
  ConsoleFilter(List<String> patterns)
    : patterns = List.unmodifiable(patterns),
      _regExps = patterns.map(tryParse).nonNulls.toList(growable: false);

  final List<String> patterns;

  final List<RegExp> _regExps;

  bool get isEmpty => _regExps.isEmpty;

  bool hides(GCodeStoreEntry entry) {
    if (_regExps.isEmpty) return false;
    return switch (entry.type) {
      ConsoleEntryType.command || ConsoleEntryType.batchCommand => false,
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
      other is ConsoleFilter && listEquals(patterns, other.patterns);

  @override
  int get hashCode => Object.hashAll(patterns);
}
