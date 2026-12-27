/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:common/data/dto/machine/printer.dart';
import 'package:common/data/dto/octoeverywhere/app_portal_result.dart';
import 'package:common/data/dto/server/klipper.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/moonraker_db/fcm/apns.dart';
import 'package:common/data/repository/fcm/apns_repository_impl.dart';
import 'package:common/exceptions/mobileraker_exception.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/demo/demo_printer.dart';
import 'package:common/service/machine_last_seen_service.dart';
import 'package:common/service/obico/obico_tunnel_service.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/util/extensions/analytics_extension.dart';
import 'package:common/util/extensions/logging_extension.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:common/util/extensions/ref_extension.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/dto/fcm/companion_meta.dart';
import '../data/dto/machine/gcode_macro.dart';
import '../data/model/moonraker_db/settings/gcode_macro.dart';
import '../data/model/moonraker_db/settings/machine_settings.dart';
import '../data/model/moonraker_db/settings/macro_group.dart';
import '../data/repository/fcm/device_fcm_settings_repository_impl.dart';
import '../data/repository/machine_hive_repository.dart';
import '../data/repository/machine_settings_moonraker_repository.dart';
import '../data/repository/machine_settings_repository.dart';
import '../network/jrpc_client_provider.dart';
import '../network/moonraker_database_client.dart';
import 'firebase/analytics.dart';
import 'firebase/remote_config.dart';
import 'misc_providers.dart';
import 'moonraker/klippy_service.dart';
import 'moonraker/printer_service.dart';
import 'octoeverywhere/app_connection_service.dart';
import 'payment_service.dart';
import 'setting_service.dart';

part 'machine_service.g.dart';

@riverpod
MachineService machineService(Ref ref) {
  ref.keepAlive();
  return MachineService(ref);
}

@riverpod
Future<Machine?> machine(Ref ref, String uuid) async {
  /// Using keepAliveFor ensures that the machineProvider remains active until all users of this provider are disposed.
  /// While ensuring that it eventually gets disposed.
  ref.keepAliveFor();

  // React to Hive changes for this specific machine UUID. Uses invalidateSelf() (soft reload by default –
  // keeps previous AsyncValue during rebuild) so downstream providers only see a value change, not a disposal.
  final box = Hive.box<Machine>('printers');
  ref.listen(hiveBoxEventsProvider(box), (_, __) {
    talker.info('machineProvider Hive event for $uuid – triggering soft reload');
    ref.invalidateSelf();
  });

  talker.info('machineProvider creation STARTED $uuid');
  final machine = await ref.read(machineRepositoryProvider).get(uuid: uuid);
  talker.info('machineProvider creation DONE $uuid - returns null: ${machine == null}');
  return machine;
}

