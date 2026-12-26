/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/perk_preview_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final base = Uri.parse(perkPreviewManifestUrl);

  test('resolves relative paths against the manifest and reads the optional fields', () {
    final previews = PerkPreview.parseManifest({
      'perks': {
        'custom_dashboard_perk': {'image': 'img/dash.webp', 'image_dark': 'img/dash_dark.webp', 'aspect_ratio': 1.5},
        'theme_perk': {'image': 'https://mobileraker.com/other/theme.webp'},
      },
    }, base);

    final dashboard = previews['custom_dashboard_perk']!;
    expect(dashboard.image, Uri.parse('https://mobileraker.com/perks/img/dash.webp'));
    expect(dashboard.imageFor(Brightness.dark), Uri.parse('https://mobileraker.com/perks/img/dash_dark.webp'));
    expect(dashboard.aspectRatio, 1.5);

    final theme = previews['theme_perk']!;
    expect(theme.imageFor(Brightness.dark), theme.image);
    expect(theme.aspectRatio, isNull);
  });

  test('skips broken entries and keeps the valid ones', () {
    final previews = PerkPreview.parseManifest({
      'perks': {
        'no_image': {'aspect_ratio': 1},
        'wrong_type': 'img/a.webp',
        'plain_http': {'image': 'http://example.com/a.webp'},
        'bad_ratio': {'image': 'img/b.webp', 'aspect_ratio': -1},
        'ok': {'image': 'img/c.webp'},
      },
    }, base);

    expect(previews.keys, unorderedEquals(['bad_ratio', 'ok']));
    expect(previews['bad_ratio']!.aspectRatio, isNull);
  });

  test('anything but a manifest gives no previews', () {
    expect(PerkPreview.parseManifest(null, base), isEmpty);
    expect(PerkPreview.parseManifest([1, 2], base), isEmpty);
    expect(PerkPreview.parseManifest({'perks': []}, base), isEmpty);
  });
}
