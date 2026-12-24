/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/util/misc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'deep_link.freezed.dart';

/// A link that opens Mobileraker, see docs/deep_links.md for the supported formats.
///
/// Links only open screens or fill in forms. They never act on a printer.
@freezed
sealed class DeepLink with _$DeepLink {
  const DeepLink._();

  /// Opens the add-printer form, filled in with the link's values. The user still tests and confirms the printer.
  const factory DeepLink.addPrinter({
    /// Moonraker's address, normalized to http(s).
    required Uri url,
    String? name,
    String? apiKey,
  }) = AddPrinterLink;

  /// Selects a printer of this device and opens its dashboard, e.g. from a Live Activity.
  const factory DeepLink.openPrinter(String machineUuid) = OpenPrinterLink;

  /// The host of the https links (Universal Links / App Links).
  static const webHost = 'mobileraker.com';

  /// The custom scheme, also used for the OctoEverywhere and Obico login callbacks.
  static const scheme = 'mobileraker';

  static const maxUrlLength = 2048;
  static const maxNameLength = 64;
  static const maxApiKeyLength = 256;

  /// Parses [uri], returns null for links the app does not handle.
  static DeepLink? tryParse(Uri uri) {
    final segments = _segments(uri);
    if (segments == null || segments.isEmpty) return null;

    return switch (segments) {
      ['add-printer'] => _parseAddPrinter(_parameters(uri)),
      ['printer', final uuid] when _uuidPattern.hasMatch(uuid) => DeepLink.openPrinter(uuid),
      _ => null,
    };
  }

  // Never log the API key.
  @override
  String toString() => switch (this) {
    AddPrinterLink(:final url, :final name, :final apiKey) =>
      'DeepLink.addPrinter(url: $url, name: $name, apiKey: ${apiKey == null ? 'none' : '***'})',
    OpenPrinterLink(:final machineUuid) => 'DeepLink.openPrinter($machineUuid)',
  };

  static final _uuidPattern = RegExp(r'^[0-9a-fA-F-]{1,64}$');
  static final _allowedSchemes = RegExp(r'^(https?|wss?)://', caseSensitive: false);
  static final _anyScheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*:');

  /// `printer.local:7125` matches [_anyScheme] too, but is a host and port.
  static final _hostPort = RegExp(r'^[\w.-]+:[0-9]+(/.*)?$');
  static final _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  /// Path segments of [uri], with the host of a custom-scheme link as the first one.
  static List<String>? _segments(Uri uri) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty);
    if (uri.isScheme('https') && uri.host.toLowerCase() == webHost) return segments.toList();
    if (uri.isScheme(scheme) && uri.host.isNotEmpty) return [uri.host.toLowerCase(), ...segments];
    return null;
  }

  /// The parameters after `#`, which browsers don't send to the server. Query parameters are accepted as well, the
  /// ones after `#` win.
  static Map<String, String> _parameters(Uri uri) {
    try {
      final fromFragment = uri.fragment.isEmpty ? const <String, String>{} : Uri.splitQueryString(uri.fragment);
      return {...uri.queryParameters, ...fromFragment};
    } on FormatException {
      // Invalid percent encoding
      return const {};
    } on ArgumentError {
      return const {};
    }
  }

  /// Returns null if `url` is missing or invalid. Invalid optional values are dropped.
  static AddPrinterLink? _parseAddPrinter(Map<String, String> parameters) {
    final rawUrl = parameters['url']?.trim();
    if (rawUrl == null || rawUrl.isEmpty || rawUrl.length > maxUrlLength) return null;
    // A bare host is fine (it becomes http), any other scheme than http(s)/ws(s) is not.
    if (_anyScheme.hasMatch(rawUrl) && !_allowedSchemes.hasMatch(rawUrl) && !_hostPort.hasMatch(rawUrl)) return null;

    var url = buildMoonrakerHttpUri(rawUrl);
    if (url == null || url.host.isEmpty) return null;
    // A WebSocket address points at Moonraker's /websocket, the printer's address is the part before it.
    if (rawUrl.toLowerCase().startsWith('ws') && url.path.endsWith('/websocket')) {
      url = url.replace(path: url.path.substring(0, url.path.length - '/websocket'.length));
    }

    return AddPrinterLink(
      url: url,
      name: _clean(parameters['name'], maxNameLength),
      apiKey: _clean(parameters['apikey'], maxApiKeyLength),
    );
  }

  static String? _clean(String? value, int maxLength) {
    final cleaned = value?.replaceAll(_controlChars, '').trim();
    if (cleaned == null || cleaned.isEmpty || cleaned.length > maxLength) return null;
    return cleaned;
  }
}

extension AddPrinterLinkForm on AddPrinterLink {
  /// Whether [url] needs the expert form: the simple form only holds http(s), a host and an optional port.
  bool get needsExpertForm =>
      (url.path.isNotEmpty && url.path != '/') || url.hasQuery || url.hasFragment || url.userInfo.isNotEmpty;
}
