/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/payment_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/service/ui/theme_service.dart';
import 'package:common/ui/theme/theme_pack.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg_provider/flutter_svg_provider.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker_pro/custom_themes/service/custom_theme_service.dart';

import '../../../../routing/app_router.dart';
import 'settings_tiles.dart';

class ThemePackSettingTile extends ConsumerWidget {
  const ThemePackSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeService = ref.watch(themeServiceProvider);
    final packs = themeService.themePacks;
    final systemIdx = ref.watch(intSettingProvider(AppSettingKeys.themePack)).clamp(0, packs.length - 1);
    final current = packs.elementAtOrNull(systemIdx) ?? packs.firstOrNull;
    if (current == null) return const SizedBox.shrink();

    final activePack = ref.watch(activeThemeProvider.select((d) => d.value?.themePack));
    final usesSystemTheme = activePack == null || activePack == current;
    final brightness = Theme.of(context).brightness;

    return SettingsPickerTile<ThemePack>(
      title: 'pages.setting.general.system_theme'.tr(),
      value: current,
      options: packs,
      labelBuilder: (p) => p.name,
      helper: usesSystemTheme ? null : 'pages.setting.general.printer_theme_warning'.tr(),
      optionLeadingBuilder: (p) => Image(
        height: 32,
        width: 32,
        image:
            (brightness == Brightness.light ? p.brandingIcon : p.brandingIconDark) ?? Svg('assets/vector/mr_logo.svg'),
        semanticLabel: p.name,
      ),
      onChanged: (p) => usesSystemTheme ? themeService.selectThemePack(p) : themeService.updateSystemThemePack(p),
    );
  }
}

class ThemeModeSettingTile extends ConsumerWidget {
  const ThemeModeSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(activeThemeProvider.select((d) => d.value?.themeMode)) ?? ThemeMode.system;
    return SettingsPickerTile<ThemeMode>(
      title: 'pages.setting.general.system_theme_mode'.tr(),
      value: mode,
      options: ThemeMode.values,
      labelBuilder: (m) => 'theme_mode'.tr(gender: m.name),
      onChanged: (m) => ref.read(themeServiceProvider).selectThemeMode(m),
    );
  }
}

class CustomThemesLinkTile extends ConsumerWidget {
  const CustomThemesLinkTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSupporter = ref.watch(isSupporterProvider);
    final count = isSupporter ? ref.watch(customThemePacksProvider.select((v) => v.value?.length)) : null;
    return SettingsLinkTile(
      title: 'pages.setting.ui.appearance.custom_themes'.tr(),
      subtitle: 'pages.setting.ui.appearance.custom_themes_hint'.tr(),
      trailingText: count == null || count == 0 ? null : count.toString(),
      onTap: () => context.pushNamed(AppRoute.settings_appearance_customThemes.name),
    );
  }
}

class MachineCardStyleSettingTile extends ConsumerWidget {
  const MachineCardStyleSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // true is the default card, false the classic (compact) one.
    final modern = ref.watch(boolSettingProvider(AppSettingKeys.machineCardStyle));
    return SettingsPickerTile<bool>(
      title: 'pages.setting.ui.machine_card_style.title'.tr(),
      helper: 'pages.setting.ui.machine_card_style.hint'.tr(),
      value: modern,
      options: const [true, false],
      labelBuilder: (m) =>
          (m ? 'pages.setting.ui.machine_card_style.default' : 'pages.setting.ui.machine_card_style.classic').tr(),
      onChanged: (m) => ref.read(settingServiceProvider).writeBool(AppSettingKeys.machineCardStyle, m),
    );
  }
}
