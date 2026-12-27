/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/setting_service.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/ui/bottomsheet/selection_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Header and card of one section on a settings page.
/// Gives settings tiles 12 px above and below their text, as Material 3 asks for tiles with three lines. Flutter's
/// default (4 px in M2, 8 px in M3) put the title close to the card edge once a subtitle wraps. Shorter tiles keep
/// their minimum height, so only wrapping tiles change.
class SettingsTileTheme extends StatelessWidget {
  const SettingsTileTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ListTileTheme.merge(minVerticalPadding: 12, child: child);
}

class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, this.note, this.notice, required this.children});

  final String? title;
  final String? note;

  /// Shown between the title and the card, e.g. why the group's settings are unavailable.
  final Widget? notice;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                title!,
                style: themeData.textTheme.titleSmall?.copyWith(color: themeData.colorScheme.primary),
              ),
            ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                note!,
                style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
              ),
            ),
          if (notice != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: notice),
          if (children.isNotEmpty)
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: SettingsTileTheme(
                child: Column(mainAxisSize: MainAxisSize.min, children: children),
              ),
            ),
        ],
      ),
    );
  }
}

/// Switch for a boolean app setting.
class BoolSettingTile extends ConsumerWidget {
  const BoolSettingTile({
    super.key,
    required this.settingKey,
    required this.title,
    this.subtitle,
    this.defaultValue = false,
    this.enabled = true,
  });

  final KeyValueStoreKey settingKey;
  final String title;
  final String? subtitle;
  final bool defaultValue;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(boolSettingProvider(settingKey, defaultValue));
    return SwitchListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      value: value,
      onChanged: enabled ? (b) => ref.read(settingServiceProvider).writeBool(settingKey, b) : null,
    );
  }
}

/// Shows the current value of a setting and opens a selection sheet to change it.
class SettingsPickerTile<T> extends ConsumerWidget {
  const SettingsPickerTile({
    super.key,
    required this.title,
    required this.value,
    required this.options,
    required this.labelBuilder,
    required this.onChanged,
    this.helper,
    this.optionLeadingBuilder,
    this.optionSubtitleBuilder,
    this.optionEnabledBuilder,
    this.showSearch = false,
    this.enabled = true,
    this.onLockedTap,
  });

  final String title;
  final T value;
  final List<T> options;
  final String Function(T) labelBuilder;
  final ValueChanged<T> onChanged;

  /// Description below the title.
  final String? helper;
  final Widget Function(T)? optionLeadingBuilder;
  final String Function(T)? optionSubtitleBuilder;

  /// Options that are shown but can't be picked.
  final bool Function(T)? optionEnabledBuilder;
  final bool showSearch;
  final bool enabled;

  /// Called on tap instead of opening the sheet, e.g. to explain that the setting is a supporter feature.
  final VoidCallback? onLockedTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      enabled: enabled,
      title: Text(title),
      subtitle: helper == null ? null : Text(helper!),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          SettingsValueText(labelBuilder(value), enabled: enabled),
          if (onLockedTap != null) const Icon(Icons.lock_outline),
        ],
      ),
      onTap: onLockedTap ?? () => _pick(ref),
    );
  }

  Future<void> _pick(WidgetRef ref) async {
    final result = await ref
        .read(bottomSheetServiceProvider)
        .show(
          BottomSheetConfig(
            type: CommonSheetType.selections,
            data: SelectionBottomSheetArgs<T>(
              title: Text(title),
              showSearch: showSearch,
              options: [
                for (final option in options)
                  SelectionOption<T>(
                    value: option,
                    label: labelBuilder(option),
                    subtitle: optionSubtitleBuilder?.call(option),
                    leading: optionLeadingBuilder?.call(option),
                    enabled: optionEnabledBuilder?.call(option) ?? true,
                    selected: option == value,
                  ),
              ],
            ),
          ),
        );
    if (!result.confirmed || result.data is! T) return;
    final picked = result.data as T;
    if (picked != value) onChanged(picked);
  }
}

/// A setting that is a set of choices, shown as filter chips below its title.
class ChipsSettingTile<T> extends StatelessWidget {
  const ChipsSettingTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.options,
    required this.selected,
    required this.labelBuilder,
    required this.onChanged,
    this.minSelected = 0,
    this.enabled = true,
    this.emptyText,
  });

  final String title;
  final String? subtitle;
  final List<T> options;
  final Set<T> selected;
  final String Function(T) labelBuilder;
  final ValueChanged<Set<T>> onChanged;

  /// Chips that would take the selection below this count can't be turned off.
  final int minSelected;
  final bool enabled;

  /// Shown instead of the chips while there are no options.
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(enabled: enabled, title: Text(title), subtitle: subtitle == null ? null : Text(subtitle!)),
        if (options.isEmpty && emptyText != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Text(
              emptyText!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).disabledColor),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final option in options)
                  FilterChip(
                    label: Text(labelBuilder(option)),
                    selected: selected.contains(option),
                    onSelected: !enabled
                        ? null
                        : (on) {
                            if (!on && selected.length <= minSelected) return;
                            onChanged(on ? {...selected, option} : ({...selected}..remove(option)));
                          },
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A row that opens a page, a sheet or a link.
class SettingsLinkTile extends StatelessWidget {
  const SettingsLinkTile({
    super.key,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.trailingTextColor,
    this.external = false,
    this.enabled = true,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? trailingText;

  /// Color of [trailingText], e.g. the error color for a problem. Defaults to the secondary text color.
  final Color? trailingTextColor;

  /// Leaves the app, e.g. a web page. Shows an open-in-new icon instead of the chevron.
  final bool external;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return ListTile(
      enabled: enabled,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (trailingText != null)
            Text(
              trailingText!,
              style: themeData.textTheme.bodyMedium?.copyWith(
                color: !enabled
                    ? themeData.disabledColor
                    : trailingTextColor ?? themeData.colorScheme.onSurfaceVariant,
              ),
            ),
          Icon(external ? Icons.open_in_new : Icons.chevron_right),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// The current value of a setting, shown on the right of its row: primary color, grey while the row is disabled, and
/// cut with "…" so a long value (e.g. a webcam name) leaves the title its room.
class SettingsValueText extends StatelessWidget {
  const SettingsValueText(this.text, {super.key, this.enabled = true});

  final String text;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.35),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: themeData.textTheme.bodyMedium?.copyWith(
          color: enabled ? themeData.colorScheme.primary : themeData.disabledColor,
        ),
      ),
    );
  }
}
