/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:common/service/app_router.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/selected_machine_service.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:mobileraker/routing/app_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'deep_link.dart';

part 'deep_link_service.g.dart';

@Riverpod(keepAlive: true)
AppLinks appLinks(Ref ref) => AppLinks();

@Riverpod(keepAlive: true)
DeepLinkService deepLinkService(Ref ref) {
  final service = DeepLinkService(ref);
  ref.onDispose(service.dispose);
  return service;
}

/// The add-printer link the add-printer page still has to apply. The page's controller clears it once it filled in
/// the form.
///
/// The state is a [DeepLink], as riverpod_generator can't resolve the classes freezed generates for the union cases.
/// Only [AddPrinterLink]s are stored.
@Riverpod(keepAlive: true)
class PendingAddPrinterLink extends _$PendingAddPrinterLink {
  @override
  DeepLink? build() => null;

  void set(AddPrinterLink link) => state = link;

  /// Returns the pending link and clears it.
  AddPrinterLink? take() {
    final link = state;
    state = null;
    return link is AddPrinterLink ? link : null;
  }
}

/// Opens the app's screens for incoming links (Universal Links, App Links and mobileraker://).
class DeepLinkService {
  DeepLinkService(this._ref);

  final Ref _ref;

  StreamSubscription<Uri>? _subscription;

  /// Starts handling links, including the one that started the app. Call it once the router is shown.
  void initialize() {
    if (_subscription != null) return;
    talker.info('Initializing DeepLinkService');
    _subscription = _ref
        .read(appLinksProvider)
        .uriLinkStream
        .listen(
          (uri) => handleUri(uri).catchError((Object e, StackTrace s) {
            talker.error('Could not handle a link', e, s);
            return false;
          }),
          onError: (Object e, StackTrace s) => talker.warning('Error in the app link stream', e, s),
        );
  }

  /// Returns whether [uri] was a link the app handles.
  Future<bool> handleUri(Uri uri) async {
    final link = DeepLink.tryParse(uri);
    // The link may hold an API key, so only its path is logged.
    if (link == null) {
      talker.info('Ignoring unsupported link ${uri.scheme}://${uri.host}${uri.path}');
      return false;
    }
    talker.info('Handling link $link');
    await handle(link);
    return true;
  }

  Future<void> handle(DeepLink link) {
    return switch (link) {
      AddPrinterLink() => _openAddPrinter(link),
      OpenPrinterLink() => _openPrinter(link),
    };
  }

  Future<void> _openAddPrinter(AddPrinterLink link) async {
    _ref.read(pendingAddPrinterLinkProvider.notifier).set(link);
    final router = _ref.read(goRouterProvider);
    // An open add-printer page picks up the pending link itself.
    if (router.state.name == AppRoute.printerAdd.name) return;
    unawaited(router.pushNamed(AppRoute.printerAdd.name));
  }

  Future<void> _openPrinter(OpenPrinterLink link) async {
    final machine = await _ref.read(machineServiceProvider).fetchMachine(link.machineUuid);
    if (!_ref.mounted) return;
    if (machine == null) {
      talker.info('The link names a printer that is not on this device: ${link.machineUuid}');
      _ref
          .read(snackBarServiceProvider)
          .show(
            SnackBarConfig(
              type: SnackbarType.warning,
              title: tr('deep_links.printer_not_found.title'),
              message: tr('deep_links.printer_not_found.body'),
            ),
          );
      return;
    }

    await _ref.read(selectedMachineServiceProvider).selectMachine(machine);
    if (!_ref.mounted) return;
    _ref.read(goRouterProvider).goNamed(AppRoute.dashBoard.name);
  }

  void dispose() {
    _subscription?.cancel();
    _subscription = null;
  }
}
