/*
 * Copyright (c) 2024-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/moonraker/temperature_store_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/ui/components/sheet_back_button.dart';
import 'package:common/util/misc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:gap/gap.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

class GraphSettingsSheet extends ConsumerWidget {
  const GraphSettingsSheet({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = PreferredSize(
      preferredSize: Size.fromHeight(kToolbarHeight),
      child: ListTile(
        visualDensity: VisualDensity.compact,
        leading: SheetBackButton.maybe(context),
        title: Text('bottom_sheets.temp_chart_settings.title', style: Theme.of(context).textTheme.headlineSmall).tr(),
      ),
    );

    return SheetContentScaffold(
      topBar: title,
      body: _OptionsList(machineUUID: machineUUID),
    );
  }
}

class _OptionsList extends ConsumerWidget {
  const _OptionsList({super.key, required this.machineUUID});

  final String machineUUID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stores = ref.read(temperatureStoresProvider(machineUUID)).value ?? {};

    if (stores.isEmpty) {
      return const ListTile(title: Text('No temperature stores found'));
    }

    var entries = stores.entries.toList();

    return ListView.builder(
      itemCount: stores.length,
      padding: EdgeInsets.only(left: 16, right: 16) + MediaQuery.viewPaddingOf(context),
      shrinkWrap: true,
      itemBuilder: (context, index) {
        final store = entries.elementAt(index);
        final themeData = Theme.of(context);
        final color = indexToColor(index);
        final tempSettingKey = CompositeKey.keyWithStrings(UtilityKeys.graphSettings, [
          store.key.$1.name,
          store.key.$2,
        ]);
        final targetSettingKey = CompositeKey.keyWithString(tempSettingKey, 'target');

        return HookConsumer(
          builder: (context, ref, child) {
            final settingService = ref.watch(settingServiceProvider);
            final tempActive = ref.watch(boolSettingProvider(tempSettingKey, true));
            final targetActive = ref.watch(boolSettingProvider(targetSettingKey, true));

            return Row(
              children: [
                GestureDetector(
                  onTap: () {
                    final updated = !tempActive && !targetActive;
                    settingService.writeBool(tempSettingKey, updated);
                    settingService.writeBool(targetSettingKey, updated);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.circle,
                        size: 10,
                        color: tempActive || targetActive ? color.$1 : themeData.disabledColor,
                      ),
                      Gap(8),
                      Text(
                        beautifyName(store.key.$2),
                        style: themeData.textTheme.bodyLarge?.copyWith(
                          color: tempActive || targetActive ? null : themeData.disabledColor,
                        ),
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    spacing: 8,
                    children: [
                      FilterChip(
                        avatar: AnimatedCrossFade(
                          firstChild: Icon(MaterialCommunityIcons.chart_line, color: color.$1),
                          // firstChild: Icon(Entypo.line_graph, color: color.$1),
                          secondChild: Icon(Icons.circle_outlined, color: themeData.disabledColor),
                          crossFadeState: tempActive ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                          duration: kThemeAnimationDuration,
                          firstCurve: Curves.easeInOutCirc,
                          secondCurve: Curves.easeInOutCirc,
                        ),
                        showCheckmark: false,
                        selected: tempActive,
                        label: Text('Temp'),
                        labelStyle: themeData.textTheme.bodySmall,
                        selectedColor: color.$2,
                        side: BorderSide(color: color.$1),
                        // backgroundColor: color.$2,
                        onSelected: (bool s) => settingService.writeBool(tempSettingKey, s),
                      ),
                      FilterChip(
                        avatar: AnimatedCrossFade(
                          firstChild: Icon(MaterialCommunityIcons.chart_areaspline_variant, color: color.$1),
                          secondChild: Icon(Icons.circle_outlined, color: themeData.disabledColor),
                          crossFadeState: targetActive ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                          duration: kThemeAnimationDuration,
                          firstCurve: Curves.easeInOutCirc,
                          secondCurve: Curves.easeInOutCirc,
                        ),
                        showCheckmark: false,
                        selected: targetActive,
                        label: Text('Target'),
                        labelStyle: themeData.textTheme.bodySmall,
                        selectedColor: color.$2,
                        side: BorderSide(color: color.$2),
                        // backgroundColor: color.$2,
                        onSelected: (bool s) => settingService.writeBool(targetSettingKey, s),
                      ),

                      // Chip(label: Text('PWM'), backgroundColor: Colors.lime),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
