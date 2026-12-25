/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:io';

import 'package:common/service/setting_service.dart';
import 'package:common/ui/bottomsheet/settings_bottom_sheet.dart';
import 'package:common/util/extensions/build_context_extension.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../routing/app_router.dart';
import '../../components/console/console_settings_button.dart';
import '../files/file_manager_page.dart';
import '../gcode_preview/gcode_preview_page.dart';
import '../overview/group_console/group_console_page.dart';
import 'components/about_settings_tiles.dart';
import 'components/ad_push_notifications_setting.dart';
import 'components/appearance_settings_tiles.dart';
import 'components/backup_tiles.dart';
import 'components/companion_missing_warning.dart';
import 'components/fcm_token_reset_tile.dart';
import 'components/general_settings_tiles.dart';
import 'components/notification_firebase_warning.dart';
import 'components/notification_permission_warning.dart';
import 'components/notification_settings_tiles.dart';
import 'components/settings_tiles.dart';
import 'settings_model.dart';

const _companionUrl = 'https://github.com/Clon1998/mobileraker_companion#companion---installation';
const _sourceUrl = 'https://github.com/Clon1998/mobileraker';

/// Every settings category with its entries, in the order of the hub. Built on each use, so labels follow the
/// current locale.
List<SettingsCategory> settingsCatalog() => [
  _general(),
  _appearance(),
  _printer(),
  _notifications(),
  _tools(),
  _data(),
  _privacy(),
  _about(),
];

/// Indices into [settingsCatalog] that the hub shows as one card each.
const settingsHubGroups = [
  [0, 1, 2],
  [3, 4],
  [5, 6, 7],
];

String Function() _kw(String id) => trKey('pages.setting.keywords.$id');

SettingsEntry _switch(
  String id,
  AppSettingKeys key,
  String titleKey, {
  String? subtitleKey,
  bool defaultValue = false,
  bool keywords = false,
  bool Function(BuildContext, WidgetRef)? isVisible,
}) {
  return SettingsEntry(
    id: id,
    title: trKey(titleKey),
    subtitle: subtitleKey == null ? null : trKey(subtitleKey),
    keywords: keywords ? _kw(id) : null,
    isVisible: isVisible,
    builder: (_) =>
        BoolSettingTile(settingKey: key, title: titleKey.tr(), subtitle: subtitleKey?.tr(), defaultValue: defaultValue),
  );
}

SettingsCategory _general() => SettingsCategory(
  id: 'general',
  route: AppRoute.settings_general,
  titleKey: 'pages.setting.categories.general.title',
  subtitleKey: 'pages.setting.categories.general.subtitle',
  icon: Icons.language,
  seedColor: Colors.blue,
  sections: [
    SettingsSection(
      titleKey: 'pages.setting.sections.region',
      entries: [
        SettingsEntry(
          id: 'language',
          title: trKey('pages.setting.general.language'),
          keywords: _kw('language'),
          builder: (_) => const LanguageSettingTile(),
        ),
        SettingsEntry(
          id: 'time_format',
          title: trKey('pages.setting.general.time_format'),
          keywords: _kw('time_format'),
          builder: (_) => const TimeFormatSettingTile(),
        ),
      ],
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.app',
      entries: [
        SettingsEntry(
          id: 'start_page',
          title: trKey('pages.setting.general.start_page'),
          keywords: _kw('start_page'),
          builder: (_) => const StartPageSettingTile(),
        ),
        _switch(
          'keep_screen_on',
          AppSettingKeys.keepScreenOn,
          'pages.setting.general.keep_screen_on',
          subtitleKey: 'pages.setting.general.keep_screen_on_hint',
          keywords: true,
        ),
      ],
    ),
  ],
);

SettingsCategory _appearance() => SettingsCategory(
  id: 'appearance',
  route: AppRoute.settings_appearance,
  titleKey: 'pages.setting.ui.appearance.title',
  subtitleKey: 'pages.setting.categories.appearance.subtitle',
  icon: Icons.palette_outlined,
  seedColor: Colors.purple,
  sections: [
    SettingsSection(
      titleKey: 'pages.setting.ui.appearance.theme_section',
      entries: [
        SettingsEntry(
          id: 'theme',
          title: trKey('pages.setting.general.system_theme'),
          keywords: _kw('theme'),
          builder: (_) => const ThemePackSettingTile(),
        ),
        SettingsEntry(
          id: 'theme_mode',
          title: trKey('pages.setting.general.system_theme_mode'),
          keywords: _kw('theme_mode'),
          builder: (_) => const ThemeModeSettingTile(),
        ),
        SettingsEntry(
          id: 'custom_themes',
          title: trKey('pages.setting.ui.appearance.custom_themes'),
          subtitle: trKey('pages.setting.ui.appearance.custom_themes_hint'),
          builder: (_) => const CustomThemesLinkTile(),
        ),
      ],
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.layout',
      entries: [
        _switch(
          'medium_ui',
          AppSettingKeys.useMediumUI,
          'pages.setting.general.medium_ui',
          subtitleKey: 'pages.setting.general.medium_ui_hint',
          keywords: true,
          isVisible: (context, _) => context.canBecomeLargerThanCompact,
        ),
        SettingsEntry(
          id: 'machine_card_style',
          title: trKey('pages.setting.ui.machine_card_style.title'),
          builder: (_) => const MachineCardStyleSettingTile(),
        ),
      ],
    ),
  ],
);

