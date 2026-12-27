/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/webcam_service_type.dart';
import 'package:common/data/model/moonraker_db/settings/machine_settings.dart';
import 'package:common/data/model/moonraker_db/webcam_info.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/ui/bottomsheet/selection_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:test_support/test_support.dart';

import '../printer_edit_harness.dart';

/// The webcam list (order only) and the page of one webcam, whose fields follow the service.
void main() {
  setUpWidgetTests();

  WebcamInfo cam(
    String uid,
    String name, {
    WebcamServiceType service = WebcamServiceType.mjpegStreamer,
    String source = 'database',
  }) => WebcamInfo(
    uid: uid,
    name: name,
    service: service,
    source: source,
    streamUrl: Uri.parse('/webcam/?action=stream'),
    snapshotUrl: Uri.parse('/webcam/?action=snapshot'),
  );

  final front = cam('a', 'Front');
  final nozzle = cam('b', 'Nozzle', service: WebcamServiceType.webRtcGo2Rtc);
  final ordered = MachineSettings(webcamOrdering: ['a', 'b'], speedXY: 55);

  MachineSettings savedSettings(PrinterEditHarness h) => h.machines.settingsUpdates.single.$2;

  group('list', () {
    testWidgets('shows each webcam with its service and no save bar', (tester) async {
      final h = PrinterEditHarness(
        settings: ordered,
        webcams: [
          front,
          nozzle,
          cam('c', 'Conf', source: 'config'),
        ],
      );
      await h.open(tester, section: PrinterEditSection.webcams);

      expect(find.text('Front'), findsOneWidget);
      expect(find.textContaining('MJPEG streamer · /webcam'), findsOneWidget);
      expect(find.textContaining('WebRTC (go2rtc)'), findsOneWidget);
      expect(find.textContaining('Set in moonraker.conf'), findsOneWidget);
      expect(saveBar, findsNothing);
    });

    testWidgets('dragging changes only the order; no webcam is written', (tester) async {
      final h = PrinterEditHarness(settings: ordered, webcams: [front, nozzle]);
      await h.open(tester, section: PrinterEditSection.webcams);

      await dragRow(tester, 0, 100);
      await tapSave(tester);

      expect(savedSettings(h).webcamOrdering, ['b', 'a']);
      expect(savedSettings(h).speedXY, 55);
      expect(h.webcams.saved, isEmpty);
    });

    testWidgets('a webcam with an unplayable service is marked', (tester) async {
      final h = PrinterEditHarness(webcams: [cam('h', 'Hls', service: WebcamServiceType.hlsStream)]);
      await h.open(tester, section: PrinterEditSection.webcams);

      expect(find.text('Can\'t be played in the app yet'), findsOneWidget);
    });

    testWidgets('going offline keeps the list and turns Save off', (tester) async {
      final h = PrinterEditHarness(settings: ordered, webcams: [front, nozzle]);
      await h.open(tester, section: PrinterEditSection.webcams);
      await dragRow(tester, 0, 100);

      h.clientState.value = ClientState.disconnected;
      await tester.pumpAndSettle();

      expect(find.text('Front'), findsOneWidget);
      expect(find.text('Voron is offline'), findsOneWidget);
      expect(saveButton(tester).onPressed, isNull);
    });

    testWidgets('settings that failed to load say so instead of a list whose order can\'t be saved', (tester) async {
      final h = PrinterEditHarness(settings: ordered, webcams: [front, nozzle])..settingsError = StateError('boom');
      await h.open(tester, section: PrinterEditSection.webcams);

      expect(find.text('Could not fetch additional settings!'), findsOneWidget);
      expect(find.text('Front'), findsNothing);
      expect(saveBar, findsNothing);
      expect(h.machines.settingsUpdates, isEmpty);
    });

    testWidgets('opened while offline shows why instead of an empty list', (tester) async {
      final h = PrinterEditHarness(webcams: [front], clientState: ClientState.error);
      await h.open(tester, section: PrinterEditSection.webcams);

      expect(find.text('Printer not reachable'), findsOneWidget);
      expect(find.text('Front'), findsNothing);
    });
  });

  group('webcam page', () {
    testWidgets('editing saves this webcam only, trimmed, and keeps the order', (tester) async {
      final h = PrinterEditHarness(settings: ordered, webcams: [front, nozzle]);
      await h.open(tester, section: PrinterEditSection.webcams, item: 'a');

      await tester.enterText(textField('Displayname'), ' Chamber ');
      await tester.enterText(textField('Stream URL'), ' http://cam.local/stream ');
      await tester.pumpAndSettle();
      await tapSave(tester);

      final stored = h.webcams.saved.single;
      expect(stored.uid, 'a');
      expect(stored.name, 'Chamber');
      expect(stored.streamUrl, Uri.parse('http://cam.local/stream'));
      // The uid didn't change, so the order needs no write.
      expect(h.machines.settingsUpdates, isEmpty);
      expect(h.popped, isNotEmpty);
    });

    testWidgets('rotation and flip are taps and are saved', (tester) async {
      final h = PrinterEditHarness(webcams: [front]);
      await h.open(tester, section: PrinterEditSection.webcams, item: 'a');

      await tester.ensureVisible(find.text('180°'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('180°'));
      await tester.tap(find.text('Vertical'));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await tapSave(tester);

      final stored = h.webcams.saved.single;
      expect(stored.rotation, 180);
      expect(stored.flipVertical, isTrue);
      expect(stored.flipHorizontal, isFalse);
    });

    testWidgets('a new webcam starts empty, gets its uid and goes last in the order', (tester) async {
      final h = PrinterEditHarness(settings: ordered, webcams: [front, nozzle]);
      await h.open(tester, section: PrinterEditSection.webcams);
      await tester.tap(find.text('Add webcam'));
      await tester.pumpAndSettle();

      expect(find.text('New Webcam'), findsOneWidget);
      expect(textOf(tester, 'Displayname'), '');
      expect(find.text('Delete webcam'), findsNothing);
      // Untouched, it is no edit yet; with only an address it can't be saved without a name.
      expect(saveBar, findsNothing);
      await tester.enterText(textField('Stream URL'), '/stream');
      await tester.pumpAndSettle();
      await tapSave(tester);
      expect(h.webcams.saved, isEmpty, reason: 'no name yet');

      await tester.enterText(textField('Displayname'), 'Chamber');
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(h.webcams.saved.single.uid, 'new-1');
      expect(savedSettings(h).webcamOrdering, ['a', 'b', 'new-1']);
    });

    testWidgets('a renamed webcam without uid keeps its place in the order', (tester) async {
      final legacy = WebcamInfo(
        uid: null,
        name: 'Old',
        service: WebcamServiceType.mjpegStreamer,
        streamUrl: Uri.parse('/s'),
        snapshotUrl: Uri.parse('/p'),
      );
      final h = PrinterEditHarness(
        settings: MachineSettings(webcamOrdering: ['a', 'Old', 'b']),
        webcams: [front, legacy, nozzle],
      );
      // Old Moonraker gives no uid; the new uid only comes from the fake.
      h.webcams.onChanged = null;
      await h.open(tester, section: PrinterEditSection.webcams, item: 'Old');

      await tester.enterText(textField('Displayname'), 'Older');
      await tester.pumpAndSettle();
      await tapSave(tester);

      final key = h.webcams.saved.single.uid ?? 'Older';
      expect(savedSettings(h).webcamOrdering, ['a', key, 'b']);
    });

    group('fields follow the service', () {
      Future<PrinterEditHarness> openFront(WidgetTester tester, {bool supporter = true}) async {
        final h = PrinterEditHarness(webcams: [front], supporter: supporter);
        await h.open(tester, section: PrinterEditSection.webcams, item: 'a');
        return h;
      }

      Future<void> pickService(WidgetTester tester, PrinterEditHarness h, WebcamServiceType service) async {
        h.sheets.result = BottomSheetResult.confirmed(service);
        await tester.ensureVisible(find.text('Cam Mode'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cam Mode'));
        await tester.pumpAndSettle();
      }

      testWidgets('the picker offers every service; unplayable ones can\'t be picked', (tester) async {
        final h = await openFront(tester);
        await pickService(tester, h, WebcamServiceType.mjpegStreamer);

        final args = h.sheets.shown.single.data as SelectionBottomSheetArgs<WebcamServiceType>;
        final options = args.options as List<SelectionOption<WebcamServiceType>>;
        final hls = options.firstWhere((o) => o.value == WebcamServiceType.hlsStream);
        expect(hls.enabled, isFalse);
        expect(options.firstWhere((o) => o.value == WebcamServiceType.mjpegStreamer).selected, isTrue);
        // Same service again: no edit.
        expect(saveBar, findsNothing);
      });

      testWidgets('adaptive MJPEG shows Target FPS; switching away hides it and keeps the value', (tester) async {
        final h = await openFront(tester);
        expect(textField('Target FPS'), findsNothing);
        expect(find.text('Notifications use the snapshot as their picture.'), findsOneWidget);

        await pickService(tester, h, WebcamServiceType.mjpegStreamerAdaptive);
        expect(textField('Target FPS'), findsOneWidget);
        await tester.enterText(textField('Target FPS'), '15');
        await tester.pumpAndSettle();

        await pickService(tester, h, WebcamServiceType.mjpegStreamer);
        expect(textField('Target FPS'), findsNothing);
        await pickService(tester, h, WebcamServiceType.mjpegStreamerAdaptive);
        expect(textOf(tester, 'Target FPS'), '15');
        await tapSave(tester);

        expect(h.webcams.saved.single.service, WebcamServiceType.mjpegStreamerAdaptive);
        expect(h.webcams.saved.single.targetFps, 15);
      });

      testWidgets('a hidden, invalid Target FPS does not block saving', (tester) async {
        final h = await openFront(tester);
        await pickService(tester, h, WebcamServiceType.mjpegStreamerAdaptive);
        await tester.enterText(textField('Target FPS'), 'abc');
        await tester.pumpAndSettle();
        expect(find.text('Fix the marked fields to save'), findsOneWidget);

        await pickService(tester, h, WebcamServiceType.uv4lMjpeg);
        expect(find.text('Fix the marked fields to save'), findsNothing);
        await tapSave(tester);

        expect(h.webcams.saved.single.service, WebcamServiceType.uv4lMjpeg);
      });

      testWidgets('UV4L and WebRTC say notifications get no picture', (tester) async {
        final h = await openFront(tester);

        await pickService(tester, h, WebcamServiceType.uv4lMjpeg);
        expect(find.text('This service gives notifications no picture.'), findsOneWidget);
        await pickService(tester, h, WebcamServiceType.webRtcGo2Rtc);
        expect(find.text('This service gives notifications no picture.'), findsOneWidget);
      });

      testWidgets('WebRTC needs a Supporter', (tester) async {
        final h = await openFront(tester, supporter: false);

        await pickService(tester, h, WebcamServiceType.webRtcGo2Rtc);

        expect(find.textContaining('only available to Supporters'), findsOneWidget);
      });
    });

    testWidgets('a webcam from moonraker.conf is read-only, without save bar or Delete', (tester) async {
      final h = PrinterEditHarness(webcams: [cam('c', 'Conf', source: 'config')]);
      await h.open(tester, section: PrinterEditSection.webcams, item: 'c');

      expect(find.text('Webcam is read-only'), findsOneWidget);
      expect(tester.widget<TextField>(textField('Displayname')).enabled, isFalse);
      expect(find.text('Delete webcam'), findsNothing);
      expect(saveBar, findsNothing);
    });

    testWidgets('Delete asks, deletes the webcam, drops it from the order and goes back', (tester) async {
      final h = PrinterEditHarness(
        settings: ordered,
        webcams: [front, nozzle],
        dialogResponse: DialogResponse.confirmed(),
      );
      await h.open(tester, section: PrinterEditSection.webcams, item: 'a');

      await tester.ensureVisible(find.text('Delete webcam'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete webcam'));
      await tester.pumpAndSettle();

      expect(h.dialogs.confirms, ['Delete webcam?']);
      expect(h.webcams.deleted.single.uid, 'a');
      expect(savedSettings(h).webcamOrdering, ['b']);
      expect(h.popped, [true]);
    });

    testWidgets('a failed save keeps the page and the edit', (tester) async {
      final h = PrinterEditHarness(webcams: [front]);
      h.webcams.fail = Exception('Moonraker said no');
      await h.open(tester, section: PrinterEditSection.webcams, item: 'a');

      await tester.enterText(textField('Displayname'), 'Chamber');
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(h.popped, isEmpty);
      expect(textOf(tester, 'Displayname'), 'Chamber');
      expect(h.snackBars.shown, isNotEmpty);
    });

    testWidgets('another webcam renamed meanwhile does not count as taken; the old list does', (tester) async {
      final h = PrinterEditHarness(webcams: [front, nozzle]);
      await h.open(tester, section: PrinterEditSection.webcams, item: 'a');

      // The names are fixed when the page opens.
      h.webcamList.value = [front, nozzle.copyWith(name: 'Side')];
      await tester.pumpAndSettle();
      await tester.enterText(textField('Displayname'), 'Nozzle');
      await tester.pumpAndSettle();

      expect(find.text('A webcam with this name already exists!'), findsOneWidget);
    });

    testWidgets('going offline mid-edit keeps the edit; Save waits for the printer', (tester) async {
      final h = PrinterEditHarness(webcams: [front]);
      await h.open(tester, section: PrinterEditSection.webcams, item: 'a');
      await tester.enterText(textField('Displayname'), 'Chamber');
      await tester.pumpAndSettle();

      h.clientState.value = ClientState.error;
      await tester.pumpAndSettle();
      expect(textOf(tester, 'Displayname'), 'Chamber');
      expect(saveButton(tester).onPressed, isNull);

      h.clientState.value = ClientState.connected;
      await tester.pumpAndSettle();
      await tapSave(tester);
      expect(h.webcams.saved.single.name, 'Chamber');
    });

    testWidgets('an unknown webcam shows that it is gone', (tester) async {
      final h = PrinterEditHarness(webcams: [front]);
      await h.open(tester, section: PrinterEditSection.webcams, item: 'zzz');

      expect(find.text('This webcam no longer exists'), findsOneWidget);
    });
  });
}
