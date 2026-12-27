/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:ui';

import 'package:collection/collection.dart';
import 'package:common/data/dto/machine/print_state_enum.dart';
import 'package:common/data/model/moonraker_db/settings/gcode_macro.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/data/model/moonraker_db/settings/macro_group.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../service/ui/bottom_sheet_service_impl.dart';
import '../../../../components/bottomsheet/macro_group/macro_settings_bottom_sheet.dart';
import '../../../../components/bottomsheet/macro_group/manage_macro_group_macros_bottom_sheet.dart';
import '../../../setting/components/settings_tiles.dart';
import '../../../../components/title_with_animated_subtitle.dart';
import '../components/printer_edit_delete_button.dart';
import '../components/printer_edit_fields.dart';
import '../printer_edit_section.dart';
import 'printer_settings_section_form.dart';

/// One macro group: its name and its macros, in order, with their visibility. [groupId] null adds a new group.
///
/// The form holds every group, because macros move between groups: adding a macro from another group or moving one
/// away changes two groups. Saving writes this group and those moves only, see [applyMacroGroupEdit].
class MacroGroupPage extends HookConsumerWidget {
  const MacroGroupPage({super.key, required this.machineUUID, this.groupId});

  final String machineUUID;
  final String? groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fresh = useMemoized(() => MacroGroup(name: ''));
    final id = groupId ?? fresh.uuid;
    final initialGroups = useRef<List<MacroGroup>?>(null);
    final storedName = ref.watch(
      machineSettingsProvider(
        machineUUID,
      ).select((s) => s.value?.macroGroups.firstWhereOrNull((g) => g.uuid == groupId)?.name),
    );

    return PrinterSettingsSectionForm<List<MacroGroup>?>(
      machineUUID: machineUUID,
      section: PrinterEditSection.macros,
      title: groupId == null ? tr('pages.printer_edit.macros.new_macro_grp') : storedName,
      valueOf: (s) {
        if (groupId != null && s.macroGroups.none((g) => g.uuid == groupId)) return null;
        return initialGroups.value ??= [...s.macroGroups, if (groupId == null) fresh];
      },
      apply: (latest, groups) =>
          groups == null ? latest : applyMacroGroupEdit(latest, initialGroups.value ?? groups, groups, id),
      fieldBuilder: (context, initial) => initial == null
          ? NoticeCard(
              icon: const Icon(Icons.search_off),
              title: const Text('pages.printer_edit.macros.gone').tr(),
              body: const Text('pages.printer_edit.item_gone_body').tr(),
            )
          : FormBuilderField<List<MacroGroup>?>(
              name: printerEditValueField,
              initialValue: initial,
              builder: (field) =>
                  _GroupFields(machineUUID: machineUUID, field: field, groupId: id, isNew: groupId == null),
            ),
    );
  }
}

/// [latest] with the edit of group [groupId]: [initial] is every group as the page opened, [draft] as edited.
///
/// The group itself is replaced (or added). Of the other groups only the macros that moved change: a macro now in the
/// group leaves the group it was in, and a macro moved to another group joins it at the end. Other changes made to
/// those groups meanwhile stay.
MachineSettings applyMacroGroupEdit(
  MachineSettings latest,
  List<MacroGroup> initial,
  List<MacroGroup> draft,
  String groupId,
) {
  final edited = draft.firstWhereOrNull((g) => g.uuid == groupId);
  if (edited == null) return latest;
  final inGroup = {for (final m in edited.macros) m.name};
  final before = initial.firstWhereOrNull((g) => g.uuid == groupId)?.macros ?? const <GCodeMacro>[];
  // Macros that left the group, with the group they went to.
  final movedOut = <String, List<GCodeMacro>>{};
  for (final macro in before.where((m) => !inGroup.contains(m.name))) {
    final target = draft.firstWhereOrNull((g) => g.uuid != groupId && g.macros.any((m) => m.name == macro.name));
    if (target == null) continue;
    movedOut.putIfAbsent(target.uuid, () => []).add(target.macros.firstWhere((m) => m.name == macro.name));
  }

  final groups = [
    for (final g in latest.macroGroups)
      if (g.uuid == groupId)
        edited
      else
        g.copyWith(
          macros: [
            ...g.macros.where((m) => !inGroup.contains(m.name)),
            for (final m in movedOut[g.uuid] ?? const <GCodeMacro>[])
              if (g.macros.none((existing) => existing.name == m.name)) m,
          ],
        ),
    if (latest.macroGroups.none((g) => g.uuid == groupId)) edited,
  ];
  return latest.copyWith(macroGroups: groups);
}

class _GroupFields extends HookConsumerWidget {
  const _GroupFields({required this.machineUUID, required this.field, required this.groupId, required this.isNew});

