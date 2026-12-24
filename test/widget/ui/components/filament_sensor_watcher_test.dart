/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:convert';
import 'dart:io';

import 'package:common/data/dto/machine/printer.dart';
import 'package:common/data/dto/machine/printer_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/components/filament_sensor_watcher.dart';
import 'package:test_support/test_support.dart';

/// A printer with an empty sensor of its own (`runout`) and, if [mmuFixture] is set, a Happy Hare MMU whose
/// simulator capture includes MMU sensors that read empty.
Printer _printer({String? mmuFixture}) {
  final builder = PrinterBuilder.preview();
  if (mmuFixture != null) {
    final json = jsonDecode(File('common/test_resources/mmu/happy_hare/$mmuFixture.json').readAsStringSync());
    final status = (json as Map<String, dynamic>)['status'] as Map<String, dynamic>;
    for (final key in status.keys) {
      builder.partialUpdateField(key, status);
    }
  }
  builder.partialUpdateField('filament_switch_sensor runout', {
    'filament_switch_sensor runout': {'filament_detected': false, 'enabled': true},
  });
  return builder.build();
}

void main() {
  setUpWidgetTests();

  final machine = Fixtures.machine();

  Future<FakeDialogService> pumpWatcher(WidgetTester tester, Printer printer) async {
    final dialogs = FakeDialogService();
    await tester.pumpApp(
      FilamentSensorWatcher(machineUUID: machine.uuid, child: const SizedBox()),
      overrides: [
        ...uiServiceOverrides(dialogs: dialogs),
        ...connectedMachineOverrides(machine, client: FakeJsonRpcClient(), printer: printer),
      ],
    );
    await tester.pumpAndSettle();
    return dialogs;
  }

  testWidgets('warns about an empty sensor', (tester) async {
    final dialogs = await pumpWatcher(tester, _printer());

    expect(dialogs.requests.map((r) => r.body), ["Sensor 'Runout' has been triggered.\n\n${_bodyTail()}"]);
    await tester.unmountApp();
  });

  testWidgets("skips the MMU's sensors but still warns about the printer's own", (tester) async {
    // BoxTurtle's tension and compression sensors read empty while the filament is at rest.
    final dialogs = await pumpWatcher(tester, _printer(mmuFixture: 'v4_3/boxturtle/loaded'));

    expect(dialogs.requests, hasLength(1));
    expect(dialogs.requests.single.body, contains("'Runout'"));
    await tester.unmountApp();
  });
}

String _bodyTail() => 'Please check the printer and the sensor to ensure filament is available or disable the sensor.';
