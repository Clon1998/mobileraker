/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:common/data/dto/machine/printer.dart';
import 'package:common/data/dto/machine/printer_builder.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/service/ui/bottom_sheet_service_impl.dart';
import 'package:mobileraker_pro/mmu/service/mmu_providers.dart';
import 'package:mobileraker_pro/mmu/ui/mmu_sheets.dart';
import 'package:mobileraker_pro/mmu/ui/sheets/mmu_gate_sheet.dart';
import 'package:mobileraker_pro/service/ui/pro_sheet_type.dart';
import 'package:test_support/test_support.dart';

import '../../../../helpers/sheet_router.dart';

/// Happy Hare simulator captures, shared with the common marshalling tests.
Printer _printer(String fixture, {Map<String, dynamic> mmu = const {}}) {
  final json = jsonDecode(File('common/test_resources/mmu/happy_hare/$fixture.json').readAsStringSync());
  final status = (json as Map<String, dynamic>)['status'] as Map<String, dynamic>;
  (status['mmu'] as Map<String, dynamic>).addAll(mmu);
  final builder = PrinterBuilder.preview();
  for (final key in status.keys) {
    builder.partialUpdateField(key, status);
  }
  return builder.build();
}

void main() {
  setUpWidgetTests();

  final machine = Fixtures.machine();
  late FakeJsonRpcClient rpc;
  late FakeDialogService dialogs;

  Future<void> open(
    WidgetTester tester,
    ProSheetType type,
    String fixture, {
    Object? data,
    Map<String, dynamic> mmu = const {},
    Map<String, dynamic> config = const {},
    DialogResponse? dialogResponse,
  }) async {
    final printer = _printer(fixture, mmu: mmu);
    printer.configFile.rawConfig.addAll(config);
    rpc = FakeJsonRpcClient();
    dialogs = FakeDialogService(response: dialogResponse);
    await tester.openSheet(
      BottomSheetConfig(type: type, data: data ?? machine.uuid),
      overrides: [
        snackBarServiceProvider.overrideWithValue(FakeSnackBarService()),
        dialogServiceProvider.overrideWithValue(dialogs),
        ...connectedMachineOverrides(machine, client: rpc, printer: printer),
        isSupporterProvider.overrideWithValue(true),
      ],
    );
  }

  List<String> gcodeSent() => [
    for (final c in rpc.calls)
      if (c.method == 'printer.gcode.script') c.params['script'] as String,
  ];

  group('actions', () {
    testWidgets('offers the selector actions only on units with a selector', (tester) async {
      await open(tester, ProSheetType.mmuActions, 'v4_3/boxturtle/loaded');

      expect(find.text('Check all gates'), findsOneWidget);
      expect(find.text('Home selector'), findsNothing);
      await tester.unmountApp();
    });

    testWidgets('an action runs and closes the sheet', (tester) async {
      await open(tester, ProSheetType.mmuActions, 'v4_3/ercf_mmu_cutter/loaded');

      expect(find.text('Home selector'), findsOneWidget);
      await tester.tap(find.text('Check all gates'));
      await tester.pumpAndSettle();

      expect(gcodeSent(), ['MMU_CHECK_GATE ALL=1']);
      expect(find.text('Check all gates'), findsNothing);
      await tester.unmountApp();
    });

    testWidgets('a tool picked on top is sent and closes both sheets', (tester) async {
      await open(tester, ProSheetType.mmuActions, 'v4_3/ercf_mmu_cutter/loaded');

      await tester.tap(find.text('Select tool'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('T2'));
      await tester.pumpAndSettle();

      expect(gcodeSent(), ['MMU_CHANGE_TOOL TOOL=2']);
      expect(find.text('T2'), findsNothing);
      expect(find.text('Check all gates'), findsNothing);
      await tester.unmountApp();
    });

    testWidgets('unload runs from here', (tester) async {
      await open(tester, ProSheetType.mmuActions, 'v4_3/ercf_mmu_cutter/loaded');

      await tester.tap(find.text('Unload'));
      await tester.pumpAndSettle();

      expect(gcodeSent(), ['MMU_UNLOAD']);
      await tester.unmountApp();
    });

    testWidgets('during a print the tool and unload rows do nothing', (tester) async {
      await open(tester, ProSheetType.mmuActions, 'v4_3/ercf_mmu_cutter/loaded', mmu: {'print_state': 'printing'});

      await tester.tap(find.text('Select tool'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unload'));
      await tester.pumpAndSettle();

      expect(find.text('T2'), findsNothing);
      expect(gcodeSent(), isEmpty);
      await tester.unmountApp();
    });

    testWidgets('the tool map opens on top and goes back without sending', (tester) async {
      await open(tester, ProSheetType.mmuActions, 'v4_3/ercf_mmu_cutter/loaded');
      // The first sheet closes by dragging or tapping outside, it has no back or close button.
      expect(find.byType(BackButtonIcon), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);

      await tester.tap(find.text('Tool → gate map'));
      await tester.pumpAndSettle();
      expect(find.text('Reset 1:1'), findsOneWidget);

      await tester.tap(find.byType(BackButtonIcon));
      await tester.pumpAndSettle();

      expect(find.text('Reset 1:1'), findsNothing);
      expect(find.text('Check all gates'), findsOneWidget);
      expect(gcodeSent(), isEmpty);
      await tester.unmountApp();
    });

    testWidgets('eject asks first', (tester) async {
      await open(
        tester,
        ProSheetType.mmuActions,
        'v4_3/ercf_mmu_cutter/loaded',
        dialogResponse: DialogResponse.confirmed(),
      );

      await tester.tap(find.text('Eject filament from gate 0'));
      await tester.pumpAndSettle();

      expect(dialogs.confirms, ['Eject the filament from gate 0?']);
      expect(gcodeSent(), ['MMU_EJECT GATE=0']);
      await tester.unmountApp();
    });

    testWidgets('disabling the MMU asks first, a declined one sends nothing', (tester) async {
      await open(tester, ProSheetType.mmuActions, 'v4_3/ercf_mmu_cutter/loaded');

      await tester.tap(find.text('MMU enabled'));
      await tester.pumpAndSettle();

      expect(dialogs.confirms, ['Disable the MMU?']);
      expect(gcodeSent(), isEmpty);
      await tester.unmountApp();
    });

    testWidgets('during a print only what the print allows can run', (tester) async {
      await open(tester, ProSheetType.mmuActions, 'v4_3/ercf_mmu_cutter/loaded', mmu: {'print_state': 'printing'});

      for (final label in ['Check all gates', 'Eject filament from gate 0', 'Home selector']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(gcodeSent(), isEmpty);

      // Endless spool belongs to the print, its sheet still opens.
      await tester.tap(find.text('Endless spool'));
      await tester.pumpAndSettle();
      expect(find.text('Group by filament'), findsOneWidget);
      await tester.unmountApp();
    });

    testWidgets('endless spool shows its state and opens its sheet on top', (tester) async {
      await open(tester, ProSheetType.mmuActions, 'v4_3/ercf_mmu_cutter/loaded');

      expect(find.text('Off'), findsOneWidget);
      await tester.tap(find.text('Endless spool'));
      await tester.pumpAndSettle();

      expect(find.text('Group by filament'), findsOneWidget);
      expect(find.byType(BackButtonIcon), findsOneWidget);
      await tester.unmountApp();
    });
  });

  group('recovery', () {
    testWidgets('shows the Happy Hare reason and unlocks', (tester) async {
      await open(tester, ProSheetType.mmuRecovery, 'v4_3/boxturtle/load_fail');

      expect(find.text('MMU paused'), findsOneWidget);
      expect(find.textContaining('Gate 1 is empty'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
      await tester.pumpAndSettle();

      expect(gcodeSent(), ['MMU_UNLOCK']);
      await tester.unmountApp();
    });

    testWidgets('a fix by hand is confirmed, then sent', (tester) async {
      await open(
        tester,
        ProSheetType.mmuRecovery,
        'v4_3/boxturtle/load_fail',
        dialogResponse: DialogResponse.confirmed(),
      );

      await tester.tap(find.widgetWithText(OutlinedButton, 'Unloaded'));
      await tester.pumpAndSettle();

      expect(dialogs.confirms, ['Set the filament position to Unloaded?']);
      expect(gcodeSent(), ['MMU_RECOVER TOOL=1 GATE=1 LOADED=0']);
      await tester.unmountApp();
    });

    testWidgets('a declined fix by hand sends nothing', (tester) async {
      await open(tester, ProSheetType.mmuRecovery, 'v4_3/boxturtle/load_fail');

      await tester.tap(find.widgetWithText(OutlinedButton, 'Loaded'));
      await tester.pumpAndSettle();

      expect(gcodeSent(), isEmpty);
      await tester.unmountApp();
    });

    testWidgets('resume closes the sheet', (tester) async {
      await open(tester, ProSheetType.mmuRecovery, 'v4_3/boxturtle/load_fail');

      await tester.tap(find.widgetWithText(OutlinedButton, 'Resume'));
      await tester.pumpAndSettle();

      expect(rpc.calls.map((c) => c.method), contains('printer.print.resume'));
      expect(find.text('MMU paused'), findsNothing);
      await tester.unmountApp();
    });

    testWidgets('says so when there is no error', (tester) async {
      await open(tester, ProSheetType.mmuRecovery, 'v4_3/boxturtle/loaded');

      expect(find.text('The MMU has no error right now.'), findsOneWidget);
      await tester.unmountApp();
    });
  });

  group('gate', () {
    // Gate 3 of the ERCF capture: PLA+ Matte, filled, 250 °C, endless spool group of its own.
    Future<void> openGate(WidgetTester tester, {Map<String, dynamic> mmu = const {}, DialogResponse? dialogResponse}) =>
        open(
          tester,
          ProSheetType.mmuGate,
          'v4_3/ercf_mmu_cutter/loaded',
          data: MmuGateSheetArgs(machineUUID: machine.uuid, laneIndex: 3),
          mmu: mmu,
          dialogResponse: dialogResponse,
        );

    testWidgets('shows the gate and changes its availability', (tester) async {
      await openGate(tester);

      expect(find.text('Gate 3'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'PLA+ Matte'), findsOneWidget);
      expect(find.text('#CB5539'), findsOneWidget);
      expect(find.text('T3'), findsOneWidget);

      await tester.tap(find.text('Buffered'));
      await tester.pumpAndSettle();

      expect(gcodeSent(), ['MMU_GATE_MAP GATE=3 AVAILABLE=2']);
      await tester.unmountApp();
    });

    testWidgets('a new name is sent once, with the temperature', (tester) async {
      await openGate(tester);

      await tester.enterText(find.widgetWithText(TextField, 'PLA+ Matte'), 'Matte #1');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      // Leaving the field must not send it again.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      expect(gcodeSent(), ["MMU_GATE_MAP GATE=3 NAME='Matte #1' TEMP=250"]);
      await tester.unmountApp();
    });

    testWidgets('an unchanged field sends nothing', (tester) async {
      await openGate(tester);

      await tester.tap(find.widgetWithText(TextField, 'PLA+'));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(gcodeSent(), isEmpty);
      await tester.unmountApp();
    });

    testWidgets('Spoolman in pull mode locks the filament fields', (tester) async {
      await openGate(tester, mmu: {'spoolman_support': 'pull'}, dialogResponse: DialogResponse.confirmed());

      expect(find.text('Spoolman provides the filament of this gate'), findsOneWidget);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'PLA+ Matte')).enabled, isFalse);
      // Availability still belongs to the MMU.
      await tester.tap(find.text('Empty'));
      await tester.pumpAndSettle();

      expect(dialogs.confirms, ['Mark gate 3 as empty?']);
      expect(gcodeSent(), ['MMU_GATE_MAP GATE=3 AVAILABLE=0']);
      await tester.unmountApp();
    });

    testWidgets('marking a gate empty sends nothing when declined', (tester) async {
      await openGate(tester);

      await tester.tap(find.text('Empty'));
      await tester.pumpAndSettle();

      expect(dialogs.confirms, ['Mark gate 3 as empty?']);
      expect(gcodeSent(), isEmpty);
      await tester.unmountApp();
    });
  });

  testWidgets('back from Edit gate returns to the gate sheet', (tester) async {
    rpc = FakeJsonRpcClient();
    late WidgetRef hostRef;
    late BuildContext hostContext;
    await tester.pumpRouterApp(
      sheetRouter(
        home: Consumer(
          builder: (context, ref, _) {
            hostRef = ref;
            hostContext = context;
            // Keeps the MMU loaded, as the card does.
            ref.watch(mmuSystemProvider(machine.uuid));
            return const SizedBox.expand();
          },
        ),
      ),
      overrides: [
        bottomSheetServiceProvider.overrideWith(bottomSheetServiceImpl),
        snackBarServiceProvider.overrideWithValue(FakeSnackBarService()),
        dialogServiceProvider.overrideWithValue(FakeDialogService()),
        ...connectedMachineOverrides(machine, client: rpc, printer: _printer('v4_3/ercf_mmu_cutter/loaded')),
        isSupporterProvider.overrideWithValue(true),
      ],
    );
    await tester.pumpAndSettle();
    unawaited(MmuSheets(hostRef, machine.uuid).gateActions(hostContext, 2));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit gate'));
    await tester.pumpAndSettle();
    expect(find.text('Availability'), findsOneWidget);

    await tester.tap(find.byType(BackButtonIcon));
    await tester.pumpAndSettle();

    expect(find.text('Availability'), findsNothing);
    expect(find.text('Edit gate'), findsOneWidget);
    await tester.unmountApp();
  });

  group('tool map', () {
    const fixture = 'v4_3/ercf_mmu_cutter/loaded';

    testWidgets('flags tools whose gate does not match the slicer color', (tester) async {
      await open(
        tester,
        ProSheetType.mmuToolMap,
        fixture,
        mmu: {
          'slicer_tool_map': {
            'tools': {
              // Gate 0 holds bd6ac3, gate 2 holds 622c48.
              '0': {'color': 'bd6ac3', 'in_use': true},
              '2': {'color': '00ff00', 'in_use': true},
            },
          },
        },
      );

      expect(find.textContaining('slicer color'), findsOneWidget);
      expect(find.text('Differs'), findsOneWidget);
      // In this capture gate 1 is empty, gates 4 and 7 unknown.
      expect(find.text('Empty'), findsOneWidget);
      expect(find.text('Unknown'), findsNWidgets(2));
      await tester.unmountApp();
    });

    testWidgets('a remap is only sent on apply', (tester) async {
      await open(tester, ProSheetType.mmuToolMap, fixture);

      final apply = find.widgetWithText(FilledButton, 'Apply');
      expect(tester.widget<FilledButton>(apply).onPressed, isNull);

      await tester.tap(find.text('T2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gate 3').last);
      await tester.pumpAndSettle();
      expect(gcodeSent(), isEmpty);

      await tester.tap(apply);
      await tester.pumpAndSettle();

      expect(gcodeSent(), ['MMU_TTG_MAP MAP=0,1,3,3,4,5,6,7 QUIET=1']);
      expect(find.text('Tool → gate map'), findsNothing);
      await tester.unmountApp();
    });

    testWidgets('reset maps every tool to its own gate', (tester) async {
      await open(
        tester,
        ProSheetType.mmuToolMap,
        fixture,
        mmu: {
          'ttg_map': [1, 0, 2, 3, 4, 5, 6, 7],
        },
      );

      await tester.tap(find.widgetWithText(OutlinedButton, 'Reset 1:1'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
      await tester.pumpAndSettle();

      expect(gcodeSent(), ['MMU_TTG_MAP MAP=0,1,2,3,4,5,6,7 QUIET=1']);
      await tester.unmountApp();
    });
  });

  group('status', () {
    testWidgets('shows the loaded filament, its position and the selector', (tester) async {
      await open(tester, ProSheetType.mmuStatus, 'v4_3/ercf_mmu_cutter/loaded');

      expect(find.text('MMU status'), findsOneWidget);
      expect(find.text('Filament position'), findsOneWidget);
      expect(find.text('Bowden'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Tool changes this print'), 100);
      expect(find.text('Selector'), findsOneWidget);
      expect(gcodeSent(), isEmpty);
      await tester.unmountApp();
    });

    testWidgets('leaves out what the unit does not have', (tester) async {
      await open(tester, ProSheetType.mmuStatus, 'v4_3/boxturtle/loaded');
      await tester.scrollUntilVisible(find.text('Tool changes this print'), 100);

      expect(find.text('Selector'), findsNothing);
      await tester.unmountApp();
    });

    testWidgets('marks where a load failed', (tester) async {
      // A load that stopped in the bowden: the next sensor, the extruder's, is where it failed.
      await open(
        tester,
        ProSheetType.mmuStatus,
        'v4_3/ercf_mmu_cutter/loaded',
        mmu: {'print_state': 'pause_locked', 'filament_pos': 3, 'filament_direction': 1},
      );
      await tester.scrollUntilVisible(find.text('Failed here'), 100);

      expect(find.text('Failed here'), findsOneWidget);
      await tester.unmountApp();
    });
  });

  group('endless spool', () {
    testWidgets('pairs two gates and sends every group with Apply', (tester) async {
      await open(tester, ProSheetType.mmuEndlessSpool, 'v4_3/ercf_mmu_cutter/loaded');

      expect(find.text('Group 1'), findsNothing);
      await tester.tap(find.text('Gate 0 · ABS+'));
      await tester.pumpAndSettle();
      // Nothing is grouped yet: only the gates to pair with.
      expect(find.text('GROUPS'), findsNothing);
      await tester.tap(find.text('Gate 4'));
      await tester.pumpAndSettle();

      expect(find.text('Group 1'), findsNWidgets(2));
      expect(gcodeSent(), isEmpty);

      // The new group comes first for the next gate, above the gates on their own.
      await tester.tap(find.text('Gate 5 · ABS+'));
      await tester.pumpAndSettle();
      expect(find.text('GROUPS'), findsOneWidget);
      expect(find.text('Gates 0, 4'), findsOneWidget);
      expect(find.text('PAIR WITH A GATE'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Gates 0, 4')).dy,
        lessThan(tester.getTopLeft(find.text('PAIR WITH A GATE')).dy),
      );
      await tester.tap(find.byType(BackButtonIcon).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(gcodeSent(), ['MMU_ENDLESS_SPOOL GROUPS=4,1,2,3,4,5,6,7 QUIET=1']);
      await tester.unmountApp();
    });

    testWidgets('groups gates with the same material and color', (tester) async {
      await open(
        tester,
        ProSheetType.mmuEndlessSpool,
        'v4_3/ercf_mmu_cutter/loaded',
        mmu: {
          // Gates 2 and 3 both hold this PLA+.
          'gate_color': ['bd6ac3', '06bdf4', '622c48', '622c48', 'c7a5c9', '9a3fc1', 'da9735', 'bb2564'],
          'gate_color_rgb': [
            [0.741, 0.416, 0.765],
            [0.024, 0.741, 0.957],
            [0.384, 0.173, 0.282],
            [0.384, 0.173, 0.282],
            [0.78, 0.647, 0.788],
            [0.604, 0.247, 0.757],
            [0.855, 0.592, 0.208],
            [0.733, 0.145, 0.392],
          ],
        },
      );

      await tester.tap(find.text('Group by filament'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(gcodeSent(), ['MMU_ENDLESS_SPOOL GROUPS=0,1,2,2,4,5,6,7 QUIET=1']);
      await tester.unmountApp();
    });

    testWidgets('the switch turns it on right away', (tester) async {
      await open(tester, ProSheetType.mmuEndlessSpool, 'v4_3/ercf_mmu_cutter/loaded');

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(gcodeSent(), ['MMU_ENDLESS_SPOOL ENABLE=1 QUIET=1']);
      await tester.unmountApp();
    });

    testWidgets('groups built by Happy Hare from the gate map are read-only', (tester) async {
      await open(
        tester,
        ProSheetType.mmuEndlessSpool,
        'v4_3/ercf_mmu_cutter/loaded',
        config: {
          'mmu_parameters': {'endless_spool_auto_groups': 1},
        },
      );

      expect(find.textContaining('endless_spool_auto_groups'), findsOneWidget);
      await tester.tap(find.text('Gate 0 · ABS+'));
      await tester.pumpAndSettle();
      expect(find.text('Gate 4'), findsNothing);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Group by filament')).onPressed, isNull);
      await tester.unmountApp();
    });
  });
}