  final String machineUUID;
  final FormFieldState<List<MacroGroup>?> field;
  final String groupId;
  final bool isNew;

  List<MacroGroup> get groups => field.value ?? const [];

  MacroGroup get group => groups.firstWhere((g) => g.uuid == groupId);

  void _update(MacroGroup Function(MacroGroup) change) {
    field.didChange(List.unmodifiable([for (final g in groups) g.uuid == groupId ? change(g) : g]));
  }

  void _updateMacro(GCodeMacro macro) => _update(
    (g) => g.copyWith(macros: List.unmodifiable([for (final m in g.macros) m.uuid == macro.uuid ? macro : m])),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = field.widget.enabled && (FormBuilder.of(context)?.enabled ?? true);
    final block = watchPrinterSaveBlock(ref, machineUUID, PrinterEditSection.macros, '');
    final themeData = Theme.of(context);
    final grp = group;
    final macros = grp.macros;

    Future<void> openMacro(GCodeMacro original) async {
      final res = await ref
          .read(bottomSheetServiceProvider)
          .show(
            BottomSheetConfig(
              type: SheetType.macroSettings,
              data: MacroSettingsSheetArgs(macro: original, groups: groups, groupUuid: groupId),
            ),
          );
      if (!res.confirmed || !field.mounted) return;
      final (:macro, :groupUuid) = res.data as MacroSettingsSheetResult;
      if (groupUuid == groupId) return _updateMacro(macro);
      // Moved: out of this group, to the end of the other one.
      field.didChange(
        List.unmodifiable([
          for (final g in groups)
            if (g.uuid == groupId)
              g.copyWith(macros: List.unmodifiable(g.macros.whereNot((m) => m.uuid == macro.uuid)))
            else if (g.uuid == groupUuid)
              g.copyWith(macros: List.unmodifiable([...g.macros, macro]))
            else
              g,
        ]),
      );
    }

    Future<void> addMacros() async {
      final res = await ref
          .read(bottomSheetServiceProvider)
          .show(
            BottomSheetConfig(
              type: SheetType.manageMacroGroupMacros,
              data: ManageMacroGroupMacrosBottomSheetArguments(targetMacroGroup: grp, allMacroGroups: groups),
            ),
          );
      if (!res.confirmed || !field.mounted) return;
      final resulting = (res.data as List).cast<GCodeMacro>();
      field.didChange(
        List.unmodifiable([
          for (final g in groups)
            if (g.uuid == groupId)
              g.copyWith(macros: List.unmodifiable(resulting))
            else
              g.copyWith(macros: List.unmodifiable(g.macros.whereNot(resulting.contains))),
        ]),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (grp.isDefaultGroup)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              tr('pages.printer_edit.macros.default_note'),
              style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
            ),
          )
        else
          PrinterEditFieldGroup(
            children: [
              FormBuilderTextField(
                name: '__internal_macro_group_name',
                autofocus: isNew,
                initialValue: grp.name,
                decoration: printerEditInputDecoration(
                  label: tr('pages.printer_edit.general.displayname'),
                  hint: tr('pages.printer_edit.macros.name_hint'),
                ),
                onChanged: (v) => _update((g) => g.copyWith(name: v?.trim() ?? '')),
                validator: FormBuilderValidators.compose([
                  FormBuilderValidators.required(),
                  (String? v) => v != null && v.trim().isEmpty ? FormBuilderValidators.required<String>()('') : null,
                ]),
              ),
            ],
          ),
        SettingsGroup(
          title: tr('pages.printer_edit.macros.macros'),
          note: tr('pages.printer_edit.macros.group_note'),
          children: [
            // On top: a group can hold many macros, and the button shouldn't need scrolling past all of them.
            ListTile(
              enabled: enabled,
              leading: const Icon(Icons.library_add_outlined),
              // An empty group needs no empty state: the button itself says what to do.
              title: Text(
                tr(macros.isEmpty ? 'pages.printer_edit.macros.add_first_macro' : 'pages.printer_edit.macros.add_macros'),
              ),
              onTap: addMacros,
            ),
            ReorderableListView(
              buildDefaultDragHandles: false,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              onReorderItem: (oldIndex, newIndex) {
                final next = [...macros];
                next.insert(newIndex, next.removeAt(oldIndex));
                _update((g) => g.copyWith(macros: List.unmodifiable(next)));
              },
              proxyDecorator: (child, _, animation) => AnimatedBuilder(
                animation: animation,
                builder: (context, c) => Material(
                  elevation: lerpDouble(0, 6, Curves.easeInOut.transform(animation.value))!,
                  color: themeData.colorScheme.surfaceContainerHigh,
                  child: c,
                ),
                child: child,
              ),
              children: [
                for (final (index, macro) in macros.indexed)
                  _MacroRow(
                    key: ValueKey(macro.uuid),
                    index: index,
                    macro: macro,
                    enabled: enabled,
                    onTap: () => openMacro(macro),
                    onToggleVisible: () => _update(
                      (g) => g.copyWith(
                        macros: List.unmodifiable([
                          for (final m in g.macros) m.uuid == macro.uuid ? m.copyWith(visible: !m.visible) : m,
                        ]),
                      ),
                    ),
                    onRemove: () => _update(
                      (g) => g.copyWith(macros: List.unmodifiable(g.macros.whereNot((m) => m.uuid == macro.uuid))),
                    ),
                  ),
              ],
            ),
          ],
        ),
        if (!isNew && !grp.isDefaultGroup)
          PrinterEditDeleteButton(
            label: tr('pages.printer_edit.macros.delete_group'),
            confirmTitle: tr('pages.printer_edit.macros.delete_group_title'),
            confirmBody: tr('pages.printer_edit.macros.delete_group_body', args: [grp.name]),
            enabled: block == null,
            onDelete: () => deleteMacroGroup(ref, machineUUID, groupId),
          ),
      ],
    );
  }
}

