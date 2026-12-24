/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../converters/integer_bool_converter.dart';

part 'hh_encoder_status.freezed.dart';
part 'hh_encoder_status.g.dart';

/// `mmu.encoder` of Happy Hare, present only if the active unit has an encoder.
@freezed
sealed class HhEncoderStatus with _$HhEncoderStatus {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory HhEncoderStatus({
    @Default(0) double encoderPos,
    @IntegerBoolConverter() @Default(false) bool enabled,

    /// Flow rate in percent (clog detection).
    @Default(100) int flowRate,
    double? headroom,
    double? minHeadroom,
  }) = _HhEncoderStatus;

  factory HhEncoderStatus.fromJson(Map<String, dynamic> json) => _$HhEncoderStatusFromJson(json);
}
