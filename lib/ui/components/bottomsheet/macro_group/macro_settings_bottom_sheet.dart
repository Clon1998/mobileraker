/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/machine/print_state_enum.dart';
import 'package:common/data/model/moonraker_db/settings/gcode_macro.dart';
import 'package:common/data/model/moonraker_db/settings/macro_group.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/ui/components/sheet_back_button.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

class MacroSettingsSheetArgs {
  const MacroSettingsSheetArgs({required this.macro, required this.groups, required this.groupUuid});

  final GCodeMacro macro;

  /// Every group, for moving the macro.
  final List<MacroGroup> groups;

  /// The group the macro is in now.
  final String groupUuid;
}

/// What the sheet returns: the macro's settings and the group it belongs in.
typedef MacroSettingsSheetResult = ({GCodeMacro macro, String groupUuid});

/// One macro's settings: shown on the macro card or not, in which print states, and in which group. Nothing to type.
class MacroSettingsBottomSheet extends HookWidget {
  const MacroSettingsBottomSheet({super.key, required this.args});

  final MacroSettingsSheetArgs args;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final macro = useState(args.macro);
    final group = useState(args.groupUuid);
    final m = macro.value;

    return SheetContentScaffold(
      topBar: ListTile(
        leading: SheetBackButton.maybe(context),
        title: Text(m.beautifiedName, style: themeData.textTheme.titleLarge),
      ),
      body: ListView(
        shrinkWrap: true,
        children: [
          SwitchListTile(
            title: const Text('bottom_sheets.macro_settings.visible').tr(),
            subtitle: const Text('bottom_sheets.macro_settings.visible_hint').tr(),
            value: m.visible,
            onChanged: (v) => macro.value = macro.value.copyWith(visible: v),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              tr('bottom_sheets.macro_settings.states'),
              style: themeData.textTheme.titleSmall?.copyWith(color: themeData.colorScheme.primary),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final state in PrintState.values)
                  FilterChip(
                    label: Text(state.displayName),
                    selected: m.showForState.contains(state),
                    // Reads the latest value, so quick taps before a rebuild don't undo each other.
                    onSelected: m.visible
                        ? (on) {
                            final current = macro.value;
                            macro.value = current.copyWith(
                              showForState: on
                                  ? {...current.showForState, state}
                                  : ({...current.showForState}..remove(state)),
                            );
                          }
                        : null,
                  ),
              ],
            ),
          ),
          if (m.visible && m.showForState.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                tr('bottom_sheets.macro_settings.no_states'),
                style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.error),
              ),
            ),
          if (args.groups.length > 1) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                tr('bottom_sheets.macro_settings.group'),
                style: themeData.textTheme.titleSmall?.copyWith(color: themeData.colorScheme.primary),
              ),
            ),
            RadioGroup<String>(
              groupValue: group.value,
              onChanged: (v) => group.value = v ?? group.value,
              child: Column(
                children: [
                  for (final grp in args.groups) RadioListTile<String>(value: grp.uuid, title: Text(grp.name)),
                ],
              ),
            ),
          ],
        ],
      ),
      bottomBarVisibility: const BottomBarVisibility.always(),
      bottomBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: 8,
            children: [
              TextButton(onPressed: () => context.pop(), child: const Text('general.cancel').tr()),
              FilledButton(
                onPressed: () => context.pop(BottomSheetResult.confirmed((macro: macro.value, groupUuid: group.value))),
                child: const Text('general.apply').tr(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
