/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobileraker/routing/app_router.dart';
import 'package:mobileraker/service/deep_link/deep_link.dart';
import 'package:mobileraker/service/deep_link/deep_link_service.dart';
import 'package:test_support/test_support.dart';

void main() {
  setUpWidgetTests();

  late _FakeAppLinks appLinks;
  late FakeSelectedMachineService selection;
  late FakeSnackBarService snackBars;
  late GoRouter router;
  late ProviderContainer container;

  final machine = Fixtures.machine(uuid: '4f1c2c8e-7d3a-4b8e-9a5e-1f2e3d4c5b6a');

  Future<void> pumpApp(WidgetTester tester) async {
    appLinks = _FakeAppLinks();
    selection = FakeSelectedMachineService();
    snackBars = FakeSnackBarService();
    router = GoRouter(
      initialLocation: '/settings',
      routes: [
        GoRoute(path: '/', name: AppRoute.dashBoard.name, builder: (_, _) => const Text('dashboard')),
        GoRoute(path: '/settings', builder: (_, _) => const Text('settings')),
        GoRoute(path: '/printer/add', name: AppRoute.printerAdd.name, builder: (_, _) => const Text('add printer')),
      ],
    );
    await tester.pumpRouterApp(
      router,
      overrides: [
        ...uiServiceOverrides(snackBars: snackBars),
        appLinksProvider.overrideWithValue(appLinks),
        machineServiceProvider.overrideWithValue(FakeMachineService(machines: [machine])),
        selectedMachineServiceProvider.overrideWithValue(selection),
      ],
    );
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(tester.element(find.text('settings')));
    container.read(deepLinkServiceProvider).initialize();
  }

  Future<void> receive(WidgetTester tester, String link) async {
    appLinks.links.add(Uri.parse(link));
    await tester.pumpAndSettle();
  }

  testWidgets('a printer link selects the printer and opens the dashboard', (tester) async {
    await pumpApp(tester);

    await receive(tester, 'mobileraker://printer/${machine.uuid}');

    expect(selection.selections, [machine]);
    expect(find.text('dashboard'), findsOneWidget);
  });

  testWidgets('a link to an unknown printer shows a snackbar and stays', (tester) async {
    await pumpApp(tester);

    await receive(tester, 'https://mobileraker.com/printer/00000000-0000-0000-0000-000000000000');

    expect(selection.selections, isEmpty);
    expect(snackBars.shown.single.type, SnackbarType.warning);
    expect(find.text('settings'), findsOneWidget);
  });

  testWidgets('an add-printer link opens the add page with the pending link', (tester) async {
    await pumpApp(tester);

    await receive(tester, 'https://mobileraker.com/add-printer#url=192.0.2.10&name=Workshop');

    expect(find.text('add printer'), findsOneWidget);
    expect(
      container.read(pendingAddPrinterLinkProvider),
      AddPrinterLink(url: Uri.parse('http://192.0.2.10'), name: 'Workshop'),
    );

    // A second link while the page is open does not push another page
    expect(router.routerDelegate.currentConfiguration.matches, hasLength(2));
    await receive(tester, 'https://mobileraker.com/add-printer#url=192.0.2.11');
    expect(router.routerDelegate.currentConfiguration.matches, hasLength(2));
    expect(container.read(pendingAddPrinterLinkProvider), AddPrinterLink(url: Uri.parse('http://192.0.2.11')));
  });

  testWidgets('other links are ignored', (tester) async {
    await pumpApp(tester);

    await receive(tester, 'mobileraker://octoeverywhere?appApiToken=x');
    await receive(tester, 'https://mobileraker.com/eula.html');

    expect(find.text('settings'), findsOneWidget);
    expect(snackBars.shown, isEmpty);
  });
}

class _FakeAppLinks extends Fake implements AppLinks {
  final links = StreamController<Uri>();

  @override
  Stream<Uri> get uriLinkStream => links.stream;
}
