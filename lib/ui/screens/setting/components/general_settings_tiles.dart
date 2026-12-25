/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/eta_data_source.dart';
import 'package:common/service/setting_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'settings_tiles.dart';

const Map<String, String> _languageToCountry = {
  'af': 'ZA',
  'cs': 'CZ',
  'en': 'US',
  'de': 'DE',
  'fr': 'FR',
  'es': 'ES',
  'it': 'IT',
  'ja': 'JP',
  'zh': 'CN',
  'ru': 'RU',
  'uk': 'UA',
};

class LanguageSettingTile extends StatelessWidget {
  const LanguageSettingTile({super.key});

  static String _flag(Locale locale) {
    var countryCode = (_languageToCountry[locale.languageCode] ?? locale.languageCode).toUpperCase();
    if (locale.countryCode == 'TW') countryCode = 'TW';
    if (countryCode.length != 2) return '';
    return String.fromCharCode(countryCode.codeUnitAt(0) - 0x41 + 0x1F1E6) +
        String.fromCharCode(countryCode.codeUnitAt(1) - 0x41 + 0x1F1E6);
  }

  static String _label(Locale locale) {
    var out = 'languages.languageCode.${locale.languageCode}.nativeName'.tr();
    if (locale.countryCode != null) {
      out += ' (${'languages.countryCode.${locale.countryCode}.nativeName'.tr()})';
    }
    return '${_flag(locale)} $out'.trim();
  }

  @override
  Widget build(BuildContext context) {
    final locales = context.supportedLocales.toList()..sort((a, b) => a.languageCode.compareTo(b.languageCode));
    return SettingsPickerTile<Locale>(
      title: 'pages.setting.general.language'.tr(),
      value: context.locale,
      options: locales,
      labelBuilder: _label,
      showSearch: true,
      onChanged: (locale) => context.setLocale(locale),
    );
  }
}

class TimeFormatSettingTile extends ConsumerWidget {
  const TimeFormatSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final use12h = ref.watch(boolSettingProvider(AppSettingKeys.timeFormat));
    final now = DateTime.now();
    return SettingsPickerTile<bool>(
      title: 'pages.setting.general.time_format'.tr(),
      value: use12h,
      options: const [false, true],
      labelBuilder: (twelve) => twelve ? DateFormat('h:mm a').format(now) : DateFormat.Hm().format(now),
      onChanged: (twelve) => ref.read(settingServiceProvider).writeBool(AppSettingKeys.timeFormat, twelve),
    );
  }
}

/// Replaces the former "Set overview as startup page" switch. Stored in the same setting.
class StartPageSettingTile extends ConsumerWidget {
  const StartPageSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(boolSettingProvider(AppSettingKeys.overviewIsHomescreen));
    return SettingsPickerTile<bool>(
      title: 'pages.setting.general.start_page'.tr(),
      helper: 'pages.setting.general.start_page_hint'.tr(),
      value: overview,
      options: const [false, true],
      labelBuilder: (o) => (o ? 'pages.overview.title' : 'pages.setting.general.start_page_dashboard').tr(),
      optionSubtitleBuilder: (o) =>
          (o ? 'pages.setting.general.start_page_overview_hint' : 'pages.setting.general.start_page_dashboard_hint')
              .tr(),
      onChanged: (o) => ref.read(settingServiceProvider).writeBool(AppSettingKeys.overviewIsHomescreen, o),
    );
  }
}

/// Replaces the former switch, so each mode can explain itself in the sheet. Stored in the same setting: true means
/// keyboard.
class NumEditModeSettingTile extends ConsumerWidget {
  const NumEditModeSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keyboard = ref.watch(boolSettingProvider(AppSettingKeys.defaultNumEditMode));
    return SettingsPickerTile<bool>(
      title: 'pages.setting.general.num_edit'.tr(),
      helper: 'pages.setting.general.num_edit_hint'.tr(),
      value: keyboard,
      options: const [false, true],
      labelBuilder: (k) =>
          (k ? 'pages.setting.general.num_edit_keyboard' : 'pages.setting.general.num_edit_slider').tr(),
      optionLeadingBuilder: (k) => Icon(k ? Icons.dialpad : Icons.linear_scale),
      optionSubtitleBuilder: (k) =>
          (k ? 'pages.setting.general.num_edit_keyboard_hint' : 'pages.setting.general.num_edit_slider_hint').tr(),
      onChanged: (k) => ref.read(settingServiceProvider).writeBool(AppSettingKeys.defaultNumEditMode, k),
    );
  }
}

class EtaSourcesSettingTile extends ConsumerWidget {
  const EtaSourcesSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sources = ref
        .watch(
          listSettingProvider(
            AppSettingKeys.etaSources,
            AppSettingKeys.etaSources.defaultValue as List<ETADataSource>,
            ETADataSource.fromJson,
          ),
        )
        .cast<ETADataSource>()
        .toSet();

    return ChipsSettingTile<ETADataSource>(
      title: 'pages.setting.general.eta_sources'.tr(),
      subtitle: 'pages.setting.general.eta_sources_hint'.tr(),
      options: ETADataSource.values,
      selected: sources,
      minSelected: 1,
      labelBuilder: (e) => 'eta_data_source.${e.name}'.tr(),
      onChanged: (next) => ref.read(settingServiceProvider).writeList(AppSettingKeys.etaSources, [
        for (final e in ETADataSource.values)
          if (next.contains(e)) e,
      ], (e) => e.toJson()),
    );
  }
}
