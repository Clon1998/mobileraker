/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/console/gcode_store_entry.dart';
import 'package:common/data/dto/server/klipper.dart';
import 'package:common/data/dto/server/moonraker_version.dart';
import 'package:common/data/enums/console_entry_type_enum.dart';
import 'package:common/data/model/macro_prompt.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/moonraker/klippy_service.dart';
import 'package:common/service/moonraker/macro_prompt_service.dart';
import 'package:common/service/moonraker/printer_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../test_utils.dart';

void main() {
  const uuid = 'test';

  const promptLines = [
    '// action:prompt_begin Load filament?',
    '// action:prompt_button Yes|RESPOND MSG=yes|primary',
    '// action:prompt_show',
  ];

  setUpAll(setupTestLogger);

  late _FakeGCodeStore store;
  late _FakeKlipper klipper;
  late _RecordingPrinterService printerService;

  ProviderContainer makeContainer() {
    final container = ProviderContainer.test(
      overrides: [
        printerGCodeStoreProvider(
          uuid,
        ).overrideWith(() => store = _FakeGCodeStore()),
        klipperProvider(uuid).overrideWith(() => klipper = _FakeKlipper()),
        printerServiceProvider(
          uuid,
        ).overrideWithValue(printerService = _RecordingPrinterService()),
      ],
    );
    container.listen(macroPromptProvider(uuid), (_, _) {});
    return container;
  }

  Future<void> settle(ProviderContainer container) async {
    await container.read(printerGCodeStoreProvider(uuid).future);
    await container.read(klipperProvider(uuid).future);
  }

  test('is the open prompt of the gcode store', () async {
    final container = makeContainer();
    await settle(container);
    expect(container.read(macroPromptProvider(uuid)), isNull);

    store.add(promptLines);
    final prompt = container.read(macroPromptProvider(uuid))!;
    expect(prompt.title, 'Load filament?');

    store.add(['// action:prompt_end']);
    expect(container.read(macroPromptProvider(uuid)), isNull);
  });

  test('is null while klippy can not receive commands', () async {
    final container = makeContainer();
    await settle(container);
    store.add(promptLines);
    expect(container.read(macroPromptProvider(uuid)), isNotNull);

    klipper.set(_klippy(KlipperState.shutdown));
    expect(container.read(macroPromptProvider(uuid)), isNull);

    klipper.set(_klippy(KlipperState.ready));
    expect(container.read(macroPromptProvider(uuid)), isNotNull);
  });

  test(
    'press sends the gcode of the button and keeps the prompt open',
    () async {
      final container = makeContainer();
      await settle(container);
      store.add(promptLines);
      final prompt = container.read(macroPromptProvider(uuid))!;

      container
          .read(macroPromptServiceProvider(uuid))
          .press((prompt.items.single as MacroPromptSingleButton).button);
      expect(printerService.sent, ['RESPOND MSG=yes']);
      expect(container.read(macroPromptProvider(uuid)), isNotNull);
    },
  );

  test('close hides the prompt right away and sends prompt_end', () async {
    final container = makeContainer();
    await settle(container);
    store.add(promptLines);

    container
        .read(macroPromptServiceProvider(uuid))
        .close(container.read(macroPromptProvider(uuid))!);
    expect(container.read(macroPromptProvider(uuid)), isNull);
    expect(printerService.sent, [macroPromptEndGcode]);

    // The next prompt is shown again
    store.add(promptLines);
    expect(container.read(macroPromptProvider(uuid)), isNotNull);
  });

  test('MacroPromptShowListener announces each shown prompt once', () {
    final client = _FakeClient();
    final shown = <String>[];
    final listener = MacroPromptShowListener(client, shown.add)..attach();

    client.emit('// action:prompt_begin First');
    client.emit('// action:prompt_text Hi');
    expect(shown, isEmpty);
    client.emit('// action:prompt_show');
    client.emit('// action:prompt_show');
    expect(shown, ['First']);

    client.emit(
      '// action:prompt_end\n// action:prompt_begin Second\n// action:prompt_show',
    );
    expect(shown, ['First', 'Second']);

    listener.detach();
    expect(client.listeners, isEmpty);
  });

  test('a button that sends prompt_end closes the prompt', () {
    expect(
      const MacroPromptButton(
        label: 'Done',
        gcode: 'RESPOND TYPE=command MSG=action:prompt_end',
      ).closesPrompt,
      isTrue,
    );
    expect(
      const MacroPromptButton(label: 'Close', gcode: 'MY_MACRO').closesPrompt,
      isFalse,
    );
  });
}

class _FakeClient extends Fake implements JsonRpcClient {
  final List<void Function(Map<String, dynamic>)> listeners = [];

  @override
  void addMethodListener(
    void Function(Map<String, dynamic>) listener, [
    String method = '*',
  ]) => listeners.add(listener);

  @override
  bool removeMethodListener(
    void Function(Map<String, dynamic>) listener, [
    String? method,
  ]) => listeners.remove(listener);

  void emit(String message) {
    for (final l in [...listeners]) {
      l({
        'method': 'notify_gcode_response',
        'params': [message],
      });
    }
  }
}

KlipperInstance _klippy(KlipperState state) => KlipperInstance(
  klippyConnected: true,
  klippyState: state,
  moonrakerVersion: MoonrakerVersion.fallback(),
);

class _FakeKlipper extends Klipper {
  @override
  Future<KlipperInstance> build(String machineUUID) async =>
      _klippy(KlipperState.ready);

  void set(KlipperInstance instance) => state = AsyncData(instance);
}

class _FakeGCodeStore extends PrinterGCodeStore {
  var _time = 0.0;

  @override
  Future<List<GCodeStoreEntry>> build(String machineUUID) async => [];

  void add(List<String> responses) {
    state = AsyncData([
      ...state.requireValue,
      for (final r in responses)
        GCodeStoreEntry(
          message: r,
          type: ConsoleEntryType.response,
          time: _time++,
        ),
    ]);
  }
}

class _RecordingPrinterService extends Fake implements PrinterService {
  final List<String> sent = [];

  @override
  Future<bool> gCode(
    String script, {
    bool throwOnError = false,
    bool showSnackOnErr = true,
  }) async {
    sent.add(script);
    return true;
  }
}