@Riverpod(keepAlive: true)
class AllMachines extends _$AllMachines {
  @override
  FutureOr<List<Machine>> build() async {
    listenSelf((previous, next) {
      next.whenData((value) => talker.info('Updated allMachinesProvider: ${value.map((e) => e.logName).join()}'));
    });

    talker.info('Received fetchAll');
    // Rebuild when a machine is added, saved or removed. Otherwise the list keeps the machines of its first build,
    // and selecting one from it (printer switcher, drawer) brings back old values, such as the theme before a save.
    ref.watch(hiveBoxEventsProvider(Hive.box<Machine>('printers')));
    var isSupporter = ref.watch(isSupporterProvider);
    var settingService = ref.watch(settingServiceProvider);
    var machines = await ref.watch(machineRepositoryProvider).fetchAll();
    // Do not touch `ref` again if we were disposed mid-await: throw immediately instead of a bare
    // ref.watch, so callers awaiting `allMachinesProvider.future` get a rejected Future (as they
    // already do today) rather than us tripping Riverpod's own disposed-ref assertion.
    if (!ref.mounted) throw StateError('AllMachines was disposed while its build was still pending');
    final ordering = ref.watch(stringListSettingProvider(UtilityKeys.machineOrdering, []));
    talker.info('Received ordering $ordering');

    // We must ensure that all machines are loaded before we can apply the ordering, otherwise we might end up in a situation where a machine is not loaded yet and thus not included in the ordering and gets pushed to the end of the list even though it should be in the middle!
    await Future.wait(machines.map((e) => ref.read(machineProvider(e.uuid).future)));
    if (!ref.mounted) throw StateError('AllMachines was disposed while its build was still pending');

    machines = machines.sorted((a, b) {
      final aOrder = ordering.indexOf(a.uuid).let((it) => it == -1 ? double.infinity : it);
      final bOrder = ordering.indexOf(b.uuid).let((it) => it == -1 ? double.infinity : it);
      return aOrder.compareTo(bOrder);
    });

    talker.info('Received isSupporter $isSupporter');
    var maxNonSupporterMachines = ref.watch(remoteConfigIntProvider('non_suporters_max_printers'));
    talker.info('Max allowed machines for non Supporters is $maxNonSupporterMachines');
    if (isSupporter) {
      await settingService.delete(UtilityKeys.nonSupporterMachineCleanup);
    }

    // The demo printer is free and never counts towards the limit.
    final realMachineCount = machines.where((m) => !m.isDemo).length;
    if (isSupporter || maxNonSupporterMachines <= 0 || realMachineCount <= maxNonSupporterMachines) {
      return machines;
    }

    DateTime? cleanupDate = settingService.read<DateTime?>(UtilityKeys.nonSupporterMachineCleanup, null);

    if (cleanupDate == null) {
      cleanupDate = DateTime.now().add(const Duration(days: 7));
      cleanupDate = DateTime(cleanupDate.year, cleanupDate.month, cleanupDate.day);
      talker.info('Writing nonSupporter machine cleanup date $cleanupDate');
      settingService.write(UtilityKeys.nonSupporterMachineCleanup, cleanupDate);
      return machines;
    }

    if (cleanupDate.isBefore(DateTime.now())) {
      // if (cleanupDate.difference(DateTime.now()).inDays >= 0) {
      var oLen = machines.length;
      var kept = 0;
      machines = [
        for (final m in machines)
          if (m.isDemo || kept++ < maxNonSupporterMachines) m,
      ];
      talker.info(
        'Hiding machines from user since he is not a supporter! Original len was $oLen, new length is ${machines.length}',
      );
      return machines;
    }

    return machines;
  }
}

@Riverpod(keepAlive: true)
class HiddenMachines extends _$HiddenMachines {
  @override
  FutureOr<List<Machine>> build() async {
    listenSelf((previous, next) {
      next.whenData((value) => talker.info('Updated hiddenMachinesProvider: ${value.map((e) => e.logName).join()}'));
    });

    var machinesAvailableToUser = await ref.watch(allMachinesProvider.selectAsync((data) => data.map((e) => e.uuid)));
    if (!ref.mounted) throw StateError('HiddenMachines was disposed while its build was still pending');
    // Since the machineServiceProvider invalidates this provider, we need to use read. This is fine since machineServiceProvider is a service and non reactive!
    var actualStoredMachines = await ref.read(machineServiceProvider).fetchAllMachines();
    var hiddenMachines = actualStoredMachines.where((e) => !machinesAvailableToUser.contains(e.uuid));

    return hiddenMachines.toList(growable: false);
  }
}

@riverpod
Future<List<Machine>> machinesWithoutCompanion(Ref ref) async {
  final machineService = ref.watch(machineServiceProvider);
  final allMachines = await ref.watch(allMachinesProvider.future);

  List<Machine> noCompanion = [];
  for (var machine in allMachines) {
    // The demo printer has no companion to install.
    if (machine.isDemo) continue;
    try {
      var meta = await machineService.fetchCompanionMetaData(machine);
      if (meta == null) noCompanion.add(machine);
    } catch (e) {
      talker.warning('Error while trying to fetch CompanionMeta for machine ${machine.logName}', e);
    }
  }
  return noCompanion;
}

