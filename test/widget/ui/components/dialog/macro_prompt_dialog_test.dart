/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/macro_prompt.dart';
import 'package:common/service/moonraker/macro_prompt_service.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/service/ui/dialog_service_impl.dart';
import 'package:mobileraker/ui/components/dialog/macro_prompt/macro_prompt_dialog.dart';
import 'package:test_support/test_support.dart';

const _uuid = 'printer-1';

MacroPromptButton _button(
  String label, {
  String? gcode,
  MacroPromptColor color = const MacroPromptColor.none(),
}) => MacroPromptButton(label: label, gcode: gcode ?? label, color: color);

final _prompt = MacroPrompt(
  title: 'Happy Hare Pause Notice',
  openedAt: 1,
  items: [
    const MacroPromptItem.text('Gate 1 is empty'),
    MacroPromptItem.button(
      _button('Check gate', gcode: 'MMU_CHECK_GATE GATE=1'),
    ),
    MacroPromptItem.group([
      _button('Left'),
      _button('Right', color: const MacroPromptColor.custom(0xFF800080)),
    ]),
  ],
  footerButtons: [
    _button(
      'RESUME',
      color: const MacroPromptColor.theme(MacroPromptThemeColor.warning),
    ),
  ],
);

final _promptHolder = NotifierProvider<_PromptHolder, MacroPrompt?>(
  _PromptHolder.new,
);

class _PromptHolder extends Notifier<MacroPrompt?> {
  @override
  MacroPrompt? build() => _prompt;

  void set(MacroPrompt? prompt) => state = prompt;
}

class _RecordingService extends Fake implements MacroPromptService {
  final List<String> pressed = [];
  final List<MacroPrompt> closed = [];

  @override
  void press(MacroPromptButton button) => pressed.add(button.gcode);

  @override
  void close(MacroPrompt prompt) => closed.add(prompt);
}

void main() {
  setUpWidgetTests();

  late List<DialogResponse> responses;
  late _RecordingService service;

  Future<ProviderContainer> pumpDialog(WidgetTester tester) async {
    responses = [];
    service = _RecordingService();
    await tester.pumpApp(
      MacroPromptDialog(
        request: DialogRequest(type: DialogType.macroPrompt, data: _uuid),
        completer: responses.add,
      ),
      overrides: [
        macroPromptProvider(
          _uuid,
        ).overrideWith((ref) => ref.watch(_promptHolder)),
        macroPromptServiceProvider(_uuid).overrideWithValue(service),
        selectedMachineProvider.overrideWith(
          (ref) => Stream<Machine?>.value(null),
        ),
      ],
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(MacroPromptDialog)),
    );
  }

  testWidgets('shows title, text and all buttons', (tester) async {
    await pumpDialog(tester);

    expect(find.text('Happy Hare Pause Notice'), findsOneWidget);
    expect(find.text('Gate 1 is empty'), findsOneWidget);
    for (final label in ['Check gate', 'Left', 'Right', 'RESUME', 'Close']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('a button sends its gcode and keeps the dialog open', (
    tester,
  ) async {
    await pumpDialog(tester);

    await tester.tap(find.text('Check gate'));
    await tester.tap(find.text('RESUME'));
    await tester.pumpAndSettle();

    expect(service.pressed, ['MMU_CHECK_GATE GATE=1', 'RESUME']);
    expect(responses, isEmpty);
  });

  testWidgets('close closes the prompt on the printer', (tester) async {
    await pumpDialog(tester);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(service.closed, [_prompt]);
  });

  testWidgets('swaps to a new prompt and completes once the prompt is gone', (
    tester,
  ) async {
    final container = await pumpDialog(tester);

    container
        .read(_promptHolder.notifier)
        .set(const MacroPrompt(title: 'Step 2', openedAt: 2));
    await tester.pumpAndSettle();
    expect(find.text('Step 2'), findsOneWidget);
    expect(responses, isEmpty);

    container.read(_promptHolder.notifier).set(null);
    await tester.pumpAndSettle();
    expect(responses, hasLength(1));
  });

  testWidgets('hides its own close button if the macro brings one', (
    tester,
  ) async {
    final container = await pumpDialog(tester);

    // Closes through prompt_end, whatever the label
    container
        .read(_promptHolder.notifier)
        .set(
          MacroPrompt(
            title: 'Own close',
            openedAt: 2,
            footerButtons: [
              _button(
                'Done',
                gcode: 'RESPOND TYPE=command MSG=action:prompt_end',
              ),
            ],
          ),
        );
    await tester.pumpAndSettle();
    expect(find.text('Close'), findsNothing);
    expect(find.text('Done'), findsOneWidget);

    // Labelled like our close button, even if it runs a macro
    container
        .read(_promptHolder.notifier)
        .set(
          MacroPrompt(
            title: 'Own close',
            openedAt: 3,
            footerButtons: [_button('Close', gcode: 'MY_CLOSE')],
          ),
        );
    await tester.pumpAndSettle();
    expect(find.text('Close'), findsOneWidget);
    await tester.tap(find.text('Close'));
    expect(service.pressed, ['MY_CLOSE']);
    expect(service.closed, isEmpty);
  });

  testWidgets('uses a fallback title for an untitled prompt', (tester) async {
    final container = await pumpDialog(tester);

    container
        .read(_promptHolder.notifier)
        .set(const MacroPrompt(title: '', openedAt: 2));
    await tester.pumpAndSettle();
    expect(find.text('Printer Prompt'), findsOneWidget);
  });

  testWidgets('custom colors get a readable text color', (tester) async {
    await pumpDialog(tester);

    final right = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Right'),
        matching: find.byType(FilledButton),
      ),
    );
    final style = right.style!;
    expect(style.backgroundColor!.resolve({}), const Color(0xFF800080));
    expect(style.foregroundColor!.resolve({}), Colors.white);
  });
}