SettingsCategory _printer() => SettingsCategory(
  id: 'printer',
  route: AppRoute.settings_printer,
  titleKey: 'pages.setting.categories.printer.title',
  subtitleKey: 'pages.setting.categories.printer.subtitle',
  icon: Icons.tune,
  seedColor: Colors.teal,
  sections: [
    SettingsSection(
      titleKey: 'pages.setting.sections.safety',
      entries: [
        _switch(
          'ems_confirm',
          AppSettingKeys.confirmEmergencyStop,
          'pages.setting.general.ems_confirm',
          subtitleKey: 'pages.setting.general.ems_confirm_hint',
          defaultValue: true,
          keywords: true,
        ),
        _switch(
          'confirm_gcode',
          AppSettingKeys.confirmMacroExecution,
          'pages.setting.general.confirm_gcode',
          subtitleKey: 'pages.setting.general.confirm_gcode_hint',
        ),
      ],
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.controls',
      entries: [
        SettingsEntry(
          id: 'num_edit',
          title: trKey('pages.setting.general.num_edit'),
          subtitle: trKey('pages.setting.general.num_edit_hint'),
          keywords: _kw('num_edit'),
          builder: (_) => const NumEditModeSettingTile(),
        ),
        _switch(
          'use_offset_pos',
          AppSettingKeys.applyOffsetsToPostion,
          'pages.setting.general.use_offset_pos',
          subtitleKey: 'pages.setting.general.use_offset_pos_hint',
        ),
      ],
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.dashboard',
      entries: [
        _switch(
          'show_recent_prints',
          AppSettingKeys.showRecentPrints,
          'pages.setting.ui.show_recent_prints',
          subtitleKey: 'pages.setting.ui.show_recent_prints_hint',
          defaultValue: true,
        ),
        _switch(
          'always_baby',
          AppSettingKeys.alwaysShowBabyStepping,
          'pages.setting.general.always_baby',
          subtitleKey: 'pages.setting.general.always_baby_hint',
          keywords: true,
        ),
        SettingsEntry(
          id: 'eta_sources',
          title: trKey('pages.setting.general.eta_sources'),
          subtitle: trKey('pages.setting.general.eta_sources_hint'),
          keywords: _kw('eta_sources'),
          builder: (_) => const EtaSourcesSettingTile(),
        ),
      ],
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.popups',
      entries: [
        _switch(
          'filament_sensor_dialog',
          AppSettingKeys.filamentSensorDialog,
          'pages.setting.general.filament_sensor_dialog',
          subtitleKey: 'pages.setting.general.filament_sensor_dialog_hint',
          defaultValue: true,
          keywords: true,
        ),
        _switch(
          'macro_prompt_dialog',
          AppSettingKeys.macroPromptDialog,
          'pages.setting.general.macro_prompt_dialog',
          subtitleKey: 'pages.setting.general.macro_prompt_dialog_hint',
          defaultValue: true,
        ),
        _switch(
          'lcFullCam',
          AppSettingKeys.fullscreenCamOrientation,
          'pages.setting.general.lcFullCam',
          subtitleKey: 'pages.setting.general.lcFullCam_hint',
          keywords: true,
        ),
      ],
    ),
  ],
);

