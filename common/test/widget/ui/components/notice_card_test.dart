/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/ui/components/notice_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:test_support/test_support.dart';

void main() {
  setUpWidgetTests();

  testWidgets('shows title, body and the icon in the accent color', (tester) async {
    await tester.pumpApp(
      const NoticeCard(icon: Icon(Icons.error), title: Text('Klipper error'), body: Text('Check the logs')),
    );

    expect(find.text('Klipper error'), findsOneWidget);
    expect(find.text('Check the logs'), findsOneWidget);
    final context = tester.element(find.byType(NoticeCard));
    final iconColor = IconTheme.of(tester.element(find.byIcon(Icons.error))).color;
    expect(iconColor, noticeAccentColor(context, NoticeSeverity.error));
  });

  testWidgets('the icon is optional', (tester) async {
    await tester.pumpApp(const NoticeCard(title: Text('No icon')));

    expect(find.text('No icon'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('each severity gets its own tint', (tester) async {
    await tester.pumpApp(
      const Column(
        children: [
          NoticeCard(severity: NoticeSeverity.error, title: Text('e')),
          NoticeCard(severity: NoticeSeverity.warning, title: Text('w')),
          NoticeCard(severity: NoticeSeverity.info, title: Text('i')),
        ],
      ),
    );

    final colors = tester.widgetList<Card>(find.byType(Card)).map((c) => c.color).toSet();
    expect(colors, hasLength(3));
  });

  testWidgets('a tappable card without a button shows a chevron and calls onTap', (tester) async {
    var taps = 0;
    await tester.pumpApp(NoticeCard(title: const Text('Tap me'), onTap: () => taps++));

    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    await tester.tap(find.text('Tap me'));

    expect(taps, 1);
  });

  testWidgets('the action button does the same as tapping the card', (tester) async {
    var taps = 0;
    await tester.pumpApp(
      NoticeCard(title: const Text('Wrong spool'), actionLabel: const Text('Change spool'), onTap: () => taps++),
    );

    expect(find.byIcon(Icons.chevron_right), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, 'Change spool'));

    expect(taps, 1);
  });

  testWidgets('no action button and no chevron without an onTap', (tester) async {
    await tester.pumpApp(const NoticeCard(title: Text('Wrong spool'), actionLabel: Text('Change spool')));

    expect(find.text('Change spool'), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
  });

  testWidgets('animates away when show becomes false', (tester) async {
    await tester.pumpApp(const NoticeCard(title: Text('Warning')));
    expect(find.text('Warning'), findsOneWidget);

    await tester.pumpApp(const NoticeCard(show: false, title: Text('Warning')));
    await tester.pumpAndSettle();

    expect(find.text('Warning'), findsNothing);
  });
}
