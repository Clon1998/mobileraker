/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../routing/app_router.dart';

/// A top level group of the settings page, shown as one row on the hub and as one page.
@immutable
class SettingsCategory {
  const SettingsCategory({
    required this.id,
    required this.route,
    required this.titleKey,
    required this.subtitleKey,
    required this.icon,
    this.seedColor,
    this.issueCount,
    this.warnings = const [],
    required this.sections,
  });

  final String id;
  final AppRoute route;
  final String titleKey;
  final String subtitleKey;
  final IconData icon;

  /// Seeds the icon's colors. The shown colors come from a color scheme seeded for the current brightness, so they
  /// work in light and dark themes. Null gives a neutral icon, for the less important categories.
  final Color? seedColor;

  /// Counts the problems the category's page warns about, shown as a badge on the main page. Called during build, so
  /// it may `ref.watch` the providers it depends on.
  final int Function(WidgetRef ref)? issueCount;

  /// Warnings shown at the top of the category's page and of the main page. Each hides itself while there is nothing
  /// to warn about.
  final List<Widget Function(EdgeInsets margin)> warnings;
  final List<SettingsSection> sections;

  String get title => titleKey.tr();
}

@immutable
class SettingsSection {
  const SettingsSection({this.titleKey, this.noteKey, required this.entries});

  /// Null for a section without a header.
  final String? titleKey;
  final String? noteKey;
  final List<SettingsEntry> entries;
}

/// One row of a settings page. [title], [subtitle] and [keywords] feed the search; an entry without a title is not
/// searchable.
@immutable
class SettingsEntry {
  const SettingsEntry({
    required this.id,
    required this.builder,
    this.title,
    this.subtitle,
    this.keywords,
    this.isVisible,
  });

  final String id;
  final WidgetBuilder builder;
  final String Function()? title;
  final String Function()? subtitle;

  /// Extra words to find the entry with: synonyms and earlier labels.
  final String Function()? keywords;

  /// Called during build, so it may `ref.watch` the providers it depends on.
  final bool Function(BuildContext context, WidgetRef ref)? isVisible;

  bool visible(BuildContext context, WidgetRef ref) => isVisible?.call(context, ref) ?? true;
}

/// Lazily translated text, so the catalog follows the current locale.
String Function() trKey(String key) =>
    () => key.tr();

@immutable
class SettingsSearchHit {
  const SettingsSearchHit({required this.category, required this.section, required this.entry});

  final SettingsCategory category;
  final SettingsSection section;
  final SettingsEntry entry;

  /// Where the entry lives, e.g. "Appearance › Theme".
  String get breadcrumb {
    final sectionTitle = section.titleKey?.tr();
    if (sectionTitle == null || sectionTitle == category.title) return category.title;
    return '${category.title} › $sectionTitle';
  }
}

/// Finds the entries whose title, subtitle, keywords, section or category contain every word of [query], ignoring
/// case. Entries matching on their title come first.
List<SettingsSearchHit> searchSettings(
  BuildContext context,
  WidgetRef ref,
  List<SettingsCategory> categories,
  String query,
) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return const [];

  final titleHits = <SettingsSearchHit>[];
  final otherHits = <SettingsSearchHit>[];
  for (final category in categories) {
    for (final section in category.sections) {
      for (final entry in section.entries) {
        final title = entry.title?.call();
        if (title == null || !entry.visible(context, ref)) continue;

        final haystack = [
          title,
          entry.subtitle?.call(),
          entry.keywords?.call(),
          section.titleKey?.tr(),
          category.title,
        ].nonNulls.join(' ').toLowerCase();
        if (!words.every(haystack.contains)) continue;

        final hit = SettingsSearchHit(category: category, section: section, entry: entry);
        final lowerTitle = title.toLowerCase();
        (words.every(lowerTitle.contains) ? titleHits : otherHits).add(hit);
      }
    }
  }
  return [...titleHits, ...otherHits];
}
