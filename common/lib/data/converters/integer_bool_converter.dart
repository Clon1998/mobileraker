/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:json_annotation/json_annotation.dart';

/// Reads a bool that may arrive as `true`/`false` or as `1`/`0` (Happy Hare mixes both).
class IntegerBoolConverter extends JsonConverter<bool, Object> {
  const IntegerBoolConverter();

  @override
  bool fromJson(Object json) => json is num ? json != 0 : json as bool;

  @override
  Object toJson(bool object) => object;
}

/// Nullable variant of [IntegerBoolConverter].
class NullableIntegerBoolConverter extends JsonConverter<bool?, Object?> {
  const NullableIntegerBoolConverter();

  @override
  bool? fromJson(Object? json) => json == null ? null : const IntegerBoolConverter().fromJson(json);

  @override
  Object? toJson(bool? object) => object;
}
