/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/service/deep_link/deep_link_service.dart';

/// Starts the [DeepLinkService] once the router is on screen, so the link that started the app can navigate.
class DeepLinkInitializer extends HookConsumerWidget {
  const DeepLinkInitializer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) ref.read(deepLinkServiceProvider).initialize();
      });
      return null;
    }, const []);
    return child;
  }
}
