/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/machine/printer.dart';
import 'package:common/data/dto/octoeverywhere/app_portal_result.dart';
import 'package:common/data/dto/server/klipper.dart';
import 'package:common/data/dto/server/moonraker_version.dart';
import 'package:common/data/dto/server/klipper_system_info.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/data/model/moonraker_db/webcam_info.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/misc_providers.dart';
import 'package:common/service/moonraker/klipper_system_service.dart';
import 'package:common/service/moonraker/klippy_service.dart';
import 'package:common/service/moonraker/printer_service.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/moonraker/webcam_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/service/ui/theme_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart';
import 'package:mobileraker/routing/app_router.dart';
import 'package:mobileraker/ui/screens/printers/edit/components/connection_tester.dart';
import 'package:mobileraker/ui/screens/printers/edit/components/printer_edit_form.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:test_support/test_support.dart';

final testMachine = Machine(
  uuid: 'm1',
  name: 'Voron',
  httpUri: Uri.parse('http://voron.local'),
  apiKey: 'secret',
  timeout: 10,
);

/// Answers connection tests with [result] and records the tested drafts.
class FakeConnectionTester extends Fake implements ConnectionTester {
  FakeConnectionTester(this.result);

  ConnectionTestResult result;
  final List<Machine> tested = [];

  @override
  Future<ConnectionTestResult> test(Machine draft) async {
    tested.add(draft);
    return result;
  }
}

/// [FakeMachineService] whose settings writes fail while [failSettings] is set.
/// Saved settings and printers are handed to [onSettingsSaved] and [onMachineChanged], like the real service refreshes
/// the providers.
class FlakyMachineService extends FakeMachineService {
  Object? failSettings;
  void Function(MachineSettings settings)? onSettingsSaved;

  /// The stored printer after an update, null after it was removed.
  void Function(Machine? machine)? onMachineChanged;

  /// How long removing takes after the printer is gone from storage, like the rest of the real removal.
  Duration removeDelay = Duration.zero;

  /// What linking OctoEverywhere returns; thrown if it isn't an [AppPortalResult].
  Object? octoLink;

  /// What linking Obico returns; thrown if it isn't a [Uri].
  Object? obicoLink;

  /// The Obico server each link asked for, null for the official one.
  final List<Uri?> obicoServers = [];

  @override
  Future<AppPortalResult> linkOctoEverywhere(Machine machineToLink) async => switch (octoLink) {
    final AppPortalResult result => result,
    final error => throw error!,
  };

  @override
  Future<Uri> linkObico(Machine machineToLink, Uri? baseUrl) async {
    obicoServers.add(baseUrl);
    return switch (obicoLink) {
      final Uri tunnel => tunnel,
      final error => throw error!,
    };
  }

  @override
  Future<void> updateSettings(Machine machine, MachineSettings machineSettings) async {
    if (failSettings != null) throw failSettings!;
    await super.updateSettings(machine, machineSettings);
    onSettingsSaved?.call(machineSettings);
  }

  @override
  Future<void> updateMachine(Machine machine) async {
    await super.updateMachine(machine);
    known[machine.uuid] = machine;
    onMachineChanged?.call(machine);
  }

  @override
  Future<void> removeMachine(Machine machine) async {
    await super.removeMachine(machine);
    known.remove(machine.uuid);
    onMachineChanged?.call(null);
    if (removeDelay > Duration.zero) await Future<void>.delayed(removeDelay);
  }
}

const noTypingDelays = PrinterEditTypingDelays(bar: Duration.zero, errors: Duration.zero);

