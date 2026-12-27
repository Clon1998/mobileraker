/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */
// ignore_for_file: prefer-match-file-name

import 'package:common/data/dto/files/folder.dart';
import 'package:common/data/dto/files/gcode_file.dart';
import 'package:common/data/dto/history/historical_print_job.dart';
import 'package:common/data/dto/files/generic_file.dart';
import 'package:common/data/model/hive/machine.dart';
import 'package:common/service/app_router.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:common/ui/components/nav/nav_rail_view.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:go_transitions/go_transitions.dart';
import 'package:mobileraker/routing/rail_destination_page.dart';
import 'package:mobileraker/service/ui/bottom_sheet_service_impl.dart';
import 'package:mobileraker/ui/components/app_version_text.dart';
import 'package:mobileraker/ui/screens/console/console_page.dart';
import 'package:mobileraker/ui/screens/dev/dev_page.dart';
import 'package:mobileraker/ui/screens/files/details/config_file_details_page.dart';
import 'package:mobileraker/ui/screens/files/details/gcode_file_details_page.dart';
import 'package:mobileraker/ui/screens/files/details/image_file_page.dart';
import 'package:mobileraker/ui/screens/files/file_manager_page.dart';
import 'package:mobileraker/ui/screens/files/file_manager_search_page.dart';
import 'package:mobileraker/ui/screens/files/fleet_print/fleet_print_controller.dart';
import 'package:mobileraker/ui/screens/files/fleet_print/fleet_print_page.dart';
import 'package:mobileraker/ui/screens/fullcam/full_cam_page.dart';
import 'package:mobileraker/ui/screens/gcode_preview/gcode_preview_page.dart';
import 'package:mobileraker/ui/screens/graph/graph_page.dart';
import 'package:mobileraker/ui/screens/history/history_page.dart';
import 'package:mobileraker/ui/screens/markdown/mark_down_page.dart';
import 'package:mobileraker/ui/screens/overview/overview_page.dart';
import 'package:mobileraker/ui/screens/dev/paywall_gallery.dart';
import 'package:mobileraker/ui/screens/paywall/components/supporter_status_card.dart';
import 'package:mobileraker/ui/screens/paywall/paywall_page.dart';
import 'package:mobileraker/ui/screens/paywall/perks/supporter_benefits_page.dart';
import 'package:common/data/enums/supporter_perk.dart';
import 'package:mobileraker/ui/screens/printers/add/printers_add_page.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_page.dart';
import 'package:mobileraker/ui/screens/printers/edit/printer_edit_section.dart';
import 'package:mobileraker/ui/screens/qr_scanner/qr_scanner_page.dart';
import 'package:mobileraker/ui/screens/setting/imprint/imprint_view.dart';
import 'package:mobileraker/ui/screens/setting/log/log_page.dart';
import 'package:mobileraker/ui/screens/setting/settings_category_page.dart';
import 'package:mobileraker/ui/screens/setting/setting_page.dart';
import 'package:mobileraker/ui/screens/spoolman/filament_detail_page.dart';
import 'package:mobileraker/ui/screens/spoolman/spool_detail_page.dart';
import 'package:mobileraker/ui/screens/spoolman/spoolman_page.dart';
import 'package:mobileraker/ui/screens/spoolman/vendor_detail_page.dart';
import 'package:mobileraker/ui/screens/themes/custom_themes_page.dart';
import 'package:mobileraker/ui/screens/themes/custom_theme_editor_page.dart';
import 'package:mobileraker/ui/screens/tools/components/belt_tuner.dart';
import 'package:mobileraker/ui/screens/updates/update_manager_page.dart';
import 'package:mobileraker_pro/custom_themes/data/model/custom_theme_pack.dart';
import 'package:mobileraker_pro/printer_groups/data/model/printer_group.dart';
import 'package:mobileraker_pro/service/ui/pro_routes.dart';
import 'package:mobileraker_pro/spoolman/dto/get_filament.dart';
import 'package:mobileraker_pro/spoolman/dto/get_spool.dart';
import 'package:mobileraker_pro/spoolman/dto/get_vendor.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:common/service/payment_service.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

