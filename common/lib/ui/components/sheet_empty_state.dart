/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:flutter/material.dart';

/// What a sheet's list shows when there is nothing in it, e.g. when a search matches nothing: a large icon, a
/// title and an optional hint. Shared by the sheets, so an empty search looks the same everywhere.
class SheetEmptyState extends StatelessWidget {
  const SheetEmptyState({super.key, this.icon = Icons.search_off, required this.title, this.body});

  final IconData icon;
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final hint = body;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 32,
            // A tint of the icon color, so the circle stays visible on any sheet color.
            backgroundColor: themeData.colorScheme.onSurfaceVariant.withValues(alpha: 0.12),
            foregroundColor: themeData.colorScheme.onSurfaceVariant,
            child: Icon(icon, size: 30),
          ),
          const SizedBox(height: 16),
          Text(title, style: themeData.textTheme.titleMedium, textAlign: TextAlign.center),
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(
              hint,
              style: themeData.textTheme.bodyMedium?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}