/// The printer edit pages with fake services, and knobs to change the printer's state while a test runs.
class PrinterEditHarness {
  PrinterEditHarness({
    Machine? machine,
    MachineSettings? settings,
    List<WebcamInfo> webcams = const [],
    ClientState clientState = ClientState.connected,
    this.klippy = KlipperState.ready,
    this.moonrakerVersion,
    this.powerDevices,
    this.printer,
    this.supporter = true,
    this.permission = PermissionStatus.granted,
    ConnectionTestResult? testResult,
    this.dialogResponse,
    this.typingDelays = noTypingDelays,
    this.reloadDelay = Duration.zero,
    this.remoteFlags = const {},
  }) : machine = machine ?? testMachine,
       storedMachine = ValueNotifier(machine ?? testMachine),
       settings = ValueNotifier(settings ?? MachineSettings()),
       clientState = ValueNotifier(clientState),
       webcamList = ValueNotifier(webcams),
       tester = FakeConnectionTester(
         testResult ?? ConnectionTestPassed(uri: Uri.parse('http://voron.local'), latency: Duration.zero),
       ) {
    machines.onSettingsSaved = (saved) => this.settings.value = saved;
    machines.onMachineChanged = (stored) => storedMachine.value = stored;
    machines.known[this.machine.uuid] = this.machine;
    // Like Moonraker: stored webcams show up in the list.
    this.webcams.onChanged = () {
      final list = [...webcamList.value];
      for (final cam in this.webcams.saved) {
        final i = list.indexWhere((c) => c.uid == cam.uid);
        if (i < 0) {
          list.add(cam);
        } else {
          list[i] = cam;
        }
      }
      list.removeWhere((c) => this.webcams.deleted.any((d) => d.uid == c.uid));
      webcamList.value = list;
    };
  }

  final Machine machine;

  /// Boolean remote config values, e.g. feature flags. Missing ones are false.
  final Map<String, bool> remoteFlags;

  /// The printer as stored on the phone: updated by saves, null once removed.
  final ValueNotifier<Machine?> storedMachine;

  /// Zero: a save shows up in the providers at once. Otherwise they keep the old value this long while they reload,
  /// like the app's providers after a write (a Moonraker roundtrip, a Hive event).
  final Duration reloadDelay;

  /// The printer's stored settings; set a new value to act like another device saved.
  final ValueNotifier<MachineSettings> settings;

  /// Set before [open]: loading the printer's settings fails with it, like a Moonraker error.
  Object? settingsError;

  /// The connection; set a new value to drop or restore it.
  final ValueNotifier<ClientState> clientState;
  final ValueNotifier<List<WebcamInfo>> webcamList;
  final KlipperState klippy;

  /// Null: Moonraker reports no version.
  final MoonrakerVersion? moonrakerVersion;

  /// Moonraker's power devices, as `machine.device_power.devices` lists them. Null: no power component.
  final List<Map<String, Object?>>? powerDevices;

  /// Defaults to [Fixtures.printer].
  final Printer? printer;
  final bool supporter;
  final PermissionStatus permission;
  final DialogResponse? dialogResponse;

  /// No typing pause by default, so a test sees the save bar and errors right after entering text. Tests of the pause
  /// pass the app's own delays.
  final PrinterEditTypingDelays typingDelays;

  late final rpc = FakeJsonRpcClient(
    responses: {
      if (powerDevices case final devices?) 'machine.device_power.devices': (_) => {'devices': devices},
    },
  );
  final machines = FlakyMachineService();
  final webcams = FakeWebcamService();
  final snackBars = FakeSnackBarService();
  late final dialogs = FakeDialogService(response: dialogResponse);
  final sheets = FakeBottomSheetService();
  final themes = FakeThemeService();
  final FakeConnectionTester tester;

  /// What the opened page was popped with.
  final List<Object?> popped = [];

