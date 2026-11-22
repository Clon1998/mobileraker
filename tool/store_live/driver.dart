/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

// Host side of the live store screenshots, started by `flutter drive` from tool/store_live.sh. Talks to the app
// (app_main.dart) through the driver extension, takes the screenshots from the simulator/emulator itself (so the
// status bar is real) and saves them as <out>/<scene>.png.
//
// Environment (set by tool/store_live.sh):
//   STORE_PLATFORM   ios | android
//   STORE_DEVICE     simulator UDID / adb serial
//   STORE_DISPLAY    optional simctl display (iPhone Duo inner display)
//   STORE_OUT        output directory
//   STORE_PRINTER    Moonraker URL, e.g. http://printer.local (dashboard, files, console, dummy print)
//   STORE_PRINTER2   second printer, only shown in the overview
//   STORE_SCENES     optional comma separated scene names (default: all)
//   STORE_LOCALE     app language (default en)
//   STORE_RESET_MACHINES  1 = remove the app's other machines on the device

import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';

late final FlutterDriver driver;
final env = Platform.environment;
final platform = env['STORE_PLATFORM']!;
final device = env['STORE_DEVICE']!;
final outDir = Directory(env['STORE_OUT']!);
final printerUrl = env['STORE_PRINTER']!;
final printer2Url = env['STORE_PRINTER2']!;
final locale = env['STORE_LOCALE']?.isNotEmpty == true
    ? env['STORE_LOCALE']!
    : 'en';

/// The dummy print (see make_dummy_print.py): dwells plus one 0.02 mm extrusion once the nozzle is hot, no axis moves.
const dummyFile = 'tool/store_live/assets/voron_design_cube_v6_PLA_35m3s.gcode';
const dummyName = 'voron_design_cube_v6_PLA_35m3s.gcode';

class Scene {
  const Scene(
    this.name,
    this.prepare, {
    this.settle = const Duration(seconds: 4),
    this.after,
    this.platforms,
  });

  final String name;
  final Future<void> Function() prepare;
  final Duration settle;

  /// Runs after the screenshot, e.g. to unlock the device again.
  final Future<void> Function()? after;

  /// Only on these platforms (ios, android), null = all.
  final Set<String>? platforms;
}

