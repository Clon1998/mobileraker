/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:cached_network_image/cached_network_image.dart';
import 'package:common/service/perk_preview_service.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// A perk's preview from the website, clipped to the theme's card shape. Takes no space if it cannot be loaded, so
/// the page looks as without one.
class PerkPreviewImage extends ConsumerWidget {
  /// The whole image, scaled down to fit [maxHeight].
  const PerkPreviewImage({super.key, required this.preview, this.maxHeight = 360}) : peek = false;

  /// The whole image at full width, or scaled down and centered if that would be taller than [maxHeight]. Its space
  /// is reserved while it loads, so nothing below moves when it appears.
  const PerkPreviewImage.peek({super.key, required this.preview, this.maxHeight = 260}) : peek = true;

  final PerkPreview preview;

  final double maxHeight;

  final bool peek;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cacheManager = ref.watch(perkPreviewCacheManagerProvider);
    final themeData = Theme.of(context);
    final ratio = preview.aspectRatio;

    if (peek) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final fullHeight = ratio == null ? maxHeight : maxWidth / ratio;
          final height = fullHeight < maxHeight ? fullHeight : maxHeight;
          final width = ratio == null || fullHeight <= maxHeight ? maxWidth : maxHeight * ratio;

          return CachedNetworkImage(
            imageUrl: preview.imageFor(themeData.brightness).toString(),
            cacheManager: cacheManager,
            fadeInDuration: const Duration(milliseconds: 200),
            imageBuilder: (_, provider) => Center(
              child: Card(
                margin: EdgeInsets.zero,
                elevation: 0,
                clipBehavior: Clip.antiAlias,
                child: Image(image: provider, width: width, height: height, fit: BoxFit.contain),
              ),
            ),
            placeholder: (_, _) => SizedBox(height: height),
            errorWidget: (_, _, _) => const SizedBox.shrink(),
          );
        },
      );
    }

    Widget image = CachedNetworkImage(
      imageUrl: preview.imageFor(themeData.brightness).toString(),
      cacheManager: cacheManager,
      fit: BoxFit.contain,
      fadeInDuration: const Duration(milliseconds: 200),
      placeholder: (_, _) =>
          ratio == null ? const SizedBox.shrink() : ColoredBox(color: themeData.colorScheme.surfaceContainerHighest),
      errorWidget: (_, _, _) => const SizedBox.shrink(),
    );
    if (ratio != null) image = AspectRatio(aspectRatio: ratio, child: image);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Center(
        heightFactor: 1,
        child: Card(margin: EdgeInsets.zero, elevation: 0, clipBehavior: Clip.antiAlias, child: image),
      ),
    );
  }
}