  List<Override> get overrides => [
    printerEditTypingDelaysProvider.overrideWithValue(typingDelays),
    ...uiServiceOverrides(snackBars: snackBars, dialogs: dialogs, bottomSheets: sheets),
    klipperProvider(machine.uuid).overrideWith(
      () => FakeKlipper(
        Fixtures.klipper(
          state: klippy,
          softwareVersion: 'v0.13.0-41-g1a2b3c4',
          moonrakerVersion: moonrakerVersion,
          components: [if (powerDevices != null) 'power'],
        ),
      ),
    ),
    printerProvider(machine.uuid).overrideWith(() => FakePrinter(printer ?? Fixtures.printer())),
    selectedMachineProvider.overrideWithValue(AsyncData(machine)),
    machineProvider(machine.uuid).overrideWith((ref) {
      void changed() => ref.invalidateSelf();
      storedMachine.addListener(changed);
      ref.onDispose(() => storedMachine.removeListener(changed));
      final stored = storedMachine.value;
      return reloadDelay == Duration.zero ? Future.value(stored) : Future.delayed(reloadDelay, () => stored);
    }),
    jrpcClientProvider(machine.uuid).overrideWithValue(rpc),
    jrpcClientTypeProvider(machine.uuid).overrideWithValue(rpc.clientType),
    ...remoteConfigOverrides(bools: remoteFlags),
    jrpcClientStateProvider(machine.uuid).overrideWith((ref) {
      void changed() => ref.invalidateSelf();
      clientState.addListener(changed);
      ref.onDispose(() => clientState.removeListener(changed));
      return Future.value(clientState.value);
    }),
    machineSettingsProvider(machine.uuid).overrideWith((ref) {
      void changed() => ref.invalidateSelf();
      settings.addListener(changed);
      ref.onDispose(() => settings.removeListener(changed));
      if (settingsError case final error?) return Stream.error(error);
      final stored = settings.value;
      return reloadDelay == Duration.zero
          ? Stream.value(stored)
          : Stream.fromFuture(Future.delayed(reloadDelay, () => stored));
    }),
    machineServiceProvider.overrideWithValue(machines),
    webcamServiceProvider(machine.uuid).overrideWithValue(webcams),
    allWebcamInfosProvider(machine.uuid).overrideWith((ref) {
      void changed() => ref.invalidateSelf();
      webcamList.addListener(changed);
      ref.onDispose(() => webcamList.removeListener(changed));
      return Stream.value(webcamList.value);
    }),
    themePackProvider.overrideWithValue(testThemePacks()),
    themeServiceProvider.overrideWithValue(themes),
    isSupporterProvider.overrideWithValue(supporter),
    permissionStatusProvider(Permission.location).overrideWith((_) async => permission),
    connectionTesterProvider.overrideWithValue(tester),
    klippySystemInfoProvider(machine.uuid).overrideWithBuild((_, _) => KlipperSystemInfo()),
  ];

  /// Pumps a start page and opens [section] (the hub if null), or one [item] of it, from it.
  Future<void> open(
    WidgetTester widgetTester, {
    PrinterEditSection? section,
    String? item,
    TestDevice device = TestDevice.phone,
    List<Override> extraOverrides = const [],
  }) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () async => popped.add(
                await context.push<Object?>(
                  [
                    '/printer/${machine.uuid}/edit',
                    if (section != null) section.name,
                    if (item != null) item,
                  ].join('/'),
                ),
              ),
              child: const Text('open'),
            ),
          ),
          // The app's own printer edit routes, below /printer like in the app.
          routes: [
            GoRoute(path: 'printer', builder: (_, _) => const SizedBox(), routes: [printerEditRoute()]),
          ],
        ),
      ],
    );
    await widgetTester.pumpRouterApp(router, device: device, overrides: [...overrides, ...extraOverrides]);
    await widgetTester.pumpAndSettle();
    await widgetTester.tap(find.text('open'));
    await widgetTester.pumpAndSettle();
  }
}

Finder textField(String label) => find.widgetWithText(TextField, label);

String textOf(WidgetTester tester, String label) => tester.widget<TextField>(textField(label)).controller!.text;

Finder get saveBar => find.byKey(const ValueKey('printer-edit-save-bar'));

FilledButton saveButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.descendant(of: saveBar, matching: find.byType(FilledButton)));

Future<void> tapSave(WidgetTester tester) async {
  await tester.tap(find.descendant(of: saveBar, matching: find.text('Save')));
  await tester.pumpAndSettle();
}

Future<void> tapDiscard(WidgetTester tester) async {
  await tester.tap(find.descendant(of: saveBar, matching: find.text('Discard')));
  await tester.pumpAndSettle();
}

/// Presses back like the system back button.
Future<void> pressBack(WidgetTester tester) async {
  final NavigatorState navigator = tester.state(find.byType(Navigator).last);
  await navigator.maybePop();
  await tester.pumpAndSettle();
}

/// Drags the [index]th row's handle of an item list by [dy], in small steps like a finger.
Future<void> dragRow(WidgetTester tester, int index, double dy) async {
  final gesture = await tester.startGesture(tester.getCenter(find.byIcon(Icons.drag_handle).at(index)));
  await tester.pump(const Duration(milliseconds: 50));
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy(Offset(0, dy / 10));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}
