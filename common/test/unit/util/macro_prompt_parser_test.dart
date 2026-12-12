/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/console/gcode_store_entry.dart';
import 'package:common/data/enums/console_entry_type_enum.dart';
import 'package:common/data/model/macro_prompt.dart';
import 'package:common/util/macro_prompt_parser.dart';
import 'package:flutter_test/flutter_test.dart';

/// Gcode store entries, one per line, with increasing times.
List<GCodeStoreEntry> _store(List<String> lines) => [
  for (final (i, line) in lines.indexed)
    line.startsWith('(command) ')
        ? GCodeStoreEntry(message: line.substring(10), type: ConsoleEntryType.command, time: i.toDouble())
        : GCodeStoreEntry(message: line, type: ConsoleEntryType.response, time: i.toDouble()),
];

MacroPromptButton _button(String label, [String? gcode, MacroPromptColor color = const MacroPromptColor.none()]) =>
    MacroPromptButton(label: label, gcode: gcode ?? label, color: color);

const _primary = MacroPromptColor.theme(MacroPromptThemeColor.primary);
const _warning = MacroPromptColor.theme(MacroPromptThemeColor.warning);

void main() {
  // Captured from Happy Hare (Klipper simulator, gate 1 empty on T1)
  const happyHarePause = [
    '// action:prompt_begin Happy Hare Pause Notice',
    '// action:prompt_text Occurred when changing tool: > T1',
    "// action:prompt_text Gate 1 is empty (and EndlessSpool on load is disabled). Load gate, remap tool to another gate, or correct the state with 'MMU_CHECK_GATE GATE=1' or 'MMU_GATE_MAP GATE=1 AVAILABLE=1'.",
    '// action:prompt_text After fixing, press RESUME to continue printing (UNLOCK restores the nozzle temperature first)',
    '// action:prompt_footer_button RESUME|RESUME|warning',
    '// action:prompt_footer_button UNLOCK|MMU_UNLOCK|primary',
    '// action:prompt_show',
  ];

  group('fromHistory', () {
    test('parses the Happy Hare pause prompt', () {
      final prompt = MacroPromptParser.fromHistory(_store(['// Klipper state: Ready', ...happyHarePause]))!;

      expect(prompt.title, 'Happy Hare Pause Notice');
      expect(prompt.openedAt, 1.0);
      expect(prompt.items, hasLength(3));
      expect(prompt.items.first, const MacroPromptItem.text('Occurred when changing tool: > T1'));
      expect(prompt.footerButtons, [_button('RESUME', 'RESUME', _warning), _button('UNLOCK', 'MMU_UNLOCK', _primary)]);
    });

    test('is closed by prompt_end, also the one the UI sends', () {
      final entries = _store([
        ...happyHarePause,
        '(command) RESPOND TYPE=command MSG="action:prompt_end"',
        '// action:prompt_end',
      ]);
      expect(MacroPromptParser.fromHistory(entries), isNull);
    });

    test('ignores the command echo of a RESPOND', () {
      final entries = _store(['(command) RESPOND TYPE=command MSG="action:prompt_begin Fake"']);
      expect(MacroPromptParser.fromHistory(entries), isNull);
    });

    test('is null without prompt lines', () {
      expect(MacroPromptParser.fromHistory(_store(['ok', '// Klipper state: Ready'])), isNull);
      expect(MacroPromptParser.fromHistory(const []), isNull);
    });

    test('only shows content sent before the last show', () {
      final prompt = MacroPromptParser.fromHistory(
        _store([
          '// action:prompt_begin Title',
          '// action:prompt_text first',
          '// action:prompt_show',
          '// action:prompt_text second',
          '// action:prompt_show',
          '// action:prompt_text not yet shown',
        ]),
      )!;
      expect(prompt.items, const [MacroPromptItem.text('first'), MacroPromptItem.text('second')]);
    });

    test('a new begin replaces the previous prompt once it is shown', () {
      final lines = [
        '// action:prompt_begin Step 1',
        '// action:prompt_text one',
        '// action:prompt_show',
        '// action:prompt_begin Step 2',
        '// action:prompt_text two',
      ];
      // Until the show of step 2, step 1 stays visible
      expect(MacroPromptParser.fromHistory(_store(lines))!.title, 'Step 1');

      final prompt = MacroPromptParser.fromHistory(_store([...lines, '// action:prompt_show']))!;
      expect(prompt.title, 'Step 2');
      expect(prompt.items, const [MacroPromptItem.text('two')]);
      expect(prompt.openedAt, 3.0);
    });

    test('a begin that is never shown does not open anything', () {
      expect(MacroPromptParser.fromHistory(_store(['// action:prompt_begin Hidden', '// action:prompt_text x'])), isNull);
    });

    test('parses button groups like SHOW_PROMPT_BUTTON_GROUPS', () {
      final prompt = MacroPromptParser.fromHistory(
        _store([
          '// action:prompt_begin MacroPrompt',
          '// action:prompt_text Text with groups',
          '// action:prompt_button_group_start',
          '// action:prompt_button First',
          '// action:prompt_button Second|RESPOND MSG=test|secondary',
          '// action:prompt_button_group_end',
          '// action:prompt_button Single|G28|primary',
          '// action:prompt_footer_button Cancel|RESPOND TYPE=command MSG=action:prompt_end|error',
          '// action:prompt_show',
        ]),
      )!;

      expect(prompt.items, [
        const MacroPromptItem.text('Text with groups'),
        MacroPromptItem.group([
          _button('First'),
          _button('Second', 'RESPOND MSG=test', const MacroPromptColor.theme(MacroPromptThemeColor.secondary)),
        ]),
        MacroPromptItem.button(_button('Single', 'G28', _primary)),
      ]);
      expect(prompt.footerButtons.single.gcode, 'RESPOND TYPE=command MSG=action:prompt_end');
    });

    test('shows the buttons of an unclosed group as single buttons and ignores a stray group end', () {
      final prompt = MacroPromptParser.fromHistory(
        _store([
          '// action:prompt_begin Broken',
          '// action:prompt_button_group_end',
          '// action:prompt_button_group_start',
          '// action:prompt_button A',
          '// action:prompt_button B',
          '// action:prompt_show',
        ]),
      )!;
      expect(prompt.items, [MacroPromptItem.button(_button('A')), MacroPromptItem.button(_button('B'))]);
    });

    test('drops empty groups and ignores unknown commands', () {
      final prompt = MacroPromptParser.fromHistory(
        _store([
          '// action:prompt_begin X',
          '// action:prompt_button_group_start',
          '// action:prompt_button_group_end',
          '// action:prompt_unknown whatever',
          '// action:prompt_show',
        ]),
      )!;
      expect(prompt.items, isEmpty);
    });

    test('allows an empty title', () {
      final prompt = MacroPromptParser.fromHistory(_store(['// action:prompt_begin', '// action:prompt_show']))!;
      expect(prompt.title, '');
    });

    test('reads prompt lines inside multi-line responses', () {
      final prompt = MacroPromptParser.fromHistory(
        _store(['// unrelated\n// action:prompt_begin Multi\n// action:prompt_text Hi\n// action:prompt_show']),
      )!;
      expect(prompt.title, 'Multi');
      expect(prompt.items, const [MacroPromptItem.text('Hi')]);
    });

    test('ignores lines without the comment prefix', () {
      expect(MacroPromptParser.fromHistory(_store(['action:prompt_begin X', 'action:prompt_show'])), isNull);
    });
  });

  group('parseButton', () {
    test('falls back to the label as gcode', () {
      expect(MacroPromptParser.parseButton('HOME'), _button('HOME'));
      expect(MacroPromptParser.parseButton('HOME||primary'), _button('HOME', 'HOME', _primary));
    });

    test('trims all parts', () {
      expect(MacroPromptParser.parseButton(' Home | G28 X | warning '), _button('Home', 'G28 X', _warning));
    });

    test('is null without label and gcode', () {
      expect(MacroPromptParser.parseButton(''), isNull);
      expect(MacroPromptParser.parseButton('|'), isNull);
    });
  });

  group('parseColor', () {
    test('parses theme colors case-insensitively', () {
      expect(MacroPromptParser.parseColor('Error'), const MacroPromptColor.theme(MacroPromptThemeColor.error));
      expect(MacroPromptParser.parseColor('info'), const MacroPromptColor.theme(MacroPromptThemeColor.info));
    });

    test('parses hex colors with and without #', () {
      expect(MacroPromptParser.parseColor('#ff8800'), const MacroPromptColor.custom(0xFFFF8800));
      expect(MacroPromptParser.parseColor('00aa55'), const MacroPromptColor.custom(0xFF00AA55));
      expect(MacroPromptParser.parseColor('#f80'), const MacroPromptColor.custom(0xFFFF8800));
      expect(MacroPromptParser.parseColor('#ff880080'), const MacroPromptColor.custom(0x80FF8800));
    });

    test('parses CSS color names', () {
      expect(MacroPromptParser.parseColor('purple'), const MacroPromptColor.custom(0xFF800080));
    });

    test('falls back to none', () {
      expect(MacroPromptParser.parseColor(''), const MacroPromptColor.none());
      expect(MacroPromptParser.parseColor('rainbow'), const MacroPromptColor.none());
      expect(MacroPromptParser.parseColor('#12345'), const MacroPromptColor.none());
    });
  });
}
