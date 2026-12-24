/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../converters/integer_bool_converter.dart';

part 'hh_unit_status.freezed.dart';
part 'hh_unit_status.g.dart';

/// One `unit_<i>` entry of Happy Hare's `mmu_machine`. Static after boot.
@freezed
sealed class HhUnitStatus with _$HhUnitStatus {
  const HhUnitStatus._();

  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory HhUnitStatus({
    @Default('') String name,

    /// v4 only, v3 reports the display name as [name].
    String? displayName,

    /// ERCF, Tradrack, BoxTurtle, NightOwl, VVD, EMU, QuattroBox, Other, …
    @Default('Other') String vendor,
    @Default('') String version,
    @Default(0) int numGates,
    @Default(0) int firstGate,

    /// LinearSelector, LinearServoSelector, RotarySelector, ServoSelector, IndexedSelector, VirtualSelector,
    /// MacroSelector, LinearMultiGearSelector, LinearMultiGearServoSelector
    @Default('') String selectorType,
    @NullableIntegerBoolConverter() bool? isHomed,
    @IntegerBoolConverter() @Default(false) bool hasBypass,
    @IntegerBoolConverter() @Default(false) bool multiGear,

    /// v4 only.
    @NullableIntegerBoolConverter() bool? filamentBuffer,
    String? environmentSensor,
    String? filamentHeater,
    List<String>? environmentSensors,
    List<String>? filamentHeaters,
  }) = _HhUnitStatus;

  factory HhUnitStatus.fromJson(Map<String, dynamic> json) => _$HhUnitStatusFromJson(json);

  String get label => displayName ?? name;
}