/// Deletes group [groupId]. Its macros go to the default group, so none is lost.
Future<void> deleteMacroGroup(WidgetRef ref, String machineUUID, String groupId) async {
  final machine = ref.read(machineProvider(machineUUID)).value;
  final latest = ref.read(machineSettingsProvider(machineUUID)).value;
  if (machine == null || latest == null) return;
  final snackBarService = ref.read(snackBarServiceProvider);
  final removed = latest.macroGroups.firstWhereOrNull((g) => g.uuid == groupId);
  if (removed == null) return;
  final groups = [
    for (final g in latest.macroGroups)
      if (g.uuid != groupId)
        g.isDefaultGroup ? g.copyWith(macros: List.unmodifiable([...g.macros, ...removed.macros])) : g,
  ];
  await ref.read(machineServiceProvider).updateSettings(machine, latest.copyWith(macroGroups: groups));
  if (removed.macros.isNotEmpty && groups.any((g) => g.isDefaultGroup)) {
    snackBarService.show(
      SnackBarConfig(
        title: tr('pages.printer_edit.macros.deleted_grp', args: [removed.name]),
        message: plural('pages.printer_edit.macros.macros_to_default', removed.macros.length),
      ),
    );
  }
}

class _MacroRow extends StatelessWidget {
  const _MacroRow({
    super.key,
    required this.index,
    required this.macro,
    required this.enabled,
    required this.onTap,
    required this.onToggleVisible,
    required this.onRemove,
  });

  final int index;
  final GCodeMacro macro;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onToggleVisible;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final gone = macro.forRemoval != null;
    final allStates = macro.showForState.length == PrintState.values.length;
    final subtitle = switch (()) {
      _ when gone => tr('pages.printer_edit.macros.macro_gone'),
      _ when !macro.visible => tr('pages.printer_edit.macros.hidden'),
      _ when macro.showForState.isEmpty => tr('pages.printer_edit.macros.no_states'),
      _ when !allStates => tr(
        'pages.printer_edit.macros.only_while',
        args: [PrintState.values.where(macro.showForState.contains).map((s) => s.displayName).join(', ')],
      ),
      _ => null,
    };

    return ListTile(
      enabled: enabled,
      leading: ReorderableDragStartListener(index: index, enabled: enabled, child: const Icon(Icons.drag_handle)),
      // Hiding a macro or changing its states adds or removes a line: animate it instead of jumping.
      title: TitleWithAnimatedSubtitle(
        title: Text(
          macro.beautifiedName,
          style: gone || !macro.visible ? TextStyle(color: themeData.colorScheme.onSurfaceVariant) : null,
        ),
        subtitle: subtitle,
        subtitleColor: gone ? themeData.colorScheme.error : null,
      ),
      onTap: gone ? null : onTap,
      trailing: gone
          ? IconButton(
              tooltip: tr('general.remove'),
              icon: const Icon(Icons.delete_outline),
              onPressed: enabled ? onRemove : null,
            )
          : IconButton(
              tooltip: tr(macro.visible ? 'pages.printer_edit.macros.hide' : 'pages.printer_edit.macros.show'),
              icon: AnimatedSwitcher(
                duration: kThemeAnimationDuration,
                child: Icon(
                  key: ValueKey(macro.visible),
                  macro.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                ),
              ),
              onPressed: enabled ? onToggleVisible : null,
            ),
    );
  }
}