@riverpod
Stream<MachineSettings> machineSettings(Ref ref, String machineUUID) async* {
  // async* bodies are lazy (only run once listened to), which can happen after this provider
  // was already disposed - guard before touching ref.
  if (!ref.mounted) return;
  ref.keepAliveFor();

  ref.listen(printerProvider(machineUUID), (AsyncValue<Printer>? prev, next) {
    // We do not want to invalidate if the printerData is available for the first time since we await that anyway!
    if (prev?.hasValue == true && prev?.value?.gcodeMacros.length != next.value?.gcodeMacros.length) {
      talker.info(
        'Detected macro count change for machine $machineUUID, refreshing settings provider to adjust default macros!',
      );
      ref.invalidateSelf(asReload: true);
    }
  });

  // Just ensure we have a machine to prevent errors while we dispose the machine/on remove the machine.
  final machine = await ref.watch(machineProvider(machineUUID).future);
  if (machine == null) return;

  final klippyState = await ref.watch(klipperProvider(machineUUID).selectAsync((d) => d.klippyState));

  if (!ref.mounted) {
    talker.warning('[machineSettingsProvider] Not mounted anymore, returning early for machine $machineUUID');
    return;
  }

  if (klippyState == KlipperState.ready) {
    // We can safely use read here since we have a listen that will trigger a refresh of this provider if the printer data changes and thus also when the macros change.
    final printerData = await ref.read(printerProvider(machineUUID).future);

    if (!ref.mounted) {
      talker.warning('[machineSettingsProvider] Not mounted anymore, returning early for machine $machineUUID');
      return;
    }
    yield await ref
        .read(machineServiceProvider)
        .fetchSettingsAndAdjustDefaultMacros(machineUUID, printerData.gcodeMacros);
    return;
  } else if (klippyState case KlipperState.error || KlipperState.unauthorized) {
    talker.error(
      'Klipper is in state $klippyState, which means there is likely an issue with the connection or authentication. Throwing an error to prevent further issues!',
    );
    throw MobilerakerException(
      'Klipper is in state $klippyState, which means there is likely an issue with the connection or authentication. Please check your connection and authentication settings!',
    );
    return;
  }
  // If we have no printer data we can still safely fetch the settings from moonraker!
  yield await ref.read(machineServiceProvider).fetchSettings(machineUUID: machineUUID);
}

/// Whether [error] indicates that no [MachineSettings] have been saved for a machine yet.
///
/// Moonraker's `server.database.get_item` raises one of two messages depending on how "empty" the
/// database is:
/// - "Key '`<key>`' in namespace '`<namespace>`' not found" once the namespace has been created (e.g. by
///   another key already being written) but this specific key never was.
/// - "Namespace '`<namespace>`' not found" if the namespace itself was never created at all, which is what
///   older/LMDB-backed Moonraker instances (e.g. pre Dec-2023, as still shipped on some vendor forks like
///   the Creality Sonic Pad) raise for a genuinely fresh machine that has never stored anything under it.
/// Both simply mean "no settings saved yet" and should fall back to defaults instead of being rethrown.
bool isMissingMachineSettingsError(JRpcError error) {
  final isMissingKey = error.message ==
      'Key \'${MachineSettingsRepository.key}\' in namespace \'${MachineSettingsRepository.namespace}\' not found';
  final isMissingNamespace = error.message == 'Namespace \'${MachineSettingsRepository.namespace}\' not found';
  return isMissingKey || isMissingNamespace;
}

/// Service handling the management of a machine
class MachineService {
  MachineService(this.ref)
    : _machineRepo = ref.watch(machineRepositoryProvider),
      _selectedMachineService = ref.watch(selectedMachineServiceProvider),
      _settingService = ref.watch(settingServiceProvider),
      _appConnectionService = ref.watch(appConnectionServiceProvider);

  final Ref ref;
  final MachineHiveRepository _machineRepo;
  final SelectedMachineService _selectedMachineService;
  final SettingService _settingService;
  final AppConnectionService _appConnectionService;

  // final MachineSettingsMoonrakerRepository _machineSettingsRepository;

  Future<void> updateMachine(Machine machine) async {
    await _machineRepo.update(machine);
    talker.info('Updated machine: ${machine.logName}');
    ref.read(analyticsProvider).logEvent(name: 'updated_machine');
    // machineProvider self-invalidates via hiveBoxEventsProvider when the Hive write above fires.
    var selectedMachineService = ref.read(selectedMachineServiceProvider);
    if (selectedMachineService.isSelectedMachine(machine)) {
      selectedMachineService.selectMachine(machine, true);
    }
  }

