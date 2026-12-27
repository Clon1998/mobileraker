/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/hive/machine.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/machine_last_seen_service.dart';
import 'package:common/service/machine_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:test_support/test_support.dart';

const _uuid = 'machine-1';
const _other = 'machine-2';

/// The machine list, changed by the test like adding or removing a printer changes it.
class _Machines extends AllMachines {
  _Machines(this.initial);

  final List<Machine> initial;

  @override
  Future<List<Machine>> build() async => initial;

  void set(List<Machine> machines) => state = AsyncData(machines);
}

void main() {
  setUpAll(() async {
    setUpTestLogger();
    await openTestHiveBoxes();
  });
  tearDown(clearTestHiveBoxes);

  late Map<String, ClientState> states;
  late _Machines machines;
  late ProviderContainer container;

  ProviderContainer makeContainer(List<String> uuids) {
    final list = _Machines([for (final uuid in uuids) Fixtures.machine(uuid: uuid)]);
    final c = ProviderContainer(
      overrides: [
        jrpcClientStateProvider.overrideWith((ref, uuid) async => states[uuid] ?? ClientState.connecting),
        allMachinesProvider.overrideWith(() => list),
      ],
    );
    machines = list;
    return c;
  }

  /// Starts tracking, as the app does on startup, and waits until the machines are known.
  Future<void> startTracking(ProviderContainer c) async {
    c.read(machineLastSeenTrackerProvider).initialize();
    await c.read(allMachinesProvider.future);
    await Future<void>.delayed(Duration.zero);
  }

  setUp(() async {
    states = {};
    container = makeContainer([_uuid]);
    await startTracking(container);
  });

  tearDown(() => container.dispose());

  /// Changes the client state of [uuid] to [to], as the real provider does when the connection changes.
  Future<void> setState(ClientState to, [String uuid = _uuid]) async {
    states[uuid] = to;
    container.invalidate(jrpcClientStateProvider(uuid));
    await container.read(jrpcClientStateProvider(uuid).future);
    // Hive reports the write to watchers asynchronously.
    await Future<void>.delayed(Duration.zero);
  }

  bool stored(String uuid) => testSettingsBox.containsKey(machineLastSeenKey(uuid).key);

  test('nothing is stored before the machine was reachable', () async {
    container.listen(machineLastSeenProvider(_uuid), (_, _) {});
    await setState(ClientState.connecting);

    expect(container.read(machineLastSeenProvider(_uuid)), isNull);
  });

  test('connecting stores the time and updates readers', () async {
    final before = DateTime.now();
    container.listen(machineLastSeenProvider(_uuid), (_, _) {});
    expect(container.read(machineLastSeenProvider(_uuid)), isNull);

    await setState(ClientState.connected);

    final seen = container.read(machineLastSeenProvider(_uuid));
    expect(seen, isNotNull);
    expect(seen!.isBefore(before), isFalse);
  });

  test('losing the connection stores the time again', () async {
    container.listen(machineLastSeenProvider(_uuid), (_, _) {});
    await setState(ClientState.connected);
    final connectedAt = container.read(machineLastSeenProvider(_uuid))!;

    await Future<void>.delayed(const Duration(milliseconds: 5));
    await setState(ClientState.disconnected);

    expect(container.read(machineLastSeenProvider(_uuid))!.isAfter(connectedAt), isTrue);
  });

  test('a stored time survives a restart while the machine is offline', () async {
    container.listen(machineLastSeenProvider(_uuid), (_, _) {});
    await setState(ClientState.connected);
    final seen = container.read(machineLastSeenProvider(_uuid));

    states[_uuid] = ClientState.error;
    final restarted = makeContainer([_uuid]);
    addTearDown(restarted.dispose);
    await startTracking(restarted);
    restarted.listen(machineLastSeenProvider(_uuid), (_, _) {});

    expect(restarted.read(machineLastSeenProvider(_uuid)), seen);
  });

  test('is tracked without anything reading the time, for every machine', () async {
    await setState(ClientState.connected);

    expect(stored(_uuid), isTrue);
  });

  test('a machine added later is tracked too', () async {
    machines.set([Fixtures.machine(uuid: _uuid), Fixtures.machine(uuid: _other)]);
    await Future<void>.delayed(Duration.zero);

    await setState(ClientState.connected, _other);

    expect(stored(_other), isTrue);
  });

  test('a removed machine is no longer watched, and nothing is stored for it', () async {
    machines.set(const []);
    await Future<void>.delayed(Duration.zero);

    expect(container.exists(jrpcClientStateProvider(_uuid)), isFalse, reason: 'its connection is not kept alive');
    states[_uuid] = ClientState.connected;
    await Future<void>.delayed(Duration.zero);
    expect(stored(_uuid), isFalse);
  });
}
