/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:math' as math;

import 'package:common/ui/components/nav/nav_drawer_view.dart';
import 'package:common/ui/components/nav/nav_rail_view.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/ui/components/responsive_limit.dart';
import 'package:common/util/extensions/build_context_extension.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/ui/components/app_version_text.dart';

import 'components/settings_category_avatar.dart';
import 'components/settings_tiles.dart';
import 'components/supporter_settings_tile.dart';
import 'settings_category_page.dart';
import 'settings_catalog.dart';
import 'settings_model.dart';

/// Settings hub: a search over all settings and one row per category.
class SettingPage extends StatelessWidget {
  const SettingPage({super.key});

  @override
  Widget build(BuildContext context) {
    // See _Body: rebuilds the title after a language change.
    context.locale;
    return RailScaffold(
      appBar: AppBar(title: const Text('pages.setting.title').tr()),
      body: const _Body(),
      drawer: const NavigationDrawerWidget(),
    );
  }
}

class _Body extends HookConsumerWidget {
  const _Body();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = useTextEditingController();
    final rawQuery = useValueListenable(controller).text.trim();
    // Debounced so results don't rebuild on every keystroke. Clearing the field shows the categories right away.
    final debouncedQuery = useDebounced(rawQuery, const Duration(milliseconds: 300)) ?? '';
    final query = rawQuery.isEmpty ? '' : debouncedQuery;
    // The category shown next to the list on large screens; unused in the single-pane layout.
    final selection = useValueNotifier<_Selection>((categoryId: settingsCatalog().first.id, focusEntryId: null));
    final themeData = Theme.of(context);
    final catalog = settingsCatalog();
    // .tr() doesn't make a widget depend on the language, so the rows (mostly const) kept the old texts after a
    // language change. Reading the locale rebuilds this page, and the key rebuilds the rows below it.
    final locale = context.locale;

    final list = ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SearchBar(
            controller: controller,
            hintText: 'pages.setting.search_hint'.tr(),
            elevation: const WidgetStatePropertyAll(0),
            backgroundColor: WidgetStatePropertyAll(themeData.colorScheme.surfaceContainerHigh),
            padding: const WidgetStatePropertyAll(EdgeInsetsDirectional.only(start: 16, end: 8)),
            leading: const Icon(Icons.search),
            trailing: [
              if (rawQuery.isNotEmpty)
                IconButton(
                  tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                  icon: const Icon(Icons.close),
                  onPressed: controller.clear,
                ),
            ],
          ),
        ),
        // The search bar stays outside, so its text survives a language change.
        KeyedSubtree(
          key: ValueKey(locale),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (query.isEmpty) ...[
                for (final category in catalog)
                  for (final warning in category.warnings) warning(const EdgeInsets.only(bottom: 12)),
                const SupporterSettingsTile(margin: EdgeInsets.only(bottom: 12)),
                for (final group in settingsHubGroups) _CategoryCard(categories: [for (final i in group) catalog[i]]),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Center(child: AppVersionText(prefix: tr('components.app_version_display.version'))),
                ),
              ] else
                ..._results(context, searchSettings(context, ref, catalog, query), query),
            ],
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // The app's breakpoint like the other pages (it follows the Tablet UI setting), plus enough width for two panes.
        if (!context.isLargerThanCompact || constraints.maxWidth < _listDetailMinWidth) {
          return Center(child: ResponsiveLimit(child: list));
        }

        // List-detail on large screens (tablets, unfolded foldables), like the file manager: the categories and the
        // search stay on the left, the selected category is shown on the right instead of as its own page.
        return _SettingsSelection(
          notifier: selection,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: math.min(_maxListWidth, constraints.maxWidth * 0.4), child: list),
              const VerticalDivider(width: 1),
              Expanded(
                child: ValueListenableBuilder(
                  valueListenable: selection,
                  builder: (context, selected, _) => SettingsCategoryBody(
                    // A new selection starts at the top, or at the focused entry.
                    key: ValueKey(selected),
                    categoryId: selected.categoryId,
                    focusEntryId: selected.focusEntryId,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _results(BuildContext context, List<SettingsSearchHit> hits, String query) {
    if (hits.isEmpty) return [_NoResults(query: query)];
    return [for (final hit in hits) _SearchHitCard(key: ValueKey('${hit.category.id}.${hit.entry.id}'), hit: hit)];
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.categories});

  final List<SettingsCategory> categories;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [for (final category in categories) _CategoryTile(category: category)],
      ),
    );
  }
}

class _CategoryTile extends ConsumerWidget {
  const _CategoryTile({required this.category});

  final SettingsCategory category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final issues = category.issueCount?.call(ref) ?? 0;
    final themeData = Theme.of(context);
    // Only in the list-detail layout: the category shown on the right.
    final selected = _SettingsSelection.maybeOf(context)?.value.categoryId == category.id;
    return ListTile(
      leading: SettingsCategoryAvatar(icon: category.icon, seedColor: category.seedColor),
      title: Text(category.title),
      subtitle: Text(category.subtitleKey.tr()),
      trailing: issues > 0
          ? Badge(
              // Tinted like the notice cards it points to.
              backgroundColor: noticeTintColor(context, NoticeSeverity.error),
              textColor: noticeOnTintColor(context, NoticeSeverity.error),
              // Badge is sized for counts; a word needs the next text style up and a bit more room.
              textStyle: themeData.textTheme.labelMedium,
              largeSize: 20,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              label: Text(plural('pages.setting.issues', issues)),
            )
          : null,
      selected: selected,
      selectedTileColor: themeData.colorScheme.primary.withValues(alpha: 0.12),
      onTap: () => _openCategory(context, category),
    );
  }
}

/// One search result: where the setting lives, tappable to open its page, and the setting itself, so it can be
/// changed right here.
class _SearchHitCard extends StatelessWidget {
  const _SearchHitCard({super.key, required this.hit});

  final SettingsSearchHit hit;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => _openCategory(context, hit.category, focusEntryId: hit.entry.id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      hit.breadcrumb,
                      style: themeData.textTheme.labelMedium?.copyWith(color: themeData.colorScheme.primary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: themeData.textTheme.labelMedium?.fontSize,
                    color: themeData.colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),
          SettingsTileTheme(child: Builder(builder: hit.entry.builder)),
        ],
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Column(
        spacing: 8,
        children: [
          Icon(Icons.search_off, size: 48, color: themeData.colorScheme.outline),
          Text(
            'pages.setting.search_empty'.tr(args: [query]),
            style: themeData.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          Text(
            'pages.setting.search_empty_hint'.tr(),
            style: themeData.textTheme.bodyMedium?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Min. width of the settings page for the list-detail layout.
const double _listDetailMinWidth = 720;

/// Max. width of the category list in the list-detail layout, the selected category takes the rest.
const double _maxListWidth = 400;

typedef _Selection = ({String categoryId, String? focusEntryId});

/// The category shown in the detail pane of the list-detail layout. Only present if the layout is used.
class _SettingsSelection extends InheritedNotifier<ValueNotifier<_Selection>> {
  const _SettingsSelection({required super.notifier, required super.child});

  static ValueNotifier<_Selection>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SettingsSelection>()?.notifier;
}

/// Opens [categoryId] (scrolled to [focusEntryId]): in the detail pane if there is one, otherwise as its own page.
void _openCategory(BuildContext context, SettingsCategory category, {String? focusEntryId}) {
  final selection = _SettingsSelection.maybeOf(context);
  if (selection != null) {
    selection.value = (categoryId: category.id, focusEntryId: focusEntryId);
  } else {
    context.goNamed(category.route.name, extra: focusEntryId);
  }
}
