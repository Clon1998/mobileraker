/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/server/moonraker_version.dart';
import 'package:flutter/material.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'klipper.freezed.dart';
part 'klipper.g.dart';

enum KlipperState {
  ready('klipper_state.ready', Colors.green),
  error('klipper_state.error', Colors.red),
  shutdown('klipper_state.shutdown'),
  startup('klipper_state.starting'),
  disconnected('klipper_state.disconnected'),
  unauthorized('klipper_state.unauthorized'),
  initializing('klipper_state.initializing');

  const KlipperState(this.displayName, [this.color = Colors.orange]);

  final String displayName;
  final Color color;
}

@freezed
sealed class KlipperInstance with _$KlipperInstance {
  const KlipperInstance._();

  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory KlipperInstance(
      {@Default(false) bool klippyConnected,
      @Default(KlipperState.disconnected) KlipperState klippyState,
      @Default([]) List<String> components,
      @Default([]) List<String> registeredDirectories,
      @Default([]) List<String> warnings,
      @JsonKey(toJson: _moonrakerToVersion, fromJson: _moonrakerFromVersion) required MoonrakerVersion moonrakerVersion,
      @JsonKey(name: 'state_message') String? klippyStateMessage,
      // From printer.info, e.g. "v0.13.0-41-g1a2b3c4". Null until Klipper answered.
      String? softwareVersion}) = _KlipperInstance;

  bool get hasTimelapseComponent => components.contains('timelapse');

  bool get hasSpoolmanComponent => components.contains('spoolman');

  bool get hasPowerComponent => components.contains('power');

  bool get hasHistoryComponent => components.contains('history');

  bool get hasUpdateManagerComponent => components.contains('update_manager');

  factory KlipperInstance.fromJson(Map<String, dynamic> json) => _$KlipperInstanceFromJson(json);

  factory KlipperInstance.partialUpdate(
          KlipperInstance current, Map<String, dynamic> partialJson) =>
      KlipperInstance.fromJson({...current.toJson(), ...partialJson});

  bool get klippyCanReceiveCommands => klippyState == KlipperState.ready && klippyConnected;
}

MoonrakerVersion _moonrakerFromVersion(dynamic raw) {
  if (raw is! String) return MoonrakerVersion.fallback();
  return MoonrakerVersion.fromString(raw);
}

String _moonrakerToVersion(MoonrakerVersion raw) => raw.toVersionString();