  Future<Machine> addMachine(Machine machine) async {
    talker.info('Trying to inser machine ${machine.logName}');
    await _machineRepo.insert(machine);
    talker.info('Inserted machine ${machine.logName}');
    await _selectedMachineService.selectMachine(machine);
    ref.invalidate(allMachinesProvider);
    FirebaseAnalytics firebaseAnalytics = ref.read(analyticsProvider);
    firebaseAnalytics.logEvent(name: 'add_machine');
    _machineRepo.count().then((value) => firebaseAnalytics.updateMachineCount(value));

    await ref.read(machineProvider(machine.uuid).future);

    return machine;
  }

  Future<void> removeMachine(Machine machine) async {
    talker.info('Removing machine ${machine.uuid}');
    try {
      await ref.read(deviceFcmSettingsRepositoryProvider(machine.uuid)).delete(machine.uuid);
    } catch (e) {
      talker.warning('Was unable to delete FCM settings from machine that is about to get deleted...', e);
    }

    // Move the selection away first: screens of the selected machine (e.g. its dashboard) would otherwise rebuild
    // against a machine that no longer exists and fail.
    if (_selectedMachineService.isSelectedMachine(machine)) {
      talker.info('Machine ${machine.uuid} that is about to be removed is the active machine... move to next one...');
      final remainingPrinters = (await _machineRepo.fetchAll()).where((m) => m.uuid != machine.uuid);
      await _selectedMachineService.selectMachine(remainingPrinters.firstOrNull);
    }

    await _machineRepo.remove(machine.uuid);
    // The time it was last reachable belongs to the machine.
    await _settingService.delete(machineLastSeenKey(machine.uuid));
    var firebaseAnalytics = ref.read(analyticsProvider);
    firebaseAnalytics.logEvent(name: 'remove_machine');
    _machineRepo.count().then((value) => firebaseAnalytics.updateMachineCount(value));

    /// Replace the manual invalidation. The machineProvider is now not kept alive, only up to 30 sec so
    /// It automatically invalidates itself after that if not used anymore.

    // await Future.delayed(Duration(seconds: 4));
    // DANGER!! It is really important to invalidate in the correct order!
    //     // Announcements API
    //     ref.invalidate(announcementProvider(machine.uuid));
    //     ref.invalidate(announcementServiceProvider(machine.uuid));
    //     // Files API
    //     ref.invalidate(fileNotificationsProvider(machine.uuid));
    //     ref.invalidate(fileServiceProvider(machine.uuid));
    //     // Webcam API
    //     ref.invalidate(webcamServiceProvider(machine.uuid));
    //
    //     // Settings
    //     // ref.invalidate(machineSettingsProvider(machine.uuid));
    //     // Printer API
    //     ref.invalidate(printerProvider(machine.uuid));
    //     ref.invalidate(printerServiceProvider(machine.uuid));
    //     // Klippy API
    //     ref.invalidate(klipperProvider(machine.uuid));
    //     ref.invalidate(klipperServiceProvider(machine.uuid));
    //     // I/O
    //     ref.invalidate(baseOptionsProvider);
    //     ref.invalidate(httpClientProvider);
    //     ref.invalidate(jrpcClientManagerProvider(machine.uuid));
    //     ref.invalidate(dioClientProvider(machine.uuid));
    //     ref.invalidate(jrpcClientStateProvider(machine.uuid));
    //     ref.invalidate(jrpcClientProvider(machine.uuid));
    //     // Actual machine
    //     ref.invalidate(machineProvider(machine.uuid));
    // ref.invalidate(selectedMachineProvider);
    ref.invalidate(allMachinesProvider);
    talker.info('Removed machine ${machine.uuid}');
  }

  Future<Machine?> fetchMachine(String uuid) {
    return _machineRepo.get(uuid: uuid);
  }

  Future<List<Machine>> fetchAllMachines() {
    return _machineRepo.fetchAll();
  }

  Future<int> countMachines() {
    return _machineRepo.count();
  }

