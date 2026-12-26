/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/ui/components/nav/nav_rail_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:test_support/test_support.dart';

Widget _page(String title) => RailScaffold(
  appBar: AppBar(title: Text(title)),
  drawer: const Drawer(child: Text('drawer')),
  body: const SizedBox(),
);

void main() {
  setUpWidgetTests();

  Future<GoRouter> pump(WidgetTester tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => _page('Home')),
        GoRoute(path: '/other', builder: (_, _) => _page('Other')),
      ],
    );
    await tester.pumpRouterApp(router);
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('a pushed page keeps its drawer, e.g. the dashboard opened from the overview', (tester) async {
    final router = await pump(tester);
    router.push('/other');
    await tester.pumpAndSettle();

    expect(find.text('Other'), findsOneWidget);
    expect(find.byType(DrawerButton), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
  });

  testWidgets('a page pushed as a detour shows a back button instead', (tester) async {
    final router = await pump(tester);
    router.push('/other?${RailScaffold.backButtonParam}=true');
    await tester.pumpAndSettle();

    expect(find.byType(BackButton), findsOneWidget);
    expect(find.byType(DrawerButton), findsNothing);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('the first page keeps its drawer', (tester) async {
    await pump(tester);

    expect(find.byType(DrawerButton), findsOneWidget);
  });
}
