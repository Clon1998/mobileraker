/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */
import 'package:collection/collection.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'file_action_enum.g.dart';

@JsonEnum(alwaysCreate: true)
enum FileAction {
  create_file, // ignore: constant_identifier_names
  create_dir, // ignore: constant_identifier_names
  delete_file, // ignore: constant_identifier_names
  delete_dir, // ignore: constant_identifier_names
  move_file, // ignore: constant_identifier_names
  move_dir, // ignore: constant_identifier_names
  modify_file, // ignore: constant_identifier_names
  root_update, // ignore: constant_identifier_names
  zip_files, // ignore: constant_identifier_names
  ;

  String toJsonEnum() => _$FileActionEnumMap[this]!;

  /// Null for an action Mobileraker does not know (e.g. one added in a newer Moonraker).
  static FileAction? tryFromJson(String json) =>
      _$FileActionEnumMap.entries.firstWhereOrNull((e) => e.value == json)?.key;

  static FileAction fromJson(String json) => tryFromJson(json)!;
}
