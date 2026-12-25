/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';

import 'package:common/ui/components/nav/nav_rail_view.dart';
import 'package:common/ui/components/responsive_limit.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'components/settings_tiles.dart';
import 'settings_catalog.dart';
import 'settings_model.dart';

/// One settings category. [focusEntryId], e.g. from a search result, scrolls to that entry and highlights it.
class SettingsCategoryPage extends StatelessWidget {
  const SettingsCategoryPage({super.key, required this.categoryId, this.focusEntryId});

  final String categoryId;
  final String? focusEntryId;

  @override
  Widget build(BuildContext context) {
    // Reading the locale rebuilds the title after a language change, see SettingsCategoryBody.
    context.locale;
    final category = settingsCatalog().firstWhere((c) => c.id == categoryId);
    return RailScaffold(
      appBar: AppBar(leading: RailScaffold.impliedLeadingOf(context), title: Text(category.title)),
      body: SafeArea(
        child: SettingsCategoryBody(categoryId: categoryId, focusEntryId: focusEntryId),
      ),
    );
  }
}

/// The sections of one category, without a page around them: the category page shows it, and on large screens the
/// settings page shows it next to the categories.
class SettingsCategoryBody extends HookConsumerWidget {
  const SettingsCategoryBody({super.key, required this.categoryId, this.focusEntryId});

  final String categoryId;
  final String? focusEntryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final focusKey = useMemoized(GlobalKey.new);
    useEffect(() {
      if (focusEntryId == null) return null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = focusKey.currentContext;
        if (target == null || !target.mounted) return;
        Scrollable.ensureVisible(target, alignment: 0.3, duration: kThemeAnimationDuration);
      });
      return null;
    }, [focusEntryId]);

    final category = settingsCatalog().firstWhere((c) => c.id == categoryId);
    // .tr() doesn't make a widget depend on the language, so the rows (mostly const) kept the old texts after a
    // language change. Reading the locale rebuilds this body, and the key rebuilds the rows below it.
    final locale = context.locale;

    Widget entry(SettingsEntry e) {
      final child = e.builder(context);
      if (e.id != focusEntryId) return child;
      return _Highlight(key: focusKey, child: child);
    }

    // Top aligned: a short category must not be centered vertically.
    return Align(
      alignment: Alignment.topCenter,
      child: ResponsiveLimit(
        // Not a lazy list: the focused entry must be built to scroll to it, and a category is short.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
          child: Column(
            key: ValueKey(locale),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final warning in category.warnings) warning(const EdgeInsets.only(top: 8)),
              for (final section in category.sections)
                if (section.entries.where((e) => e.visible(context, ref)).toList() case final entries
                    when entries.isNotEmpty)
                  SettingsGroup(
                    title: section.titleKey?.tr(),
                    note: section.noteKey?.tr(),
                    children: [for (final e in entries) entry(e)],
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Briefly tints its child to show where a search result led.
class _Highlight extends HookWidget {
  const _Highlight({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final on = useState(true);
    useEffect(() {
      final timer = Timer(const Duration(milliseconds: 1500), () => on.value = false);
      return timer.cancel;
    }, const []);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 600),
      color: on.value ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.12) : Colors.transparent,
      // The row paints its ripple on the nearest Material; without this one the tint would hide it.
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}
