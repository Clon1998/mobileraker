/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/ui/animation/animated_size_and_fade.dart';
import 'package:flutter/material.dart';

/// A [ListTile.title] whose second line can come and go smoothly.
///
/// [ListTile.subtitle] switches the tile between its one- and two-line layout in one frame, so the title and every
/// row below jump. Pass this as the title instead and leave [ListTile.subtitle] empty: the line fades in and out and
/// the row grows or shrinks with it.
class TitleWithAnimatedSubtitle extends StatelessWidget {
  const TitleWithAnimatedSubtitle({super.key, required this.title, this.subtitle, this.subtitleColor});

  final Widget title;

  /// The second line, or null for none.
  final String? subtitle;

  /// Defaults to the color [ListTile] uses for subtitles.
  final Color? subtitleColor;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final text = subtitle;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        AnimatedSizeAndFade(
          fadeDuration: kThemeAnimationDuration,
          sizeDuration: kThemeAnimationDuration,
          alignment: Alignment.topLeft,
          child: text == null
              ? const SizedBox(key: ValueKey('none'), width: double.infinity)
              : SizedBox(
                  key: ValueKey(text),
                  width: double.infinity,
                  child: Text(
                    text,
                    style: themeData.textTheme.bodyMedium?.copyWith(
                      color: subtitleColor ?? themeData.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