SettingsCategory _notifications() => SettingsCategory(
  id: 'notifications',
  route: AppRoute.settings_notification,
  titleKey: 'pages.setting.categories.notifications.title',
  subtitleKey: 'pages.setting.categories.notifications.subtitle',
  icon: Icons.notifications_outlined,
  seedColor: Colors.amber,
  issueCount: (ref) => [
    notificationPermissionMissing(ref),
    notificationFirebaseMissing(ref),
    companionMissing(ref),
  ].where((missing) => missing).length,
  warnings: [
    (margin) => NotificationPermissionWarning(margin: margin),
    (margin) => NotificationFirebaseWarning(margin: margin),
    (margin) => CompanionMissingWarning(margin: margin),
  ],
  sections: [
    SettingsSection(
      titleKey: 'pages.setting.sections.this_device',
      entries: [
        _switch(
          'live_activity',
          AppSettingKeys.useLiveActivity,
          'pages.setting.notification.enable_live_activity',
          subtitleKey: 'pages.setting.notification.enable_live_activity_helper',
          defaultValue: true,
          isVisible: (_, _) => Platform.isIOS,
        ),
        SettingsEntry(
          id: 'live_activity_style',
          title: trKey('pages.setting.notification.live_activity_style'),
          isVisible: (_, _) => Platform.isIOS,
          builder: (_) => const LiveActivityStyleSettingTile(),
        ),
        _switch(
          'progressbar',
          AppSettingKeys.useProgressbarNotifications,
          'pages.setting.notification.use_progressbar_notification',
          subtitleKey: 'pages.setting.notification.use_progressbar_notification_helper',
          defaultValue: true,
          isVisible: (_, _) => Platform.isAndroid,
        ),
        SettingsEntry(
          id: 'progress_interval',
          title: trKey('pages.setting.notification.progress_label'),
          subtitle: trKey('pages.setting.notification.progress_helper'),
          builder: (_) => const ProgressIntervalSettingTile(),
        ),
        SettingsEntry(
          id: 'print_states',
          title: trKey('pages.setting.notification.state_label'),
          subtitle: trKey('pages.setting.notification.state_helper'),
          builder: (_) => const PrintStatesSettingTile(),
        ),
      ],
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.per_printer',
      noteKey: 'pages.setting.sections.per_printer_note',
      entries: [
        SettingsEntry(
          id: 'per_printer',
          title: trKey('pages.setting.sections.per_printer'),
          subtitle: trKey('pages.setting.sections.per_printer_note'),
          keywords: _kw('per_printer'),
          builder: (_) => const NotificationDeviceList(),
        ),
      ],
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.more',
      entries: [
        SettingsEntry(
          id: 'companion',
          title: trKey('pages.setting.notification.companion_setup'),
          subtitle: trKey('pages.setting.notification.companion_setup_hint'),
          keywords: _kw('companion'),
          builder: (_) => SettingsLinkTile(
            title: 'pages.setting.notification.companion_setup'.tr(),
            subtitle: 'pages.setting.notification.companion_setup_hint'.tr(),
            external: true,
            onTap: () => launchExternal(_companionUrl),
          ),
        ),
        SettingsEntry(
          id: 'marketing',
          title: trKey('pages.setting.notification.opt_out_marketing'),
          subtitle: trKey('pages.setting.notification.opt_out_marketing_helper'),
          builder: (_) => const AdPushNotificationsSetting(),
        ),
        SettingsEntry(
          id: 'reset_fcm_token',
          title: trKey('pages.setting.developer.reset_fcm_token.title'),
          subtitle: trKey('pages.setting.developer.reset_fcm_token.subtitle'),
          keywords: _kw('reset_fcm_token'),
          builder: (_) => const FcmTokenResetTile(),
        ),
      ],
    ),
  ],
);

/// Entries for the items of a tool's settings sheet, so both show the same settings.
List<SettingsEntry> _itemEntries(String prefix, List<SettingItem> items) {
  return [
    for (final (i, item) in items.indexed)
      if (_itemTexts(item) case (final title, final subtitle))
        SettingsEntry(
          id: '$prefix.$i',
          title: () => title,
          subtitle: subtitle == null ? null : () => subtitle,
          keywords: _kw(prefix),
          // Same padding and height as the other settings rows: 16 before, 24 after (the ListTile default).
          builder: (_) => SettingItemTile(
            setting: item,
            padding: const EdgeInsetsDirectional.only(start: 16, end: 24),
            compact: false,
          ),
        ),
  ];
}

(String, String?)? _itemTexts(SettingItem item) => switch (item) {
  SwitchSettingItem(:final title, :final subtitle) => (title, subtitle),
  NumSettingItem(:final title) => (title, null),
  ChoiceSettingItem(:final title, :final subtitle) => (title, subtitle),
  StringListSettingItem(:final title, :final subtitle) => (title, subtitle),
  DividerSettingItem() => null,
};

SettingsCategory _tools() => SettingsCategory(
  id: 'tools',
  route: AppRoute.settings_tools,
  titleKey: 'pages.setting.categories.tools.title',
  subtitleKey: 'pages.setting.categories.tools.subtitle',
  icon: Icons.terminal,
  seedColor: Colors.indigo,
  sections: [
    SettingsSection(
      titleKey: 'pages.setting.sections.console',
      noteKey: 'pages.setting.categories.tools.note',
      entries: _itemEntries('console', consoleSettingItems()),
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.group_console',
      entries: _itemEntries('group_console', groupConsoleSettingItems()),
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.files',
      entries: _itemEntries('files', fileManagerSettingItems()),
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.gcode_preview',
      entries: _itemEntries('gcode_preview', gCodeVisualizerSettingItems()),
    ),
  ],
);