import '../ui/screens/dashboard/customizable_dashboard_page.dart';
import '../ui/screens/files/details/video_player_page.dart';
import '../ui/screens/files/move_file_destination_page.dart';
import '../ui/screens/overview/group_console/group_console_page.dart';
import '../ui/screens/printers/groups/printer_group_edit_page.dart';
import '../ui/screens/printers/groups/printer_groups_page.dart';
import '../ui/screens/setting/notification/machine_notification_settings_page.dart';
import '../ui/screens/spoolman/filament_form_page.dart';
import '../ui/screens/spoolman/spool_form_page.dart';
import '../ui/screens/spoolman/vendor_form_page.dart';
import '../ui/screens/tools/bedMesh/bed_mesh_page.dart';
import '../ui/screens/tools/tool_page.dart';

part 'app_router.g.dart';

/// Debug builds only: the paywall query parameter that shows it as to a non-Supporter.
const paywallDebugAsNonSupporterParam = 'debug_as_non_supporter';

/// Debug builds only: the paywall shows this Supporter status, see `debugSupporterStatuses`.
const paywallDebugSupporterParam = 'debug_supporter';

enum AppRoute implements RouteDefinitionMixin {
  dashBoard,
  overview,
  printerEdit,
  printerEdit_section,
  printerEdit_item,
  fullCam,
  printerAdd,
  printerGroups,
  printerGroupEdit,
  groupConsole,
  qrScanner,
  console,
  history,
  history_job,
  updates,
  settings,
  settings_general,
  settings_appearance,
  settings_appearance_customThemes,
  settings_appearance_customThemeNew,
  settings_appearance_customThemeEdit,
  settings_notification,
  settings_notification_device,
  settings_printer,
  settings_tools,
  settings_data,
  settings_privacy,
  settings_about,
  imprint,
  dev,
  faq,
  changelog,
  talker_logscreen,
  supportDev,
  supportDev_detour,
  supportDev_benefits,
  tool,
  tool_beltTuner,
  tool_bedMesh,
  graph,
  fileManager_explorer,
  fileManager_exlorer_search,
  fileManager_exlorer_move,
  fileManager_exlorer_gcodeDetail,
  fileManager_exlorer_editor,
  fileManager_exlorer_videoPlayer,
  fileManager_exlorer_imageViewer,
  fileManager_fleetPrint,
}

@riverpod
Future<String> initialRoute(Ref ref) async {
  ref.keepAlive();
  SettingService settingService = ref.watch(settingServiceProvider);

  if (!settingService.readBool(AppSettingKeys.overviewIsHomescreen)) {
    return '/';
  }
  int printerCnt = await ref.watch(allMachinesProvider.selectAsync((data) => data.length));

  if (printerCnt > 1) {
    return '/overview';
  }
  return '/';
}

