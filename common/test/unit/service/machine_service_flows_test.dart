/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:convert';
import 'dart:typed_data';

import 'package:common/data/adapters/uri_adapter.dart';
import 'package:common/data/dto/machine/gcode_macro.dart';
import 'package:common/data/dto/server/klipper.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/data/model/hive/octoeverywhere.dart';
import 'package:common/data/model/hive/remote_interface.dart';
import 'package:common/data/model/moonraker_db/settings/gcode_macro.dart';
import 'package:common/service/demo/demo_printer.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/data/model/moonraker_db/settings/macro_group.dart';
import 'package:common/exceptions/mobileraker_exception.dart';
import 'package:common/network/jrpc_client_provider.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/firebase/analytics.dart';
import 'package:common/service/machine_last_seen_service.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/moonraker/klippy_service.dart';
import 'package:common/service/moonraker/printer_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart';
import 'package:test_support/test_support.dart';

/// [MachineService] on the real Hive repository (in memory) and the real Moonraker settings repository (on a fake
/// JSON-RPC client). Only Firebase is faked.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    setUpTestLogger();
    await setUpTestLocalization();
    await openTestHiveBoxes();
    void register<T>(TypeAdapter<T> adapter) {
      if (!Hive.isAdapterRegistered(adapter.typeId)) Hive.registerAdapter<T>(adapter);
    }

    register(MachineAdapter());
    register(UriAdapter());
    register(OctoEverywhereAdapter());
    register(RemoteInterfaceAdapter());
    await Hive.openBox<Machine>('printers', bytes: Uint8List(0));
    await Hive.openBox<String>('uuidbox', bytes: Uint8List(0));
  });

  tearDown(() async {
    await clearTestHiveBoxes();
    await Hive.box<Machine>('printers').clear();
    await Hive.box<String>('uuidbox').clear();
  });

  Box<Machine> printers() => Hive.box<Machine>('printers');
  String? selectedUuid() => Hive.box<String>('uuidbox').get('selectedPrinter');

  late _FakeAnalytics analytics;

  /// The Moonraker database of each machine, `namespace.key` -> value.
  late Map<String, Map<String, dynamic>> databases;
  late Map<String, FakeJsonRpcClient> clients;

  FakeJsonRpcClient clientFor(String uuid) => clients.putIfAbsent(uuid, () {
    final db = databases.putIfAbsent(uuid, () => {});
    return FakeJsonRpcClient(
      responses: {
        'server.database.get_item': (params) {
          final id = '${params['namespace']}.${params['key']}';
          if (!db.containsKey(id)) {
            throw JRpcError(404, "Key '${params['key']}' in namespace '${params['namespace']}' not found");
          }
          return {'namespace': params['namespace'], 'key': params['key'], 'value': db[id]};
        },
        'server.database.post_item': (params) {
          // Stored like Moonraker does, as JSON.
          final value = params['value'];
          db['${params['namespace']}.${params['key']}'] = jsonDecode(jsonEncode(value));
          return {'value': params['value']};
        },
        'server.database.delete_item': (params) => {'value': db.remove('${params['namespace']}.${params['key']}')},
      },
    );
  });

  ProviderContainer makeContainer({
    bool supporter = true,
    int maxNonSupporterMachines = 0,
    ClientState clientState = ClientState.connected,
    List<Override> overrides = const [],
  }) {
    analytics = _FakeAnalytics();
    databases = {};
    clients = {};
    return ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        analyticsProvider.overrideWithValue(analytics),
        isSupporterProvider.overrideWithValue(supporter),
        ...remoteConfigOverrides(ints: {'non_suporters_max_printers': maxNonSupporterMachines}),
        jrpcClientProvider.overrideWith((ref, uuid) => clientFor(uuid)),
        jrpcClientStateProvider.overrideWith((ref, uuid) async => clientState),
        ...overrides,
      ],
    );
  }

  Machine machine(String uuid, {String? name}) =>
      Machine(name: name ?? 'Printer $uuid', httpUri: Uri.parse('http://$uuid.local'), uuid: uuid);

  Future<void> store(List<Machine> machines) async {
    for (final m in machines) {
      await printers().put(m.uuid, m);
    }
  }

  MachineService serviceOf(ProviderContainer c) => c.read(machineServiceProvider);

  Map<String, dynamic>? storedSettings(String uuid) =>
      databases[uuid]?['mobileraker.settings'] as Map<String, dynamic>?;

  void storeSettings(String uuid, MachineSettings settings) {
    databases.putIfAbsent(uuid, () => {})['mobileraker.settings'] = jsonDecode(jsonEncode(settings));
  }

  group('add, update, remove', () {
    test('addMachine stores the machine, selects it and logs it', () async {
      final c = makeContainer();
      final m = machine('a');

      await serviceOf(c).addMachine(m);

      expect(printers().get('a')?.name, 'Printer a');
      expect(printers().get('a')?.lastModified, isNotNull, reason: 'stamped on insert');
      expect(selectedUuid(), 'a');
      expect(analytics.events, contains('add_machine'));
      await pumpEventQueue();
      expect(analytics.userProperties['machine_count'], '1');
      expect((await c.read(allMachinesProvider.future)).map((m) => m.uuid), ['a']);
    });

    test('updateMachine stores the changes', () async {
      final c = makeContainer();
      await store([machine('a')]);

      await serviceOf(c).updateMachine(machine('a', name: 'Renamed'));

      expect(printers().get('a')?.name, 'Renamed');
      expect(analytics.events, contains('updated_machine'));
    });

    test('updateMachine of the selected machine selects the new version', () async {
      final c = makeContainer();
      final service = serviceOf(c);
      await service.addMachine(machine('a'));
      final selected = <Machine?>[];
      c.listen(selectedMachineProvider, (_, next) => next.whenData(selected.add), fireImmediately: true);
      await pumpEventQueue();

      await service.updateMachine(machine('a', name: 'Renamed'));
      await pumpEventQueue();

      expect(selected.last?.name, 'Renamed');
    });

    test('removeMachine deletes the machine and its FCM settings', () async {
      final c = makeContainer();
      await store([machine('a'), machine('b')]);
      clientFor('b');
      databases['b']!['mobileraker.fcm.client'] = {'x': 1};

      await serviceOf(c).removeMachine(machine('b'));

      expect(printers().containsKey('b'), isFalse);
      expect(printers().containsKey('a'), isTrue);
      expect(analytics.events, contains('remove_machine'));
      expect(
        clients['b']!.calls.where((call) => call.method == 'server.database.delete_item'),
        isNotEmpty,
        reason: 'the FCM settings of the device are removed from the printer',
      );
    });

    test('removeMachine deletes the time the machine was last seen, and only that one', () async {
      final c = makeContainer();
      await store([machine('a'), machine('b')]);
      clientFor('b');
      await testSettingsBox.put(machineLastSeenKey('a').key, DateTime(2026));
      await testSettingsBox.put(machineLastSeenKey('b').key, DateTime(2026));

      await serviceOf(c).removeMachine(machine('b'));

      expect(testSettingsBox.containsKey(machineLastSeenKey('b').key), isFalse);
      expect(testSettingsBox.containsKey(machineLastSeenKey('a').key), isTrue);
    });

    test('removing the selected machine selects another one first', () async {
      final c = makeContainer();
      final service = serviceOf(c);
      await store([machine('a')]);
      await service.addMachine(machine('b'));
      expect(selectedUuid(), 'b');

      await service.removeMachine(machine('b'));

      expect(selectedUuid(), 'a');
    });

    test('removing the last machine selects none', () async {
      final c = makeContainer();
      final service = serviceOf(c);
      await service.addMachine(machine('a'));

      await service.removeMachine(machine('a'));

      expect(selectedUuid(), isNull);
      expect(await c.read(allMachinesProvider.future), isEmpty);
    });

    test('a failing FCM cleanup does not stop the removal', () async {
      final c = makeContainer();
      await store([machine('a')]);
      clientFor('a').responses['server.database.delete_item'] = (_) => throw StateError('offline');

      await serviceOf(c).removeMachine(machine('a'));

      expect(printers().isEmpty, isTrue);
    });
  });

  group('allMachinesProvider', () {
    test('lists the machines in the stored order, unknown ones last', () async {
      await store([machine('a'), machine('b'), machine('c'), machine('d')]);
      await testSettingsBox.put(UtilityKeys.machineOrdering.key, ['c', 'a']);
      final c = makeContainer();

      final machines = await c.read(allMachinesProvider.future);

      expect(machines.map((m) => m.uuid), ['c', 'a', 'b', 'd']);
    });

    test('shows a machine as saved by updateMachine', () async {
      await store([machine('a'), machine('b')]);
      final c = makeContainer();
      c.listen(allMachinesProvider, (_, _) {});
      await c.read(allMachinesProvider.future);

      await serviceOf(c).updateMachine(machine('a').copyWith(printerThemePack: 2));
      await pumpEventQueue();

      final machines = await c.read(allMachinesProvider.future);
      expect(machines.firstWhere((m) => m.uuid == 'a').printerThemePack, 2);
    });

    test('reordered moves the machine and stores the order of all machines', () async {
      await store([machine('a'), machine('b'), machine('c')]);
      final c = makeContainer();
      c.listen(allMachinesProvider, (_, _) {});
      await c.read(allMachinesProvider.future);

      await serviceOf(c).reordered('c', 2, 0);

      expect(testSettingsBox.get(UtilityKeys.machineOrdering.key), ['c', 'a', 'b']);
      await pumpEventQueue();
      expect((await c.read(allMachinesProvider.future)).map((m) => m.uuid), ['c', 'a', 'b']);
    });

    test('reordered ignores indexes out of range', () async {
      await store([machine('a'), machine('b')]);
      final c = makeContainer();

      await serviceOf(c).reordered('a', 0, 5);

      expect(testSettingsBox.get(UtilityKeys.machineOrdering.key), isNull);
    });

    test('supporters see every machine', () async {
      await store([machine('a'), machine('b'), machine('c')]);
      final c = makeContainer(supporter: true, maxNonSupporterMachines: 1);

      expect(await c.read(allMachinesProvider.future), hasLength(3));
      expect(testSettingsBox.get(UtilityKeys.nonSupporterMachineCleanup.key), isNull);
    });

    test('a supporter clears a pending cleanup date', () async {
      await store([machine('a'), machine('b')]);
      await testSettingsBox.put(UtilityKeys.nonSupporterMachineCleanup.key, DateTime(2020));
      final c = makeContainer(supporter: true, maxNonSupporterMachines: 1);

      await c.read(allMachinesProvider.future);

      expect(testSettingsBox.containsKey(UtilityKeys.nonSupporterMachineCleanup.key), isFalse);
    });

    test('a free user over the limit gets a week before machines are hidden', () async {
      await store([machine('a'), machine('b'), machine('c')]);
      final c = makeContainer(supporter: false, maxNonSupporterMachines: 2);

      final machines = await c.read(allMachinesProvider.future);

      expect(machines, hasLength(3), reason: 'nothing is hidden yet');
      final cleanup = testSettingsBox.get(UtilityKeys.nonSupporterMachineCleanup.key) as DateTime;
      final inAWeek = DateTime.now().add(const Duration(days: 7));
      expect(cleanup, DateTime(inAWeek.year, inAWeek.month, inAWeek.day));
    });

    test('a free user over the limit before the cleanup date sees every machine', () async {
      await store([machine('a'), machine('b'), machine('c')]);
      await testSettingsBox.put(
        UtilityKeys.nonSupporterMachineCleanup.key,
        DateTime.now().add(const Duration(days: 3)),
      );
      final c = makeContainer(supporter: false, maxNonSupporterMachines: 2);

      expect(await c.read(allMachinesProvider.future), hasLength(3));
    });

    test('after the cleanup date a free user only sees the allowed machines, the rest is hidden', () async {
      await store([machine('a'), machine('b'), machine('c')]);
      await testSettingsBox.put(UtilityKeys.machineOrdering.key, ['c', 'b', 'a']);
      await testSettingsBox.put(UtilityKeys.nonSupporterMachineCleanup.key, DateTime(2020));
      final c = makeContainer(supporter: false, maxNonSupporterMachines: 2);

      final visible = await c.read(allMachinesProvider.future);
      final hidden = await c.read(hiddenMachinesProvider.future);

      expect(visible.map((m) => m.uuid), ['c', 'b'], reason: 'the first ones in the user\'s order');
      expect(hidden.map((m) => m.uuid), ['a']);
      expect(printers().length, 3, reason: 'hidden, not deleted');
    });

    test('the demo printer never counts towards the limit', () async {
      final demo = machine(demoMachineUuid);
      await store([demo, machine('a'), machine('b')]);
      await testSettingsBox.put(UtilityKeys.nonSupporterMachineCleanup.key, DateTime(2020));
      final c = makeContainer(supporter: false, maxNonSupporterMachines: 2);

      final visible = await c.read(allMachinesProvider.future);

      expect(visible, hasLength(3));
      expect(testSettingsBox.get(UtilityKeys.nonSupporterMachineCleanup.key), DateTime(2020));
    });

    test('a limit of 0 means no limit', () async {
      await store([machine('a'), machine('b'), machine('c')]);
      final c = makeContainer(supporter: false, maxNonSupporterMachines: 0);

      expect(await c.read(allMachinesProvider.future), hasLength(3));
      expect(testSettingsBox.get(UtilityKeys.nonSupporterMachineCleanup.key), isNull);
    });
  });

  group('fetchSettings', () {
    test('returns the stored settings', () async {
      final c = makeContainer();
      clientFor('a');
      storeSettings(
        'a',
        MachineSettings(
          macroGroups: [MacroGroup(uuid: 'g', name: 'Mine')],
        ),
      );

      final settings = await serviceOf(c).fetchSettings(machineUUID: 'a');

      expect(settings.macroGroups.single.name, 'Mine');
    });

    test('without stored settings it falls back to the defaults and stores them', () async {
      final c = makeContainer();

      final settings = await serviceOf(c).fetchSettings(machineUUID: 'a');
      await pumpEventQueue();

      expect(settings.temperaturePresets.map((p) => p.name), ['PLA', 'PETG', 'ABS']);
      expect(storedSettings('a'), isNotNull);
    });

    test('an older Moonraker without the namespace also falls back to the defaults', () async {
      final c = makeContainer();
      clientFor('a').responses['server.database.get_item'] = (_) =>
          throw JRpcError(404, "Namespace 'mobileraker' not found");

      final settings = await serviceOf(c).fetchSettings(machineUUID: 'a');

      expect(settings.temperaturePresets, hasLength(3));
    });

    test('other errors are passed on, nothing is overwritten', () async {
      final c = makeContainer();
      clientFor('a').responses['server.database.get_item'] = (_) => throw JRpcError(500, 'Database locked');

      await expectLater(serviceOf(c).fetchSettings(machineUUID: 'a'), throwsA(isA<JRpcError>()));
      expect(clients['a']!.methods, isNot(contains('server.database.post_item')));
    });

    test('updateSettings stores the settings', () async {
      final c = makeContainer();

      await serviceOf(c).updateSettings(machine('a'), MachineSettings(macroGroups: [MacroGroup(name: 'New')]));

      expect((storedSettings('a')!['macroGroups'] as List).single['name'], 'New');
    });
  });

  group('fetchSettingsAndAdjustDefaultMacros', () {
    Map<String, GcodeMacro> macros(List<String> names) => {for (final n in names) n.toLowerCase(): GcodeMacro(name: n)};

    Future<MachineSettings> adjust(ProviderContainer c, List<String> printerMacros) =>
        serviceOf(c).fetchSettingsAndAdjustDefaultMacros('a', macros(printerMacros));

    test('fails for an unknown machine', () async {
      final c = makeContainer();

      await expectLater(adjust(c, ['PURGE']), throwsA(isA<MobilerakerException>()));
    });

    test('puts the visible macros of the printer into a new default group', () async {
      await store([machine('a')]);
      final c = makeContainer();

      final settings = await adjust(c, ['PURGE', '_HIDDEN', 'PARK']);

      final group = settings.macroGroups.single;
      expect(group.isDefaultGroup, isTrue);
      expect(group.macros.map((m) => m.name), ['PURGE', 'PARK']);
      expect(storedSettings('a'), isNotNull, reason: 'saved');
    });

    test('macros already in a group are not added again', () async {
      await store([machine('a')]);
      final c = makeContainer();
      clientFor('a');
      storeSettings(
        'a',
        MachineSettings(
          macroGroups: [
            MacroGroup(
              uuid: 'g',
              name: 'Mine',
              macros: [GCodeMacro(name: 'PURGE')],
            ),
          ],
        ),
      );

      final settings = await adjust(c, ['PURGE', 'PARK']);

      expect(settings.macroGroups.map((g) => g.name), ['Mine', isNot('Mine')]);
      expect(settings.macroGroups.firstWhere((g) => g.isDefaultGroup).macros.map((m) => m.name), ['PARK']);
    });

    test('nothing changed: the settings are returned without saving', () async {
      await store([machine('a')]);
      final c = makeContainer();
      clientFor('a');
      storeSettings(
        'a',
        MachineSettings(
          macroGroups: [
            MacroGroup.defaultGroup(
              name: 'Default',
              macros: [GCodeMacro(name: 'PURGE')],
            ),
          ],
        ),
      );

      await adjust(c, ['PURGE']);

      expect(clients['a']!.methods, isNot(contains('server.database.post_item')));
    });

    test('a macro that is gone from the printer is marked for removal', () async {
      await store([machine('a')]);
      final c = makeContainer();
      clientFor('a');
      storeSettings(
        'a',
        MachineSettings(
          macroGroups: [
            MacroGroup(
              uuid: 'g',
              name: 'Mine',
              macros: [
                GCodeMacro(name: 'PURGE'),
                GCodeMacro(name: 'OLD'),
              ],
            ),
          ],
        ),
      );

      final settings = await adjust(c, ['PURGE']);

      final mine = settings.macroGroups.firstWhere((g) => g.uuid == 'g');
      expect(mine.macros.map((m) => m.name), ['PURGE', 'OLD'], reason: 'kept for now');
      expect(mine.macros.last.forRemoval, isNotNull);
      expect(mine.macros.first.forRemoval, isNull);
      expect(clients['a']!.methods, contains('server.database.post_item'));
    });

    test('a macro marked for removal more than 12 hours ago is removed', () async {
      await store([machine('a')]);
      final c = makeContainer();
      clientFor('a');
      storeSettings(
        'a',
        MachineSettings(
          macroGroups: [
            MacroGroup(
              uuid: 'g',
              name: 'Mine',
              macros: [
                GCodeMacro(name: 'PURGE'),
                GCodeMacro(name: 'OLD', forRemoval: DateTime.now().subtract(const Duration(hours: 13))),
              ],
            ),
          ],
        ),
      );

      final settings = await adjust(c, ['PURGE']);

      expect(settings.macroGroups.firstWhere((g) => g.uuid == 'g').macros.map((m) => m.name), ['PURGE']);
    });

    test('a macro marked for removal recently is kept, without saving again', () async {
      await store([machine('a')]);
      final c = makeContainer();
      clientFor('a');
      final marked = DateTime.now().subtract(const Duration(hours: 2));
      storeSettings(
        'a',
        MachineSettings(
          macroGroups: [
            MacroGroup(
              uuid: 'g',
              name: 'Mine',
              macros: [
                GCodeMacro(name: 'PURGE'),
                GCodeMacro(name: 'OLD', forRemoval: marked),
              ],
            ),
            MacroGroup.defaultGroup(name: 'Default'),
          ],
        ),
      );

      final settings = await adjust(c, ['PURGE']);

      expect(settings.macroGroups.first.macros.last.forRemoval, isNotNull);
      expect(clients['a']!.methods, isNot(contains('server.database.post_item')));
    });

    // Finding: the macro is unmarked in the working copy, but nothing else changed, so the method returns the stored
    // settings early. The mark stays and the macro is removed 12 hours later although the printer has it again.
    test('a macro marked for removal that is back on the printer is unmarked', () async {
      await store([machine('a')]);
      final c = makeContainer();
      clientFor('a');
      storeSettings(
        'a',
        MachineSettings(
          macroGroups: [
            MacroGroup(
              uuid: 'g',
              name: 'Mine',
              macros: [GCodeMacro(name: 'PURGE', forRemoval: DateTime.now().subtract(const Duration(hours: 2)))],
            ),
            MacroGroup.defaultGroup(name: 'Default'),
          ],
        ),
      );

      final settings = await adjust(c, ['PURGE']);

      expect(settings.macroGroups.first.macros.single.forRemoval, isNull);
      expect(clients['a']!.methods, contains('server.database.post_item'));
      expect(
        (storedSettings('a')!['macroGroups'] as List).first['macros'].single['forRemoval'],
        isNull,
        reason: 'saved',
      );
    });

    test('a legacy "Default" group becomes the default group when new macros come in', () async {
      await store([machine('a')]);
      final c = makeContainer();
      clientFor('a');
      storeSettings(
        'a',
        MachineSettings(
          macroGroups: [
            MacroGroup(
              uuid: 'legacy',
              name: 'Default',
              macros: [GCodeMacro(name: 'PURGE', visible: false)],
            ),
          ],
        ),
      );

      final settings = await adjust(c, ['PURGE', 'PARK']);

      final group = settings.macroGroups.single;
      expect(group.isDefaultGroup, isTrue);
      expect(group.macros.map((m) => m.name), ['PURGE', 'PARK']);
      expect(group.macros.first.visible, isFalse, reason: 'the settings of the macros are kept');
    });

    // Finding: the legacy group is taken out of the list and replaced by a new default group, but that group is only
    // added back if there are new macros. Without new macros the legacy group (and the settings of its macros) is
    // dropped and saved that way.
    test('a legacy "Default" group becomes the default group', () async {
      await store([machine('a')]);
      final c = makeContainer();
      clientFor('a');
      storeSettings(
        'a',
        MachineSettings(
          macroGroups: [
            MacroGroup(
              uuid: 'legacy',
              name: 'Default',
              macros: [GCodeMacro(name: 'PURGE')],
            ),
          ],
        ),
      );

      final settings = await adjust(c, ['PURGE']);

      final group = settings.macroGroups.single;
      expect(group.isDefaultGroup, isTrue);
      expect(group.macros.map((m) => m.name), ['PURGE']);
      expect(clients['a']!.methods, contains('server.database.post_item'));
    });

    test('new macros are appended to an existing default group', () async {
      await store([machine('a')]);
      final c = makeContainer();
      clientFor('a');
      storeSettings(
        'a',
        MachineSettings(
          macroGroups: [
            MacroGroup.defaultGroup(
              name: 'Default',
              macros: [GCodeMacro(name: 'PURGE')],
            ),
          ],
        ),
      );

      final settings = await adjust(c, ['PURGE', 'PARK']);

      expect(settings.macroGroups.single.macros.map((m) => m.name), ['PURGE', 'PARK']);
    });
  });

  group('machineSettingsProvider', () {
    List<Override> klippy(KlipperState state, {Map<String, GcodeMacro> macros = const {}}) => [
      klipperProvider('a').overrideWith(() => FakeKlipper(Fixtures.klipper(state: state))),
      printerProvider('a').overrideWith(() => FakePrinter(Fixtures.printer().copyWith(gcodeMacros: macros))),
    ];

    test('with Klipper ready the printer\'s macros are synced into the settings', () async {
      await store([machine('a')]);
      final c = makeContainer(
        overrides: klippy(KlipperState.ready, macros: {'purge': const GcodeMacro(name: 'PURGE')}),
      );

      c.listen(machineSettingsProvider('a'), (_, _) {});
      final settings = await c.read(machineSettingsProvider('a').future);

      expect(settings.macroGroups.single.macros.single.name, 'PURGE');
    });

    test('without Klipper the stored settings are read as they are', () async {
      await store([machine('a')]);
      final c = makeContainer(overrides: klippy(KlipperState.disconnected));

      c.listen(machineSettingsProvider('a'), (_, _) {});
      final settings = await c.read(machineSettingsProvider('a').future);

      expect(settings.macroGroups, isEmpty);
    });

    test('Klipper in error is an error', () async {
      await store([machine('a')]);
      final c = makeContainer(overrides: klippy(KlipperState.error));

      c.listen(machineSettingsProvider('a'), (_, _) {});

      await expectLater(c.read(machineSettingsProvider('a').future), throwsA(isA<MobilerakerException>()));
    });
  });

  group('fetchCompanionMetaData', () {
    test('null without the companion', () async {
      final c = makeContainer();

      expect(await serviceOf(c).fetchCompanionMetaData(machine('a')), isNull);
    });

    test('a disconnected machine is an error', () async {
      final c = makeContainer(clientState: ClientState.error);

      await expectLater(serviceOf(c).fetchCompanionMetaData(machine('a')), throwsA(isA<MobilerakerException>()));
    });
  });
}

class _FakeAnalytics extends Fake implements FirebaseAnalytics {
  final List<String> events = [];
  final Map<String, String?> userProperties = {};

  // Caught here instead of overriding: the signatures change between firebase_analytics versions.
  @override
  dynamic noSuchMethod(Invocation invocation) {
    final args = invocation.namedArguments;
    switch (invocation.memberName) {
      case #logEvent:
        events.add(args[#name] as String);
        return Future<void>.value();
      case #setUserProperty:
        userProperties[args[#name] as String] = args[#value] as String?;
        return Future<void>.value();
    }
    return super.noSuchMethod(invocation);
  }
}
