/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/hive/octoeverywhere.dart';
import 'package:common/data/model/hive/remote_interface.dart';
import 'package:common/service/misc_providers.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// The app gets it through common.
// ignore: depend_on_referenced_packages
import 'package:network_info_plus/network_info_plus.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

void main() {
  setUpWidgetTests();

  final remote = RemoteInterface(remoteUri: Uri.parse('https://voron.example.com'));
  final octo = OctoEverywhere(
    appApiToken: 't',
    authBasicHttpPassword: 'p',
    authBasicHttpUser: 'u',
    authBearerToken: 'b',
    appConnectionId: 'c',
    url: 'https://voron.octoeverywhere.com',
  );

  testWidgets('without a remote connection says so', (tester) async {
    final h = PrinterEditHarness();
    await h.open(tester, section: PrinterEditSection.remote);

    expect(find.text('No remote connection'), findsOneWidget);
    expect(find.text('WiFi Information Unavailable'), findsNothing);
  });

  testWidgets('warns when the Wi-Fi name can\'t be read', (tester) async {
    final h = PrinterEditHarness(permission: PermissionStatus.denied);
    await h.open(tester, section: PrinterEditSection.remote);

    expect(find.text('WiFi Information Unavailable'), findsOneWidget);
    expect(find.text('Grant permission'), findsOneWidget);
  });

  testWidgets('linking a remote connection is saved with Save', (tester) async {
    final h = PrinterEditHarness();
    h.sheets.result = BottomSheetResult.confirmed(remote);
    await h.open(tester, section: PrinterEditSection.remote);

    await tester.tap(find.text('No remote connection'));
    await tester.pumpAndSettle();
    expect(find.text('voron.example.com'), findsOneWidget);
    expect(h.machines.updated, isEmpty);
    await tapSave(tester);

    expect(h.machines.updated.single.remoteInterface, remote);
  });

  testWidgets('removing the remote connection is saved with Save', (tester) async {
    final h = PrinterEditHarness(machine: testMachine.copyWith(remoteInterface: remote));
    h.sheets.result = BottomSheetResult.confirmed(null);
    await h.open(tester, section: PrinterEditSection.remote);

    await tester.tap(find.text('voron.example.com'));
    await tester.pumpAndSettle();
    expect(find.text('No remote connection'), findsOneWidget);
    await tapSave(tester);

    final saved = h.machines.updated.single;
    expect(saved.remoteInterface, isNull);
    expect(saved.octoEverywhere, isNull);
  });

  testWidgets('a second remote service is refused', (tester) async {
    final h = PrinterEditHarness(machine: testMachine.copyWith(octoEverywhere: octo));
    h.sheets.result = BottomSheetResult.confirmed(remote);
    await h.open(tester, section: PrinterEditSection.remote);

    await tester.tap(find.textContaining('OctoEverywhere'));
    await tester.pumpAndSettle();

    expect(h.snackBars.shown.single.title, 'Remote Connection Found');
    expect(saveBar, findsNothing);
  });

  group('home Wi-Fi names', () {
    Future<PrinterEditHarness> openWith(WidgetTester tester, _Wifi wifi, {List<String> ssids = const ['HomeNet']}) async {
      final h = PrinterEditHarness(machine: testMachine.copyWith(localSsids: ssids));
      await h.open(
        tester,
        section: PrinterEditSection.remote,
        extraOverrides: [networkInfoServiceProvider.overrideWithValue(wifi)],
      );
      await tester.ensureVisible(find.text('Add current Wi-Fi'));
      await tester.pumpAndSettle();
      return h;
    }

    Future<void> addCurrent(WidgetTester tester) async {
      await tester.tap(find.text('Add current Wi-Fi'));
      await tester.pumpAndSettle();
    }

    testWidgets('Add current Wi-Fi adds the phone\'s network, saved with Save', (tester) async {
      final h = await openWith(tester, _Wifi(name: 'Garage'));

      await addCurrent(tester);
      expect(find.text('Garage'), findsOneWidget);
      await tapSave(tester);

      expect(h.machines.updated.single.localSsids, ['HomeNet', 'Garage']);
    });

    testWidgets('the current network already in the list is not added twice', (tester) async {
      final h = await openWith(tester, _Wifi(name: 'HomeNet'));

      await addCurrent(tester);

      expect(h.snackBars.shown.single.title, '"HomeNet" is already in the list.');
      expect(saveBar, findsNothing);
    });

    for (final (what, wifi) in [
      ('no name', _Wifi()),
      ('an empty name', _Wifi(name: '')),
      ('an error', _Wifi(error: PlatformException(code: 'denied'))),
    ]) {
      testWidgets('$what while reading the network warns and adds nothing', (tester) async {
        final h = await openWith(tester, wifi);

        await addCurrent(tester);

        expect(h.snackBars.shown.single.title, 'Error while fetching WiFi name!');
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(saveBar, findsNothing);
      });
    }

    testWidgets('a name can be edited and removed', (tester) async {
      final h = await openWith(tester, _Wifi(), ssids: ['HomeNet', 'Garage']);

      await tester.tap(find.text('HomeNet'));
      await tester.pumpAndSettle();
      await tester.enterText(textField('WiFi Name (SSID)'), 'HomeNet-5G');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Apply'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Remove').last);
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(h.machines.updated.single.localSsids, ['HomeNet-5G']);
    });

    testWidgets('editing a name to itself is no edit, and its own name is not "already in the list"', (tester) async {
      await openWith(tester, _Wifi());

      await tester.tap(find.text('HomeNet'));
      await tester.pumpAndSettle();
      await tester.enterText(textField('WiFi Name (SSID)'), 'HomeNet');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Apply'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
      await tester.pumpAndSettle();

      expect(find.text('"HomeNet" is already in the list.'), findsNothing);
      expect(saveBar, findsNothing);
    });
  });
}

class _Wifi extends Fake implements NetworkInfo {
  _Wifi({this.name, this.error});

  final String? name;
  final Object? error;

  @override
  Future<String?> getWifiName() async {
    if (error != null) throw error!;
    return name;
  }
}
