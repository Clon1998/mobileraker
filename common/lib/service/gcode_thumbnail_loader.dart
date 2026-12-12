/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:collection/collection.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../data/dto/files/gcode_file.dart';
import '../network/dio_provider.dart';
import '../util/extensions/ref_extension.dart';

/// Downloads a thumbnail of [file] for native views (live activity, home widgets).
///
/// Thumbnails are sorted by size, the smallest one that is at least [minSize] px is sufficient.
/// Returns null if the file has no thumbnail. Throws if the download failed.
Future<Uint8List?> downloadGCodeThumbnail(Ref ref, String machineUUID, GCodeFile file, {int minSize = 100}) async {
  final thumbnail =
      file.thumbnails.firstWhereOrNull((e) => e.width >= minSize && e.height >= minSize) ?? file.thumbnails.lastOrNull;
  if (thumbnail == null) return null;

  final dioSubscription = ref.keepAliveExternally(dioClientProvider(machineUUID));
  try {
    final dio = dioSubscription.read();
    final baseUri = Uri.parse(dio.options.baseUrl);
    final uri = baseUri.replace(pathSegments: [
      ...baseUri.pathSegments,
      'server',
      'files',
      ...file.parentPath.split('/'),
      ...thumbnail.relativePath.split('/'),
    ]);

    final response = await dio.getUri<List<int>>(uri, options: Options(responseType: ResponseType.bytes));
    final bytes = response.data;
    return bytes == null ? null : Uint8List.fromList(bytes);
  } finally {
    dioSubscription.close();
  }
}
