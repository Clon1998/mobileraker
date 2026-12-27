/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/network/json_rpc_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/printers/edit/components/connection_tester.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

void main() {
  setUpWidgetTests();

  const name = 'Displayname';
  const address = 'Printer - Address';
  const apiKey = 'Moonraker - API Key';
  const timeout = 'Client timeout';

  testWidgets('shows the stored connection, saved on this phone', (tester) async {
    final h = PrinterEditHarness();
    await h.open(tester, section: PrinterEditSection.connection);

    expect(find.text('Saved on this phone, only for Voron.'), findsOneWidget);
    expect(textOf(tester, name), 'Voron');
    expect(textOf(tester, address), 'http://voron.local');
    expect(textOf(tester, apiKey), 'secret');
    expect(textOf(tester, timeout), '10');
  });

  testWidgets('saving stores the edited connection on the machine and goes back', (tester) async {
    final h = PrinterEditHarness();
    await h.open(tester, section: PrinterEditSection.connection);

    await tester.enterText(textField(name), 'Voron 2.4');
    await tester.enterText(textField(address), '192.168.1.42');
    await tester.enterText(textField(apiKey), 'new-key');
    await tester.enterText(textField(timeout), '30');
    await tester.pumpAndSettle();
    expect(find.text('Saves on this phone'), findsOneWidget);
    await tapSave(tester);

    final saved = h.machines.updated.single;
    expect(saved.uuid, 'm1');
    expect(saved.name, 'Voron 2.4');
    expect(saved.httpUri, Uri.parse('http://192.168.1.42'));
    expect(saved.apiKey, 'new-key');
    expect(saved.timeout, 30);
    expect(h.popped, [true]);
    expect(h.snackBars.shown.single.title, 'Connection saved for Voron');
  });

  testWidgets('an emptied API key is stored as none', (tester) async {
    final h = PrinterEditHarness();
    await h.open(tester, section: PrinterEditSection.connection);

    await tester.enterText(textField(apiKey), '');
    await tester.pumpAndSettle();
    await tapSave(tester);

    expect(h.machines.updated.single.apiKey, isNull);
  });

  testWidgets('saving works while the printer is offline: the connection is stored on the phone', (tester) async {
    final h = PrinterEditHarness(clientState: ClientState.error);
    await h.open(tester, section: PrinterEditSection.connection);

    await tester.enterText(textField(address), '192.168.1.42');
    await tester.pumpAndSettle();
    expect(saveButton(tester).onPressed, isNotNull);
    await tapSave(tester);

    expect(h.machines.updated.single.httpUri, Uri.parse('http://192.168.1.42'));
  });

  testWidgets('an invalid address blocks saving and the test', (tester) async {
    final h = PrinterEditHarness();
    await h.open(tester, section: PrinterEditSection.connection);

    await tester.enterText(textField(address), 'not an address !');
    await tester.pumpAndSettle();
    expect(find.text('Fix the marked fields to save'), findsOneWidget);
    await tester.tap(find.text('Test connection'));
    await tester.pumpAndSettle();
    await tapSave(tester);

    expect(h.tester.tested, isEmpty);
    expect(h.machines.updated, isEmpty);
  });

  group('Test connection', () {
    testWidgets('tests the entered, unsaved values and shows what it reached', (tester) async {
      final h = PrinterEditHarness(
        testResult: ConnectionTestPassed(
          uri: Uri.parse('http://192.168.1.42'),
          latency: const Duration(milliseconds: 38),
          moonrakerVersion: 'v0.9.3-12',
          klippyState: 'ready',
        ),
      );
      await h.open(tester, section: PrinterEditSection.connection);

      await tester.enterText(textField(address), '192.168.1.42');
      await tester.enterText(textField(apiKey), 'other-key');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test connection'));
      await tester.pumpAndSettle();

      final draft = h.tester.tested.single;
      expect(draft.httpUri, Uri.parse('http://192.168.1.42'));
      expect(draft.apiKey, 'other-key');
      expect(find.text('Reached http://192.168.1.42 in 38 ms'), findsOneWidget);
      expect(find.textContaining('Moonraker v0.9.3-12'), findsOneWidget);
      // Testing saves nothing.
      expect(h.machines.updated, isEmpty);
      expect(saveBar, findsOneWidget);
    });

    testWidgets('a refused API key says so', (tester) async {
      final h = PrinterEditHarness(testResult: ConnectionTestUnauthorized(uri: Uri.parse('http://voron.local')));
      await h.open(tester, section: PrinterEditSection.connection);

      await tester.tap(find.text('Test connection'));
      await tester.pumpAndSettle();

      expect(find.text('API key refused'), findsOneWidget);
    });

    testWidgets('a timeout names the waited time', (tester) async {
      final h = PrinterEditHarness(
        testResult: ConnectionTestFailed(
          uri: Uri.parse('http://voron.local'),
          reason: 'timeout',
          timeout: const Duration(seconds: 10),
          timedOut: true,
        ),
      );
      await h.open(tester, section: PrinterEditSection.connection);

      await tester.tap(find.text('Test connection'));
      await tester.pumpAndSettle();

      expect(find.text('No connection to http://voron.local'), findsOneWidget);
      expect(find.textContaining('No answer within 10 s'), findsOneWidget);
    });
  });
}
