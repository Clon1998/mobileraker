/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../converters/integer_bool_converter.dart';

import 'hh_encoder_status.dart';
import 'hh_selector_status.dart';

part 'hh_mmu_status.freezed.dart';
part 'hh_mmu_status.g.dart';

/// Raw status of Happy Hare's `mmu` object (v3.4 and v4). It mirrors the JSON, the MMU UI maps it to its own model.
///
/// Per-gate lists are indexed by the global gate number over all units. `-1` in [tool]/[gate] means unknown, `-2` bypass.
@freezed
sealed class HhMmuStatus with _$HhMmuStatus {
  const HhMmuStatus._();

  @JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
  const factory HhMmuStatus({
    @IntegerBoolConverter() @Default(true) bool enabled,
    @Default(0) int numGates,
    @IntegerBoolConverter() @Default(false) bool isHomed,

    /// initialized, ready, started, printing, pause_locked, paused, complete, cancelled, error, standby, idle
    @Default('') String printState,
    @Default(0) int unit,
    @Default(-1) int tool,
    @Default(-1) int gate,

    /// Idle, Loading, Unloading, Loading Ext, Exiting Ext, Forming Tip, Cutting Tip, Heating, Checking, Homing,
    /// Selecting, Cutting Filament, Purging, Preload, Unknown
    @Default('Idle') String action,

    /// State machine position, -1 unknown, 0 unloaded … 10 loaded.
    @Default(-1) int filamentPos,

    /// 1 load, 0 unknown, -1 unload
    @Default(0) int filamentDirection,

    /// Progress of the bowden move in percent, -1 while none runs.
    @Default(-1) int bowdenProgress,
    @IntegerBoolConverter() @Default(false) bool syncDrive,
    @Default('') String reasonForPause,
    @Default('') String pauseHint,

    /// off, readonly, push, pull
    @Default('off') String spoolmanSupport,
    @Default(0) int numToolchanges,
    @Default(-1) int lastTool,
    @Default(-1) int nextTool,
    @Default({}) Map<String, dynamic> activeFilament,
    @Default([]) List<int> ttgMap,
    @Default([]) List<int> endlessSpoolGroups,
    @IntegerBoolConverter() @Default(false) bool endlessSpoolEnabled,

    /// -1 unknown, 0 empty, 1 available, 2 available from buffer
    @Default([]) List<int> gateStatus,
    @Default([]) List<String> gateFilamentName,
    @Default([]) List<String> gateMaterial,
    @Default([]) List<String> gateVendor,
    @Default([]) List<String> gateColor,

    /// Resolved gate colors, each [r, g, b] in 0..1.
    @Default([]) List<List<double>> gateColorRgb,
    @Default([]) List<int> gateTemperature,
    @Default([]) List<int> gateSpoolId,
    @Default([]) List<int> gateSpeedOverride,
    @Default([]) List<double> gateRemainingWeight,
    @Default([]) List<List<double>> slicerColorRgb,

    /// Tools of the print file, set by `MMU_SLICER_TOOL_MAP` at print start: `{tools: {"0": {color, material, temp,
    /// name, in_use}}, referenced_tools, …}`. Colors are `RRGGBB[AA]` or W3C names.
    @Default({}) Map<String, dynamic> slicerToolMap,

    /// Active unit's selector (v4). v3 reports [servo]/[grip] at the top level instead.
    HhSelectorStatus? selector,
    String? servo,
    String? grip,

    /// Sensors of the selected gate, null = sensor disabled.
    @Default({}) Map<String, bool?> sensors,

    /// Only present if the active unit has an encoder.
    HhEncoderStatus? encoder,
    String? syncFeedbackState,
    double? syncFeedbackBiasModelled,
    Map<String, dynamic>? flowguard,

    /// Per-gate eSpooler operation: '' none, off, rewind, assist, print.
    @Default([]) List<String> espooler,
    @Default([]) List<String> dryingState,
    String? extruderName,
  }) = _HhMmuStatus;

  factory HhMmuStatus.fromJson(Map<String, dynamic> json) => _$HhMmuStatusFromJson(json);

  factory HhMmuStatus.partialUpdate(HhMmuStatus? current, Map<String, dynamic> partialJson) {
    final old = current ?? const HhMmuStatus();
    return HhMmuStatus.fromJson({...old.toJson(), ...partialJson});
  }
}
