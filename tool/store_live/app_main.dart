/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

// Entry point for the live store screenshots (tool/store_live.sh): the real app plus a Flutter Driver extension
// whose request handler lets the host script (driver.dart) set the app up and navigate without tapping through the UI.

import 'dart:async';
import 'dart:convert';

import 'package:animated_bottom_navigation_bar/animated_bottom_navigation_bar.dart';
import 'package:common/data/enums/consent_entry_type.dart';
import 'package:common/data/enums/consent_status.dart';
import 'package:common/data/enums/eta_data_source.dart';
import 'package:common/data/enums/sort_kind_enum.dart';
import 'package:common/data/enums/sort_mode_enum.dart';
import 'package:common/data/dto/files/gcode_file.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/util/extensions/build_context_extension.dart';
import 'package:common/service/app_router.dart';
import 'package:common/service/consent_service.dart';
import 'package:common/service/device_fcm_settings_service.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/notification_service.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/service/ui/theme_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_driver/driver_extension.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/main.dart' as app;
import 'package:mobileraker/ui/screens/dashboard/layouts/dashboard_medium_layout.dart';
import 'package:mobileraker/ui/screens/files/components/remote_file_list_tile.dart';
import 'package:uuid/uuid.dart';

void main() {
  enableFlutterDriverExtension(handler: _handle);
  app.main();
}

Future<String> _handle(String? request) async {
  try {
    final req = jsonDecode(request ?? '{}') as Map<String, dynamic>;
    final result = await _dispatch(req['cmd'] as String, req);
    return jsonEncode({'ok': true, 'result': result});
  } catch (e, s) {
    return jsonEncode({'ok': false, 'error': '$e', 'stack': '$s'});
  }
}

