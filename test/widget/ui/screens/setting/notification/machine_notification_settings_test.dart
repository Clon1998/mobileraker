/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/machine/print_state_enum.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/moonraker_db/fcm/device_fcm_settings.dart';
import 'package:common/data/repository/fcm/device_fcm_settings_repository_impl.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/machine_fcm_settings_service.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/moonraker/webcam_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/misc.dart' show Override;
import 'package:mobileraker/ui/screens/setting/components/notification_settings_tiles.dart';
import 'package:mobileraker/ui/screens/setting/notification/machine_notification_settings_page.dart';
import 'package:test_support/test_support.dart';

/// Records the calls instead of writing to the printer.
class _FakeFcmSettingsService extends Fake implements MachineFcmSettingsService {
  final List<bool?> inheritChanges = [];

  @override
  Future<DeviceFcmSettings> updateNotificationSettings({
    DeviceFcmSettings? currentSettings,
    bool? inheritGlobalSettings,
    bool? androidProgressbar,
    double? progress,
    Set<PrintState>? states,
    String? snapshotWebcam,
    Set<String>? excludeFilamentSensors,
    bool removeSnapshotWebcam = false,
  }) async {
    inheritChanges.add(inheritGlobalSettings);
    return currentSettings!;
  }
}

DeviceFcmSettings _settings(Machine machine, {bool own = false}) {
  final fallback = DeviceFcmSettings.fallback('', machine.name, null, null);
  return fallback.copyWith(settings: fallback.settings.copyWith(inheritGlobalSettings: !own));
}

void main() {
  setUpWidgetTests();

  final voron = Fixtures.machine(uuid: 'm1', name: 'Voron');
  final v2 = Fixtures.machine(uuid: 'm2', name: 'V2');
  final snappy = Fixtures.machine(uuid: 'm3', name: 'Snappy');
  final sim = Fixtures.machine(uuid: 'm4', name: 'HH Sim');

  List<Override> printerOverrides(Machine machine, {bool own = false, ClientState state = ClientState.connected}) => [
    ...connectedMachineOverrides(machine, clientState: state, selected: false),
    deviceFcmSettingsProvider(machine.uuid).overrideWith((_) async => _settings(machine, own: own)),
  ];

  group('per-printer rows', () {
    Future<void> pumpList(WidgetTester tester) async {
      await tester.pumpApp(
        const Material(child: NotificationDeviceList()),
        overrides: [
          ...uiServiceOverrides(),
          allMachinesProvider.overrideWith(() => FakeAllMachines([sim, voron, v2, snappy])),
          machinesWithoutCompanionProvider.overrideWith((_) async => [snappy]),
          ...printerOverrides(sim, state: ClientState.disconnected),
          ...printerOverrides(voron),
          ...printerOverrides(v2, own: true),
          ...printerOverrides(snappy),
        ],
      );
      await tester.pumpAndSettle();
    }

    Color? statusColor(WidgetTester tester, String text) => tester.widget<Text>(find.text(text)).style?.color;

    testWidgets('show the name, the host and a short status on the right', (tester) async {
      await pumpList(tester);

      expect(find.text('Voron'), findsOneWidget);
      expect(find.text('voron.local'), findsOneWidget);
      expect(find.text('Follows above'), findsOneWidget);
      expect(find.text('Own settings'), findsOneWidget);
      expect(find.text('No companion'), findsOneWidget);
      expect(find.text('Not connected'), findsOneWidget);
    });

    testWidgets('a printer without the companion has its status in the error color', (tester) async {
      await pumpList(tester);

      final context = tester.element(find.text('No companion'));
      expect(statusColor(tester, 'No companion'), noticeAccentColor(context, NoticeSeverity.error));
    });

    testWidgets('a disconnected printer is greyed out, its status included', (tester) async {
      await pumpList(tester);

      final row = tester.widget<ListTile>(find.widgetWithText(ListTile, 'HH Sim'));
      expect(row.enabled, isFalse);
      final context = tester.element(find.text('Not connected'));
      expect(statusColor(tester, 'Not connected'), Theme.of(context).disabledColor);
    });
  });

  group('per-printer page', () {
    Future<_FakeFcmSettingsService> pumpPage(
      WidgetTester tester,
      Machine machine, {
      List<Machine> withoutCompanion = const [],
    }) async {
      final service = _FakeFcmSettingsService();
      await tester.pumpApp(
        MachineNotificationSettingsPage(machine: machine),
        overrides: [
          ...uiServiceOverrides(),
          ...printerOverrides(machine),
          machinesWithoutCompanionProvider.overrideWith((_) async => withoutCompanion),
          machineFcmSettingsServiceProvider(machine.uuid).overrideWithValue(service),
          allSupportedWebcamInfosProvider(machine.uuid).overrideWith((_) async => []),
          isSupporterProvider.overrideWithValue(true),
        ],
      );
      await tester.pumpAndSettle();
      return service;
    }

    testWidgets('shows both groups with the printer in the title', (tester) async {
      await pumpPage(tester, voron);

      expect(find.text('Voron · Notifications'), findsOneWidget);
      expect(find.text('Use Own Settings'), findsOneWidget);
      expect(find.text('This Printer Only'), findsOneWidget);
      expect(find.text('Snapshot Webcam'), findsOneWidget);
      expect(find.text('No sensors found'), findsOneWidget);
    });

    testWidgets('while it follows the global settings, those rows are greyed out', (tester) async {
      await pumpPage(tester, voron);

      final progress = tester.widget<ListTile>(find.widgetWithText(ListTile, 'Print-Progress Notification'));
      expect(progress.enabled, isFalse);
      // The printer-only rows always apply.
      final webcam = tester.widget<ListTile>(find.widgetWithText(ListTile, 'Snapshot Webcam'));
      expect(webcam.enabled, isTrue);
    });

    testWidgets('turning on own settings writes it to the printer', (tester) async {
      final service = await pumpPage(tester, voron);

      await tester.tap(find.text('Use Own Settings'));
      await tester.pumpAndSettle();

      expect(service.inheritChanges, [false]);
    });

    testWidgets('a printer without the companion shows the warning for this printer only', (tester) async {
      await pumpPage(tester, snappy, withoutCompanion: [snappy, voron]);

      expect(find.text('Companion not found!'), findsOneWidget);
      expect(find.textContaining('not installed on this printer'), findsOneWidget);
      expect(find.text('Set Up the Companion'), findsOneWidget);
    });

    testWidgets('a printer with the companion shows no warning, even if another printer lacks it', (tester) async {
      await pumpPage(tester, voron, withoutCompanion: [snappy]);

      expect(find.text('Companion not found!'), findsNothing);
    });
  });
}
