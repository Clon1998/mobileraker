/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../converters/integer_bool_converter.dart';

part 'hh_selector_status.freezed.dart';
part 'hh_selector_status.g.dart';

/// `mmu.selector` of Happy Hare v4: the active unit's selector.
@freezed
sealed class HhSelectorStatus with _$HhSelectorStatus {
  @JsonSerializable(fieldRename: FieldRename.snake)
  const factory HhSelectorStatus({
    @IntegerBoolConverter() @Default(false) bool hasBypass,

    /// Up, Down, Move, Unknown. Only servo selectors report it.
    String? servo,

    /// Gripped, Released, Unknown
    String? grip,
  }) = _HhSelectorStatus;

  factory HhSelectorStatus.fromJson(Map<String, dynamic> json) => _$HhSelectorStatusFromJson(json);
}