  Future<MachineSettings> fetchSettings({Machine? machine, String? machineUUID}) async {
    assert(machine != null || machineUUID != null, 'Either machine or machineUUID must be provided!');
    // await _tryMigrateSettings(machine);
    MachineSettings? machineSettings;
    try {
      machineSettings = await ref.read(machineSettingsRepositoryProvider(machineUUID ?? machine!.uuid)).get();
    } on JRpcError catch (e) {
      talker.error('Error while fetching settings for ${machine?.logName ?? machineUUID}', e);
      if (!isMissingMachineSettingsError(e)) {
        rethrow;
      }
    }

    if (machineSettings == null) {
      talker.info(
        'No settings found for ${machine?.logName ?? machineUUID}, falling back to default and writing it to database!',
      );
      machineSettings = MachineSettings.fallback();
      ref.read(machineSettingsRepositoryProvider(machineUUID ?? machine!.uuid)).update(machineSettings);
    } else {
      talker.info('Fetched settings for ${machine?.logName ?? machineUUID}: $machineSettings');
    }

    return machineSettings;
  }

  Future<void> updateSettings(Machine machine, MachineSettings machineSettings) {
    return ref
        .read(machineSettingsRepositoryProvider(machine.uuid))
        .update(machineSettings)
        .whenComplete(() => ref.refresh(machineSettingsProvider(machine.uuid)));
  }

  Future<void> updateMachineFcmLiveActivity({required Machine machine, String? liveActivityPushToken}) async {
    var keepAliveExternally = ref.keepAliveExternally(apnsRepositoryProvider(machine.uuid));
    try {
      var repo = ref.read(apnsRepositoryProvider(machine.uuid));

      talker.info('Updating live activity in FCM for machine ${machine.logName}');

      var connectionResult = await ref.readWhere(
        jrpcClientStateProvider(machine.uuid),
        (state) => ![ClientState.connecting, ClientState.disconnected].contains(state),
      );
      if (connectionResult != ClientState.connected) {
        talker.warning(
          '${machine.logTagExtended} Unable to Propagated live activity in FCM because JRPC was not connected!',
        );
        return;
      }
      if (liveActivityPushToken == null) {
        await repo.delete(machine.uuid);
      } else {
        await repo.write(machine.uuid, APNs(liveActivity: liveActivityPushToken));
      }
      talker.info('${machine.logTagExtended} Propagated new live activity in FCM');
    } finally {
      keepAliveExternally.close();
    }
  }

  Future<void> updateApplePushNotificationToken(String machineUUID, String? liveActivityPushToken) async {
    final keepAliveExternally = ref.keepAliveExternally(apnsRepositoryProvider(machineUUID));
    try {
      talker.info('Trying to update Apple Push Notification Token for machine $machineUUID');
      final repo = ref.read(apnsRepositoryProvider(machineUUID));

      final connectionResult = await ref.readWhere(
        jrpcClientStateProvider(machineUUID),
        (state) => state == ClientState.connected || state == ClientState.connecting,
      );

      if (connectionResult != ClientState.connected) {
        talker.warning(
          'Unable to update Apple Push Notification Token because JRPC was not connected for machine $machineUUID',
        );
        return;
      }

      if (liveActivityPushToken == null) {
        await repo.delete(machineUUID);
      } else {
        await repo.write(machineUUID, APNs(liveActivity: liveActivityPushToken));
      }
      talker.info('Successfully updated Apple Push Notification Token for machine $machineUUID');
    } catch (e) {
      talker.warning(
        'Error while trying to update Apple Push Notification Token for machine $machineUUID. Rethrowing...',
        e,
      );
      rethrow;
    } finally {
      keepAliveExternally.close();
    }
  }

  Future<void> removeFCMCapability(Machine machine) async {
    try {
      await ref.read(deviceFcmSettingsRepositoryProvider(machine.uuid)).delete(machine.uuid);
    } catch (e) {
      talker.warning('Was unable to delete FCM settings from machine', e);
    }
  }

  Future<CompanionMetaData?> fetchCompanionMetaData(Machine machine) async {
    var machineUUID = machine.uuid;

    var connectionResult = await ref.readWhere(
      jrpcClientStateProvider(machine.uuid),
      (state) => ![ClientState.connecting, ClientState.disconnected].contains(state),
    );
    if (connectionResult != ClientState.connected) {
      talker.warning(
        '${machine.logTagExtended} Unable to propagate new notification settings because JRPC was not connected!',
      );
      throw const MobilerakerException('Machine not connected');
    }

    var databaseClient = ref.read(moonrakerDatabaseClientProvider(machineUUID));
    Map<String, dynamic>? databaseItem = await databaseClient.getDatabaseItem('mobileraker', key: 'fcm.client');

    if (databaseItem == null) {
      return null;
    }

    return CompanionMetaData.fromJson(databaseItem);
  }

