/*
 * Copyright (c) 2025-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/util/logger.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../network/json_rpc_client.dart';

part 'machine_last_seen_service.g.dart';

@riverpod
MachineLastSeenService machineLastSeenService(Ref ref, String machineUUID) {
  ref.keepAlive();
  return MachineLastSeenService(ref, machineUUID)..trackLastSeen();
}

@riverpod
DateTime? machineLastSeen(Ref ref, String machineUUID) {
  final service = ref.watch(machineLastSeenServiceProvider(machineUUID));
  // Re-read whenever a new time is stored, like the setting providers do.
  final sub = Hive.box('settingsbox').watch(key: service.lastSeenKey.key).listen((_) => ref.invalidateSelf());
  ref.onDispose(sub.cancel);
  return service.getLastSeen();
}

class MachineLastSeenService {
  MachineLastSeenService(this.ref, this.machineUUID);

  final Ref ref;
  final String machineUUID;
  bool _isTracking = false;

  MachineService get machineService => ref.read(machineServiceProvider);

  SettingService get _settingService => ref.read(settingServiceProvider);

  KeyValueStoreKey get lastSeenKey => CompositeKey.keyWithString(UtilityKeys.machineLastSeen, machineUUID);

  void trackLastSeen() {
    if (_isTracking) {
      talker.warning('machineLastSeenService($machineUUID): machine with UUID $machineUUID is already tracking last seen, skipping');
      return;
    }
    _isTracking = true;
    talker.info('machineLastSeenService($machineUUID): machine with UUID $machineUUID is tracking last seen');
    ref.listen(jrpcClientStateProvider(machineUUID), (previous, next) async {
      try {
        talker.info(
            'machineLastSeenService($machineUUID): machine with UUID $machineUUID changed state: $previous ${next}');
        // Connecting and losing the connection both mark the last time the machine was reachable.
        if (next.value == ClientState.connected || previous?.value == ClientState.connected) {
          talker.info(
              'machineLastSeenService($machineUUID): machine with UUID $machineUUID was reachable, will update lastSeen');
          updateLastSeen(DateTime.now());
        }
      } catch (e, s) {
        talker.error('machineLastSeenService($machineUUID): Unexpected error in machineLastSeenService: $e', s);
      }
    }, fireImmediately: true);
  }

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
