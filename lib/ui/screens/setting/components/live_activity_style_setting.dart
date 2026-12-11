/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/live_activity_style.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

class LiveActivityStyleSetting extends StatelessWidget {
  const LiveActivityStyleSetting({
    super.key,
    required this.value,
    this.onChanged,
  });

  final LiveActivityStyle value;
  final ValueChanged<LiveActivityStyle?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelStyle: Theme.of(context).textTheme.labelLarge,
        labelText: 'pages.setting.notification.live_activity_style'.tr(),
        helperText: 'pages.setting.notification.live_activity_style_helper'
            .tr(),
        helperMaxLines: 3,
      ),
      child: DropdownButton(
        isDense: true,
        isExpanded: true,
        underline: const SizedBox.shrink(),
        value: value,
        items: [
          for (final style in LiveActivityStyle.values)
            DropdownMenuItem(
              value: style,
              child: Text(
                'pages.setting.notification.live_activity_styles.${style.name}',
              ).tr(),
            ),
        ],
        onChanged: onChanged,
      ),
    );
  }
}
