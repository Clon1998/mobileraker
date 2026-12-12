/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/macro_prompt.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/moonraker/klippy_service.dart';
import 'package:common/service/moonraker/printer_service.dart';
import 'package:common/util/extensions/async_ext.dart';
import 'package:common/util/logger.dart';
import 'package:common/util/macro_prompt_parser.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'macro_prompt_service.g.dart';

/// The gcode a UI sends to close a macro prompt (the same Mainsail and Fluidd send).
const String macroPromptEndGcode =
    'RESPOND TYPE=command MSG="action:prompt_end"';

/// The macro prompt that is currently open on [machineUUID], or null.
///
/// Derived from the gcode store, so a prompt that was opened before the app connected is restored as well (like
/// Mainsail and Fluidd do). Null while Klippy can not receive commands, and once the user closed the prompt locally.
@riverpod
MacroPrompt? macroPrompt(Ref ref, String machineUUID) {
  final klippyReady = ref
      .watch(
        klipperProvider(
          machineUUID,
        ).selectAs((d) => d.klippyCanReceiveCommands),
      )
      .value;
  final entries = ref.watch(printerGCodeStoreProvider(machineUUID)).value;
  final closedLocally = ref.watch(_closedMacroPromptProvider(machineUUID));

  if (klippyReady != true || entries == null) return null;

  final prompt = MacroPromptParser.fromHistory(entries);
  if (prompt == null || prompt.openedAt == closedLocally) return null;
  return prompt;
}

/// The [MacroPrompt.openedAt] of the prompt the user closed, until the printer confirmed it.
@riverpod
class _ClosedMacroPrompt extends _$ClosedMacroPrompt {
  @override
  double? build(String machineUUID) => null;

  void close(MacroPrompt prompt) => state = prompt.openedAt;
}

@riverpod
MacroPromptService macroPromptService(Ref ref, String machineUUID) {
  return MacroPromptService(ref, machineUUID);
}

/// Runs the actions of a macro prompt on its printer.
class MacroPromptService {
  MacroPromptService(this._ref, this._machineUUID);

  final Ref _ref;
  final String _machineUUID;

  PrinterService get _printerService =>
      _ref.read(printerServiceProvider(_machineUUID));

  /// Sends the gcode of [button]. The prompt stays open, the macro decides if it closes it.
  void press(MacroPromptButton button) {
    talker.info(
      '[MacroPromptService@$_machineUUID] Pressed "${button.label}", sending "${button.gcode}"',
    );
    // Not awaited: a macro can run for minutes, errors are shown by the printer service
    _printerService.gCode(button.gcode).ignore();
  }

  /// Closes [prompt] on the printer and hides it right away, in case Klipper is busy (like Mainsail).
  void close(MacroPrompt prompt) {
    talker.info(
      '[MacroPromptService@$_machineUUID] Closing prompt "${prompt.title}"',
    );
    _ref.read(_closedMacroPromptProvider(_machineUUID).notifier).close(prompt);
    _printerService.gCode(macroPromptEndGcode).ignore();
  }
}

/// Calls [onShown] with the title whenever the printer behind [client] shows a new macro prompt.
///
/// Listens to the client directly instead of through a provider, so it does not keep the connection alive: used to
/// announce prompts of printers that are not selected, as long as their connection is open anyway.
class MacroPromptShowListener {
  MacroPromptShowListener(this.client, this.onShown);

  final JsonRpcClient client;
  final void Function(String title) onShown;

  String? _title;
  bool _announced = false;

  void attach() =>
      client.addMethodListener(_onGcodeResponse, 'notify_gcode_response');

  void detach() =>
      client.removeMethodListener(_onGcodeResponse, 'notify_gcode_response');

  void _onGcodeResponse(Map<String, dynamic> rawMessage) {
    final message = rawMessage['params']?[0];
    if (message is! String || !message.contains(MacroPromptParser.linePrefix)) {
      return;
    }

    for (final line in message.split('\n')) {
      final parsed = MacroPromptParser.parseLine(line);
      switch (parsed?.type) {
        case 'begin':
          _title = parsed!.argument;
          _announced = false;
        case 'show' when _title != null && !_announced:
          _announced = true;
          onShown(_title!);
        case 'end':
          _title = null;
      }
    }
  }
}
