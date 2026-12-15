/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/jrpc/rpc_response.dart';
import 'package:common/exceptions/mobileraker_exception.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/util/logger.dart';

import '../model/moonraker_db/webcam_info.dart';
import 'webcam_info_repository.dart';


/// Moonraker identifies webcams by `uid` only since v0.8.0-143. Older versions do not return a uid and require the
/// `name` instead, in which case [WebcamInfo.uid] holds the name. Therefore, requests contain both fields: Moonraker
/// prefers the `uid` if it knows about it and older versions ignore it.
class WebcamInfoRepositoryImpl extends WebcamInfoRepository {
  WebcamInfoRepositoryImpl(this._rpcClient);

  final JsonRpcClient _rpcClient;

  @override
  Future<List<WebcamInfo>> fetchAll() async {
    try {
      talker.info('Trying to fetch all webcams from moonraker.');
      RpcResponse response = await _rpcClient.sendJRpcMethod('server.webcams.list');
      var webcams = response.result['webcams'] as List<dynamic>?;
      if (webcams == null) return [];
      talker.info('Received ${webcams.length} webcams from moonraker.');
      return webcams.map((e) => WebcamInfo.fromJson(e as Map<String, dynamic>)).toList();
    } on JRpcError catch (e) {
      throw MobilerakerException('Unable to fetch all webcams', parentException: e);
    }
  }

  @override
  Future<WebcamInfo> addOrUpdate(WebcamInfo webcamInfo) async {
    try {
      talker.info('Trying to update or add webcam ${webcamInfo.name} with uuid:"${webcamInfo.uid}".');

      final response = await _rpcClient.sendJRpcMethod('server.webcams.post_item', params: webcamInfo.toJson());
      final json = response.result['webcam'] as Map<String, dynamic>;

      // Without uid support a rename creates a new webcam, so the one with the previous name has to be removed.
      final previousName = webcamInfo.uid;
      if (!json.containsKey('uid') && previousName != null && previousName != webcamInfo.name) {
        await remove(previousName);
      }
      return WebcamInfo.fromJson(json);
    } on JRpcError catch (e) {
      throw MobilerakerException('Unable to add or update webcam with uuid:${webcamInfo.uid}', parentException: e);
    }
  }

  @override
  Future<void> remove(String uuid) async {
    try {
      talker.info('Trying to delete webcam with uuid:"$uuid".');
      await _rpcClient.sendJRpcMethod('server.webcams.delete_item', params: {'uid': uuid, 'name': uuid});
    } on JRpcError catch (e) {
      throw MobilerakerException('Unable to delete webcam with uuid:$uuid', parentException: e);
    }
  }

  @override
  Future<WebcamInfo> get(String uuid) async {
    try {
      talker.info('Trying to fetch webcam with uuid:"$uuid" from moonraker.');
      var response = await _rpcClient.sendJRpcMethod('server.webcams.get_item', params: {'uid': uuid, 'name': uuid});
      talker.info('Received webcam with uuid:"$uuid" from moonraker');
      return WebcamInfo.fromJson(response.result['webcam']!);
    } on JRpcError catch (e) {
      throw MobilerakerException('Unable to fetch webcam with uuid:$uuid', parentException: e);
    }
  }
}
