/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';

import 'package:common/service/moonraker/temperature_store_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/graph/graph_page.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:test_support/test_support.dart';

/// A temperature history that is still loading until [complete] is called.
class _LoadingTemperatureHistory extends TemperatureStores {
  static final completer = Completer<TemperatureStore>();

  @override
  Future<TemperatureStore> build(String machineUUID) => completer.future;
}

class _FailingTemperatureHistory extends TemperatureStores {
  @override
  Future<TemperatureStore> build(String machineUUID) => Future.error(StateError('history unavailable'));
}

void main() {
  setUpWidgetTests();

  final machine = Fixtures.machine();

  Future<void> pumpGraph(WidgetTester tester, TemperatureStores Function() history) async {
    await tester.pumpApp(
      GraphPage(machineUUID: machine.uuid),
      device: TestDevice.tablet,
      overrides: [
        ...remoteConfigOverrides(),
        ...connectedMachineOverrides(machine),
        canUseProFeaturesProvider(machine.uuid).overrideWithValue(true),
        temperatureStoresProvider(machine.uuid).overrideWith(history),
      ],
    );
    await tester.pump();
  }

  testWidgets('while the history loads it shows a progress indicator instead of failing, then the chart', (
    tester,
  ) async {
    await pumpGraph(tester, _LoadingTemperatureHistory.new);

    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(SfCartesianChart), findsNothing);

    _LoadingTemperatureHistory.completer.complete({});
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(SfCartesianChart), findsOneWidget);
  });

  testWidgets('a history that cannot be loaded shows an error with retry', (tester) async {
    await pumpGraph(tester, _FailingTemperatureHistory.new);
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Could not load the temperatures'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
