/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:collection/collection.dart';
import 'package:common/data/model/moonraker_db/settings/gcode_macro.dart';
import 'package:common/data/model/moonraker_db/settings/macro_group.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/ui/components/sheet_back_button.dart';
import 'package:common/ui/components/sheet_empty_state.dart';
import 'package:common/ui/components/sheet_keep_height.dart';
import 'package:common/ui/components/sheet_search_header.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

import '../../title_with_animated_subtitle.dart';

/// Picks macros from the other groups to add to [ManageMacroGroupMacrosBottomSheetArguments.targetMacroGroup]. A macro
/// is in one group only, so a picked macro moves. Returns the target group's macros with the picked ones at the end.
class ManageMacroGroupMacrosBottomSheet extends HookWidget {
  const ManageMacroGroupMacrosBottomSheet({super.key, required this.arguments});

  final ManageMacroGroupMacrosBottomSheetArguments arguments;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final target = arguments.targetMacroGroup;
    final query = useState('');
    final picked = useState<List<GCodeMacro>>(const []);
    final searchController = useTextEditingController();

    // Other groups with their macros by name; macros already gone from the printer can't be added.
    final groups = [
      for (final grp in arguments.allMacroGroups)
        if (grp.uuid != target.uuid)
          (
            grp,
            grp.macros
                .where((m) => m.forRemoval == null)
                .sorted((a, b) => a.beautifiedName.toLowerCase().compareTo(b.beautifiedName.toLowerCase())),
          ),
    ];
    final total = groups.fold(0, (n, g) => n + g.$2.length);
    // The list follows the search after a short pause; the field itself shows every key at once.
    final searched = (useDebounced(query.value, kSheetSearchDebounce) ?? '').trim();
    final q = searched.toLowerCase();
    final visible = [
      for (final (grp, macros) in groups)
        (
          grp,
          // The shown name or the Klipper name people know from their config (with underscores).
          macros
              .where((m) => q.isEmpty || m.beautifiedName.toLowerCase().contains(q) || m.name.toLowerCase().contains(q))
              .toList(),
        ),
    ].where((g) => g.$2.isNotEmpty).toList();
    // Macros from a group other than the default one leave a group someone set up.
    final moves = picked.value.where((m) => groups.any((g) => !g.$1.isDefaultGroup && g.$2.contains(m))).length;

    void toggle(GCodeMacro macro, bool on) {
      picked.value = on ? [...picked.value, macro] : picked.value.whereNot((m) => m == macro).toList();
    }

    return SheetContentScaffold(
      topBar: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: SheetBackButton.maybe(context),
            title: Text(
              // A new group may not have a name yet.
              target.name.trim().isEmpty
                  ? tr('pages.printer_edit.macros.add_macros')
                  : tr('bottom_sheets.manage_macros_in_grp.add_to', args: [target.name.trim()]),
              style: themeData.textTheme.titleLarge,
            ),
          ),
          if (total > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SearchBar(
                controller: searchController,
                elevation: const WidgetStatePropertyAll(0),
                leading: const Icon(Icons.search),
                hintText: tr('bottom_sheets.manage_macros_in_grp.search', args: ['$total']),
                onChanged: (v) => query.value = v,
                trailing: [
                  if (query.value.isNotEmpty)
                    IconButton(
                      tooltip: tr('general.clear'),
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        searchController.clear();
                        query.value = '';
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
      // Holds its height while searching, so the search field doesn't jump down when fewer macros match.
      body: SheetKeepHeight(
        hold: searched.isNotEmpty,
        child: total == 0
            ? SheetEmptyState(icon: Icons.done_all, title: tr('bottom_sheets.manage_macros_in_grp.none_left'))
            : visible.isEmpty
            ? SheetEmptyState(
                title: tr('bottom_sheets.manage_macros_in_grp.no_match', args: [searched]),
                body: tr('bottom_sheets.manage_macros_in_grp.no_match_hint'),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final (grp, macros) in visible) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              grp.isDefaultGroup
                                  ? grp.name
                                  : tr('bottom_sheets.manage_macros_in_grp.in_group', args: [grp.name]),
                              style: themeData.textTheme.titleSmall?.copyWith(color: themeData.colorScheme.primary),
                            ),
                          ),
                          Text('${macros.length}', style: themeData.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    for (final macro in macros)
                      CheckboxListTile(
                        controlAffinity: ListTileControlAffinity.leading,
                        value: picked.value.contains(macro),
                        // The "moves from" line comes and goes with the checkbox: animate it instead of jumping.
                        title: TitleWithAnimatedSubtitle(
                          title: Text(macro.beautifiedName),
                          subtitle: grp.isDefaultGroup || !picked.value.contains(macro)
                              ? null
                              : tr('bottom_sheets.manage_macros_in_grp.moves_from', args: [grp.name]),
                          subtitleColor: themeData.colorScheme.tertiary,
                        ),
                        onChanged: (v) => toggle(macro, v ?? false),
                      ),
                  ],
                ],
              ),
      ),
      bottomBarVisibility: const BottomBarVisibility.always(),
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Text(
                  [
                    plural('bottom_sheets.manage_macros_in_grp.selected', picked.value.length),
                    if (moves > 0) plural('bottom_sheets.manage_macros_in_grp.moving', moves),
                  ].join(' · '),
                  style: themeData.textTheme.bodySmall,
                ),
              ),
              TextButton(onPressed: () => context.pop(), child: const Text('general.cancel').tr()),
              FilledButton(
                onPressed: picked.value.isEmpty
                    ? null
                    : () => context.pop(
                        BottomSheetResult.confirmed(List<GCodeMacro>.unmodifiable([...target.macros, ...picked.value])),
                      ),
                child: Text(plural('bottom_sheets.manage_macros_in_grp.add_n', picked.value.length)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ManageMacroGroupMacrosBottomSheetArguments {
  const ManageMacroGroupMacrosBottomSheetArguments({required this.targetMacroGroup, required this.allMacroGroups});

  final MacroGroup targetMacroGroup;
  final List<MacroGroup> allMacroGroups;
}
