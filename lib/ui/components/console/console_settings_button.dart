/*
 * Copyright (c) 2025-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/model/console_filter.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/service/ui/bottom_sheet_service_impl.dart';
import 'package:mobileraker/ui/components/bottomsheet/settings_bottom_sheet.dart';

class ConsoleSettingsButton extends ConsumerWidget {
  const ConsoleSettingsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      icon: Icon(Icons.settings),
      onPressed: () {
        ref
            .read(bottomSheetServiceProvider)
            .show(
          BottomSheetConfig(
            type: SheetType.changeSettings,
            data: SettingsBottomSheetArgs(
              title: tr('bottom_sheets.console_settings.title'),
              settings: [
                SwitchSettingItem(
                  settingKey: AppSettingKeys.reverseConsole,
                  title: tr('bottom_sheets.console_settings.reverse.title'),
                  subtitle: tr('bottom_sheets.console_settings.reverse.subtitle'),
                ),
                SwitchSettingItem(
                  settingKey: AppSettingKeys.filterTemperatureResponse,
                  title: tr('bottom_sheets.console_settings.filter_temp_responses.title'),
                  subtitle: tr('bottom_sheets.console_settings.filter_temp_responses.subtitle'),
                ),
                SwitchSettingItem(
                  settingKey: AppSettingKeys.consoleShowTimestamp,
                  title: tr('bottom_sheets.console_settings.show_timestamps.title'),
                  subtitle: tr('bottom_sheets.console_settings.show_timestamps.subtitle'),
                ),
                const DividerSettingItem(),
                consoleFiltersSettingItem(),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Settings sheet item to edit the user's custom console filters (regex), shared by the machine and group console.
StringListSettingItem consoleFiltersSettingItem() => StringListSettingItem(
  settingKey: AppSettingKeys.consoleFilters,
  title: tr('bottom_sheets.console_settings.custom_filters.title'),
  subtitle: tr('bottom_sheets.console_settings.custom_filters.subtitle'),
  hintText: '^// pressure_advance',
  addTooltip: tr('bottom_sheets.console_settings.custom_filters.add'),
  validator: (pattern) =>
      ConsoleFilter.tryParse(pattern) == null ? tr('bottom_sheets.console_settings.custom_filters.invalid') : null,
);