final scenes = <Scene>[
  Scene('dashboard', () async {
    await app('selectMachine', {'name': 'Voron'});
    await app('go', {'location': '/'});
    await dashboardPage(0);
  }, settle: const Duration(seconds: 6)),
  Scene('dashboard_control', () async {
    await app('go', {'location': '/'});
    await dashboardPage(1);
  }),
  Scene(
    'overview',
    () => app('go', {'location': '/overview'}),
    settle: const Duration(seconds: 6),
  ),
  Scene('files', () async {
    // By name, so every device lists the same files (and the benchy below is on the first screen).
    await app('fileSort', {'mode': 'name', 'kind': 'ascending'});
    await app('go', {'location': '/files/gcodes'});
    // Tablets/foldables: a file in the detail pane next to the list, which is empty otherwise.
    final end = DateTime.now().add(const Duration(seconds: 30));
    while (true) {
      try {
        log(
          'files: ${await app('tapFile', {'name': '3dbenchy_PETG_47m38s.gcode', 'prefer': '_PETG_'})}',
        );
        break;
      } catch (e) {
        if (DateTime.now().isAfter(end)) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }, settle: const Duration(seconds: 4)),
  Scene('console', () async {
    // Fresh, friendly output at the bottom of the console instead of whatever happened last on the printer.
    for (final cmd in [
      'STATUS',
      'M115',
      'QUERY_ENDSTOPS',
      'M114',
      'M105',
      'GET_POSITION',
      'M115',
      'QUERY_ENDSTOPS',
      'M105',
      'M114',
    ]) {
      await gcode(cmd);
    }
    await app('go', {'location': '/console'});
  }),
  Scene('printing', () async {
    await startDummyPrint();
    await app('selectMachine', {'name': 'Voron'});
    await app('go', {'location': '/'});
    await dashboardPage(0);
    // Long enough for the "State of ... changed" banner (iOS with notification permission) to go away again.
  }, settle: const Duration(seconds: 15)),
  // The companion's push notifications on the lock screen. The app does not show them while it is in the
  // foreground, so the device is locked first and the dummy print (re)started afterwards.
  Scene(
    'dashboard_dark',
    () async {
      await app('themePack', {'name': 'Mobileraker (OLED)'});
      await app('themeMode', {'mode': 'dark'});
      await app('go', {'location': '/'});
      await dashboardPage(0);
    },
    after: () async {
      await app('themePack', {'name': 'Mobileraker'});
      await app('themeMode', {'mode': 'light'});
    },
  ),
  // Android: the companion's push notifications. The app does not show them while it is in the foreground, so the
  // device is locked first and the dummy print (re)started afterwards.
  // iOS: the simulator gets no push token, so instead the Live Activity, which the app only creates while it is in
  // the foreground and the printer prints; the print keeps running and the device is locked afterwards.
  Scene(
    'lockscreen',
    () async {
      if (platform == 'android') {
        await stopDummyPrint();
        await app('clearNotifications');
        await snoozeOtherNotifications();
        await adb(['shell', 'input', 'keyevent', 'KEYCODE_SLEEP']);
        await Future<void>.delayed(const Duration(seconds: 3));
        await startDummyPrint();
        await Future<void>.delayed(const Duration(seconds: 15));
        await adb(['shell', 'input', 'keyevent', 'KEYCODE_WAKEUP']);
      } else {
        await startDummyPrint();
        await app('selectMachine', {'name': 'Voron'});
        await app('go', {'location': '/'});
        await Future<void>.delayed(const Duration(seconds: 8));
        await devicehub(
          'click menu item "Lock" of menu "Controls" of menu bar 1',
        );
        await Future<void>.delayed(const Duration(seconds: 2));
        await iosPush(
          'State of Voron changed',
          'Started to print file: "$dummyName"',
        );
      }
    },
    settle: const Duration(seconds: 4),
    after: () async {
      // Android stays locked for "notifications".
      if (platform != 'android') await unlock();
    },
  ),
  // Android: the companion's progress bar notification on the lock screen (below the state notification of
  // "lockscreen", which leaves the device locked). It comes in steps, the first one at 0 % shows no bar, so wait for 6 %.
  Scene(
    'notifications',
    () async {
      await startDummyPrint();
      await waitForProgress(0.06);
      await Future<void>.delayed(const Duration(seconds: 10));
      await adb([
        'shell',
        'input',
        'keyevent',
        'KEYCODE_WAKEUP',
      ]); // stays on the lock screen
    },
    after: unlock,
    platforms: {'android'},
  ),
];

/// Shows a notification on the iOS simulator as if it came in via APNs. The simulator gets no push token, so the
/// companion can not reach it; the texts are the ones the companion sends.
Future<void> iosPush(String title, String body) async {
  final file = File('${Directory.systemTemp.path}/store_live_push.apns');
  await file.writeAsString(
    jsonEncode({
      'aps': {
        'alert': {'title': title, 'body': body},
        'sound': 'default',
      },
    }),
  );
  await run('xcrun', [
    'simctl',
    'push',
    device,
    'com.mobileraker.ios',
    file.path,
  ]);
}

Future<void> unlock() async {
  if (platform == 'android') {
    await adb([
      'shell',
      'input',
      'keyevent',
      'KEYCODE_WAKEUP',
    ]); // the display may have gone to sleep meanwhile
    await adb(['shell', 'wm', 'dismiss-keyguard']);
  } else {
    await devicehub('click menu item "Home" of menu "Controls" of menu bar 1');
    await Process.run('xcrun', [
      'simctl',
      'launch',
      device,
      'com.mobileraker.ios',
    ]);
  }
  await Future<void>.delayed(const Duration(seconds: 2));
}

/// Snoozes every notification that is not Mobileraker's for a day (e.g. Android's "Set a screen lock").
Future<void> snoozeOtherNotifications() async {
  final res = await Process.run('adb', [
    '-s',
    device,
    'shell',
    'dumpsys',
    'notification',
    '--noredact',
  ]);
  final keys = RegExp(r'NotificationRecord\(.*key=([^:\s]+)')
      .allMatches(res.stdout as String)
      .map((m) => m.group(1)!)
      .where((k) => !k.contains('|com.mobileraker.android|'))
      .toSet();
  for (final key in keys) {
    await Process.run('adb', [
      '-s',
      device,
      'shell',
      'cmd',
      'notification',
      'snooze',
      '--for',
      '86400000',
      "'$key'",
    ]);
  }
}

/// Without the notification permission iOS drops the (simulated) pushes silently. The permission dialog can not be
/// answered by a script, so ask the user to tap "Allow"; the answer stays as long as the app stays installed.
Future<void> ensureIosNotificationPermission() async {
  if (await app('notificationPermission', {'request': true}) == true) return;
  log('>>> Tap "Allow" in the notification dialog on the simulator <<<');
  final end = DateTime.now().add(const Duration(minutes: 3));
  while (DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(seconds: 2));
    if (await app('notificationPermission') == true)
      return log('notifications allowed');
  }
  // The dialog would cover every screenshot from here on.
  throw Exception(
    'No notification permission: tap "Allow" on the simulator, then run again',
  );
}

Future<void> adb(List<String> args) => run('adb', ['-s', device, ...args]);

/// Clicks an item of DeviceHub's Controls menu (Lock, Home) for this simulator. DeviceHub (Xcode 27's simulator UI)
/// is the only way to lock a simulator; its menu only acts while it is frontmost and shows the simulator in a window.
Future<void> devicehub(String command) async {
  final selected = await Process.run('osascript', [
    'tool/store_live/select_device.applescript',
    env['STORE_DEVICE_NAME'] ?? '',
    env['STORE_DEVICE_OS'] ?? '',
  ]);
  final shown = (selected.stdout as String).trim();
  // DeviceHub's menu acts on whichever simulator its window shows: never lock another one.
  if (selected.exitCode != 0 ||
      shown.isEmpty ||
      shown.startsWith('not found')) {
    throw Exception(
      'DeviceHub does not show ${env['STORE_DEVICE_NAME']} (${shown.isEmpty ? selected.stderr : shown}). '
      'Select it in DeviceHub by hand, then run again.',
    );
  }
  var enabled = false;
  for (var i = 0; i < 10 && !enabled; i++) {
    final res = await Process.run('osascript', [
      '-e',
      'tell application "DeviceHub" to activate',
      '-e',
      'delay 0.5',
      '-e',
      'tell application "System Events" to tell process "DeviceHub" to get enabled of menu item "Lock" of menu "Controls" of menu bar 1',
    ]);
    enabled = (res.stdout as String).trim() == 'true';
    if (!enabled) await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  if (!enabled) {
    throw Exception(
      'DeviceHub can not control the simulator (${(selected.stdout as String).trim()} ${selected.stderr}). '
      'Is the Mac screen locked? Its windows are not reachable for automation then.',
    );
  }
  await run('osascript', [
    '-e',
    'tell application "System Events" to tell process "DeviceHub" to $command',
  ]);
}

Future<void> main() async {
  driver = await FlutterDriver.connect(printCommunication: false);
  try {
    await outDir.create(recursive: true);
    await waitReady();
    if (platform == 'android') {
      // Android 13+ asks for the notification permission on start; grant it so no dialog covers the screenshots.
      await Process.run('adb', [
        '-s',
        device,
        'shell',
        'pm',
        'grant',
        'com.mobileraker.android',
        'android.permission.POST_NOTIFICATIONS',
      ]);
    }
    await app('locale', {'locale': locale});
    // Light Mobileraker theme for every scene but dashboard_dark, whatever the app was left on.
    await app('themePack', {'name': 'Mobileraker'});
    await app('themeMode', {'mode': 'light'});
    await app('consent', {
      'type': 'marketingNotifications',
      'status': 'DENIED',
    });
    await app('etaSources', {
      'sources': ['slicer'],
    });
    // Android's progress bar notification (off by default); before ensureMachines, so it lands in their FCM settings.
    await app('settingBool', {
      'key': 'useProgressbarNotifications',
      'value': true,
    });
    // Android: no text progress notifications (index of ProgressNotificationMode.DISABLED). The companion sends them
    // besides the progress bar one, and the lock screen folds the two into a group that hides the bar.
    if (platform == 'android')
      await app('settingInt', {'key': 'progressNotificationMode', 'value': 0});
    if (platform == 'ios') await ensureIosNotificationPermission();
    await app('ensureMachines', {
      'machines': [
        {'name': 'Voron', 'url': printerUrl},
        {'name': 'Charlie', 'url': printer2Url},
      ],
      'reset': env['STORE_RESET_MACHINES'] == '1',
    });
    await app('syncFcm');

    final uuids =
        ((await app('status') as Map<String, dynamic>)['uuids'] as Map).values
            .cast<String>()
            .toList();
    final only = env['STORE_SCENES']
        ?.split(',')
        .where((s) => s.isNotEmpty)
        .toSet();
    for (final scene in scenes) {
      if (only != null && only.isNotEmpty && !only.contains(scene.name))
        continue;
      if (scene.platforms != null && !scene.platforms!.contains(platform))
        continue;
      // iPads have no Live Activities, so their lock screen has little to show.
      if (scene.name == 'lockscreen' &&
          (env['STORE_DEVICE_NAME'] ?? '').startsWith('iPad'))
        continue;
      log('scene ${scene.name}');
      await scene.prepare();
      await Future<void>.delayed(scene.settle);
      await screenshot(scene.name);
      await scene.after?.call();
    }
    // The app is reinstalled on every run, so drop this run's notification targets from the printers' databases.
    await removeFcmEntries(uuids);
  } finally {
    await driver.close();
  }
}

Future<Object?> app(String cmd, [Map<String, Object?> args = const {}]) async {
  final raw = await driver.requestData(jsonEncode({'cmd': cmd, ...args}));
  final res = jsonDecode(raw) as Map<String, dynamic>;
  if (res['ok'] != true)
    throw Exception('$cmd failed: ${res['error']}\n${res['stack']}');
  return res['result'];
}

/// Switches the dashboard to [page] (0 = first) via its bottom bar, waiting until the dashboard is there.
Future<void> dashboardPage(int page) async {
  final end = DateTime.now().add(const Duration(seconds: 30));
  while (true) {
    try {
      await app('dashboardPage', {'index': page});
      break;
    } catch (e) {
      if (DateTime.now().isAfter(end)) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }
  await Future<void>.delayed(const Duration(milliseconds: 800));
}

// --- Moonraker ---

Future<Map<String, dynamic>> moonraker(
  String method,
  String path, [
  Map<String, String>? query,
]) => moonrakerAt(printerUrl, method, path, query);

Future<Map<String, dynamic>> moonrakerAt(
  String base,
  String method,
  String path, [
  Map<String, String>? query,
]) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final uri = Uri.parse(base).replace(path: path, queryParameters: query);
    final req = await client.openUrl(method, uri);
    final res = await req.close();
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode != 200)
      throw Exception('$method $path: ${res.statusCode} $body');
    return jsonDecode(body) as Map<String, dynamic>;
  } finally {
    client.close();
  }
}

