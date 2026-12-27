/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/util/extensions/object_extension.dart';
import 'package:flutter/material.dart';

/// Round icon of a settings category. Its colors come from a color scheme seeded with [seedColor] in the current
/// brightness, so the container and icon colors fit light and dark themes. Without a seed, the icon uses the theme's
/// neutral surface colors.
class SettingsCategoryAvatar extends StatelessWidget {
  const SettingsCategoryAvatar({super.key, required this.icon, this.seedColor, this.radius});

  final IconData icon;
  final Color? seedColor;

  /// Defaults to [CircleAvatar]'s size. The icon grows with it.
  final double? radius;

  static final Map<(Color, Brightness), ColorScheme> _schemes = {};

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final seed = seedColor;
    if (seed == null) {
      return CircleAvatar(
        radius: radius,
        // A tint of the icon color, so the circle stays visible on any card color.
        backgroundColor: themeData.colorScheme.onSurfaceVariant.withValues(alpha: 0.12),
        foregroundColor: themeData.colorScheme.onSurfaceVariant,
        child: Icon(icon, size: radius?.let((r) => r * 0.9)),
      );
    }
    final scheme = _schemes.putIfAbsent((
      seed,
      themeData.brightness,
    ), () => ColorScheme.fromSeed(seedColor: seed, brightness: themeData.brightness));
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      child: Icon(icon, size: radius?.let((r) => r * 0.9)),
    );
  }
}
