/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/ui/components/notice_card.dart';
import 'package:flutter/material.dart';

/// Dev only: every [NoticeCard] style and variant, to check them in the current theme. Switch themes in the settings to
/// compare M2 and M3, light and dark.
class NoticeGallery extends StatelessWidget {
  const NoticeGallery({super.key});

  @override
  Widget build(BuildContext context) {
    void tap() {}

    return ExpansionTile(
      title: const Text('Notice cards'),
      initiallyExpanded: true,
      childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final severity in NoticeSeverity.values) ...[
          NoticeCard(
            severity: severity,
            margin: const EdgeInsets.only(bottom: 8),
            icon: Icon(_icon(severity)),
            title: Text('${severity.name}: tap to fix'),
            body: const Text('Tappable card without a button shows a chevron.'),
            onTap: tap,
          ),
          NoticeCard(
            severity: severity,
            margin: const EdgeInsets.only(bottom: 8),
            icon: Icon(_icon(severity)),
            title: Text('${severity.name}: with action'),
            body: const Text('The button does the same as tapping the card.'),
            onTap: tap,
            actionLabel: const Text('Grant permission'),
          ),
        ],
        NoticeCard(
          severity: NoticeSeverity.info,
          margin: const EdgeInsets.only(bottom: 8),
          icon: const Icon(Icons.info_outline),
          title: const Text('info: not tappable, title only'),
        ),
        const NoticeCard(
          severity: NoticeSeverity.warning,
          margin: EdgeInsets.only(bottom: 8),
          title: Text('warning: no icon'),
          body: Text('The icon is optional.'),
        ),
      ],
    );
  }

  static IconData _icon(NoticeSeverity severity) => switch (severity) {
    NoticeSeverity.error => Icons.error_outline,
    NoticeSeverity.warning => Icons.warning_amber,
    NoticeSeverity.info => Icons.info_outline,
  };
}