Future<void> gcode(String script) =>
    moonraker('POST', '/printer/gcode/script', {'script': script});

Future<Map<String, dynamic>> printStats() async {
  final res = await moonraker('GET', '/printer/objects/query', {
    'print_stats': '',
  });
  return res['result']['status']['print_stats'] as Map<String, dynamic>;
}

/// Uploads and starts the dummy print. Refuses to do anything while a real print is running or paused.
Future<void> startDummyPrint() async {
  final stats = await printStats();
  final state = stats['state'] as String;
  if (state == 'printing' || state == 'paused') {
    if (stats['filename'] == dummyName)
      return log('dummy print already running');
    throw Exception(
      'Printer is busy ($state ${stats['filename']}), not starting the dummy print',
    );
  }
  log('uploading and starting the dummy print');
  final upload = await Process.run('curl', [
    '-sf',
    '-F',
    'file=@$dummyFile;filename=$dummyName',
    '$printerUrl/server/files/upload',
  ]);
  if (upload.exitCode != 0) throw Exception('Upload failed: ${upload.stderr}');
  // The dummy extrudes 0.02 mm right away (so Klipper counts print time), which needs a hot nozzle.
  await heat();
  await waitForHeat();
  await moonraker('POST', '/printer/print/start', {'filename': dummyName});
}

