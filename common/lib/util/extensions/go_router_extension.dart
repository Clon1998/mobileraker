/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/ui/components/nav/nav_rail_view.dart';
import 'package:go_router/go_router.dart';

/// Name of the paywall route inside the shell that hosts the navigation rail (`AppRoute.supportDev`).
const paywallRouteName = 'supportDev';

/// Name of the paywall route outside the shell, on the root navigator (`AppRoute.supportDev_detour`).
const paywallDetourRouteName = 'supportDev_detour';

/// Pushing a page of the shell that hosts the navigation rail only works while the top page is in the shell too. On
/// top of a page on the root navigator (printer edit, graph, the paywall detour, ...) go_router adds a second shell with
/// the same navigator key, which fails and leaves a gray screen, or the page would open below the top page.
extension ShellSafeNavigation on GoRouter {
  /// Opens the paywall from a locked feature, starting with [perk]'s showcase. Uses the paywall copy on the root
  /// navigator where the one in the shell can't be pushed.
  Future<T?> pushPaywall<T extends Object?>({SupporterPerk? perk}) {
    return pushNamed<T>(
      _topPageIsInShell ? paywallRouteName : paywallDetourRouteName,
      // A detour: phones show a back button instead of the drawer.
      queryParameters: {...?perk?.paywallQuery, RailScaffold.backButtonParam: 'true'},
    );
  }

  /// Pushes [location], or goes there (replacing the stack) where a page of the shell can't be pushed.
  void pushOrGo(String location) {
    if (canPushLocation(location)) {
      push(location);
    } else {
      go(location);
    }
  }

  /// Whether [location] can be pushed on top of the current page.
  bool canPushLocation(String location) {
    final target = configuration.findMatch(Uri.parse(location));
    if (target.matches.isEmpty || target.matches.last is! ShellRouteMatch) return true;
    return _topPageIsInShell;
  }

  bool get _topPageIsInShell {
    final matches = routerDelegate.currentConfiguration.matches;
    if (matches.isEmpty || matches.last is! ShellRouteMatch) return false;
    // Pages of the shell's routes that set a parentNavigatorKey are shown on the root navigator, above the shell.
    return (matches.last as ShellRouteMatch).matches.every(
      (m) => m is! RouteMatch || m.route is! GoRoute || (m.route as GoRoute).parentNavigatorKey == null,
    );
  }
}
