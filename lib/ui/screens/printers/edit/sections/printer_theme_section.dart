/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:collection/collection.dart';
import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/service/ui/theme_service.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/ui/theme/theme_pack.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_svg_provider/flutter_svg_provider.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../printer_edit_section.dart';
import 'phone_settings_section_form.dart';

/// Form field name of the theme page.
const printerThemeField = 'themePack';

/// The theme the app uses while this printer is selected. Previewed live; Discard or leaving puts the app's theme
/// back. Supporters only.
class PrinterThemeSection extends ConsumerWidget {
  const PrinterThemeSection({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeService = ref.watch(themeServiceProvider);
    final themePacks = ref.watch(themePackProvider);
    final isSupporter = ref.watch(isSupporterProvider);
    final selectedMachine = ref.watch(selectedMachineProvider).value;

    // Captured here: it also runs while the page is being disposed, when ref can't be used anymore.
    void restoreTheme() => restoreActiveTheme(themeService, themePacks.length, selectedMachine, isSupporter);

    return PhoneSettingsSectionForm(
      machineUUID: machineUUID,
      section: PrinterEditSection.theme,
      trackedFields: const [printerThemeField],
      onDiscarded: restoreTheme,
      // The saved theme, if this is the printer in use, else the one in use.
      onSaved: (saved) => restoreActiveTheme(
        themeService,
        themePacks.length,
        selectedMachine?.uuid == saved.uuid ? saved : selectedMachine,
        isSupporter,
      ),
      notices: [
        if (!isSupporter)
          NoticeCard(
            severity: NoticeSeverity.info,
            icon: const Icon(FontAwesome5Solid.hand_holding_heart),
            title: const Text('pages.printer_edit.hub.theme_supporter_title').tr(),
            body: const Text('pages.printer_edit.hub.theme_supporter_body').tr(),
            actionLabel: const Text('pages.printer_edit.hub.become_supporter').tr(),
            onTap: () => ref
                .read(dialogServiceProvider)
                .show(
                  DialogRequest(
                    type: CommonDialogs.supporterOnlyFeature,
                    data: SupporterPerk.printerTheme,
                    body: tr('components.supporter_only_feature.printer_theme'),
                  ),
                ),
          ),
      ],
      apply: (latest, values) => latest.copyWith(printerThemePack: values[printerThemeField] as int? ?? -1),
      childrenBuilder: (context, initial) => [
        FormBuilderField<int>(
          name: printerThemeField,
          initialValue: initial.printerThemePack.clamp(-1, themePacks.length - 1),
          enabled: isSupporter,
          onChanged: (index) => previewTheme(themeService, themePacks, index),
          builder: (field) {
            final enabled = field.widget.enabled && (FormBuilder.of(context)?.enabled ?? true);
            return Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: RadioGroup<int>(
                groupValue: field.value ?? -1,
                onChanged: (v) {
                  if (enabled && v != null) field.didChange(v);
                },
                child: Column(
                  children: [
                    RadioListTile<int>(
                      value: -1,
                      enabled: enabled,
                      title: const Text('pages.printer_edit.general.app_theme').tr(),
                      subtitle: const Text('pages.printer_edit.hub.app_theme_hint').tr(),
                    ),
                    ...themePacks.mapIndexed(
                      (i, pack) => RadioListTile<int>(
                        value: i,
                        enabled: enabled,
                        title: Text(pack.name),
                        secondary: _BrandingIcon(pack: pack),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Shows [index] (-1: the app's theme) right away, without storing it.
void previewTheme(ThemeService themeService, List<ThemePack> themePacks, int? index) {
  if (index == null || index < 0 || index >= themePacks.length) {
    themeService.selectSystemThemePack();
  } else {
    themeService.selectThemePack(themePacks[index], false);
  }
}

/// Puts the theme back to what the selected printer uses, after a preview.
void restoreActiveTheme(ThemeService themeService, int packCount, Machine? selectedMachine, bool isSupporter) {
  final index = selectedMachine?.printerThemePack ?? -1;
  if (isSupporter && index >= 0 && index < packCount) {
    themeService.selectThemeIndex(index);
  } else {
    themeService.selectSystemThemePack();
  }
}

class _BrandingIcon extends StatelessWidget {
  const _BrandingIcon({required this.pack});

  final ThemePack pack;

  @override
  Widget build(BuildContext context) {
    final icon = Theme.of(context).brightness == Brightness.light ? pack.brandingIcon : pack.brandingIconDark;
    return Image(height: 32, width: 32, image: icon ?? const Svg('assets/vector/mr_logo.svg'));
  }
}
