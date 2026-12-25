/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/ui/components/simple_error_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:test_support/test_support.dart';

void main() {
  setUpWidgetTests();

  testWidgets('shows title, body and the optional action', (tester) async {
    await tester.pumpApp(
      SimpleErrorWidget(
        title: const Text('No connection'),
        body: const Text('Check the printer'),
        action: TextButton(onPressed: () {}, child: const Text('Retry')),
      ),
    );

    expect(find.text('No connection'), findsOneWidget);
    expect(find.text('Check the printer'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