Future<Object?> _dispatch(String cmd, Map<String, dynamic> req) async {
  switch (cmd) {
    case 'status':
      final appElement = _find((w) => w is app.MyApp);
      if (appElement == null) return {'ready': false};
      final machines = await _container.read(allMachinesProvider.future);
      final router = _container.read(goRouterProvider);
      return {
        'ready': true,
        'machines': [for (final m in machines) m.name],
        'uuids': {for (final m in machines) m.name: m.uuid},
        'location': router.state.uri.toString(),
      };

    case 'ensureMachines':
      // [{name, url}], in this order. With reset, machines with other names are removed (the app's data on this
      // simulator/emulator!) so every run starts the same way.
      final wanted = (req['machines'] as List).cast<Map<String, dynamic>>();
      final service = _container.read(machineServiceProvider);
      var existing = await _container.read(allMachinesProvider.future);
      if (req['reset'] == true) {
        for (final m in existing) {
          if (!wanted.any((w) => w['name'] == m.name && Uri.parse(w['url'] as String) == m.httpUri)) {
            await service.removeMachine(m);
          }
        }
      }
      existing = await _container.read(allMachinesProvider.future);
      for (final w in wanted) {
        final url = Uri.parse(w['url'] as String);
        final same = existing.where((m) => m.name == w['name']).firstOrNull;
        if (same != null) {
          if (same.httpUri != url) await service.updateMachine(same.copyWith(httpUri: url));
          continue;
        }
        await service.addMachine(
          Machine(name: w['name'] as String, httpUri: Uri.parse(w['url'] as String), uuid: const Uuid().v4()),
        );
      }
      return null;

    case 'removeMachines':
      // Removes the given machines again; removeMachine also deletes their FCM entry in the printer's database, so
      // runs do not pile up notification targets on the printer.
      final names = (req['names'] as List).cast<String>();
      final service = _container.read(machineServiceProvider);
      for (final m in await _container.read(allMachinesProvider.future)) {
        if (names.contains(m.name)) await service.removeMachine(m);
      }
      return null;

    case 'selectMachine':
      final machines = await _container.read(allMachinesProvider.future);
      final machine = machines.firstWhere((m) => m.name == req['name']);
      await _container.read(selectedMachineServiceProvider).selectMachine(machine);
      return null;

    case 'go':
      _container.read(goRouterProvider).go(req['location'] as String);
      return null;

    case 'push':
      _container.read(goRouterProvider).push(req['location'] as String);
      return null;

    case 'pop':
      final router = _container.read(goRouterProvider);
      if (router.canPop()) router.pop();
      return null;

    case 'dashboardPage':
      // Same as tapping the tab in the dashboard's bottom bar.
      final bar = _find((w) => w is AnimatedBottomNavigationBar);
      // Tablets show the medium layout: every page at once, no bottom bar.
      if (bar == null && _find((w) => w is DashboardMediumLayout) != null) return 'medium';
      if (bar == null) throw StateError('No dashboard bottom bar');
      (bar.widget as AnimatedBottomNavigationBar).onTap(req['index'] as int);
      return null;

    case 'fileSort':
      // The gcode list's sort, as its sort button would store it (index into the modes the list offers).
      final mode = SortMode.values.byName(req['mode'] as String);
      final kind = SortKind.values.byName(req['kind'] as String);
      final settings = _container.read(settingServiceProvider);
      await settings.writeInt(
        CompositeKey.keyWithString(UtilityKeys.fileExplorerSortCfg, 'mode:gcodes'),
        SortMode.availableForGCodes().indexOf(mode),
      );
      await settings.writeInt(CompositeKey.keyWithString(UtilityKeys.fileExplorerSortCfg, 'kind:gcodes'), kind.index);
      return null;

    case 'tapFile':
      // List-detail layout (tablets, foldables): show a gcode file in the detail pane, as tapping it would. Phones
      // would open the details page instead, so nothing happens there. Falls back to a `prefer` match, then the first gcode file listed.
      final tiles = <Element>[];
      void collect(Element e) {
        if (e.widget is RemoteFileListTile) tiles.add(e);
        e.visitChildren(collect);
      }
      WidgetsBinding.instance.rootElement?.visitChildren(collect);
      if (tiles.isEmpty) throw StateError('No files listed yet');
      if (!tiles.first.isLargerThanCompact) return 'compact';
      final gcode = tiles.where((e) => (e.widget as RemoteFileListTile).file is GCodeFile).toList();
      // Then one whose name matches `prefer` (e.g. the active spool's material, so no mismatch warning shows).
      String nameOf(Element e) => (e.widget as RemoteFileListTile).file.name;
      final prefer = RegExp(req['prefer'] as String? ?? r'$^');
      final tile = gcode.where((e) => nameOf(e) == req['name']).firstOrNull ??
          gcode.where((e) => prefer.hasMatch(nameOf(e))).firstOrNull ??
          gcode.firstOrNull;
      if (tile == null) throw StateError('No gcode file listed');
      (tile.widget as RemoteFileListTile).onTap?.call();
      return (tile.widget as RemoteFileListTile).file.name;

    case 'etaSources':
      // Same as the setting page. The dummy print extrudes almost nothing, so only the slicer estimate makes sense.
      final sources = [for (final n in (req['sources'] as List).cast<String>()) ETADataSource.values.byName(n)];
      await _container.read(settingServiceProvider).writeList(AppSettingKeys.etaSources, sources, (e) => e.toJson());
      return null;

    case 'settingBool':
      // An app setting (AppSettingKeys name), as the setting page would write it.
      final key = AppSettingKeys.values.byName(req['key'] as String);
      await _container.read(settingServiceProvider).writeBool(key, req['value'] as bool);
      return null;

    case 'settingInt':
      final key = AppSettingKeys.values.byName(req['key'] as String);
      await _container.read(settingServiceProvider).writeInt(key, req['value'] as int);
      return null;

    case 'syncFcm':
      // Pushes the device's notification settings (progress step, progress bar, ETA sources) to the printers now.
      final service = _container.read(deviceFcmSettingsServiceProvider);
      for (final m in await _container.read(allMachinesProvider.future)) {
        await service.syncDeviceFcmToMachine(m);
      }
      return null;

    case 'notificationPermission':
      // Returns whether notifications are allowed. With request, asks for it (the system dialog, iOS shows it only
      // once) without waiting for the answer; the host polls instead.
      final service = _container.read(notificationServiceProvider);
      if (await service.hasNotificationPermission()) return true;
      if (req['request'] == true) unawaited(service.requestNotificationPermission());
      return false;

    case 'clearNotifications':
      // Removes the app's notifications (e.g. of earlier runs) from the notification shade and lock screen.
      await _container.read(awesomeNotificationProvider).dismissAllNotifications();
      return null;

    case 'themeMode':
      final mode = ThemeMode.values.byName(req['mode'] as String);
      _container.read(themeServiceProvider).selectThemeMode(mode);
      return null;

    case 'themePack':
      final service = _container.read(themeServiceProvider);
      final packs = service.themePacks;
      final name = req['name'] as String?;
      final pack = name != null ? packs.firstWhere((p) => p.name == name) : packs[req['index'] as int];
      service.selectThemePack(pack);
      return {
        'packs': [for (final p in packs) p.name],
      };

    case 'consent':
      // Answers the consent cards (marketing notifications) so they do not show up on the dashboard. Reading and
      // writing go through Firestore; on devices without a route to Google neither completes, so give up after a while
      // (the local cache, and with it the card, still updates once the write was issued).
      final type = ConsentEntryType.values.byName(req['type'] as String);
      final status = ConsentStatus.values.byName(req['status'] as String);
      try {
        final entry = await _container.read(consentEntryProvider(type).future).timeout(const Duration(seconds: 5));
        if (entry?.status == status) return 'already $status';
      } on TimeoutException {
        // Unknown, write anyway.
      }
      try {
        await _container
            .read(consentServiceProvider)
            .updateConsentEntry(type, status)
            .timeout(const Duration(seconds: 5));
      } on TimeoutException {
        return 'not confirmed by Firestore';
      }
      return null;

    case 'locale':
      final element = _find((w) => w is MaterialApp)!; // below EasyLocalization
      final parts = (req['locale'] as String).split(RegExp('[-_]'));
      await EasyLocalization.of(element)!.setLocale(Locale(parts[0], parts.length > 1 ? parts[1] : null));
      return null;

    default:
      throw ArgumentError('Unknown command $cmd');
  }
}

ProviderContainer get _container {
  final scope = _find((w) => w is UncontrolledProviderScope);
  if (scope == null) throw StateError('No ProviderScope yet');
  Element? child;
  scope.visitChildren((e) => child ??= e);
  return ProviderScope.containerOf(child!, listen: false);
}

Element? _find(bool Function(Widget) test) {
  Element? found;
  void visit(Element e) {
    if (found != null) return;
    if (test(e.widget)) {
      found = e;
      return;
    }
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return found;
}
