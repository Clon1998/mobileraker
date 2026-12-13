/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:collection/collection.dart';
import 'package:common/data/enums/live_activity_style.dart';
import 'package:common/service/live_activity_service_v2.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/ui/theme_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The live activity's Lock Screen view, rendered natively by the widget's own SwiftUI views (iOS only).
/// Shows a sample print in the colors of the active theme.
class LiveActivityStylePreview extends ConsumerStatefulWidget {
  const LiveActivityStylePreview({super.key, required this.style});

  /// Must match `LiveActivityPreviewFactory.viewType` on iOS
  static const _viewType = 'mobileraker/live_activity_preview';

  final LiveActivityStyle style;

  @override
  ConsumerState<LiveActivityStylePreview> createState() =>
      _LiveActivityStylePreviewState();
}

class _LiveActivityStylePreviewState
    extends ConsumerState<LiveActivityStylePreview> {
  static const _equality = DeepCollectionEquality();

  /// Same as the native cross-fade between the styles
  static const _animationDuration = Duration(milliseconds: 500);

  MethodChannel? _channel;

  /// The parameters the native view shows
  Map<String, Object>? _shown;

  /// The parameters it should show
  late Map<String, Object> _params;

  @override
  Widget build(BuildContext context) {
    final themePack =
        ref.watch(activeThemeProvider).value?.themePack ??
        ref.read(themeServiceProvider).activeTheme.themePack;
    final machineName =
        ref.watch(selectedMachineProvider).value?.name ?? 'Mobileraker';
    final attributes = liveActivityAttributes(
      machineUUID: 'preview',
      machineName: machineName,
      themePack: themePack,
    );

    _params = {
      'style': widget.style.name,
      'dark': Theme.of(context).brightness == Brightness.dark,
      'machineName': attributes.machineName,
      'colorLight': attributes.colorLight,
      'colorDark': attributes.colorDark,
      'etaLabel': attributes.etaLabel,
      'remainingLabel': attributes.remainingLabel,
      'stateLabels': attributes.stateLabels,
    };
    // The native view is updated in place, recreating it flashes while the new one is created
    _sync();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: AnimatedContainer(
          duration: _animationDuration,
          curve: Curves.easeInOut,
          // The styles differ in height
          height: widget.style == LiveActivityStyle.classic ? 124 : 146,
          child: UiKitView(
            viewType: LiveActivityStylePreview._viewType,
            layoutDirection: Directionality.of(context),
            creationParams: _params,
            creationParamsCodec: const StandardMessageCodec(),
            onPlatformViewCreated: _onPlatformViewCreated,
          ),
        ),
      ),
    );
  }

  void _onPlatformViewCreated(int id) {
    _channel = MethodChannel('${LiveActivityStylePreview._viewType}_$id');
    // The view shows its creation parameters, they may have changed since
    _sync();
  }

  void _sync() {
    final channel = _channel;
    if (channel == null) {
      _shown ??= _params;
      return;
    }
    if (_equality.equals(_shown, _params)) return;
    _shown = _params;
    channel.invokeMethod('update', _params);
  }
}
