/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/live_activity_style.dart';
import 'package:common/service/live_activity_service_v2.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/ui/theme_service.dart';
import 'package:common/ui/animation/animated_size_and_fade.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The live activity's Lock Screen view, rendered natively by the widget's own SwiftUI views (iOS only).
/// Shows a sample print in the colors of the active theme.
class LiveActivityStylePreview extends ConsumerWidget {
  const LiveActivityStylePreview({super.key, required this.style});

  /// Must match `LiveActivityPreviewFactory.viewType` on iOS
  static const _viewType = 'mobileraker/live_activity_preview';

  final LiveActivityStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themePack =
        ref.watch(activeThemeProvider).value?.themePack ??
        ref.read(themeServiceProvider).activeTheme.themePack;
    final machineName =
        ref.watch(selectedMachineProvider).value?.name ?? 'Mobileraker';
    final dark = Theme.of(context).brightness == Brightness.dark;
    final attributes = liveActivityAttributes(
      machineUUID: 'preview',
      machineName: machineName,
      themePack: themePack,
    );

    final params = <String, Object>{
      'style': style.name,
      'dark': dark,
      'machineName': attributes.machineName,
      'colorLight': attributes.colorLight,
      'colorDark': attributes.colorDark,
      'etaLabel': attributes.etaLabel,
      'remainingLabel': attributes.remainingLabel,
      'stateLabels': attributes.stateLabels,
    };

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        // Fades to the new style instead of jumping, the styles differ in height
        child: AnimatedSizeAndFade(
          alignment: Alignment.topCenter,
          child: SizedBox(
            // The native view only reads its parameters once, a new key creates a new one
            key: ValueKey(
              Object.hash(
                style,
                dark,
                machineName,
                attributes.colorLight,
                attributes.colorDark,
              ),
            ),
            height: style == LiveActivityStyle.classic ? 124 : 146,
            child: UiKitView(
              viewType: _viewType,
              layoutDirection: Directionality.of(context),
              creationParams: params,
              creationParamsCodec: const StandardMessageCodec(),
            ),
          ),
        ),
      ),
    );
  }
}
