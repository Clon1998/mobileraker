/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import 'sheet_back_button.dart';

/// How long a sheet's search waits after the last key before it filters. Short enough to feel instant, long enough
/// that the list doesn't jump on every key of a word that isn't finished yet.
const kSheetSearchDebounce = Duration(milliseconds: 150);

/// Header of the list sheets (macros, spools, services, …): compact title tile with an optional subtitle (e.g. a count),
/// an optional outlined search field, an optional row of filter chips and a divider. Same structure as
/// [SelectionBottomSheet]'s header.
class SheetSearchHeader extends StatelessWidget {
  const SheetSearchHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.trailing,
    this.search,
    this.searchAction,
    this.chips = const [],
  });

  final String title;
  final String? subtitle;

  /// Replaces the back button a sheet pushed on top of another one gets, see [automaticallyImplyLeading].
  final Widget? leading;

  /// Without a [leading], show a [SheetBackButton] while the sheet is stacked on another one.
  final bool automaticallyImplyLeading;

  /// E.g. actions on the whole list.
  final Widget? trailing;

  /// The search field is only shown with a controller.
  final TextEditingController? search;

  /// Shown at the end of the search field while it is empty, replaced by the clear button once there is text.
  /// Without it the clear button is always shown.
  final Widget? searchAction;

  /// Filter chips, shown in a horizontally scrolling row below the search field if not empty.
  final List<Widget> chips;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final search = this.search;
    final leading = this.leading ?? (automaticallyImplyLeading ? SheetBackButton.maybe(context) : null);

    return Material(
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            visualDensity: VisualDensity.compact,
            // Icon buttons bring 12dp of padding: trim the tile's 16dp so their icons line up at 16dp like the titles
            // of the other sheets (and like an AppBar's back button)
            contentPadding: EdgeInsetsDirectional.only(start: leading == null ? 16 : 4, end: trailing == null ? 16 : 4),
            horizontalTitleGap: leading == null ? null : 8,
            leading: leading,
            trailing: trailing,
            titleAlignment: ListTileTitleAlignment.center,
            title: Text(title, style: themeData.textTheme.headlineSmall),
            subtitle: subtitle == null ? null : Text(subtitle!, style: themeData.textTheme.bodySmall),
          ),
          if (search != null) _searchField(context, search),
          if (chips.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                children: [
                  for (final chip in chips) Padding(padding: const EdgeInsets.only(right: 8), child: chip),
                ],
              ),
            ),
          // Like SelectionBottomSheet: the divider follows the title right away, only a search field or chips get a gap
          if (search != null || chips.isNotEmpty) const SizedBox(height: 8),
          const Divider(height: 0),
        ],
      ),
    );
  }

  Widget _searchField(BuildContext context, TextEditingController search) {
    final clear = IconButton(
      tooltip: tr('pages.files.search.clear_search'),
      icon: const Icon(Icons.clear),
      onPressed: search.clear,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0),
      child: TextField(
        controller: search,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: '${MaterialLocalizations.of(context).searchFieldLabel}…',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: searchAction == null
              ? clear
              : ValueListenableBuilder(
                  valueListenable: search,
                  builder: (context, value, _) => AnimatedSwitcher(
                    duration: kThemeAnimationDuration,
                    child: value.text.isEmpty ? KeyedSubtree(key: const ValueKey('action'), child: searchAction!) : clear,
                  ),
                ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }
}
