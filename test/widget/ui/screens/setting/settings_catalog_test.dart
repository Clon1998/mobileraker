/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/routing/app_router.dart';
import 'package:mobileraker/ui/screens/setting/settings_catalog.dart';
import 'package:mobileraker/ui/screens/setting/settings_model.dart';
import 'package:test_support/test_support.dart';

/// A text that easy_localization handed back untranslated: the key itself, e.g. `pages.setting.keywords.theme`.
final _rawKey = RegExp(r'^[a-z0-9_]+(\.[a-zA-Z0-9_]+)+$');

/// The keys below [path] (dot separated) of a translation file, flattened to `a.b.c`.
Set<String> _keysBelow(Map<String, dynamic> translations, String path) {
  Object? node = translations;
  for (final part in path.split('.')) {
    node = (node as Map<String, dynamic>)[part];
  }
  final keys = <String>{};
  void walk(Object? value, String prefix) {
    if (value is Map<String, dynamic>) {
      for (final e in value.entries) {
        walk(e.value, prefix.isEmpty ? e.key : '$prefix.${e.key}');
      }
    } else {
      keys.add(prefix);
    }
  }

  walk(node, '');
  return keys;
}

void main() {
  setUpWidgetTests();

  /// Pumps an empty page, so the translations are loaded, and hands out its context and ref for [searchSettings].
  Future<(BuildContext, WidgetRef)> pumpContext(WidgetTester tester) async {
    late BuildContext context;
    late WidgetRef ref;
    await tester.pumpApp(
      Consumer(
        builder: (c, r, _) {
          context = c;
          ref = r;
          return const SizedBox();
        },
      ),
      overrides: [...uiServiceOverrides(), ...remoteConfigOverrides()],
    );
    await tester.pumpAndSettle();
    return (context, ref);
  }

  group('catalog', () {
    testWidgets('category ids and routes are unique', (tester) async {
      await pumpContext(tester);
      final catalog = settingsCatalog();

      expect(catalog.map((c) => c.id).toSet(), hasLength(catalog.length));
      expect(catalog.map((c) => c.route).toSet(), hasLength(catalog.length));
    });

    testWidgets('entry ids are unique within their category, as a search result opens its row by id', (tester) async {
      await pumpContext(tester);

      for (final category in settingsCatalog()) {
        final ids = [for (final s in category.sections) ...s.entries.map((e) => e.id)];
        final dupes = ids.where((id) => ids.where((other) => other == id).length > 1).toSet();
        expect(dupes, isEmpty, reason: category.id);
      }
    });

    testWidgets('the hub shows every category exactly once', (tester) async {
      await pumpContext(tester);
      final count = settingsCatalog().length;

      final shown = [for (final group in settingsHubGroups) ...group];
      expect(shown.toSet(), hasLength(shown.length));
      expect(shown.toSet(), {for (var i = 0; i < count; i++) i});
    });

    testWidgets('every row has a title, so search can find it', (tester) async {
      await pumpContext(tester);

      for (final category in settingsCatalog()) {
        for (final section in category.sections) {
          for (final entry in section.entries) {
            expect(entry.title?.call(), isNotNull, reason: '${category.id}.${entry.id}');
          }
        }
      }
    });

    testWidgets('no title, subtitle, search word, section or category is an untranslated key', (tester) async {
      await pumpContext(tester);

      for (final category in settingsCatalog()) {
        final texts = <String, String?>{
          '${category.id} title': category.title,
          '${category.id} subtitle': category.subtitleKey.tr(),
          for (final (i, section) in category.sections.indexed) ...{
            '${category.id} section $i': section.titleKey?.tr(),
            '${category.id} note $i': section.noteKey?.tr(),
            for (final entry in section.entries) ...{
              '${category.id}.${entry.id} title': entry.title?.call(),
              '${category.id}.${entry.id} subtitle': entry.subtitle?.call(),
              '${category.id}.${entry.id} keywords': entry.keywords?.call(),
            },
          },
        };
        for (final MapEntry(:key, :value) in texts.entries) {
          if (value != null) expect(value, isNot(matches(_rawKey)), reason: key);
        }
      }
    });
  });

  group('translations', () {
    // en.yaml and de.yaml are kept in sync by hand; the other languages come from Crowdin. A key missing in German
    // falls back to English, so the widget tests can't see it.
    Set<String> keys(String locale, String path) => _keysBelow(TestTranslationsLoader.loadSync(Locale(locale))!, path);

    for (final path in ['pages.setting', 'pages.printer_edit']) {
      test('$path has the same keys in en.yaml and de.yaml', () {
        final en = keys('en', path);
        final de = keys('de', path);

        expect(en.difference(de), isEmpty, reason: 'missing in de.yaml');
        expect(de.difference(en), isEmpty, reason: 'missing in en.yaml');
      });
    }
  });

  group('searchSettings', () {
    SettingsEntry entry(String id, {String? title, String? subtitle, String? keywords, bool visible = true}) =>
        SettingsEntry(
          id: id,
          title: title == null ? null : () => title,
          subtitle: subtitle == null ? null : () => subtitle,
          keywords: keywords == null ? null : () => keywords,
          isVisible: (_, _) => visible,
          builder: (_) => const SizedBox(),
        );

    // Plain words instead of keys: tr() hands them back as they are.
    final catalog = [
      SettingsCategory(
        id: 'one',
        route: AppRoute.settings_general,
        titleKey: 'Alpha',
        subtitleKey: 'Alpha',
        icon: Icons.abc,
        sections: [
          SettingsSection(
            titleKey: 'Basics',
            entries: [
              entry('keywords', title: 'Screen', keywords: 'sleep display'),
              entry('subtitle', title: 'Brightness', subtitle: 'How bright the display is'),
              entry('title', title: 'Display Mode'),
              entry('hidden', title: 'Display Secret', visible: false),
              entry('untitled', keywords: 'display'),
            ],
          ),
          SettingsSection(entries: [entry('no_section', title: 'Loose')]),
        ],
      ),
      SettingsCategory(
        id: 'two',
        route: AppRoute.settings_about,
        titleKey: 'Bravo',
        subtitleKey: 'Bravo',
        icon: Icons.abc,
        sections: [
          SettingsSection(
            titleKey: 'Bravo',
            entries: [entry('same_name', title: 'Version')],
          ),
        ],
      ),
    ];

    Future<List<String>> search(WidgetTester tester, String query) async {
      final (context, ref) = await pumpContext(tester);
      return [for (final hit in searchSettings(context, ref, catalog, query)) hit.entry.id];
    }

    testWidgets('a blank query finds nothing', (tester) async {
      expect(await search(tester, '   '), isEmpty);
    });

    testWidgets('title matches come first, the others keep their order', (tester) async {
      expect(await search(tester, 'display'), ['title', 'keywords', 'subtitle']);
    });

    testWidgets('every word has to match, in any order, case and field', (tester) async {
      expect(await search(tester, 'DISPLAY bright'), ['subtitle']);
      expect(await search(tester, 'display nothing'), isEmpty);
    });

    testWidgets('the section and the category names are searched too', (tester) async {
      expect(await search(tester, 'basics'), ['keywords', 'subtitle', 'title']);
      expect(await search(tester, 'alpha loose'), ['no_section']);
    });

    testWidgets('hidden rows and rows without a title are left out', (tester) async {
      final ids = await search(tester, 'display');

      expect(ids, isNot(contains('hidden')));
      expect(ids, isNot(contains('untitled')));
    });

    testWidgets('the breadcrumb leaves out a missing section and one named like its category', (tester) async {
      final (context, ref) = await pumpContext(tester);
      String crumb(String query) => searchSettings(context, ref, catalog, query).single.breadcrumb;

      expect(crumb('brightness'), 'Alpha › Basics');
      expect(crumb('loose'), 'Alpha');
      expect(crumb('version'), 'Bravo');
    });
  });
}
