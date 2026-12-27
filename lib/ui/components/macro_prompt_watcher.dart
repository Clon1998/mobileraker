/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';

import 'package:common/data/model/hive/machine.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/app_router.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/moonraker/macro_prompt_service.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:common/util/extensions/logging_extension.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../routing/app_router.dart';
import '../../service/ui/dialog_service_impl.dart';

/// Shows the macro prompts (`// action:prompt_*`) of the selected printer as a dialog, on every page except the
/// ones in [_excludedRoutes]. Prompts of other printers whose connection is open are announced with a snackbar.
class MacroPromptWatcher extends ConsumerStatefulWidget {
  const MacroPromptWatcher({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<MacroPromptWatcher> createState() => _MacroPromptWatcherState();
}

// Pages a prompt must not cover. It is shown once the user leaves them.
final Set<String> _excludedRoutes = {
  AppRoute.settings.name,
  AppRoute.settings_general.name,
  AppRoute.settings_appearance.name,
  AppRoute.settings_appearance_customThemes.name,
  AppRoute.settings_appearance_customThemeNew.name,
  AppRoute.settings_appearance_customThemeEdit.name,
  AppRoute.settings_notification.name,
  AppRoute.settings_notification_device.name,
  AppRoute.settings_printer.name,
  AppRoute.settings_tools.name,
  AppRoute.settings_data.name,
  AppRoute.settings_privacy.name,
  AppRoute.settings_about.name,
  AppRoute.supportDev.name,
  AppRoute.supportDev_detour.name,
  AppRoute.supportDev_benefits.name,
  AppRoute.imprint.name,
  AppRoute.dev.name,
  AppRoute.faq.name,
  AppRoute.changelog.name,
  AppRoute.talker_logscreen.name,
  AppRoute.printerAdd.name,
  AppRoute.printerEdit.name,
  AppRoute.printerEdit_section.name,
  AppRoute.printerEdit_item.name,
  AppRoute.qrScanner.name,
};

class _MacroPromptWatcherState extends ConsumerState<MacroPromptWatcher> {
  static const Duration _retryDelay = Duration(seconds: 1);

  DialogService get _dialogService => ref.read(dialogServiceProvider);

  GoRouter get _goRouter => ref.read(goRouterProvider);

  bool get _enabled =>
      ref.read(boolSettingProvider(AppSettingKeys.macroPromptDialog, true));

  String? _machineUUID;
  ProviderSubscription<Object?>? _promptSubscription;
  bool _showing = false;
  Timer? _retryTimer;

  // Other printers: listeners on their already open connections
  final Map<String, MacroPromptShowListener> _otherListeners = {};
  Timer? _otherMachinesTimer;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      selectedMachineProvider,
      (_, next) => _onSelectedMachine(next.value),
      fireImmediately: true,
    );
    ref.listenManual(
      boolSettingProvider(AppSettingKeys.macroPromptDialog, true),
      (_, _) => _evaluate(),
    );
    ref.listenManual(
      allMachinesProvider,
      (_, _) => _scheduleOtherMachinesCheck(),
    );
    _goRouter.routerDelegate.addListener(_onRouteChanged);
  }

  @override
  void dispose() {
    _goRouter.routerDelegate.removeListener(_onRouteChanged);
    _promptSubscription?.close();
    _retryTimer?.cancel();
    _otherMachinesTimer?.cancel();
    for (final listener in _otherListeners.values) {
      listener.detach();
    }
    _otherListeners.clear();
    super.dispose();
  }

  void _onSelectedMachine(Machine? machine) {
    if (machine?.uuid == _machineUUID) return;
    talker.info(
      '[MacroPromptWatcher] Watching macro prompts of ${machine?.logName}',
    );
    _machineUUID = machine?.uuid;
    _promptSubscription?.close();
    _promptSubscription = null;
    if (machine != null) {
      _promptSubscription = ref.listenManual(
        macroPromptProvider(machine.uuid),
        (_, _) => _evaluate(),
      );
    }
    // listenManual's fireImmediately would call into the dialog service while the tree builds
    WidgetsBinding.instance.addPostFrameCallback((_) => _evaluate());
    _scheduleOtherMachinesCheck();
  }

  void _onRouteChanged() {
    _evaluate();
    _scheduleOtherMachinesCheck();
  }

  void _evaluate() {
    if (!mounted || _showing) return;
    final machineUUID = _machineUUID;
    if (machineUUID == null || !_enabled) return;
    if (ref.read(macroPromptProvider(machineUUID)) == null) return;
    if (_excludedRoutes.contains(_goRouter.state.name)) return;

    if (_dialogService.isDialogOpen) {
      // Another dialog is open, try again once it was closed
      _retryTimer?.cancel();
      _retryTimer = Timer(_retryDelay, _evaluate);
      return;
    }

    talker.info('[MacroPromptWatcher] Showing macro prompt of $machineUUID');
    _showing = true;
    _dialogService
        .show(
          DialogRequest(
            type: DialogType.macroPrompt,
            data: machineUUID,
            barrierDismissible: false,
          ),
        )
        .whenComplete(() {
          _showing = false;
          // E.g. the selected printer changed while the dialog was open
          if (mounted) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _evaluate());
          }
        });
  }

  /// Checks a bit later as well, because a page opens the connections it needs while it builds.
  void _scheduleOtherMachinesCheck() {
    _updateOtherMachineListeners();
    _otherMachinesTimer?.cancel();
    _otherMachinesTimer = Timer(
      const Duration(seconds: 2),
      _updateOtherMachineListeners,
    );
  }

  /// Listens to the gcode responses of other printers whose connection is open anyway. Does not open connections.
  void _updateOtherMachineListeners() {
    if (!mounted) return;
    final machines = ref.read(allMachinesProvider).value ?? const <Machine>[];
    final wanted = <String, JsonRpcClient>{};
    for (final machine in machines) {
      if (machine.uuid == _machineUUID) continue;
      if (!ref.exists(jrpcClientProvider(machine.uuid))) continue;
      wanted[machine.uuid] = ref.read(jrpcClientProvider(machine.uuid));
    }

    _otherListeners.removeWhere((uuid, listener) {
      final remove = wanted[uuid] != listener.client;
      if (remove) listener.detach();
      return remove;
    });

    for (final MapEntry(key: uuid, value: client) in wanted.entries) {
      if (_otherListeners.containsKey(uuid)) continue;
      final machine = machines.firstWhere((m) => m.uuid == uuid);
      _otherListeners[uuid] = MacroPromptShowListener(
        client,
        (title) => _announce(machine, title),
      )..attach();
    }
  }

  void _announce(Machine machine, String title) {
    if (!mounted || !_enabled || machine.uuid == _machineUUID) return;
    talker.info(
      '[MacroPromptWatcher] ${machine.logName} opened the macro prompt "$title"',
    );
    ref
        .read(snackBarServiceProvider)
        .show(
          SnackBarConfig(
            title: tr(
              'dialogs.macro_prompt.snackbar_title',
              args: [machine.name],
            ),
            message: title.isNotEmpty
                ? title
                : tr('dialogs.macro_prompt.fallback_title'),
            duration: const Duration(seconds: 10),
            mainButtonTitle: tr('dialogs.macro_prompt.snackbar_action'),
            closeOnMainButtonTapped: true,
            onMainButtonTapped: () =>
                ref.read(selectedMachineServiceProvider).selectMachine(machine),
          ),
        );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
