/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/machine_last_seen_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:test_support/test_support.dart';

const _uuid = 'machine-1';

void main() {
  setUpAll(() async {
    setUpTestLogger();
    await openTestHiveBoxes();
  });
  tearDown(clearTestHiveBoxes);

  late ClientState current;
  late ProviderContainer container;

  setUp(() {
    current = ClientState.connecting;
    container = ProviderContainer(overrides: [jrpcClientStateProvider.overrideWith((ref, uuid) async => current)]);
  });

  tearDown(() => container.dispose());

  /// Changes the client state to [to], as the real provider does when the connection changes.
  Future<void> setState(ClientState to) async {
    current = to;
    container.invalidate(jrpcClientStateProvider(_uuid));
    await container.read(jrpcClientStateProvider(_uuid).future);
    // Hive reports the write to watchers asynchronously.
    await Future<void>.delayed(Duration.zero);
  }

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

    final restarted = ProviderContainer(
      overrides: [jrpcClientStateProvider.overrideWith((ref, uuid) async => ClientState.error)],
    );
    addTearDown(restarted.dispose);
    restarted.listen(machineLastSeenProvider(_uuid), (_, _) {});
    await restarted.read(jrpcClientStateProvider(_uuid).future);
    await Future<void>.delayed(Duration.zero);

    expect(restarted.read(machineLastSeenProvider(_uuid)), seen);
  });
}
