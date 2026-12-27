/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/device_fcm_settings_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/printers/edit/components/connection_tester.dart';
import 'package:test_support/test_support.dart';

import 'printer_edit_harness.dart';

/// Whole trips through the hub and its pages, with the real routes between them.
void main() {
  setUpWidgetTests();

  testWidgets('Motion: the printer drops mid-edit, the edit survives a back and is saved after reconnecting', (
    tester,
  ) async {
    final h = PrinterEditHarness(settings: MachineSettings(speedXY: 100, speedZ: 20));
    await h.open(tester, extraOverrides: [deviceFcmSettingsServiceProvider.overrideWithValue(_NoFcm())]);
    expect(find.text('X/Y 100 mm/s · Z 20 mm/s'), findsOneWidget);

    // Open Motion and change the speed.
    await tester.tap(find.text('Motion'));
    await tester.pumpAndSettle();
    await tester.enterText(textField('X/Y'), '250');
    await tester.pumpAndSettle();

    // The printer drops: the edit stays, Save waits.
    h.clientState.value = ClientState.error;
    await tester.pumpAndSettle();
    expect(saveButton(tester).onPressed, isNull);

    // Back asks; Keep editing stays on the page with the edit.
    h.dialogs.response = DialogResponse.aborted();
    await pressBack(tester);
    expect(h.dialogs.confirms, ['Discard changes?']);
    expect(textOf(tester, 'X/Y'), '250');

    // The printer is back: Save works and returns to the hub, which shows the new value.
    h.clientState.value = ClientState.connected;
    await tester.pumpAndSettle();
    await tapSave(tester);

    expect(h.machines.settingsUpdates.single.$2.speedXY, 250);
    expect(h.snackBars.shown.single.title, 'Motion saved on Voron');
    expect(find.text('On the printer'), findsOneWidget);
    expect(find.text('X/Y 250 mm/s · Z 20 mm/s'), findsOneWidget);
  });

  testWidgets('Connection is tested and saved, then a webcam edit is dropped on back', (tester) async {
    final h = PrinterEditHarness(
      testResult: ConnectionTestPassed(uri: Uri.parse('http://10.0.0.5'), latency: const Duration(milliseconds: 12)),
    );
    await h.open(tester, extraOverrides: [deviceFcmSettingsServiceProvider.overrideWithValue(_NoFcm())]);

    // Connection: new address, test it, save it.
    await tester.tap(find.text('Connection'));
    await tester.pumpAndSettle();
    await tester.enterText(textField('Printer - Address'), '10.0.0.5');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test connection'));
    await tester.pumpAndSettle();
    expect(find.text('Reached http://10.0.0.5 in 12 ms'), findsOneWidget);
    await tapSave(tester);
    expect(h.machines.updated.single.httpUri, Uri.parse('http://10.0.0.5'));
    expect(find.text('On this phone'), findsOneWidget);

    // Webcams: start a new one, name it, then leave with the system back button and discard.
    await tester.tap(find.text('Webcams'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add webcam'));
    await tester.pumpAndSettle();
    await tester.enterText(textField('Displayname'), 'Chamber');
    await tester.pumpAndSettle();
    h.dialogs.response = DialogResponse.confirmed();
    await pressBack(tester);
    expect(h.dialogs.confirms, ['Discard changes?']);

    // Back on the webcam list, which has nothing to save; once more to the hub.
    expect(find.text('Add webcam'), findsOneWidget);
    expect(find.text('Chamber'), findsNothing);
    await pressBack(tester);

    expect(find.text('On this phone'), findsOneWidget);
    expect(h.webcams.saved, isEmpty);
    expect(h.machines.settingsUpdates, isEmpty);
  });
}

class _NoFcm extends Fake implements DeviceFcmSettingsService {}
