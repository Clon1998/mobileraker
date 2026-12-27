/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/server/klipper.dart';
import 'package:common/data/dto/server/moonraker_version.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/data/model/moonraker_db/settings/macro_group.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/device_fcm_settings_service.dart';
import 'package:common/service/machine_last_seen_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/service/ui/dialog_service_impl.dart';
import 'package:mobileraker/ui/components/dialog/import_settings/import_settings_dialog.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:test_support/test_support.dart';

import 'printer_edit_harness.dart';

class _FakeFcmService extends Fake implements DeviceFcmSettingsService {
  final List<String> calls = [];

  @override
  Future<void> clearAllDeviceFcm(Machine machine) async => calls.add('clear');

  @override
  Future<void> syncDeviceFcmToMachine(Machine machine, [bool clearOrphan = false]) async => calls.add('sync');
}

void main() {
  setUpWidgetTests();

  final settings = MachineSettings(speedXY: 120, speedZ: 15, macroGroups: [MacroGroup(name: 'Prep')]);

  /// Scrolls the hub until [finder] is fully on screen.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  ListTile row(WidgetTester tester, String title) => tester.widget<ListTile>(find.widgetWithText(ListTile, title));

  Future<PrinterEditHarness> openHub(
    WidgetTester tester, {
    ClientState clientState = ClientState.connected,
    KlipperState klippy = KlipperState.ready,
    bool supporter = true,
    PermissionStatus permission = PermissionStatus.granted,
    Machine? machine,
    _FakeFcmService? fcm,
    TestDevice device = TestDevice.phone,
    DateTime? lastSeen,
    MoonrakerVersion? moonrakerVersion,
    Duration reloadDelay = Duration.zero,
  }) async {
    final h = PrinterEditHarness(
      reloadDelay: reloadDelay,
      machine: machine,
      settings: settings,
      clientState: clientState,
      klippy: klippy,
      moonrakerVersion: moonrakerVersion,
      supporter: supporter,
      permission: permission,
    );
    await h.open(
      tester,
      device: device,
      extraOverrides: [
        deviceFcmSettingsServiceProvider.overrideWithValue(fcm ?? _FakeFcmService()),
        machineLastSeenProvider(h.machine.uuid).overrideWithValue(lastSeen),
      ],
    );
    // The first load takes as long as a reload.
    if (reloadDelay > Duration.zero) {
      await tester.pump(reloadDelay);
      await tester.pumpAndSettle();
    }
    return h;
  }

  testWidgets('groups the sections by where they are stored, with their current values', (tester) async {
    await openHub(tester);

    expect(find.text('On this phone'), findsOneWidget);
    expect(find.text('On the printer'), findsOneWidget);
    expect(find.text('voron.local · API key'), findsOneWidget);
    expect(find.text('No remote connection'), findsOneWidget);
    expect(find.text('App Theme'), findsOneWidget);
    expect(find.text('No webcams'), findsOneWidget);
    expect(find.text('X/Y 120 mm/s · Z 15 mm/s'), findsOneWidget);
    expect(find.text('1 macro group'), findsOneWidget);
    for (final title in ['Connection', 'Motion', 'Macro groups', 'Dashboard order']) {
      expect(row(tester, title).enabled, isTrue, reason: title);
    }
  });

  testWidgets('header shows the state as a pill and the versions as chips', (tester) async {
    await openHub(tester, moonrakerVersion: MoonrakerVersion.fromString('v0.9.3-12-gabcdef0'));

    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('Klipper v0.13.0'), findsOneWidget);
    expect(find.text('Moonraker v0.9.3'), findsOneWidget);
  });

  testWidgets('header leaves out a Moonraker that reports no version', (tester) async {
    await openHub(tester);

    expect(find.text('Klipper v0.13.0'), findsOneWidget);
    expect(find.textContaining('Moonraker v'), findsNothing);
  });

  testWidgets('header shows a Klipper problem in the pill', (tester) async {
    await openHub(tester, klippy: KlipperState.shutdown);

    expect(find.text('Ready'), findsNothing);
    expect(find.text(tr(KlipperState.shutdown.displayName)), findsWidgets);
  });

  testWidgets('header shows when an offline printer was last seen', (tester) async {
    await openHub(tester, clientState: ClientState.error, lastSeen: DateTime.now().subtract(const Duration(hours: 2)));

    expect(find.text('Not reachable'), findsOneWidget);
    expect(find.textContaining('Last seen'), findsOneWidget);
    expect(find.text('Klipper v0.13.0'), findsNothing);
  });

  testWidgets('a row opens its page', (tester) async {
    await openHub(tester);

    await tester.tap(find.text('Motion'));
    await tester.pumpAndSettle();

    expect(find.text('Jog speed'), findsOneWidget);
  });

  testWidgets('offline: the printer rows are off and a notice offers Retry', (tester) async {
    await openHub(tester, clientState: ClientState.error);

    expect(find.text('Printer not reachable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Not reachable'), findsOneWidget);
    for (final title in ['Webcams', 'Motion', 'Extruder & filament', 'Macro groups']) {
      expect(row(tester, title).enabled, isFalse, reason: title);
    }
    // What is stored on the phone can still be changed.
    expect(row(tester, 'Connection').enabled, isTrue);
    expect(row(tester, 'Remote access').enabled, isTrue);
  });

  testWidgets('Klipper not ready: only the pages that need Klipper are off', (tester) async {
    await openHub(tester, klippy: KlipperState.startup);

    expect(find.text('Klipper isn\'t ready'), findsOneWidget);
    for (final title in ['Webcams', 'Motion', 'Extruder & filament']) {
      expect(row(tester, title).enabled, isTrue, reason: title);
    }
    for (final title in ['Macro groups', 'Temperature presets', 'Dashboard order']) {
      expect(row(tester, title).enabled, isFalse, reason: title);
    }
  });

  testWidgets('a missing location permission marks Remote access when home Wi-Fi switching is set up', (tester) async {
    await openHub(
      tester,
      permission: PermissionStatus.denied,
      machine: testMachine.copyWith(localSsids: ['HomeNet']),
    );

    expect(
      find.descendant(of: find.widgetWithText(ListTile, 'Remote access'), matching: find.text('1 issue')),
      findsOneWidget,
    );
  });

  testWidgets('no issue without home Wi-Fi names, even without the permission', (tester) async {
    await openHub(tester, permission: PermissionStatus.denied);

    expect(find.text('1 issue'), findsNothing);
  });

  testWidgets('non-Supporters see the theme as a Supporter feature', (tester) async {
    await openHub(tester, supporter: false);

    expect(find.text('Supporter feature'), findsOneWidget);
  });

  group('actions', () {
    testWidgets('copying settings writes them to the printer right away', (tester) async {
      final h = await openHub(tester);
      h.dialogs.response = DialogResponse.confirmed(<SettingReference, dynamic>{
        (ImportableSettingType.speedXY, 'other'): 300,
      });

      await reveal(tester, find.text('Copy settings from another printer'));
      await tester.tap(find.text('Copy settings from another printer'));
      await tester.pumpAndSettle();

      expect(h.dialogs.requests.single.type, DialogType.importSettings);
      final (_, saved) = h.machines.settingsUpdates.single;
      expect(saved.speedXY, 300);
      expect(saved.macroGroups.single.name, 'Prep');
    });

    testWidgets('reset notifications asks, then clears and syncs', (tester) async {
      final fcm = _FakeFcmService();
      final h = await openHub(tester, fcm: fcm);
      h.dialogs.response = DialogResponse.confirmed();

      await reveal(tester, find.text('Reset Notifications DB'));
      await tester.tap(find.text('Reset Notifications DB'));
      await tester.pumpAndSettle();

      expect(h.dialogs.confirms.single, 'Clear Notification Device Registry?');
      expect(fcm.calls, ['clear', 'sync']);
    });

    testWidgets('copy and reset need the printer; remove does not', (tester) async {
      await openHub(tester, clientState: ClientState.error);
      await reveal(tester, find.text('Remove Printer'));

      expect(row(tester, 'Copy settings from another printer').enabled, isFalse);
      expect(row(tester, 'Reset Notifications DB').enabled, isFalse);
      expect(row(tester, 'Remove Printer').enabled, isTrue);
    });

    testWidgets('removing asks, removes and goes back', (tester) async {
      final h = await openHub(tester, reloadDelay: const Duration(milliseconds: 50));
      // As in the app, the printer is gone from storage (and the hub shows "removed") before the removal is done.
      h.machines.removeDelay = const Duration(seconds: 1);
      h.dialogs.response = DialogResponse.confirmed();

      await reveal(tester, find.text('Remove Printer'));
      await tester.tap(find.text('Remove Printer'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(h.dialogs.confirms.single, 'Delete Voron?');
      expect(h.machines.removed.single.uuid, 'm1');
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('removing is not done when the dialog is dismissed', (tester) async {
      final h = await openHub(tester);
      h.dialogs.response = DialogResponse.aborted();

      await reveal(tester, find.text('Remove Printer'));
      await tester.tap(find.text('Remove Printer'));
      await tester.pumpAndSettle();

      expect(h.machines.removed, isEmpty);
    });
  });

  group('tablet', () {
    testWidgets('shows the selected section next to the list', (tester) async {
      await openHub(tester, device: TestDevice.tablet);

      // Connection is shown first.
      expect(textOf(tester, 'Displayname'), 'Voron');
      await tester.tap(find.text('Motion'));
      await tester.pumpAndSettle();

      expect(find.text('Jog speed'), findsOneWidget);
      expect(find.text('open'), findsNothing);
    });

    testWidgets('switching away from unsaved changes asks first', (tester) async {
      final h = await openHub(tester, device: TestDevice.tablet);
      h.dialogs.response = DialogResponse.aborted();

      await tester.enterText(textField('Displayname'), 'Voron 2.4');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Motion'));
      await tester.pumpAndSettle();

      expect(h.dialogs.confirms, ['Discard changes?']);
      expect(textOf(tester, 'Displayname'), 'Voron 2.4');

      h.dialogs.response = DialogResponse.confirmed();
      await tester.tap(find.text('Motion'));
      await tester.pumpAndSettle();
      expect(find.text('Jog speed'), findsOneWidget);
    });

    testWidgets('the selected section is highlighted in the list', (tester) async {
      await openHub(tester, device: TestDevice.tablet);
      expect(row(tester, 'Connection').selected, isTrue);

      await tester.tap(find.text('Motion'));
      await tester.pumpAndSettle();

      expect(row(tester, 'Motion').selected, isTrue);
      expect(row(tester, 'Connection').selected, isFalse);
    });

    // The providers reload after a save and still hold the old values meanwhile, like in the app: longer than the
    // frames until the pane has restarted.
    const reload = Duration(seconds: 1);

    testWidgets('saving keeps the section open next to the list, with the saved values', (tester) async {
      final h = await openHub(tester, device: TestDevice.tablet, reloadDelay: reload);

      await tester.enterText(textField('Displayname'), 'Voron 2.4');
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(h.machines.updated.single.name, 'Voron 2.4');
      expect(saveBar, findsNothing);
      expect(textOf(tester, 'Displayname'), 'Voron 2.4');
      expect(h.popped, isEmpty);

      // The next save keeps the first one.
      await tester.enterText(textField('Client timeout'), '30');
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(h.machines.updated.last.name, 'Voron 2.4');
      expect(h.machines.updated.last.timeout, 30);
      await tester.pump(reload);
    });

    testWidgets('a printer section shows its saved values, and the next save keeps them', (tester) async {
      final h = await openHub(tester, device: TestDevice.tablet, reloadDelay: reload);
      await tester.tap(find.text('Motion'));
      await tester.pumpAndSettle();

      await tester.enterText(textField('X/Y'), '250');
      await tester.pumpAndSettle();
      await tapSave(tester);
      expect(textOf(tester, 'X/Y'), '250');

      await tester.enterText(textField('Z'), '30');
      await tester.pumpAndSettle();
      await tapSave(tester);

      final (_, saved) = h.machines.settingsUpdates.last;
      expect(saved.speedXY, 250);
      expect(saved.speedZ, 30);
      await tester.pump(reload);
    });
  });
}
