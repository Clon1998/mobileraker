/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:freezed_annotation/freezed_annotation.dart';

part 'companion_meta.freezed.dart';
part 'companion_meta.g.dart';

@freezed
sealed class CompanionMetaData with _$CompanionMetaData {
  const CompanionMetaData._();

  const factory CompanionMetaData({
    required String version,
    required DateTime lastSeen,
    @Default([]) List<String> features,
  }) = _CompanionMetaData;

  factory CompanionMetaData.fromJson(Map<String, dynamic> json) =>
      _$CompanionMetaDataFromJson(json);

  /// Whether the companion starts live activities via push, so the app does not have to.
  bool get startsLiveActivities => features.contains('liveActivityRemoteStart');
}
