/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:flutter/material.dart';

enum NoticeSeverity { error, warning, info }

/// A card that points out a problem or a hint, e.g. a missing permission.
///
/// Calmer than a solid error container: the card's own surface tinted with the severity's color, with the icon and
/// action in that color. Shape and text styles come from the theme, so it sits in line with the cards around it in
/// light and dark, M2 and M3 themes.
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    this.severity = NoticeSeverity.error,
    this.show = true,
    this.icon,
    required this.title,
    this.body,
    this.onTap,
    this.actionLabel,
    this.margin = EdgeInsets.zero,
  });

  final NoticeSeverity severity;

  /// Animates the card in and out, so callers can keep it in the tree.
  final bool show;
  final Widget? icon;
  final Widget title;
  final Widget? body;
  final VoidCallback? onTap;

  /// A button below the text that does the same as tapping the card. Without one, a tappable card shows a chevron.
  final Widget? actionLabel;

  /// Only applied while the card is shown.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: kThemeAnimationDuration,
      transitionBuilder: (child, anim) => SizeTransition(
        sizeFactor: anim,
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: show ? Padding(padding: margin, child: _card(context)) : const SizedBox.shrink(),
    );
  }

  Widget _card(BuildContext context) {
    final themeData = Theme.of(context);
    final colorScheme = themeData.colorScheme;
    final accent = noticeAccentColor(context, severity);
    final base =
        themeData.cardTheme.color ?? (themeData.useMaterial3 ? colorScheme.surfaceContainerLow : themeData.cardColor);
    final tappable = onTap != null;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: Color.alphaBlend(noticeTintColor(context, severity).withValues(alpha: 0.4), base),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          // The button brings its own padding, so less space below and to the end of it.
          padding: switch ((tappable, actionLabel != null)) {
            (true, true) => const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 4),
            (true, false) => const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 12),
            _ => const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                spacing: 16,
                children: [
                  if (icon != null)
                    IconTheme.merge(
                      data: IconThemeData(color: accent),
                      child: icon!,
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 2,
                      children: [
                        DefaultTextStyle.merge(
                          style: themeData.textTheme.titleSmall?.copyWith(color: colorScheme.onSurface),
                          child: title,
                        ),
                        if (body != null)
                          DefaultTextStyle.merge(
                            style: themeData.textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant),
                            child: body!,
                          ),
                      ],
                    ),
                  ),
                  if (tappable && actionLabel == null) Icon(Icons.chevron_right, color: colorScheme.onSurfaceVariant),
                ],
              ),
              if (tappable && actionLabel != null)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: onTap,
                    style: TextButton.styleFrom(foregroundColor: accent),
                    child: actionLabel!,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final _seeded = <(int, Brightness), ColorScheme>{};

/// A scheme seeded from [seed] with strong colors, cached as building one is not free.
ColorScheme _seededScheme(Color seed, Brightness brightness) => _seeded[(seed.toARGB32(), brightness)] ??=
    ColorScheme.fromSeed(seedColor: seed, brightness: brightness, dynamicSchemeVariant: DynamicSchemeVariant.vibrant);

Color _seedOf(ThemeData themeData, NoticeSeverity severity) => switch (severity) {
  NoticeSeverity.error => themeData.colorScheme.error,
  NoticeSeverity.warning => Colors.amber,
  // Fixed hues: themes have no warning color, and some use red as primary, which would make info look like an error.
  NoticeSeverity.info => Colors.blue,
};

/// The color a [NoticeCard] of [severity] uses for its icon and action: the hue of the theme's error color (amber for
/// warnings, blue for info), at a lightness that stays readable on the card. Not the theme's color
/// itself, as some themes use dark colors in dark mode (and custom themes can use anything).
Color noticeAccentColor(BuildContext context, NoticeSeverity severity) {
  final themeData = Theme.of(context);
  return _seededScheme(_seedOf(themeData, severity), themeData.brightness).primary;
}

/// The color a [NoticeCard] of [severity] tints its surface with: the container tone of the severity's color. Taken
/// from a seeded scheme, not the theme's own containers: M3 dark themes use a pale error color that tints gray, and M2
/// themes have a loud error container.
Color noticeTintColor(BuildContext context, NoticeSeverity severity) {
  final themeData = Theme.of(context);
  return _seededScheme(_seedOf(themeData, severity), themeData.brightness).primaryContainer;
}

/// Text and icon color on a full [noticeTintColor] background, e.g. a badge.
Color noticeOnTintColor(BuildContext context, NoticeSeverity severity) {
  final themeData = Theme.of(context);
  return _seededScheme(_seedOf(themeData, severity), themeData.brightness).onPrimaryContainer;
}