const bedTarget = 60;
const extruderTarget = 200;

/// Real heat (nothing moves), so the temperature cards and graphs show what they can. Stays on across scenes and
/// devices; tool/store_live.sh turns it off when the whole run ends.
Future<void> heat() async {
  await gcode('M140 S$bedTarget');
  await gcode('M104 S$extruderTarget');
}

/// Waits until bed and nozzle are (nearly) at temperature, immediate when an earlier device already heated them.
Future<void> waitForHeat() async {
  final end = DateTime.now().add(const Duration(minutes: 6));
  while (true) {
    final res = await moonraker('GET', '/printer/objects/query', {
      'extruder': 'temperature',
      'heater_bed': 'temperature',
    });
    final status = res['result']['status'] as Map<String, dynamic>;
    final ext = (status['extruder']['temperature'] as num).toDouble();
    final bed = (status['heater_bed']['temperature'] as num).toDouble();
    if (ext >= extruderTarget - 5 && bed >= bedTarget - 3)
      return log('heated: nozzle $ext °C, bed $bed °C');
    if (DateTime.now().isAfter(end))
      return log(
        'heating takes too long (nozzle $ext °C, bed $bed °C), going on',
      );
    log(
      'heating: nozzle ${ext.toStringAsFixed(0)} °C, bed ${bed.toStringAsFixed(0)} °C',
    );
    await Future<void>.delayed(const Duration(seconds: 10));
  }
}

