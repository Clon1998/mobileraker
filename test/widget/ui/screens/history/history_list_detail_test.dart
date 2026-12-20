/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/files/gcode_file.dart';
import 'package:common/data/dto/history/historical_print_job.dart';
import 'package:common/data/dto/machine/print_state_enum.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobileraker/routing/app_router.dart';
import 'package:mobileraker/ui/screens/history/history_page.dart';
import 'package:test_support/test_support.dart';

/// The detail pane of the history on tablets/foldables and the print details page on phones.
void main() {
  setUpWidgetTests();

  final machine = Fixtures.machine();
  late FakeJsonRpcClient rpc;
  late FakeDialogService dialogs;
  late FakeBottomSheetService sheets;
  late GoRouter router;

  /// The start of the most recent job.
  const latestStart = 1762761600.0;

  Map<String, dynamic> jobJson(
    String id,
    String filename, {
    String status = 'completed',
    double hoursAgo = 0,
    bool exists = true,
  }) => {
    'job_id': id,
    'user': '_TRUSTED_USER_',
    'filename': filename,
    'status': status,
    'start_time': latestStart - hoursAgo * 3600,
    'end_time': status == 'in_progress' ? null : latestStart - hoursAgo * 3600 + 1200,
    'print_duration': 1000.0,
    'total_duration': 1200.0,
    'filament_used': 1000.0,
    'metadata': {'size': 1, 'modified': 1.0, 'filament_type': 'PLA'},
    'auxiliary_data': [],
    'exists': exists,
  };

  /// Three different files, plus older prints of the cube on other days.
  List<Map<String, dynamic>> defaultJobs() => [
    jobJson('1', 'cube.gcode'),
    jobJson('2', 'benchy.gcode', status: 'cancelled', hoursAgo: 1),
    jobJson('3', 'gone.gcode', hoursAgo: 2, exists: false),
    jobJson('4', 'cube.gcode', status: 'error', hoursAgo: 30),
    jobJson('5', 'cube.gcode', hoursAgo: 60),
  ];

  Future<void> pumpPage(
    WidgetTester tester, {
    TestDevice device = TestDevice.tablet,
    List<Map<String, dynamic>>? jobs,
    PrintState printState = PrintState.standby,
    DialogResponse? dialogResponse,
    bool deleteFails = false,
  }) async {
    final history = [...?jobs ?? defaultJobs()];
    rpc = FakeJsonRpcClient(
      responses: {
        'server.history.list': (_) => {'jobs': history},
        'server.history.totals': (_) => {
          'job_totals': {
            'total_jobs': history.length,
            'total_time': 0.0,
            'total_print_time': 0.0,
            'total_filament_used': 0.0,
            'longest_job': 0.0,
            'longest_print': 0.0,
          },
        },
        // The job actions keep the (pro) job queue service alive.
        'server.job_queue.status': (_) => {'queued_jobs': [], 'queue_state': 'ready'},
        'server.history.delete_job': (params) {
          if (deleteFails) throw StateError('delete failed');
          history.removeWhere((j) => j['job_id'] == params!['uid']);
          return {
            'deleted_jobs': [params!['uid']],
          };
        },
      },
    );
    dialogs = FakeDialogService(response: dialogResponse);
    sheets = FakeBottomSheetService();
    router = GoRouter(
      initialLocation: '/history',
      routes: [
        GoRoute(
          path: '/history',
          name: AppRoute.history.name,
          builder: (_, _) => const HistoryPage(),
          routes: [
            GoRoute(
              path: 'job',
              name: AppRoute.history_job.name,
              builder: (context, state) => switch (state.extra) {
                [String machineUUID, HistoricalPrintJob job, List<HistoricalPrintJob> fileJobs] => HistoryJobPage(
                  machineUUID: machineUUID,
                  job: job,
                  fileJobs: fileJobs,
                ),
                _ => throw ArgumentError('bad extra ${state.extra}'),
              },
            ),
          ],
        ),
        GoRoute(
          path: '/files/:path/gcode-details',
          name: AppRoute.fileManager_exlorer_gcodeDetail.name,
          builder: (_, state) => Scaffold(body: Text('Details of ${(state.extra! as GCodeFile).name}')),
        ),
      ],
    );
    await tester.pumpRouterApp(
      router,
      device: device,
      overrides: [
        ...uiServiceOverrides(dialogs: dialogs, bottomSheets: sheets),
        ...remoteConfigOverrides(),
        ...connectedMachineOverrides(
          machine,
          client: rpc,
          klipper: Fixtures.klipper(components: ['history']),
          printer: Fixtures.printer(state: printState),
        ),
        allMachinesProvider.overrideWith(() => FakeAllMachines([machine])),
        isSupporterProvider.overrideWithValue(false),
      ],
    );
    await tester.pumpAndSettle();
  }

  /// The row of a job in the list (its display name).
  Finder listEntry(String name) => find.text(name).first;

  /// Something only the details (pane or page) show.
  final details = find.text('Total time');
  final placeholder = find.text('Select a print to see its details');

  Finder button(String label) =>
      find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

  bool enabled(WidgetTester tester, String label) => tester.widget<ButtonStyleButton>(button(label).first).enabled;

  List<String> deletedIds() => [
    for (final c in rpc.calls)
      if (c.method == 'server.history.delete_job') c.params['uid'] as String,
  ];

  group('tablet (list-detail)', () {
    testWidgets('shows a placeholder next to the list until a print is picked', (tester) async {
      await pumpPage(tester);

      expect(placeholder, findsOneWidget);
      expect(details, findsNothing);
      await tester.unmountApp();
    });

    testWidgets('a tap shows the print in the pane instead of opening a page', (tester) async {
      await pumpPage(tester);

      await tester.tap(listEntry('benchy'));
      await tester.pumpAndSettle();

      expect(find.byType(HistoryJobPage), findsNothing);
      expect(placeholder, findsNothing);
      expect(details, findsOneWidget);
      expect(find.text('benchy.gcode'), findsOneWidget);
      expect(find.text('Cancelled'), findsWidgets);
      expect(find.text('Started'), findsOneWidget);
      expect(find.text('Ended'), findsOneWidget);
      await tester.unmountApp();
    });

    testWidgets('tapping another print switches the pane', (tester) async {
      await pumpPage(tester);
      await tester.tap(listEntry('benchy'));
      await tester.pumpAndSettle();

      await tester.tap(listEntry('cube'));
      await tester.pumpAndSettle();

      expect(find.text('benchy.gcode'), findsNothing);
      expect(find.text('cube.gcode'), findsOneWidget);
      await tester.unmountApp();
    });

    testWidgets('lists the other prints of the file, picking one shows it', (tester) async {
      await pumpPage(tester);
      await tester.tap(listEntry('cube'));
      await tester.pumpAndSettle();

      expect(find.text('Prints of this file'), findsOneWidget);
      expect(find.text('2 of 3 completed'), findsOneWidget);

      final failedAttempt = find.descendant(
        of: find.ancestor(of: find.text('Prints of this file'), matching: find.byType(Card)),
        matching: find.textContaining('Failed'),
      );
      await tester.ensureVisible(failedAttempt);
      await tester.tap(failedAttempt);
      await tester.pumpAndSettle();

      // The status in the header of the pane.
      expect(find.descendant(of: find.byType(ListView), matching: find.text('Failed')), findsOneWidget);
      await tester.unmountApp();
    });

    testWidgets('a file printed once has no "prints of this file"', (tester) async {
      await pumpPage(tester);
      await tester.tap(listEntry('benchy'));
      await tester.pumpAndSettle();

      expect(find.text('Prints of this file'), findsNothing);
      await tester.unmountApp();
    });

    testWidgets('a long press still opens the action sheet', (tester) async {
      await pumpPage(tester);

      await tester.longPress(listEntry('benchy'));
      await tester.pumpAndSettle();

      expect(sheets.shown.single.type, CommonSheetType.actions);
      expect(details, findsNothing, reason: 'the pane is not changed');
      await tester.unmountApp();
    });

    testWidgets('print again is offered while the printer is idle', (tester) async {
      await pumpPage(tester);
      await tester.tap(listEntry('cube'));
      await tester.pumpAndSettle();

      expect(enabled(tester, 'Print again'), isTrue);
      expect(enabled(tester, 'Show file details'), isTrue);
      expect(enabled(tester, 'Remove from history'), isTrue);
      await tester.unmountApp();
    });

    testWidgets('print again is disabled while printing', (tester) async {
      await pumpPage(tester, printState: PrintState.printing);
      await tester.tap(listEntry('cube'));
      await tester.pumpAndSettle();

      expect(enabled(tester, 'Print again'), isFalse);
      expect(enabled(tester, 'Show file details'), isTrue);
      await tester.unmountApp();
    });

    testWidgets('a deleted file can not be printed or opened', (tester) async {
      await pumpPage(tester);
      await tester.tap(listEntry('gone'));
      await tester.pumpAndSettle();

      expect(find.text('gone.gcode · File was deleted'), findsOneWidget);
      expect(enabled(tester, 'Print again'), isFalse);
      expect(enabled(tester, 'Show file details'), isFalse);
      expect(enabled(tester, 'Remove from history'), isTrue);
      await tester.unmountApp();
    });

    testWidgets('a running print can not be removed', (tester) async {
      await pumpPage(tester, jobs: [jobJson('1', 'cube.gcode', status: 'in_progress')]);
      await tester.tap(listEntry('cube'));
      await tester.pumpAndSettle();

      expect(find.text('Ended'), findsNothing);
      expect(enabled(tester, 'Remove from history'), isFalse);
      await tester.unmountApp();
    });

    testWidgets('"show file details" opens the G-code details of the file', (tester) async {
      await pumpPage(tester);
      await tester.tap(listEntry('cube'));
      await tester.pumpAndSettle();

      await tester.tap(button('Show file details'));
      await tester.pumpAndSettle();

      expect(find.text('Details of cube.gcode'), findsOneWidget);
      await tester.unmountApp();
    });

    testWidgets('removing asks first, removes the job and empties the pane', (tester) async {
      await pumpPage(tester, dialogResponse: DialogResponse.confirmed());
      await tester.tap(listEntry('benchy'));
      await tester.pumpAndSettle();

      await tester.tap(button('Remove from history'));
      await tester.pumpAndSettle();

      expect(deletedIds(), ['2']);
      expect(find.text('benchy'), findsNothing, reason: 'the list is reloaded');
      expect(placeholder, findsOneWidget);
      await tester.unmountApp();
    });

    testWidgets('a cancelled remove dialog keeps the job', (tester) async {
      await pumpPage(tester, dialogResponse: DialogResponse.aborted());
      await tester.tap(listEntry('benchy'));
      await tester.pumpAndSettle();

      await tester.tap(button('Remove from history'));
      await tester.pumpAndSettle();

      expect(dialogs.requests, isEmpty, reason: 'showDangerConfirm is not a request');
      expect(deletedIds(), isEmpty);
      expect(find.text('benchy.gcode'), findsOneWidget);
      await tester.unmountApp();
    });

    testWidgets('a failed remove keeps the job in the pane', (tester) async {
      await pumpPage(tester, dialogResponse: DialogResponse.confirmed(), deleteFails: true);
      await tester.tap(listEntry('benchy'));
      await tester.pumpAndSettle();

      await tester.tap(button('Remove from history'));
      await tester.pumpAndSettle();

      expect(find.text('benchy.gcode'), findsOneWidget);
      await tester.unmountApp();
    });

    testWidgets('the selection is lost when the layout goes back to a single list', (tester) async {
      await pumpPage(tester);
      await tester.tap(listEntry('benchy'));
      await tester.pumpAndSettle();

      TestDevice.phone.apply(tester);
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      expect(placeholder, findsNothing);
      expect(listEntry('benchy'), findsOneWidget, reason: 'the list is kept');

      TestDevice.tablet.apply(tester);
      await tester.pumpAndSettle();
      expect(find.text('benchy.gcode'), findsOneWidget, reason: 'the picked print is remembered');
      await tester.unmountApp();
    });
  });

  group('breakpoint', () {
    testWidgets('839 wide is a single list', (tester) async {
      await pumpPage(tester, device: TestDevice.sized(839, 800));

      expect(placeholder, findsNothing);
      expect(placeholder, findsNothing);
      await tester.unmountApp();
    });

    testWidgets('840 wide is list-detail', (tester) async {
      await pumpPage(tester, device: TestDevice.sized(840, 800));

      expect(placeholder, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.unmountApp();
    });

    testWidgets('a portrait tablet is a single list', (tester) async {
      await pumpPage(tester, device: TestDevice.tabletPortrait);

      expect(placeholder, findsNothing);
      await tester.unmountApp();
    });
  });

  group('phone (print details page)', () {
    testWidgets('a tap opens the print details page, back returns to the list', (tester) async {
      await pumpPage(tester, device: TestDevice.phone);

      await tester.tap(listEntry('benchy'));
      await tester.pumpAndSettle();

      expect(find.byType(HistoryJobPage), findsOneWidget);
      expect(find.text('Print details'), findsOneWidget);
      expect(find.text('benchy.gcode'), findsOneWidget);
      expect(details, findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(HistoryJobPage), findsNothing);
      expect(listEntry('benchy'), findsOneWidget);
      await tester.unmountApp();
    });

    testWidgets('another print of the file can be picked on the page', (tester) async {
      await pumpPage(tester, device: TestDevice.phone);
      await tester.tap(listEntry('cube'));
      await tester.pumpAndSettle();

      expect(find.text('2 of 3 completed'), findsOneWidget);
      final failedAttempt = find.descendant(
        of: find.ancestor(of: find.text('Prints of this file'), matching: find.byType(Card)),
        matching: find.textContaining('Failed'),
      );
      await tester.ensureVisible(failedAttempt);
      await tester.pumpAndSettle();
      await tester.tap(failedAttempt);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Failed'),
        -200,
        scrollable: find.descendant(of: find.byType(HistoryJobPage), matching: find.byType(Scrollable)).first,
      );

      expect(find.text('Failed'), findsOneWidget, reason: 'the status of the picked print');
      expect(find.byType(HistoryJobPage), findsOneWidget, reason: 'no new page');
      await tester.unmountApp();
    });

    testWidgets('removing the print closes the page', (tester) async {
      await pumpPage(tester, device: TestDevice.phone, dialogResponse: DialogResponse.confirmed());
      await tester.tap(listEntry('benchy'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(button('Remove from history'));
      await tester.pumpAndSettle();
      await tester.tap(button('Remove from history'));
      await tester.pumpAndSettle();

      expect(deletedIds(), ['2']);
      expect(find.byType(HistoryJobPage), findsNothing);
      expect(find.text('benchy'), findsNothing);
      expect(listEntry('cube'), findsOneWidget);
      await tester.unmountApp();
    });

    testWidgets('a long press opens the action sheet, not the page', (tester) async {
      await pumpPage(tester, device: TestDevice.phone);

      await tester.longPress(listEntry('benchy'));
      await tester.pumpAndSettle();

      expect(sheets.shown.single.type, CommonSheetType.actions);
      expect(find.byType(HistoryJobPage), findsNothing);
      await tester.unmountApp();
    });

    testWidgets('fits a 360 wide phone', (tester) async {
      await pumpPage(tester, device: TestDevice.sized(360, 740));
      await tester.tap(listEntry('cube'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await tester.unmountApp();
    });
  });
}