SettingsCategory _data() => SettingsCategory(
  id: 'data',
  route: AppRoute.settings_data,
  titleKey: 'pages.setting.categories.data.title',
  subtitleKey: 'pages.setting.categories.data.subtitle',
  icon: Icons.backup_outlined,
  sections: [
    SettingsSection(
      titleKey: 'pages.setting.sections.backup',
      entries: [
        SettingsEntry(
          id: 'export',
          title: trKey('pages.setting.data.export.title'),
          subtitle: trKey('pages.setting.data.export.helper'),
          keywords: _kw('backup'),
          builder: (_) => const ExportDataTile(),
        ),
        SettingsEntry(
          id: 'import',
          title: trKey('pages.setting.data.import.title'),
          subtitle: trKey('pages.setting.data.import.helper'),
          keywords: _kw('backup'),
          builder: (_) => const ImportDataTile(),
        ),
      ],
    ),
  ],
);

SettingsCategory _privacy() => SettingsCategory(
  id: 'privacy',
  route: AppRoute.settings_privacy,
  titleKey: 'pages.setting.categories.privacy.title',
  subtitleKey: 'pages.setting.categories.privacy.subtitle',
  icon: Icons.shield_outlined,
  sections: [
    SettingsSection(
      titleKey: 'pages.setting.sections.privacy',
      entries: [
        SettingsEntry(
          id: 'crashlytics',
          title: trKey('pages.setting.developer.crashlytics'),
          keywords: _kw('crashlytics'),
          builder: (_) => const CrashReportsSettingTile(),
        ),
        SettingsEntry(
          id: 'consent',
          title: trKey('pages.setting.ump_dialog'),
          subtitle: trKey('pages.setting.consent_hint'),
          keywords: _kw('consent'),
          isVisible: isConsentFormAvailable,
          builder: (_) => const ConsentFormSettingTile(),
        ),
      ],
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.diagnostics',
      entries: [
        SettingsEntry(
          id: 'debug_logs',
          title: trKey('pages.setting.developer.debug_logs'),
          subtitle: trKey('pages.setting.developer.debug_logs_hint'),
          keywords: _kw('debug_logs'),
          builder: (context) => SettingsLinkTile(
            title: 'pages.setting.developer.debug_logs'.tr(),
            subtitle: 'pages.setting.developer.debug_logs_hint'.tr(),
            onTap: () => context.pushNamed(AppRoute.talker_logscreen.name),
          ),
        ),
      ],
    ),
  ],
);

SettingsCategory _about() => SettingsCategory(
  id: 'about',
  route: AppRoute.settings_about,
  titleKey: 'pages.setting.categories.about.title',
  subtitleKey: 'pages.setting.categories.about.subtitle',
  icon: Icons.info_outline,
  sections: [
    SettingsSection(
      titleKey: 'pages.setting.categories.about.title',
      entries: [
        SettingsEntry(
          id: 'version',
          title: trKey('components.app_version_display.version'),
          builder: (_) => const VersionSettingTile(),
        ),
        SettingsEntry(
          id: 'source',
          title: trKey('pages.setting.about.source'),
          keywords: _kw('source'),
          builder: (_) => SettingsLinkTile(
            title: 'pages.setting.about.source'.tr(),
            external: true,
            onTap: () => launchExternal(_sourceUrl),
          ),
        ),
      ],
    ),
    SettingsSection(
      titleKey: 'pages.setting.sections.legal',
      entries: [
        SettingsEntry(id: 'eula', title: () => 'EULA', builder: (_) => const EulaSettingTile()),
        SettingsEntry(
          id: 'imprint',
          title: trKey('pages.setting.imprint'),
          builder: (context) => SettingsLinkTile(
            title: 'pages.setting.imprint'.tr(),
            onTap: () => context.pushNamed(AppRoute.imprint.name),
          ),
        ),
        SettingsEntry(
          id: 'consent',
          title: trKey('pages.setting.ump_dialog'),
          subtitle: trKey('pages.setting.consent_hint'),
          keywords: _kw('consent'),
          isVisible: isConsentFormAvailable,
          builder: (_) => const ConsentFormSettingTile(),
        ),
        SettingsEntry(
          id: 'licenses',
          title: trKey('pages.setting.about.licenses'),
          keywords: _kw('licenses'),
          builder: (_) => const LicensesSettingTile(),
        ),
      ],
    ),
  ],
);
