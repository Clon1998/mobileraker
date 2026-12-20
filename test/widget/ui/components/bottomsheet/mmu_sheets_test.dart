/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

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
import 'package:mobileraker_pro/service/ui/pro_sheet_type.dart';
import 'package:test_support/test_support.dart';

import '../../../../helpers/sheet_router.dart';

/// Happy Hare simulator captures, shared with the common marshalling tests.
Printer _printer(String fixture) {
  final json = jsonDecode(File('common/test_resources/mmu/happy_hare/$fixture.json').readAsStringSync());
  final status = (json as Map<String, dynamic>)['status'] as Map<String, dynamic>;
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

  Future<void> open(WidgetTester tester, ProSheetType type, String fixture, {DialogResponse? dialogResponse}) async {
    rpc = FakeJsonRpcClient();
    dialogs = FakeDialogService(response: dialogResponse);
    await tester.openSheet(
      BottomSheetConfig(type: type, data: machine.uuid),
      overrides: [
        snackBarServiceProvider.overrideWithValue(FakeSnackBarService()),
        dialogServiceProvider.overrideWithValue(dialogs),
        ...connectedMachineOverrides(machine, client: rpc, printer: _printer(fixture)),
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

    testWidgets('the endless spool switch toggles it', (tester) async {
      await open(tester, ProSheetType.mmuActions, 'v4_3/ercf_mmu_cutter/loaded');

      final value = tester.widget<Switch>(find.byType(Switch).first).value;
      await tester.tap(find.text('Endless spool'));
      await tester.pumpAndSettle();

      expect(gcodeSent(), ['MMU_ENDLESS_SPOOL ENABLE=${value ? 0 : 1} QUIET=1']);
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
}
