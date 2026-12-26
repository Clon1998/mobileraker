/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:common/util/logger.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'perk_preview_service.g.dart';

/// Lists the preview images of the Supporter perks. Hosted on the website, so the images are not part of the app.
const perkPreviewManifestUrl = 'https://mobileraker.com/perks/manifest.json';

/// A preview image of one Supporter perk, as listed in the manifest.
@immutable
class PerkPreview {
  const PerkPreview({required this.image, this.imageDark, this.aspectRatio});

  final Uri image;

  /// Shown instead of [image] in dark mode, if set.
  final Uri? imageDark;

  /// Width divided by height. Lets the tile reserve the space before the image is loaded.
  final double? aspectRatio;

  Uri imageFor(Brightness brightness) => brightness == Brightness.dark ? (imageDark ?? image) : image;

  Iterable<Uri> get images => [image, ?imageDark];

  /// Parses the manifest. Entries that are not valid are skipped, so one broken entry does not hide all previews.
  ///
  /// ```json
  /// {"perks": {"custom_dashboard_perk": {"image": "img/dashboard_v1.webp", "image_dark": "img/dashboard_dark_v1.webp", "aspect_ratio": 1.5}}}
  /// ```
  /// Image paths may be relative to [base].
  static Map<String, PerkPreview> parseManifest(Object? json, Uri base) {
    if (json is! Map || json['perks'] is! Map) return const {};

    final result = <String, PerkPreview>{};
    for (final MapEntry(:key, :value) in (json['perks'] as Map).entries) {
      if (key is! String || value is! Map) continue;
      final image = _uri(value['image'], base);
      if (image == null) continue;
      final ratio = value['aspect_ratio'];
      result[key] = PerkPreview(
        image: image,
        imageDark: _uri(value['image_dark'], base),
        aspectRatio: ratio is num && ratio > 0 ? ratio.toDouble() : null,
      );
    }
    return result;
  }

  static Uri? _uri(Object? value, Uri base) {
    if (value is! String || value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null) return null;
    final resolved = base.resolveUri(uri);
    return resolved.isScheme('https') ? resolved : null;
  }

  @override
  bool operator ==(Object other) =>
      other is PerkPreview && other.image == image && other.imageDark == imageDark && other.aspectRatio == aspectRatio;

  @override
  int get hashCode => Object.hash(image, imageDark, aspectRatio);
}

/// Own cache for the manifest and the images, apart from the printer file cache.
@Riverpod(keepAlive: true)
CacheManager perkPreviewCacheManager(Ref ref) {
  return CacheManager(
    Config('mobileraker-perk-previews', stalePeriod: const Duration(days: 30), maxNrOfCacheObjects: 60),
  );
}

/// The perk previews by perk id. Empty if the manifest cannot be loaded: the perks then show without images.
///
/// Once loaded, the images are downloaded in the background, so they are ready when a perk is expanded.
@riverpod
Future<Map<String, PerkPreview>> perkPreviews(Ref ref) async {
  final cacheManager = ref.watch(perkPreviewCacheManagerProvider);
  try {
    final file = await _loadManifest(cacheManager);
    final previews = PerkPreview.parseManifest(
      jsonDecode(await file.readAsString()),
      Uri.parse(perkPreviewManifestUrl),
    );

    for (final url in previews.values.expand((e) => e.images).toSet()) {
      unawaited(
        cacheManager
            .getSingleFile(url.toString())
            .then((_) {}, onError: (e) => talker.warning('[PerkPreviews] Could not download $url', e)),
      );
    }
    return previews;
  } catch (e) {
    talker.warning('[PerkPreviews] Could not load the manifest, showing the perks without images', e);
    return const {};
  }
}

/// The cached manifest while it is fresh, else a new download. Offline, an outdated copy is better than none.
Future<File> _loadManifest(CacheManager cacheManager) async {
  try {
    return await cacheManager.getSingleFile(perkPreviewManifestUrl);
  } catch (e) {
    final cached = await cacheManager.getFileFromCache(perkPreviewManifestUrl, ignoreMemCache: true);
    if (cached != null) return cached.file;
    rethrow;
  }
}
