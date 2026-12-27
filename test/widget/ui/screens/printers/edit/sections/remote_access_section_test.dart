/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/octoeverywhere/app_portal_result.dart';
import 'package:common/data/model/hive/octoeverywhere.dart';
import 'package:common/data/model/hive/remote_interface.dart';
import 'package:common/service/misc_providers.dart';
import 'package:common/exceptions/octo_everywhere_exception.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// The app gets it through common.
// ignore: depend_on_referenced_packages
import 'package:network_info_plus/network_info_plus.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:mobileraker/ui/screens/printers/edit/sections/remote_connection_page.dart';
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

  final portal = AppPortalResult(
    appApiToken: 't',
    authBasicHttpUser: 'u',
    authBasicHttpPassword: 'p',
    authBearerToken: 'b',
    appConnectionID: 'c',
    url: 'https://voron.octoeverywhere.com',
  );

  Finder providerTile(String title) => find.widgetWithText(ListTile, title);

  group('provider list', () {
    test('Obico only with its flag, the services in either order, the own address last', () {
      expect(RemoteProvider.listed(obicoEnabled: false, obicoFirst: true), [
        RemoteProvider.octoeverywhere,
        RemoteProvider.manual,
      ]);
      expect(RemoteProvider.listed(obicoEnabled: true, obicoFirst: false), [
        RemoteProvider.octoeverywhere,
        RemoteProvider.obico,
        RemoteProvider.manual,
      ]);
      expect(RemoteProvider.listed(obicoEnabled: true, obicoFirst: true), [
        RemoteProvider.obico,
        RemoteProvider.octoeverywhere,
        RemoteProvider.manual,
      ]);
    });

    testWidgets('without a remote connection lists the ways to add one', (tester) async {
      final h = PrinterEditHarness();
      await h.open(tester, section: PrinterEditSection.remote);

      expect(providerTile('OctoEverywhere'), findsOneWidget);
      expect(providerTile('Own address'), findsOneWidget);
      expect(providerTile('Obico'), findsNothing);
      expect(find.text('WiFi Information Unavailable'), findsNothing);
    });

    testWidgets('lists Obico while its flag is on', (tester) async {
      final h = PrinterEditHarness(remoteFlags: {'obico_remote_connection': true});
      await h.open(tester, section: PrinterEditSection.remote);

      expect(providerTile('Obico'), findsOneWidget);
    });

    testWidgets('with a connection shows it, and the other ways disabled', (tester) async {
      final h = PrinterEditHarness(machine: testMachine.copyWith(octoEverywhere: octo));
      await h.open(tester, section: PrinterEditSection.remote);

      expect(find.text('In use · voron.octoeverywhere.com'), findsOneWidget);
      final manual = tester.widget<ListTile>(providerTile('Own address'));
      expect(manual.enabled, isFalse);
      expect(find.text('Unlink OctoEverywhere first'), findsOneWidget);
    });
  });

  testWidgets('warns when the Wi-Fi name can\'t be read', (tester) async {
    final h = PrinterEditHarness(permission: PermissionStatus.denied);
    await h.open(tester, section: PrinterEditSection.remote);

    expect(find.text('WiFi Information Unavailable'), findsOneWidget);
    expect(find.text('Grant permission'), findsOneWidget);
  });

  group('services', () {
    testWidgets('linking OctoEverywhere is saved right away', (tester) async {
      final h = PrinterEditHarness();
      h.machines.octoLink = portal;
      await h.open(tester, section: PrinterEditSection.remote);

      await tester.tap(providerTile('OctoEverywhere'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Link OctoEverywhere'));
      await tester.pumpAndSettle();

      expect(h.machines.updated.single.octoEverywhere, OctoEverywhere.fromDto(portal));
      expect(h.snackBars.shown.single.title, 'Linked to OctoEverywhere.');
      // Back on Remote access, with nothing left to save.
      expect(find.text('In use · voron.octoeverywhere.com'), findsOneWidget);
      expect(saveBar, findsNothing);
    });

    testWidgets('linking Obico with an own server saves the tunnel', (tester) async {
      final h = PrinterEditHarness(remoteFlags: {'obico_remote_connection': true});
      final tunnel = Uri.parse('https://u:p@tunnel.obico.example.com');
      h.machines.obicoLink = tunnel;
      await h.open(tester, section: PrinterEditSection.remote, item: RemoteProvider.obico.name);

      await tester.enterText(textField('Self-hosted URL (optional)'), 'https://obico.example.com');
      await tester.tap(find.text('Link Obico'));
      await tester.pumpAndSettle();

      expect(h.machines.obicoServers.single, Uri.parse('https://obico.example.com'));
      expect(h.machines.updated.single.obicoTunnel, tunnel);
      expect(h.popped.single, isTrue);
    });

    testWidgets('a cancelled link saves nothing and says why', (tester) async {
      final h = PrinterEditHarness();
      h.machines.octoLink = const OctoEverywhereException('Setup process canceled!');
      await h.open(tester, section: PrinterEditSection.remote, item: RemoteProvider.octoeverywhere.name);

      await tester.tap(find.text('Link OctoEverywhere'));
      await tester.pumpAndSettle();

      expect(h.machines.updated, isEmpty);
      expect(h.snackBars.shown.single.title, 'Linking with OctoEverywhere failed');
      expect(find.text('Link OctoEverywhere'), findsOneWidget);
    });

    testWidgets('unlinking is saved right away after confirming', (tester) async {
      final h = PrinterEditHarness(
        machine: testMachine.copyWith(octoEverywhere: octo),
        dialogResponse: DialogResponse.confirmed(),
      );
      await h.open(tester, section: PrinterEditSection.remote, item: RemoteProvider.octoeverywhere.name);

      expect(find.text('Linked with OctoEverywhere'), findsOneWidget);
      await tester.tap(find.text('Unlink OctoEverywhere'));
      await tester.pumpAndSettle();

      expect(h.dialogs.confirms.single, 'Unlink Voron?');
      expect(h.machines.updated.single.octoEverywhere, isNull);
      expect(h.popped.single, isTrue);
    });

    testWidgets('another connection in use blocks linking', (tester) async {
      final h = PrinterEditHarness(machine: testMachine.copyWith(remoteInterface: remote));
      await h.open(tester, section: PrinterEditSection.remote, item: RemoteProvider.octoeverywhere.name);

      expect(find.text('Own address is in use'), findsOneWidget);
      final button = tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Link OctoEverywhere'));
      expect(button.onPressed, isNull);
    });
  });

  group('own address', () {
    testWidgets('is saved with Save', (tester) async {
      final h = PrinterEditHarness();
      await h.open(tester, section: PrinterEditSection.remote, item: RemoteProvider.manual.name);

      await tester.enterText(textField('Alternative Address'), 'https://voron.example.com');
      await tester.pumpAndSettle();
      await tapSave(tester);

      final saved = h.machines.updated.single.remoteInterface!;
      expect(saved.remoteUri.host, 'voron.example.com');
      expect(saved.timeout, 10);
      expect(h.popped.single, isTrue);
    });

    testWidgets('tests the entered address with the printer\'s API key', (tester) async {
      final h = PrinterEditHarness();
      await h.open(tester, section: PrinterEditSection.remote, item: RemoteProvider.manual.name);

      await tester.enterText(textField('Alternative Address'), 'https://voron.example.com');
      await tester.ensureVisible(find.text('Test connection'));
      await tester.tap(find.text('Test connection'));
      await tester.pumpAndSettle();

      final draft = h.tester.tested.single;
      expect(draft.httpUri.host, 'voron.example.com');
      expect(draft.apiKey, 'secret');
    });

    testWidgets('can\'t be saved while a service is linked', (tester) async {
      final h = PrinterEditHarness(machine: testMachine.copyWith(octoEverywhere: octo));
      await h.open(tester, section: PrinterEditSection.remote, item: RemoteProvider.manual.name);

      expect(find.text('OctoEverywhere is in use'), findsOneWidget);
      await tester.enterText(textField('Alternative Address'), 'https://voron.example.com');
      await tester.pumpAndSettle();
      expect(saveButton(tester).onPressed, isNull);
    });

    testWidgets('is removed after confirming', (tester) async {
      final h = PrinterEditHarness(
        machine: testMachine.copyWith(remoteInterface: remote),
        dialogResponse: DialogResponse.confirmed(),
      );
      await h.open(tester, section: PrinterEditSection.remote, item: RemoteProvider.manual.name);

      await tester.ensureVisible(find.text('Remove address'));
      await tester.tap(find.text('Remove address'));
      await tester.pumpAndSettle();

      expect(h.machines.updated.single.remoteInterface, isNull);
    });
  });

  testWidgets('saving the home Wi-Fis keeps the remote connection', (tester) async {
    final h = PrinterEditHarness(machine: testMachine.copyWith(octoEverywhere: octo, localSsids: ['HomeNet']));
    await h.open(
      tester,
      section: PrinterEditSection.remote,
      extraOverrides: [networkInfoServiceProvider.overrideWithValue(_Wifi(name: 'Garage'))],
    );

    await tester.ensureVisible(find.text('Add current Wi-Fi'));
    await tester.tap(find.text('Add current Wi-Fi'));
    await tester.pumpAndSettle();
    await tapSave(tester);

    final saved = h.machines.updated.single;
    expect(saved.localSsids, ['HomeNet', 'Garage']);
    expect(saved.octoEverywhere, octo);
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
