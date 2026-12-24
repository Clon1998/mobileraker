/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:convert';
import 'dart:io';

import 'package:common/data/dto/machine/mmu/happy_hare/hh_machine_status.dart';
import 'package:common/data/dto/machine/mmu/happy_hare/hh_mmu_status.dart';
import 'package:common/data/dto/machine/printer_builder.dart';
import 'package:common/util/extensions/printer_extension.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../test_utils.dart';

const _fixtureRoot = 'test_resources/mmu/happy_hare';

/// `status` of a captured `printer.objects.query` (see test_resources/mmu/happy_hare).
Map<String, dynamic> _status(String fixture) =>
    (jsonDecode(File('$_fixtureRoot/$fixture.json').readAsStringSync()) as Map<String, dynamic>)['status']
        as Map<String, dynamic>;

HhMmuStatus _mmu(String fixture) => HhMmuStatus.fromJson(_status(fixture)['mmu'] as Map<String, dynamic>);

HhMachineStatus _machine(String fixture) =>
    HhMachineStatus.fromJson(_status(fixture)['mmu_machine'] as Map<String, dynamic>);

void main() {
  setUpAll(() => setupTestLogger());

  group('every captured fixture parses', () {
    final files =
        Directory(_fixtureRoot)
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.json'))
            .map((f) => f.path.substring(_fixtureRoot.length + 1, f.path.length - 5))
            .toList()
          ..sort();

    test('fixtures exist', () => expect(files, isNotEmpty));

    for (final fixture in files) {
      test(fixture, () {
        final status = _status(fixture);
        final mmu = HhMmuStatus.fromJson(status['mmu'] as Map<String, dynamic>);
        final machine = HhMachineStatus.fromJson(status['mmu_machine'] as Map<String, dynamic>);

        expect(machine.units, hasLength(machine.numUnits));
        expect(machine.units.fold<int>(0, (sum, u) => sum + u.numGates), mmu.numGates);
        expect(mmu.gateStatus, hasLength(mmu.numGates));
        expect(mmu.gateColorRgb, hasLength(mmu.numGates));
        expect(mmu.ttgMap, hasLength(mmu.numGates));
      });
    }
  });

  group('HhMmuStatus', () {
    test('BoxTurtle loaded', () {
      final mmu = _mmu('v4_3/boxturtle/loaded');

      expect(mmu.tool, 0);
      expect(mmu.gate, 0);
      expect(mmu.filamentPos, 10);
      expect(mmu.action, 'Idle');
      expect(mmu.encoder, isNull);
      expect(mmu.selector?.hasBypass, isFalse);
      expect(mmu.selector?.servo, isNull);
      expect(mmu.gateColorRgb.first, hasLength(3));
      expect(mmu.espooler, hasLength(4));
      expect(mmu.sensors, containsPair('mmu_entry', isA<bool>()));
    });

    test('ERCF with servo and encoder', () {
      final mmu = _mmu('v4_3/ercf_vvd/boot');

      expect(mmu.selector?.servo, 'Up');
      expect(mmu.selector?.grip, 'Released');
      expect(mmu.encoder, isNotNull);
      expect(mmu.encoder!.encoderPos, 0);
    });

    test('bypass selected', () {
      final mmu = _mmu('v4_3/ercf_vvd/bypass');

      expect(mmu.tool, -2);
      expect(mmu.gate, -2);
    });

    test('paused on an MMU error', () {
      final mmu = _mmu('v4_3/boxturtle/load_fail');

      expect(mmu.printState, 'pause_locked');
      expect(mmu.reasonForPause, startsWith('Gate 1 is empty'));
    });

    test('v3.4 reports servo and grip at the top level', () {
      final mmu = _mmu('v3_4/ercf/loaded');

      expect(mmu.selector, isNull);
      expect(mmu.servo, isNotNull);
      expect(mmu.grip, isNotNull);
      expect(mmu.gateVendor, isEmpty);
      expect(mmu.sensors.keys, contains('mmu_pre_gate'));
    });

    test('partialUpdate keeps fields missing from the delta', () {
      final old = _mmu('v4_3/boxturtle/boot');
      final updated = HhMmuStatus.partialUpdate(old, {
        'filament_pos': 3,
        'action': 'Loading',
        'sensors': {'mmu_entry': true},
      });

      expect(updated.filamentPos, 3);
      expect(updated.action, 'Loading');
      expect(updated.gateStatus, old.gateStatus);
      expect(updated.selector, old.selector);
      // Nested dicts arrive whole.
      expect(updated.sensors, {'mmu_entry': true});
    });

    test('partialUpdate replays a captured delta', () {
      final boot = _mmu('v4_3/boxturtle/boot');
      final loadedStatus = _status('v4_3/boxturtle/loaded')['mmu'] as Map<String, dynamic>;
      final delta = {
        for (final MapEntry(:key, :value) in loadedStatus.entries)
          if (jsonEncode(boot.toJson()[key]) != jsonEncode(value)) key: value,
      };

      expect(HhMmuStatus.partialUpdate(boot, delta), _mmu('v4_3/boxturtle/loaded'));
    });
  });

  group('HhMachineStatus', () {
    test('multi-unit v4', () {
      final machine = _machine('v4_3/ercf_vvd/boot');

      expect(machine.happyHareVersion, '4.3.0');
      expect(machine.units.map((u) => u.vendor), ['ERCF', 'VVD']);
      expect(machine.units[0].selectorType, 'LinearServoSelector');
      expect(machine.units[0].label, 'ERCF-0');
      expect(machine.units[1].firstGate, 9);
    });

    test('gear-per-gate unit', () {
      final unit = _machine('v4_3/boxturtle/boot').units.single;

      expect(unit.multiGear, isTrue);
      expect(unit.selectorType, 'VirtualSelector');
    });

    test('v3.4 has no version and no display name', () {
      final machine = _machine('v3_4/ercf/loaded');

      expect(machine.happyHareVersion, isNull);
      expect(machine.units.single.displayName, isNull);
      expect(machine.units.single.label, 'ERCF');
    });

    test('partialUpdate replaces only the units it contains', () {
      final old = _machine('v4_3/ercf_vvd/boot');
      final updated = HhMachineStatus.partialUpdate(old, {
        'unit_1': {'name': 'unit1', 'vendor': 'VVD', 'num_gates': 4, 'first_gate': 9, 'has_bypass': true},
      });

      expect(updated.units[0], old.units[0]);
      expect(updated.units[1].hasBypass, isTrue);
      expect(updated.happyHareVersion, '4.3.0');
    });
  });

  group('PrinterBuilder', () {
    test('routes mmu and mmu_machine', () {
      final status = _status('v4_3/ercf_vvd/loaded');
      final builder = PrinterBuilder.preview()
        ..partialUpdateField('mmu', status)
        ..partialUpdateField('mmu_machine', status);
      final printer = builder.build();

      expect(printer.mmu, isNotNull);
      expect(printer.mmuMachine?.units, hasLength(2));
      expect(printer.hasMmu, isTrue);
    });

    test('a malformed update keeps the previous status', () {
      final status = _status('v4_3/boxturtle/boot');
      final builder = PrinterBuilder.preview()..partialUpdateField('mmu', status);
      final before = builder.mmu;

      builder.partialUpdateField('mmu', {
        'mmu': {'gate_status': 'not a list'},
      });

      expect(builder.mmu, before);
    });

    test('printer without MMU', () {
      expect(PrinterBuilder.preview().build().hasMmu, isFalse);
    });
  });
}
