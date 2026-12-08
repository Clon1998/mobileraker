/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/console/gcode_store_entry.dart';
import 'package:common/data/model/console_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const paResponse = '// pressure_advance: 0.013000\n// pressure_advance_smooth_time: 0.020000';

  test('hides responses matching a pattern, also on later lines', () {
    final filter = ConsoleFilter(['^// pressure_advance_smooth']);
    expect(filter.hides(GCodeStoreEntry.response(paResponse)), isTrue);
    expect(filter.hides(GCodeStoreEntry.response('// Klipper state: Ready')), isFalse);
  });

  test('is case-insensitive', () {
    final filter = ConsoleFilter(['^// PRESSURE_ADVANCE']);
    expect(filter.hides(GCodeStoreEntry.response(paResponse)), isTrue);
  });

  test('never hides commands', () {
    final filter = ConsoleFilter(['SET_PRESSURE_ADVANCE']);
    expect(filter.hides(GCodeStoreEntry.command('SET_PRESSURE_ADVANCE ADVANCE=0.01')), isFalse);
  });

  test('ignores invalid and empty patterns', () {
    final filter = ConsoleFilter(['(unclosed', '']);
    expect(filter.isEmpty, isTrue);
    expect(filter.hides(GCodeStoreEntry.response('(unclosed')), isFalse);
    expect(ConsoleFilter.tryParse('(unclosed'), isNull);
  });

  test('equality is based on the patterns', () {
    expect(ConsoleFilter(['a', 'b']), ConsoleFilter(['a', 'b']));
    expect(ConsoleFilter(['a']), isNot(ConsoleFilter(['b'])));
  });
}
