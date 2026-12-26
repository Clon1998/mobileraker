/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/util/extensions/go_router_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  late GlobalKey<NavigatorState> rootKey;

  GoRouter buildRouter() {
    rootKey = GlobalKey<NavigatorState>();
    return GoRouter(
      navigatorKey: rootKey,
      routes: [
        ShellRoute(
          builder: (context, state, child) => Scaffold(body: child),
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Text('dashboard'),
              routes: [
                GoRoute(path: 'detail', parentNavigatorKey: rootKey, builder: (_, _) => const Text('root detail')),
              ],
            ),
            GoRoute(path: '/paywall', name: paywallRouteName, builder: (_, s) => Text('shell paywall ${s.uri}')),
          ],
        ),
        GoRoute(path: '/supporter', name: paywallDetourRouteName, builder: (_, s) => Text('root paywall ${s.uri}')),
        GoRoute(path: '/edit', builder: (_, _) => const Text('edit')),
      ],
    );
  }

  Future<GoRouter> pump(WidgetTester tester) async {
    final router = buildRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    return router;
  }

  testWidgets('a page in the shell opens the paywall in the shell', (tester) async {
    final router = await pump(tester);

    router.pushPaywall(perk: SupporterPerk.values.first);
    await tester.pumpAndSettle();

    expect(find.textContaining('shell paywall'), findsOneWidget);
    expect(find.textContaining('feature=${SupporterPerk.values.first.id}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a page outside the shell opens the paywall on the root navigator', (tester) async {
    final router = await pump(tester);
    router.push('/edit');
    await tester.pumpAndSettle();

    router.pushPaywall();
    await tester.pumpAndSettle();

    expect(find.textContaining('root paywall'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a root navigator page of a shell route opens the paywall above it', (tester) async {
    final router = await pump(tester);
    router.push('/detail');
    await tester.pumpAndSettle();

    router.pushPaywall();
    await tester.pumpAndSettle();

    expect(find.textContaining('root paywall'), findsOneWidget);
    expect(find.text('root detail'), findsNothing);
  });

  testWidgets('pushOrGo pushes a shell page from a page in the shell', (tester) async {
    final router = await pump(tester);
    router.push('/paywall');
    await tester.pumpAndSettle();

    router.pushOrGo('/');
    await tester.pumpAndSettle();

    expect(find.text('dashboard'), findsOneWidget);
    expect(router.canPop(), isTrue);
  });

  testWidgets('pushOrGo goes to a shell page from a page on the root navigator', (tester) async {
    final router = await pump(tester);
    router.pushPaywall();
    router.push('/edit');
    await tester.pumpAndSettle();

    router.pushOrGo('/paywall');
    await tester.pumpAndSettle();

    expect(find.textContaining('shell paywall'), findsOneWidget);
    expect(find.text('edit'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pushOrGo pushes a root page from a page on the root navigator', (tester) async {
    final router = await pump(tester);
    router.push('/edit');
    await tester.pumpAndSettle();

    router.pushOrGo('/supporter');
    await tester.pumpAndSettle();

    expect(find.textContaining('root paywall'), findsOneWidget);
    expect(router.canPop(), isTrue);
  });
}
