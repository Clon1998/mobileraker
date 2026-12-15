/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/exceptions/mobileraker_exception.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:uuid/uuid.dart';

import '../../network/moonraker_database_client.dart';
import '../model/moonraker_db/webcam_info.dart';
import 'webcam_info_repository.dart';

class WebcamInfoRepositoryLegacy extends WebcamInfoRepository {
  WebcamInfoRepositoryLegacy(this._databaseService);

  final MoonrakerDatabaseClient _databaseService;

  @override
  Future<List<WebcamInfo>> fetchAll() async {
    Map<String, dynamic>? json = await _databaseService.getDatabaseItem('mobileraker', key: 'webcams');
    if (json == null) return [];

    return json
        .map((key, value) {
          return MapEntry(
              key,
              // The DB key is the only reliable id. Entries might have no uid or a wrong one (the cam's name) stored,
              // so it must override whatever is in the value.
              WebcamInfo.fromJson({...value, 'uid': key}));
        })
        .values
        .toList(growable: false);
  }

  @override
  Future<WebcamInfo> addOrUpdate(WebcamInfo webcamInfo) async {
    var uuid = (webcamInfo.uid == null || webcamInfo.uid!.isEmpty) ? const Uuid().v4() : webcamInfo.uid!;

    final toStore = webcamInfo.copyWith(uid: uuid);
    await _databaseService.addDatabaseItem('mobileraker', 'webcams.$uuid', toStore);
    return toStore;
  }

  @override
  Future<void> remove(String uuid) async {
    try {
      await _databaseService.deleteDatabaseItem('mobileraker', 'webcams.$uuid', throwOnError: true);
    } on JRpcError catch (e) {
      // Already gone, e.g. deleted by another device.
      if (e.message.contains('not found')) return;
      throw MobilerakerException('Unable to delete webcam with uuid:$uuid', parentException: e);
    }
  }

  @override
  Future<WebcamInfo> get(String uuid) async {
    Map<String, dynamic> json = await _databaseService.getDatabaseItem('mobileraker', key: 'webcams.$uuid');
    return WebcamInfo.fromJson({...json, 'uid': uuid});
  }
}