  /// Fetches the settings for a machine and adjusts the default macros.
  ///
  /// This method fetches the settings for a machine with the provided UUID.
  /// It then adjusts the default macros based on the provided list of macros.
  /// If a macro already exists in the default group, it is not added again.
  /// If a macro does not exist in the default group, it is added.
  /// If a macro exists in the default group but not in the provided list, it is removed.
  ///
  /// This method is useful for keeping the default macros up to date with the actual macros
  /// that are available on the machine.
  ///
  /// [machineUUID] is the UUID of the machine to fetch the settings for.
  /// [macros] is the list of macros to adjust the default macros with.
  ///
  /// Throws a [MobilerakerException] if the machine with the provided UUID does not exist.
  ///
  /// Returns the updated [MachineSettings] for the machine.
  Future<MachineSettings> fetchSettingsAndAdjustDefaultMacros(
    String machineUUID,
    Map<String, GcodeMacro> macros,
  ) async {
    // Get the machine with the provided UUID
    final machine = await _machineRepo.get(uuid: machineUUID);

    if (machine == null) {
      talker.error('Could not update macros, machine $machineUUID not found!');
      return throw const MobilerakerException('Machine not found');
    }

    // Log the machine information
    talker.info('Updating Default Macros for "${machine.logNameExtended})"!');

    // Fetch the machine settings
    var machineSettings = await fetchSettings(machineUUID: machineUUID);

    // Filter out macros that start with '_'
    final filteredRawMacros = macros.values.where((element) => element.isVisible).toList();

    // Create a copy of the modifiable macro groups
    List<MacroGroup> modifiableMacroGrps = machineSettings.macroGroups.toList();

    bool hasUnavailableMacro = false;
    bool hasMarkedForRemoval = false;
    // A macro marked for removal that is back on the printer, its mark is cleared.
    bool hasUnmarkedMacro = false;
    final now = DateTime.now();
    // Iterate through the macro groups and remove macros that already exist
    for (int i = 0; i < modifiableMacroGrps.length; i++) {
      final grp = modifiableMacroGrps[i];
      final mMacros = [
        // Filter out group macros that reached the 7 day limit after they were marked for removal
        for (var macro in grp.macros.where((m) => (m.forRemoval?.difference(now).inHours.abs() ?? 0) < 12))
          macro.copyWith(
            forRemoval: (macro.forRemoval ?? now).unless(filteredRawMacros.any((e) => e.name == macro.name)).also((it) {
              hasMarkedForRemoval = hasMarkedForRemoval || it == now;
              hasUnmarkedMacro = hasUnmarkedMacro || (macro.forRemoval != null && it == null);
              if (it == now) {
                talker.info('Marking macro "${macro.name}" for removal in 12 hr(s)!');
              }
            }),
          ),
      ];

      modifiableMacroGrps[i] = grp.copyWith(macros: mMacros);

      hasUnavailableMacro = hasUnavailableMacro || grp.macros.length != mMacros.length;
      filteredRawMacros.removeWhere((macro) => grp.macros.any((existingMacro) => existingMacro.name == macro.name));
    }

    bool hasLegacyDefaultGroup = false;
    int legacyIndex = 0;
    // Find the default macro group or create it if it doesn't exist
    final defaultGroup = modifiableMacroGrps.firstWhere(
      (element) => element.isDefaultGroup,
      orElse: () {
        final legacyDefaultGrp = modifiableMacroGrps.firstWhereOrNull((element) => element.name == 'Default');

        if (legacyDefaultGrp != null) {
          hasLegacyDefaultGroup = true;
          talker.info('Found legacy default group, migrating it to the new default group format!');
          legacyIndex = modifiableMacroGrps.indexOf(legacyDefaultGrp);
          modifiableMacroGrps.removeAt(legacyIndex);

          return MacroGroup.defaultGroup(
            name: tr('pages.printer_edit.macros.default_grp'),
            macros: legacyDefaultGrp.macros,
          );
        }

        return MacroGroup.defaultGroup(name: tr('pages.printer_edit.macros.default_grp'));
      },
    );

    // If there's no legacy group and no new macros to add, return early
    if (!hasLegacyDefaultGroup &&
        !hasUnavailableMacro &&
        filteredRawMacros.isEmpty &&
        !hasMarkedForRemoval &&
        !hasUnmarkedMacro) {
      return machineSettings;
    }

    // The migrated legacy group replaces the one removed above, also without new macros.
    if (hasLegacyDefaultGroup) modifiableMacroGrps.insert(legacyIndex, defaultGroup);

    if (hasUnavailableMacro) {
      talker.info('Removing macros that reached the 7 day limit after they were marked for removal!');
    }

    if (hasMarkedForRemoval) {
      talker.info('Some macros were marked for removal, they will be removed in 7 days!');
    }

    if (filteredRawMacros.isNotEmpty) {
      // Log the number of new macros being added to the default group
      talker.info('Adding ${filteredRawMacros.length} new macros to the default group!');

      // Create an updated default group with the combined macros
      final updatedDefaultGrp = defaultGroup.copyWith(
        macros: List.unmodifiable([...defaultGroup.macros, ...filteredRawMacros.map((e) => GCodeMacro(name: e.name))]),
      );

      // Update or add the default group to the list of modifiable macro groups
      if (modifiableMacroGrps.contains(defaultGroup)) {
        modifiableMacroGrps[modifiableMacroGrps.indexOf(defaultGroup)] = updatedDefaultGrp;
      } else {
        modifiableMacroGrps.add(updatedDefaultGrp);
      }
    }

    // Update the machine settings and save
    machineSettings = machineSettings.copyWith(macroGroups: List.unmodifiable(modifiableMacroGrps));
    await ref.read(machineSettingsRepositoryProvider(machine.uuid)).update(machineSettings);
    return machineSettings;
  }

