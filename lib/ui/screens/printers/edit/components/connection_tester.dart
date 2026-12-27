/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:common/data/model/hive/machine.dart';
import 'package:common/network/http_client_factory.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/util/extensions/dio_options_extension.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:common/util/extensions/uri_extension.dart';
import 'package:common/util/logger.dart';
import 'package:dio/dio.dart';
import 'package:hashlib/hashlib.dart';
import 'package:hashlib_codecs/hashlib_codecs.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'connection_tester.g.dart';

/// What a connection test found out.
sealed class ConnectionTestResult {
  const ConnectionTestResult();
}

/// Moonraker answered over HTTP and the websocket.
class ConnectionTestPassed extends ConnectionTestResult {
  const ConnectionTestPassed({required this.uri, required this.latency, this.moonrakerVersion, this.klippyState});

  final Uri uri;
  final Duration latency;
  final String? moonrakerVersion;

  /// Klipper's state as Moonraker reports it, e.g. ready or startup.
  final String? klippyState;
}

/// Moonraker answered, but refused the API key (401/403).
class ConnectionTestUnauthorized extends ConnectionTestResult {
  const ConnectionTestUnauthorized({required this.uri});

  final Uri uri;
}

/// No answer, or no Moonraker answering.
class ConnectionTestFailed extends ConnectionTestResult {
  const ConnectionTestFailed({required this.uri, required this.reason, required this.timeout, this.timedOut = false});

  final Uri uri;
  final String reason;

  /// How long the test waited for an answer.
  final Duration timeout;
  final bool timedOut;
}

@riverpod
ConnectionTester connectionTester(Ref ref) => ConnectionTester(ref.watch(httpClientFactoryProvider));

/// Tests the connection settings of a printer before they are saved: asks Moonraker for its server info over HTTP,
/// then opens a websocket, the way the app connects.
class ConnectionTester {
  ConnectionTester(this._httpClientFactory);

  final HttpClientFactory _httpClientFactory;

  Future<ConnectionTestResult> test(Machine draft) async {
    final options =
        BaseOptions(
            baseUrl: draft.httpUri.toString(),
            headers: draft.headerWithApiKey,
            connectTimeout: Duration(seconds: draft.timeout),
            receiveTimeout: Duration(seconds: draft.timeout),
          )
          ..trustUntrustedCertificate = draft.trustUntrustedCertificate
          ..pinnedCertificateFingerPrint = draft.pinnedCertificateDERBase64?.let((it) => sha256.convert(fromBase64(it)))
          ..clientType = ClientType.local;

    final httpClient = _httpClientFactory.fromBaseOptions(options);
    final timeout = Duration(seconds: draft.timeout);
    final uri = draft.httpUri;
    try {
      final watch = Stopwatch()..start();
      final request = await httpClient.getUrl(uri.appendPath('/server/info')).timeout(timeout);
      draft.headerWithApiKey.forEach(request.headers.add);
      final response = await request.close().timeout(timeout);
      final body = await response.transform(utf8.decoder).join().timeout(timeout);
      watch.stop();

      if (response.statusCode == HttpStatus.unauthorized || response.statusCode == HttpStatus.forbidden) {
        return ConnectionTestUnauthorized(uri: uri);
      }
      if (response.statusCode != HttpStatus.ok) {
        return ConnectionTestFailed(
          uri: uri,
          reason: '${response.statusCode} ${response.reasonPhrase}',
          timeout: timeout,
        );
      }

      final result = (jsonDecode(body) as Map<String, dynamic>?)?['result'] as Map<String, dynamic>?;
      final wsError = await _testWebsocket(options, httpClient, timeout);
      if (wsError != null) return ConnectionTestFailed(uri: uri, reason: wsError, timeout: timeout);

      return ConnectionTestPassed(
        uri: uri,
        latency: watch.elapsed,
        moonrakerVersion: result?['moonraker_version'] as String?,
        klippyState: result?['klippy_state'] as String?,
      );
    } on TimeoutException {
      return ConnectionTestFailed(uri: uri, reason: 'timeout', timeout: timeout, timedOut: true);
    } catch (e) {
      talker.warning('[ConnectionTester] Test of $uri failed', e);
      return ConnectionTestFailed(uri: uri, reason: e.toString(), timeout: timeout);
    } finally {
      httpClient.close(force: true);
    }
  }

  /// Null if the websocket connected, else why not.
  Future<String?> _testWebsocket(BaseOptions options, HttpClient httpClient, Duration timeout) async {
    final client = (JsonRpcClientBuilder.fromBaseOptions(options)..httpClient = httpClient).build();
    try {
      final state = client.stateStream.firstWhere((s) => s == ClientState.connected || s == ClientState.error);
      client.openChannel();
      final reached = await state.timeout(timeout);
      return reached == ClientState.connected ? null : (client.errorReason?.toString() ?? 'websocket');
    } on TimeoutException {
      return 'websocket timeout';
    } finally {
      client.dispose();
    }
  }
}
