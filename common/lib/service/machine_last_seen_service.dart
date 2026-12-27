/*
 * Copyright (c) 2025-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/util/logger.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../network/json_rpc_client.dart';

part 'machine_last_seen_service.g.dart';

/// Where the last time [machineUUID] was reachable is stored.
KeyValueStoreKey machineLastSeenKey(String machineUUID) =>
    CompositeKey.keyWithString(UtilityKeys.machineLastSeen, machineUUID);

@riverpod
MachineLastSeenService machineLastSeenService(Ref ref, String machineUUID) {
  return MachineLastSeenService(ref, machineUUID);
}

@riverpod
DateTime? machineLastSeen(Ref ref, String machineUUID) {
  final service = ref.watch(machineLastSeenServiceProvider(machineUUID));
  // Re-read whenever a new time is stored, like the setting providers do.
  final sub = Hive.box('settingsbox').watch(key: service.lastSeenKey.key).listen((_) => ref.invalidateSelf());
  ref.onDispose(sub.cancel);
  return service.getLastSeen();
}

/// Reads and stores the last time one machine was reachable. [MachineLastSeenTracker] keeps it up to date.
class MachineLastSeenService {
  MachineLastSeenService(this.ref, this.machineUUID);

  final Ref ref;
  final String machineUUID;

  SettingService get _settingService => ref.read(settingServiceProvider);

  KeyValueStoreKey get lastSeenKey => machineLastSeenKey(machineUUID);

  DateTime? getLastSeen() {
    DateTime? lastSeen = _settingService.read(lastSeenKey, null);
    talker.info('machineLastSeenService($machineUUID): machine with UUID $machineUUID last seen time: $lastSeen');
    return lastSeen;
  }

  void updateLastSeen(DateTime now) {
    _settingService.write(lastSeenKey, now);
    talker.info('machineLastSeenService($machineUUID): machine with UUID $machineUUID last seen time updated to $now');
  }
}

@Riverpod(keepAlive: true)
MachineLastSeenTracker machineLastSeenTracker(Ref ref) {
  final tracker = MachineLastSeenTracker(ref);
  ref.onDispose(tracker.dispose);
  return tracker;
}

/// Stores when each machine was last reachable: when it connects and when it loses the connection.
///
/// Like the FCM settings sync, it follows [allMachinesProvider]: a machine gets a connection listener when it shows
/// up, and loses it once it is removed, so nothing keeps watching a machine that is gone.
class MachineLastSeenTracker {
  MachineLastSeenTracker(this.ref);

  final Ref ref;

  final Map<String, ProviderSubscription> _machineSubscriptions = {};

  void initialize() {
    ref.listen(allMachinesProvider, (previous, next) {
      next.whenData((machines) {
        final allUuids = machines.map((m) => m.uuid).toSet();

        final removed = _machineSubscriptions.keys.where((uuid) => !allUuids.contains(uuid)).toList();
        for (final uuid in removed) {
          talker.info('[MachineLastSeenTracker] Machine $uuid removed, no longer tracking it');
          _machineSubscriptions.remove(uuid)?.close();
        }

        final added = allUuids.where((uuid) => !_machineSubscriptions.containsKey(uuid)).toList();
        for (final uuid in added) {
          _trackMachine(uuid);
        }
        talker.info('[MachineLastSeenTracker] Tracking ${_machineSubscriptions.length} machines');
      });
    }, fireImmediately: true);
  }

  void _trackMachine(String machineUUID) {
    talker.info('[MachineLastSeenTracker] Tracking machine $machineUUID');
    _machineSubscriptions[machineUUID]?.close();
    _machineSubscriptions[machineUUID] = ref.listen(jrpcClientStateProvider(machineUUID), (previous, next) {
      // Connecting and losing the connection both mark the last time the machine was reachable.
      if (next.value == ClientState.connected || previous?.value == ClientState.connected) {
        ref.read(settingServiceProvider).write(machineLastSeenKey(machineUUID), DateTime.now());
        talker.info('[MachineLastSeenTracker] Machine $machineUUID was reachable, stored the time');
      }
    }, fireImmediately: true);
  }

  void dispose() {
    for (final sub in _machineSubscriptions.values) {
      sub.close();
    }
    _machineSubscriptions.clear();
  }
}