  /// Links the machine to the octoEverywhere service
  Future<AppPortalResult> linkOctoEverywhere(Machine machineToLink) async {
    MoonrakerDatabaseClient moonrakerDatabaseClient = ref.read(moonrakerDatabaseClientProvider(machineToLink.uuid));
    String? octoPrinterId;
    try {
      octoPrinterId = await moonrakerDatabaseClient.getDatabaseItem('octoeverywhere', key: 'public.printerId');
    } on WebSocketException {
      talker.warning('Rpc Client was not connected, could not fetch octo.printerId. User can select by himself!');
    }

    return _appConnectionService.linkAppWithOcto(printerId: octoPrinterId);
  }

  Future<Uri> linkObico(Machine machineToLink, Uri? baseUrl) async {
    MoonrakerDatabaseClient moonrakerDatabaseClient = ref.read(moonrakerDatabaseClientProvider(machineToLink.uuid));
    String? obicoPrinterId;
    try {
      obicoPrinterId = await moonrakerDatabaseClient.getDatabaseItem('obico', key: 'printer_id');
    } on WebSocketException {
      talker.warning('Rpc Client was not connected, could not fetch obico.printer_id. User can select by himself!');
    }

    return ref.read(obicoTunnelServiceProvider(baseUrl)).linkApp(printerId: obicoPrinterId);
  }

  Future<void> reordered(String machineUUID, int oldIndex, int newIndex) async {
    final allMachines = await ref.read(allMachinesProvider.future);
    if (oldIndex >= allMachines.length || newIndex >= allMachines.length) {
      talker.warning('Invalid index for reordering machines: $oldIndex -> $newIndex');
      return;
    }
    final machine = allMachines[oldIndex];

    talker.info('Reordering machine ${machine.logName} from $oldIndex to $newIndex');
    final readList = [..._settingService.readList<String>(UtilityKeys.machineOrdering, fallback: [])];

    // add all missing machines to the list
    for (var m in allMachines) {
      if (!readList.contains(m.uuid)) {
        readList.add(m.uuid);
      }
    }

    // remove the machine from the list
    readList.remove(machine.uuid);
    // insert the machine at the new index
    readList.insert(newIndex, machine.uuid);

    _settingService.write(UtilityKeys.machineOrdering, readList);
  }
}