GoRouter goRouterImpl(Ref ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: ref.watch(initialRouteProvider).requireValue,
    debugLogDiagnostics: false,
    observers: [
      FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance),
      GoTransition.observer,
      MobilerakerRouteObserver('Main'),
    ],

    // redirect: (state) {
    //
    //   return null;
    // },
    // refreshListenable: GoRouterRefreshStream(authRepository.authStateChanges()),
    routes: [
      // All top-level destinations reachable via the navigation rail/drawer. Switching between them only replaces
      // the shell's nested Navigator content (see RailDestinationPage for the tablet transition). On tablets the shell
      // hosts the app bar, drawer and rail provided by the current page's RailScaffold, so only the bodies animate.
      // Sub-routes shown next to the rail use railSubPage (push transition of the body only), sub-routes that should
      // cover the shell (details, fullscreen dialogs, ...) use the root navigator.
      ShellRoute(
        builder: (context, state, child) => NavigationRailShell(child: child),
        routes: [
          GoRoute(
            path: '/',
            name: AppRoute.dashBoard.name,
            pageBuilder: railDestination(ref, (context, state) => const CustomizableDashboardPage()),
          ),
          GoRoute(
            path: '/overview',
            name: AppRoute.overview.name,
            pageBuilder: railDestination(ref, (context, state) => const OverviewPage()),
          ),
          GoRoute(
            path: '/printer-groups',
            name: AppRoute.printerGroups.name,
            builder: (context, state) => const PrinterGroupsPage(),
            routes: [
              GoRoute(
                path: 'edit',
                parentNavigatorKey: rootNavigatorKey,
                name: AppRoute.printerGroupEdit.name,
                builder: (context, state) => PrinterGroupEditPage(group: state.extra as PrinterGroup?),
              ),
              GoRoute(
                path: 'console',
                parentNavigatorKey: rootNavigatorKey,
                name: AppRoute.groupConsole.name,
                builder: (context, state) => GroupConsolePage(group: state.extra as PrinterGroup),
              ),
            ],
          ),
          GoRoute(
            path: '/files/:path',
            name: AppRoute.fileManager_explorer.name,
            pageBuilder: railDestination(
              ref,
              (context, state) =>
                  FileManagerPage(filePath: state.pathParameters['path']!, folder: state.extra as Folder?),
              // Only the root folder is a rail destination, sub folders are pushed and keep the regular transition.
              railTransitionWhen: (state) => !state.pathParameters['path']!.contains('/'),
            ),
            routes: [
              GoRoute(
                path: 'search',
                parentNavigatorKey: rootNavigatorKey,
                name: AppRoute.fileManager_exlorer_search.name,
                builder: (context, state) => FileManagerSearchPage(
                  machineUUID: state.uri.queryParameters['machineUUID']!,
                  path: state.pathParameters['path']!,
                ),
                pageBuilder: GoTransitions.fullscreenDialog,
              ),
              GoRoute(
                path: 'move',
                parentNavigatorKey: rootNavigatorKey,
                name: AppRoute.fileManager_exlorer_move.name,
                builder: (context, state) => MoveFileDestinationPage(
                  machineUUID: state.uri.queryParameters['machineUUID']!,
                  path: state.pathParameters['path']!,
                  submitLabel: state.uri.queryParameters['submitLabel']!,
                ),
                pageBuilder: (context, state) {
                  final path = state.pathParameters['path'] as String;
                  final parts = path.split('/');

                  if (parts.length > 1) {
                    return GoTransitions.theme(context, state);
                  }

                  return GoTransitions.fullscreenDialog(context, state);
                },
              ),
              GoRoute(
                path: 'gcode-preview',
                parentNavigatorKey: rootNavigatorKey,
                name: ProRoutes.fileManager_exlorer_gcodePreview.name,
                builder: (context, state) => GCodePreviewPage(
                  machineUUID: state.uri.queryParameters['machineUUID']!,
                  file: state.extra as GCodeFile,
                  live: state.uri.queryParameters['live'] == 'true',
                ),
                pageBuilder: GoTransitions.fullscreenDialog,
              ),
              GoRoute(
                path: 'gcode-details',
                parentNavigatorKey: rootNavigatorKey,
                name: AppRoute.fileManager_exlorer_gcodeDetail.name,
                builder: (context, state) => GCodeFileDetailPage(gcodeFile: state.extra! as GCodeFile),
              ),
              GoRoute(
                path: 'editor',
                parentNavigatorKey: rootNavigatorKey,
                name: AppRoute.fileManager_exlorer_editor.name,
                builder: (context, state) => ConfigFileDetailPage(
                  machineUUID: state.uri.queryParameters['machineUUID']!,
                  file: state.extra! as GenericFile,
                ),
              ),
              GoRoute(
                path: 'video-player',
                parentNavigatorKey: rootNavigatorKey,
                name: AppRoute.fileManager_exlorer_videoPlayer.name,
                builder: (context, state) => VideoPlayerPage(state.extra! as GenericFile),
              ),
              GoRoute(
                path: 'image-viewer',
                parentNavigatorKey: rootNavigatorKey,
                name: AppRoute.fileManager_exlorer_imageViewer.name,
                builder: (context, state) => ImageFilePage(state.extra! as GenericFile),
              ),
              GoRoute(
                path: 'fleet-print',
                parentNavigatorKey: rootNavigatorKey,
                name: AppRoute.fileManager_fleetPrint.name,
                builder: (context, state) => FleetPrintPage(args: state.extra! as FleetPrintArgs),
                pageBuilder: GoTransitions.fullscreenDialog,
              ),
            ],
          ),
          GoRoute(
            path: '/setting',
            name: AppRoute.settings.name,
            pageBuilder: railDestination(ref, (context, state) => const SettingPage()),
            routes: [
              _settingsCategoryRoute('general', AppRoute.settings_general),
              _settingsCategoryRoute(
                'appearance',
                AppRoute.settings_appearance,
                routes: [
                  GoRoute(
                    path: 'themes',
                    parentNavigatorKey: rootNavigatorKey,
                    name: AppRoute.settings_appearance_customThemes.name,
                    builder: (context, state) => const CustomThemesPage(),
                    routes: [
                      GoRoute(
                        path: 'new',
                        parentNavigatorKey: rootNavigatorKey,
                        name: AppRoute.settings_appearance_customThemeNew.name,
                        builder: (context, state) => const CustomThemeEditorPage(),
                        pageBuilder: GoTransitions.fullscreenDialog,
                      ),
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: rootNavigatorKey,
                        name: AppRoute.settings_appearance_customThemeEdit.name,
                        builder: (context, state) => CustomThemeEditorPage(initialPack: state.extra as CustomThemePack),
                        pageBuilder: GoTransitions.fullscreenDialog,
                      ),
                    ],
                  ),
                ],
              ),
              _settingsCategoryRoute('printer', AppRoute.settings_printer),
              _settingsCategoryRoute(
                'notifications',
                AppRoute.settings_notification,
                path: 'notification',
                routes: [
                  GoRoute(
                    path: 'device',
                    name: AppRoute.settings_notification_device.name,
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (context, state) => MachineNotificationSettingsPage(machine: state.extra as Machine),
                  ),
                ],
              ),
              _settingsCategoryRoute('tools', AppRoute.settings_tools),
              _settingsCategoryRoute('data', AppRoute.settings_data),
              _settingsCategoryRoute('privacy', AppRoute.settings_privacy),
              _settingsCategoryRoute('about', AppRoute.settings_about),
            ],
          ),
          GoRoute(
            path: '/console',
            name: AppRoute.console.name,
            pageBuilder: railDestination(ref, (context, state) => const ConsolePage()),
          ),
          GoRoute(
            path: '/history',
            name: AppRoute.history.name,
            pageBuilder: railDestination(ref, (context, state) => const HistoryPage()),
            routes: [
              GoRoute(
                path: 'job',
                parentNavigatorKey: rootNavigatorKey,
                name: AppRoute.history_job.name,
                builder: (context, state) => switch (state.extra) {
                  [String machineUUID, HistoricalPrintJob job, List<HistoricalPrintJob> fileJobs] => HistoryJobPage(
                    machineUUID: machineUUID,
                    job: job,
                    fileJobs: fileJobs,
                  ),
                  _ => throw ArgumentError('Invalid state.extra for history-job route'),
                },
              ),
            ],
          ),
          GoRoute(
            path: '/updates',
            name: AppRoute.updates.name,
            pageBuilder: railDestination(ref, (context, state) => const UpdateManagerPage()),
          ),
          GoRoute(
            path: '/faq',
            name: AppRoute.faq.name,
            pageBuilder: railDestination(
              ref,
              (context, state) => MarkDownPage(
                title: tr('pages.faq.title'),
                mdRoot: Uri.parse('https://raw.githubusercontent.com/Clon1998/mobileraker/master/docs/faq.md'),
                mdHuman: Uri.parse('https://github.com/Clon1998/mobileraker/blob/master/docs/faq.md'),
              ),
            ),
          ),
          GoRoute(
            path: '/changelog',
            name: AppRoute.changelog.name,
            pageBuilder: railDestination(
              ref,
              (context, state) => MarkDownPage(
                title: tr('pages.changelog.title'),
                mdRoot: Uri.parse('https://raw.githubusercontent.com/Clon1998/mobileraker/master/docs/changelog.md'),
                mdHuman: Uri.parse('https://github.com/Clon1998/mobileraker/blob/master/docs/changelog.md'),
                topWidget: Center(
                  child: NoticeCard(
                    severity: NoticeSeverity.info,
                    margin: const EdgeInsets.all(4),
                    icon: const Icon(FontAwesome.code_fork),
                    title: const Text('components.app_version_display.installed_version').tr(),
                    body: const AppVersionText(prefix: 'Mobileraker'),
                  ),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/paywall',
            name: AppRoute.supportDev.name,
            pageBuilder: railDestination(ref, (context, state) => _paywallPage(state)),
          ),
          GoRoute(
            path: '/dev',
            name: AppRoute.dev.name,
            pageBuilder: railDestination(ref, (context, state) => DevPage()),
          ),
          GoRoute(
            path: '/tool',
            name: AppRoute.tool.name,
            pageBuilder: railDestination(ref, (context, state) => const ToolPage()),
            routes: [
              GoRoute(
                path: 'belt-tuner',
                parentNavigatorKey: rootNavigatorKey,
                name: AppRoute.tool_beltTuner.name,
                builder: (context, state) => const BeltTuner(),
              ),
              GoRoute(
                path: 'bed-mesh',
                name: AppRoute.tool_bedMesh.name,
                parentNavigatorKey: rootNavigatorKey,
                builder: (context, state) => BedMeshPage(args: state.extra as BedMeshPageArgs),
                pageBuilder: GoTransitions.zoom.withBackGesture.build(
                  settings: const GoTransitionSettings(fullscreenDialog: true),
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/spoolman',
            name: ProRoutes.spoolman.name,
            pageBuilder: railDestination(ref, (context, state) => const SpoolmanPage()),
            routes: [
              GoRoute(
                path: 'details/spool',
                parentNavigatorKey: rootNavigatorKey,
                name: ProRoutes.spoolman_details_spool.name,
                builder: (context, state) => switch (state.extra) {
                  [String machineUUID, GetSpool spool] => SpoolDetailPage(spool: spool, machineUUID: machineUUID),
                  _ => throw ArgumentError('Invalid state.extra for spool-details route'),
                },
              ),
              GoRoute(
                path: 'details/filament',
                parentNavigatorKey: rootNavigatorKey,
                name: ProRoutes.spoolman_details_filament.name,
                builder: (context, state) => switch (state.extra) {
                  [String machineUUID, GetFilament filament] => FilamentDetailPage(
                    filament: filament,
                    machineUUID: machineUUID,
                  ),
                  _ => throw ArgumentError('Invalid state.extra for spool-details route'),
                },
              ),
              GoRoute(
                path: 'details/vendor',
                parentNavigatorKey: rootNavigatorKey,
                name: ProRoutes.spoolman_details_vendor.name,
                builder: (context, state) => switch (state.extra) {
                  [String machineUUID, GetVendor vendor] => VendorDetailPage(vendor: vendor, machineUUID: machineUUID),
                  _ => throw ArgumentError('Invalid state.extra for spool-details route'),
                },
              ),
              GoRoute(
                path: 'create/spool',
                parentNavigatorKey: rootNavigatorKey,
                name: ProRoutes.spoolman_form_spool.name,
                builder: (context, state) => switch (state.extra) {
                  [String machineUUID] => SpoolFormPage(machineUUID: machineUUID),
                  [String machineUUID, GetSpool spool] => SpoolFormPage(
                    machineUUID: machineUUID,
                    initialSpool: spool,
                    isCopy: state.uri.queryParameters['isCopy'] == 'true',
                  ),
                  [String machineUUID, GetFilament filament] => SpoolFormPage(
                    machineUUID: machineUUID,
                    initialFilament: filament,
                  ),
                  _ => throw ArgumentError('Invalid state.extra for spool-details route'),
                },
                pageBuilder: GoTransitions.fullscreenDialog,
              ),
              GoRoute(
                path: 'create/filament',
                parentNavigatorKey: rootNavigatorKey,
                name: ProRoutes.spoolman_form_filament.name,
                builder: (context, state) => switch (state.extra) {
                  [String machineUUID] => FilamentFormPage(machineUUID: machineUUID),
                  [String machineUUID, GetFilament filament] => FilamentFormPage(
                    machineUUID: machineUUID,
                    initialFilament: filament,
                    isCopy: state.uri.queryParameters['isCopy'] == 'true',
                  ),
                  [String machineUUID, GetVendor vendor] => FilamentFormPage(
                    machineUUID: machineUUID,
                    initialVendor: vendor,
                  ),
                  _ => throw ArgumentError('Invalid state.extra for spool-details route'),
                },
                pageBuilder: GoTransitions.fullscreenDialog,
              ),
              GoRoute(
                path: 'create/vendor',
                parentNavigatorKey: rootNavigatorKey,
                name: ProRoutes.spoolman_form_vendor.name,
                builder: (context, state) => switch (state.extra) {
                  [String machineUUID] => VendorFormPage(machineUUID: machineUUID),
                  [String machineUUID, GetVendor vendor] => VendorFormPage(
                    machineUUID: machineUUID,
                    vendor: vendor,
                    isCopy: state.uri.queryParameters['isCopy'] == 'true',
                  ),
                  _ => throw ArgumentError('Invalid state.extra for spool-details route'),
                },
                pageBuilder: GoTransitions.fullscreenDialog,
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: '/qrScanner', name: AppRoute.qrScanner.name, builder: (context, state) => const QrScannerPage()),
      GoRoute(
        path: '/fullcam',
        name: AppRoute.fullCam.name,
        builder: (context, state) {
          Map<String, dynamic> b = state.extra as Map<String, dynamic>;
          return FullCamPage(b['machine'], b['selectedCam']);
        },
      ),
      // The paywall on the root navigator, for locked features on pages outside the shell (see pushPaywall).
      GoRoute(
        path: '/supporter',
        name: AppRoute.supportDev_detour.name,
        builder: (context, state) => _paywallPage(state),
      ),
      // On the root navigator, so both paywall routes can push it.
      GoRoute(
        path: '/supporter-benefits',
        name: AppRoute.supportDev_benefits.name,
        pageBuilder: GoTransitions.fullscreenDialog,
        builder: (context, state) => const SupporterBenefitsPage(),
      ),
      GoRoute(
        path: '/graph',
        name: AppRoute.graph.name,
        builder: (context, state) => GraphPage(machineUUID: state.uri.queryParameters['machineUUID']!),
        pageBuilder: GoTransitions.fullscreenDialog,
      ),
      GoRoute(
        path: '/printer',
        builder: (_, __) => const SizedBox(),
        routes: [
          printerEditRoute(),
          GoRoute(path: 'add', name: AppRoute.printerAdd.name, builder: (context, state) => const PrinterAddPage()),
        ],
      ),
      GoRoute(path: '/imprint', name: AppRoute.imprint.name, builder: (context, state) => const ImprintPage()),
      GoRoute(path: '/talker', name: AppRoute.talker_logscreen.name, builder: (context, state) => LogPage()),
      ShellRoute(
        observers: [MobilerakerRouteObserver('SheetShell')],
        pageBuilder: (context, state, child) {
          // Use ModalSheetPage to show a modal sheet.
          return ModalSheetPage(
            name: 'BottomSheetModalSheet',
            // transitionDuration: const Duration(milliseconds: 3000),
            swipeDismissible: true,
            viewportBuilder: (context, child) {
              return SheetViewport(
                padding: EdgeInsets.only(
                  top: MediaQuery.viewPaddingOf(context).top,
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                // The child is the widget built by the builder callback.
                child: child,
              );
            },
            child: PagedSheet(
              decoration: MaterialSheetDecoration(
                size: SheetSize.stretch,
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                clipBehavior: Clip.antiAlias,
              ),
              navigator: Builder(
                builder: (context) {
                  // Lets the bottom sheet service wait for a closing sheet before it pushes the next one.
                  BottomSheetServiceImpl.trackSheetRoute(ModalRoute.of(context));
                  return ConstrainedBox(constraints: const BoxConstraints(maxWidth: 500), child: child);
                },
              ),
            ),
          );
        },
        routes: BottomSheetServiceImpl.routes,
      ),
    ],
    // errorBuilder: (context, state) => const NotFoundScreen(),
  );
}

/// A settings category page next to the rail. The route's extra may name an entry to scroll to, e.g. from a search
/// result.
/// The printer settings: the hub, one page per section and one per item (webcam, preset, macro group), below
/// `/printer`. Its own function so the widget tests use the same routes.
GoRoute printerEditRoute() => GoRoute(
  path: ':machineUUID/edit',
  name: AppRoute.printerEdit.name,
  builder: (context, state) => PrinterEditPage(machineUUID: state.pathParameters['machineUUID']!),
  routes: [
    GoRoute(
      path: ':section',
      name: AppRoute.printerEdit_section.name,
      builder: (context, state) => PrinterEditSectionPage(
        machineUUID: state.pathParameters['machineUUID']!,
        section: PrinterEditSection.values.byName(state.pathParameters['section']!),
      ),
      routes: [
        GoRoute(
          path: ':item',
          name: AppRoute.printerEdit_item.name,
          builder: (context, state) => PrinterEditItemPage(
            machineUUID: state.pathParameters['machineUUID']!,
            section: PrinterEditSection.values.byName(state.pathParameters['section']!),
            itemId: state.pathParameters['item']!,
          ),
        ),
      ],
    ),
  ],
);

GoRoute _settingsCategoryRoute(String categoryId, AppRoute route, {String? path, List<RouteBase> routes = const []}) {
  return GoRoute(
    path: path ?? categoryId,
    name: route.name,
    pageBuilder: railSubPage(
      (context, state) => SettingsCategoryPage(categoryId: categoryId, focusEntryId: state.extra as String?),
    ),
    routes: routes,
  );
}

/// The paywall, opened with the perk of the `feature` query parameter.
Widget _paywallPage(GoRouterState state) {
  final page = PaywallPage(perk: SupporterPerk.tryParse(state.uri.queryParameters['feature']));
  // Debug builds always count as Supporter; the dev page's paywall gallery previews the other view.
  if (kDebugMode && state.uri.queryParameters[paywallDebugAsNonSupporterParam] == 'true') {
    return ProviderScope(
      overrides: [
        isSupporterProvider.overrideWithValue(false),
        isSupporterAsyncProvider.overrideWithValue(const AsyncData(false)),
      ],
      child: page,
    );
  }
  final debugStatus = kDebugMode ? state.uri.queryParameters[paywallDebugSupporterParam] : null;
  if (debugStatus != null && debugSupporterStatuses.containsKey(debugStatus)) {
    return ProviderScope(
      overrides: [
        supporterStatusProvider.overrideWithValue(debugSupporterStatuses[debugStatus]),
        paywallDebugFakeSaleProvider.overrideWithValue(debugStatus == 'sale'),
      ],
      child: page,
    );
  }
  return page;
}