/// Waits until the print reached [fraction] of its G-code (file position between the first and last command, as the
/// companion measures it).
Future<void> waitForProgress(double fraction) async {
  final meta =
      (await moonraker('GET', '/server/files/metadata', {
            'filename': dummyName,
          }))['result']
          as Map<String, dynamic>;
  final start = meta['gcode_start_byte'] as int,
      end = meta['gcode_end_byte'] as int;
  final until = DateTime.now().add(const Duration(minutes: 4));
  while (DateTime.now().isBefore(until)) {
    final res = await moonraker('GET', '/printer/objects/query', {
      'virtual_sdcard': 'file_position',
    });
    final pos =
        res['result']['status']['virtual_sdcard']['file_position'] as int;
    final progress = (pos - start) / (end - start);
    if (progress >= fraction) return;
    log(
      'print at ${(progress * 100).toStringAsFixed(1)} %, waiting for ${(fraction * 100).toStringAsFixed(0)} %',
    );
    await Future<void>.delayed(const Duration(seconds: 10));
  }
}

Future<void> removeFcmEntries(List<String> uuids) async {
  for (final url in {printerUrl, printer2Url}) {
    for (final uuid in uuids) {
      try {
        await moonrakerAt(url, 'DELETE', '/server/database/item', {
          'namespace': 'mobileraker',
          'key': 'fcm.$uuid',
        });
      } catch (_) {
        // Not registered on this printer.
      }
    }
  }
}

/// Stops the dummy print without CANCEL_PRINT (its macro would retract and park). Only touches the dummy file.
Future<void> stopDummyPrint() async {
  final stats = await printStats();
  if (stats['filename'] != dummyName ||
      !(stats['state'] == 'printing' || stats['state'] == 'paused'))
    return;
  log('stopping the dummy print');
  await gcode(
    'SDCARD_RESET_FILE',
  ); // heaters stay on, tool/store_live.sh turns them off at the very end
}

Future<void> waitReady() async {
  final end = DateTime.now().add(const Duration(minutes: 2));
  while (DateTime.now().isBefore(end)) {
    try {
      final status = await app('status') as Map<String, dynamic>;
      if (status['ready'] == true) {
        log('app ready: $status');
        return;
      }
    } catch (_) {
      // ProviderScope not built yet.
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  throw Exception('App did not start');
}

Future<void> screenshot(String name) async {
  final file = File('${outDir.path}/$name.png');
  if (platform == 'ios') {
    final display = env['STORE_DISPLAY'];
    await run('xcrun', [
      'simctl',
      'io',
      device,
      'screenshot',
      '--type=png',
      if (display != null && display.isNotEmpty) '--display=$display',
      file.path,
    ]);
  } else {
    final res = await Process.run('adb', [
      '-s',
      device,
      'exec-out',
      'screencap',
      '-p',
    ], stdoutEncoding: null);
    if (res.exitCode != 0) throw Exception('screencap failed: ${res.stderr}');
    await file.writeAsBytes(res.stdout as List<int>);
  }
  log('saved ${file.path}');
}

Future<void> run(String exe, List<String> args) async {
  final res = await Process.run(exe, args);
  if (res.exitCode != 0)
    throw Exception('$exe ${args.join(' ')} failed: ${res.stderr}');
}

void log(String msg) => stdout.writeln('[store_live] $msg');
