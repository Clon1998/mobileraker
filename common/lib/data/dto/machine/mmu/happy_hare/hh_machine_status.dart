/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:freezed_annotation/freezed_annotation.dart';

import 'hh_unit_status.dart';

part 'hh_machine_status.freezed.dart';

final RegExp _unitKey = RegExp(r'^unit_(\d+)$');

/// Raw status of Happy Hare's `mmu_machine` object: version and the units. Static after boot.
@freezed
sealed class HhMachineStatus with _$HhMachineStatus {
  const HhMachineStatus._();

  const factory HhMachineStatus({
    /// v4 only. v3 keeps its version in the `[mmu]` config section.
    String? happyHareVersion,
    @Default(0) int numUnits,
    @Default(0) int numGates,
    @Default([]) List<HhUnitStatus> units,
  }) = _HhMachineStatus;

  /// The units arrive as `unit_0`, `unit_1`, … keys next to the scalar fields.
  factory HhMachineStatus.fromJson(Map<String, dynamic> json) {
    final units = <(int, HhUnitStatus)>[
      for (final MapEntry(:key, :value) in json.entries)
        if (_unitKey.firstMatch(key) case final match? when value is Map<String, dynamic>)
          (int.parse(match.group(1)!), HhUnitStatus.fromJson(value)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    return HhMachineStatus(
      happyHareVersion: json['happy_hare_version'] as String?,
      numUnits: (json['num_units'] as num?)?.toInt() ?? units.length,
      numGates: (json['num_gates'] as num?)?.toInt() ?? 0,
      units: [for (final (_, unit) in units) unit],
    );
  }

  factory HhMachineStatus.partialUpdate(HhMachineStatus? current, Map<String, dynamic> partialJson) {
    if (current == null) return HhMachineStatus.fromJson(partialJson);
    final update = HhMachineStatus.fromJson(partialJson);
    // Units arrive whole per key, so an update replaces the units it contains and keeps the others.
    final units = [...current.units];
    for (final MapEntry(:key, :value) in partialJson.entries) {
      if (_unitKey.firstMatch(key) case final match? when value is Map<String, dynamic>) {
        final index = int.parse(match.group(1)!);
        final unit = HhUnitStatus.fromJson(value);
        if (index < units.length) {
          units[index] = unit;
        } else {
          units.add(unit);
        }
      }
    }
    return current.copyWith(
      happyHareVersion: partialJson.containsKey('happy_hare_version')
          ? update.happyHareVersion
          : current.happyHareVersion,
      numUnits: partialJson.containsKey('num_units') ? update.numUnits : current.numUnits,
      numGates: partialJson.containsKey('num_gates') ? update.numGates : current.numGates,
      units: units,
    );
  }
}
