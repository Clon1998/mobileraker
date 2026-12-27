/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/dto/update_manager/updater_info.dart';
import 'package:common/data/model/hive/dashboard_layout.dart';
import 'package:common/service/app_router.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/ui/bottomsheet/confirmation_bottom_sheet.dart';
import 'package:common/util/extensions/build_context_extension.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:common/ui/bottomsheet/action_bottom_sheet.dart';
import 'package:mobileraker/ui/components/bottomsheet/graph_settings_sheet.dart';
import 'package:mobileraker/ui/components/bottomsheet/macros_bottom_sheet.dart';
import 'package:mobileraker/ui/components/bottomsheet/manage_services_bottom_sheet.dart';
import 'package:mobileraker/ui/components/bottomsheet/power_devices_bottom_sheet.dart';
import 'package:mobileraker/ui/components/bottomsheet/select_file_bottom_sheet.dart';
import 'package:common/ui/bottomsheet/settings_bottom_sheet.dart';
import 'package:common/ui/bottomsheet/sort_mode_bottom_sheet.dart';
import 'package:mobileraker/ui/components/bottomsheet/update_log_bottom_sheet.dart';
import 'package:mobileraker/ui/components/bottomsheet/update_recover_bottom_sheet.dart';
import 'package:mobileraker_pro/mmu/ui/sheets/mmu_actions_sheet.dart';
import 'package:mobileraker_pro/mmu/ui/sheets/mmu_gate_sheet.dart';
import 'package:mobileraker_pro/mmu/ui/sheets/mmu_status_sheet.dart';
import 'package:mobileraker_pro/mmu/ui/sheets/mmu_endless_spool_sheet.dart';
import 'package:mobileraker_pro/mmu/ui/sheets/mmu_tool_map_sheet.dart';
import 'package:mobileraker_pro/mmu/ui/sheets/mmu_recovery_sheet.dart';
import 'package:mobileraker_pro/ads/coddy/ui/about_coddy_ad_sheet.dart';
import 'package:mobileraker_pro/job_queue/ui/job_queue_sheet.dart';
import 'package:mobileraker_pro/service/ui/pro_sheet_type.dart';
import 'package:mobileraker_pro/spoolman/ui/select_spoolman_sheet.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

import 'package:common/ui/bottomsheet/color_picker_sheet.dart';
import '../../ui/components/bottomsheet/dashboard_cards_sheet.dart';
import '../../ui/components/bottomsheet/dashboard_layout_sheet.dart';
import '../../ui/components/bottomsheet/macro_group/macro_settings_bottom_sheet.dart';
import '../../ui/components/bottomsheet/macro_group/manage_macro_group_macros_bottom_sheet.dart';
import '../../ui/components/bottomsheet/non_printing_bottom_sheet.dart';
import '../../ui/components/bottomsheet/remote_connection/add_remote_connection_bottom_sheet.dart';
import '../../ui/components/bottomsheet/remote_connection/add_remote_connection_bottom_sheet_controller.dart';
import 'package:common/ui/bottomsheet/selection_bottom_sheet.dart';
import '../../ui/components/bottomsheet/supporter_perk_bottom_sheet.dart';
import '../../ui/components/bottomsheet/user_bottom_sheet.dart';

enum SheetType implements BottomSheetIdentifierMixin {
  nonPrintingMenu,
  manageMachineServices,
  addRemoteCon,
  manageMacroGroupMacros,
  macroSettings,
  userManagement,
  dashboardCards,
  dashobardLayout,
  graphSettings,
  selectPrintJob,
  macros,
  updateRecover,
  updateLog,
  powerDevices,
  supporterPerk,
}

BottomSheetService bottomSheetServiceImpl(Ref ref) => BottomSheetServiceImpl(ref);

class BottomSheetServiceImpl implements BottomSheetService {
  BottomSheetServiceImpl(this.ref);

  final Ref ref;

  // SheetContentScaffold -> SafeAreas its content but body will never go under the SystemUI
  // Nothing -> No safe area, content will go under the SystemUI
  // ListView -> Automatically adds safe area padding to its content. This ensures that the content can be scrolled behind the SystemUI but if bottom reached no systemUI will cover the list

  /// The modal route of the sheet shown last. The sheet shell route reports it through [trackSheetRoute].
  static ModalRoute<dynamic>? _lastSheetRoute;

  /// Called by the sheet shell route with the modal route that hosts the sheets.
  static void trackSheetRoute(ModalRoute<dynamic>? route) {
    if (route != null) _lastSheetRoute = route;
  }

  /// Set from a [show] call until the end of the frame that pushes its sheet, before the sheet's barrier is on
  /// screen. A second tap in that time would push a second sheet into the same modal.
  static bool _showPending = false;

  static List<RouteBase> get routes => [
    GoRoute(
      name: SheetType.nonPrintingMenu.name,
      path: '/sheet/non-printing',
      pageBuilder: (context, state) => PagedSheetPage(key: state.pageKey, child: NonPrintingBottomSheet()),
      routes: [
        GoRoute(
          name: SheetType.manageMachineServices.name,
          path: 'manage-services',
          pageBuilder: (context, state) => PagedSheetPage(
            scrollConfiguration: const SheetScrollConfiguration(),
            key: state.pageKey,
            child: ManageServicesBottomSheet(),
          ),
        ),
      ],
    ),
    GoRoute(
      name: CommonSheetType.confirm.name,
      path: '/sheet/confirm',
      pageBuilder: (context, state) {
        assert(state.extra is ConfirmationBottomSheetArgs, 'Invalid extra data for ConfirmationBottomSheetArgs');

        // SheetContentScaffold
        return PagedSheetPage(
          key: state.pageKey,
          name: state.name,
          child: ConfirmationBottomSheet(args: state.extra as ConfirmationBottomSheetArgs),
        );
      },
    ),
    GoRoute(
      name: ProSheetType.jobQueueMenu.name,
      path: '/sheet/job-queue',
      pageBuilder: (context, state) {
        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: const JobQueueBottomSheet(),
        );
      },
    ),
    for (final (type, path) in [
      (ProSheetType.mmuActions, '/sheet/mmu-actions'),
      (ProSheetType.mmuRecovery, '/sheet/mmu-recovery'),
      (ProSheetType.mmuToolMap, '/sheet/mmu-tool-map'),
      (ProSheetType.mmuEndlessSpool, '/sheet/mmu-endless-spool'),
      (ProSheetType.mmuStatus, '/sheet/mmu-status'),
    ])
      GoRoute(
        name: type.name,
        path: path,
        pageBuilder: (context, state) {
          assert(state.extra is String, 'Invalid extra data for String');
          final machineUUID = state.extra as String;
          return PagedSheetPage(
            scrollConfiguration: const SheetScrollConfiguration(),
            key: state.pageKey,
            name: state.name,
            child: switch (type) {
              ProSheetType.mmuRecovery => MmuRecoverySheet(machineUUID: machineUUID),
              ProSheetType.mmuToolMap => MmuToolMapSheet(machineUUID: machineUUID),
              ProSheetType.mmuEndlessSpool => MmuEndlessSpoolSheet(machineUUID: machineUUID),
              ProSheetType.mmuStatus => MmuStatusSheet(machineUUID: machineUUID),
              _ => MmuActionsSheet(machineUUID: machineUUID),
            },
          );
        },
      ),
    GoRoute(
      name: ProSheetType.mmuGate.name,
      path: '/sheet/mmu-gate',
      pageBuilder: (context, state) {
        assert(state.extra is MmuGateSheetArgs, 'Invalid extra data for MmuGateSheetArgs');
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: MmuGateSheet(args: state.extra as MmuGateSheetArgs),
        );
      },
    ),
    GoRoute(
      name: ProSheetType.aboutCoddyAd.name,
      path: '/sheet/about-coddy-ad',
      pageBuilder: (context, state) =>
          PagedSheetPage(key: state.pageKey, name: state.name, child: const AboutCoddyAdSheet()),
    ),
    GoRoute(
      name: SheetType.addRemoteCon.name,
      path: '/sheet/add-remote-connection',
      pageBuilder: (context, state) {
        assert(state.extra is AddRemoteConnectionSheetArgs, 'Invalid extra data for AddRemoteConnectionSheetArgs');
        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: AddRemoteConnectionBottomSheet(args: state.extra as AddRemoteConnectionSheetArgs),
        );
      },
    ),
    GoRoute(
      name: SheetType.manageMacroGroupMacros.name,
      path: '/sheet/manage-macro-group-macros',
      pageBuilder: (context, state) {
        assert(
          state.extra is ManageMacroGroupMacrosBottomSheetArguments,
          'Invalid extra data for ManageMacroGroupMacrosBottomSheetArguments',
        );
        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: ManageMacroGroupMacrosBottomSheet(
            arguments: state.extra as ManageMacroGroupMacrosBottomSheetArguments,
          ),
        );
      },
    ),
    GoRoute(
      name: SheetType.macroSettings.name,
      path: '/sheet/macro-settings',
      pageBuilder: (context, state) => PagedSheetPage(
        scrollConfiguration: const SheetScrollConfiguration(),
        key: state.pageKey,
        name: state.name,
        child: MacroSettingsBottomSheet(args: state.extra as MacroSettingsSheetArgs),
      ),
    ),
    GoRoute(
      name: SheetType.userManagement.name,
      path: '/sheet/user-management',
      pageBuilder: (context, state) {
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: const UserBottomSheet(),
        );
      },
    ),
    GoRoute(
      name: ProSheetType.selectSpoolman.name,
      path: '/sheet/select-spoolman',
      pageBuilder: (context, state) {
        assert(
          state.extra is String || state.extra is SelectSpoolmanSheetArgs,
          'Invalid extra data for String or SelectSpoolmanSheetArgs',
        );

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: switch (state.extra) {
            final SelectSpoolmanSheetArgs args => SelectSpoolmanSheet.pick(args),
            _ => SelectSpoolmanSheet(machineUUID: state.extra as String),
          },
        );
      },
    ),
    GoRoute(
      name: SheetType.dashboardCards.name,
      path: '/sheet/dashboard-cards',
      pageBuilder: (context, state) {
        assert(state.extra is String, 'Invalid extra data for String');

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          initialOffset: SheetOffset(context.isCompact ? 0.6 : 1),
          // Configure initial offset
          child: DashboardCardsBottomSheet(machineUUID: state.extra as String),
        );
      },
    ),
    GoRoute(
      name: SheetType.dashobardLayout.name,
      path: '/sheet/dashboard-layout',
      pageBuilder: (context, state) {
        assert(state.extra is DashboardLayout, 'Invalid extra data for DashboardLayout');

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: DashboardLayoutBottomSheet(
            machineUUID: state.uri.queryParameters['machineUUID']!,
            currentLayout: state.extra as DashboardLayout,
          ),
        );
      },
    ),
    GoRoute(
      name: CommonSheetType.sortMode.name,
      path: '/sheet/sort-mode',
      pageBuilder: (context, state) {
        assert(state.extra is SortModeSheetArgs, 'Invalid extra data for SortModeSheetArgs');

        // ListView for padding handling
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: SortModeBottomSheet(arguments: state.extra as SortModeSheetArgs),
        );
      },
    ),
    GoRoute(
      name: CommonSheetType.actions.name,
      path: '/sheet/actions',
      pageBuilder: (context, state) {
        assert(state.extra is ActionBottomSheetArgs, 'Invalid extra data for ActionBottomSheetArgs');

        // ListView for padding handling
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: ActionBottomSheet(arguments: state.extra as ActionBottomSheetArgs),
        );
      },
    ),
    GoRoute(
      name: CommonSheetType.selections.name,
      path: '/sheet/selections',
      pageBuilder: (context, state) {
        assert(state.extra is SelectionBottomSheetArgs, 'Invalid extra data for SelectionBottomSheetArgs');

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          name: state.name,
          child: SelectionBottomSheet(arguments: state.extra as SelectionBottomSheetArgs),
        );
      },
    ),
    GoRoute(
      name: CommonSheetType.colorPicker.name,
      path: '/sheet/color-picker',
      pageBuilder: (context, state) {
        assert(state.extra is ColorPickerSheetArgs?, 'Invalid extra data for ColorPickerSheetArgs');

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: ColorPickerSheet(args: state.extra as ColorPickerSheetArgs?),
        );
      },
    ),
    GoRoute(
      name: SheetType.graphSettings.name,
      path: '/sheet/graph-settings',
      pageBuilder: (context, state) {
        // assert(state.extra is String?, 'Invalid extra data for String');

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: GraphSettingsSheet(machineUUID: state.extra as String),
        );
      },
    ),
    GoRoute(
      name: SheetType.selectPrintJob.name,
      path: '/sheet/select-print-job',
      pageBuilder: (context, state) {
        assert(state.extra is SelectFileBottomSheetArgs, 'Invalid extra data for SelectFileBottomSheetArgs');

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          // initialOffset: SheetOffset(0.7),
          key: state.pageKey,
          name: state.name,
          child: SelectFileBottomSheet(args: state.extra as SelectFileBottomSheetArgs),
        );
      },
    ),
    GoRoute(
      name: SheetType.macros.name,
      path: '/sheet/macros',
      pageBuilder: (context, state) {
        assert(state.extra is MacrosBottomSheetArgs, 'Invalid extra data for MacrosBottomSheetArgs');

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: MacrosBottomSheet(args: state.extra as MacrosBottomSheetArgs),
        );
      },
    ),
    GoRoute(
      name: CommonSheetType.changeSettings.name,
      path: '/sheet/settings',
      pageBuilder: (context, state) {
        assert(state.extra is SettingsBottomSheetArgs, 'Invalid extra data for SettingsBottomSheetArgs: ${state.extra.runtimeType}');

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: SettingsBottomSheet(arguments: state.extra as SettingsBottomSheetArgs),
        );
      },
    ),
    GoRoute(
      name: SheetType.updateRecover.name,
      path: '/sheet/update-recover',
      pageBuilder: (context, state) {
        assert(state.extra is UpdaterInfo, 'Invalid extra data for UpdaterInfo');

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: UpdateRecoverBottomSheet(updater: state.extra as UpdaterInfo),
        );
      },
    ),
    GoRoute(
      name: SheetType.supporterPerk.name,
      path: '/sheet/supporter-perk',
      pageBuilder: (context, state) {
        assert(state.extra is SupporterPerkSheetArgs, 'Invalid extra data for SupporterPerkSheetArgs');

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: SupporterPerkBottomSheet(args: state.extra as SupporterPerkSheetArgs),
        );
      },
    ),
    GoRoute(
      name: SheetType.updateLog.name,
      path: '/sheet/update-log',
      pageBuilder: (context, state) {
        assert(state.extra is String, 'Invalid extra data for String');

        // SheetContentScaffold, the log scrolls on its own
        return PagedSheetPage(
          key: state.pageKey,
          name: state.name,
          child: UpdateLogBottomSheet(machineUUID: state.extra as String),
        );
      },
    ),
    GoRoute(
      name: SheetType.powerDevices.name,
      path: '/sheet/power-devices',
      pageBuilder: (context, state) {
        assert(state.extra is String, 'Invalid extra data for String');

        // SheetContentScaffold
        return PagedSheetPage(
          scrollConfiguration: const SheetScrollConfiguration(),
          key: state.pageKey,
          name: state.name,
          child: PowerDevicesBottomSheet(machineUUID: state.extra as String),
        );
      },
    ),
  ];

  @override
  final Map<BottomSheetIdentifierMixin, Widget Function(BuildContext, Object?)> availableSheets = {};

  @override
  Future<BottomSheetResult> show(BottomSheetConfig config) async {
    final goRouter = ref.read(goRouterProvider);

    if (_showPending) return BottomSheetResult.dismissed();
    _showPending = true;

    // All sheets share the shell route's navigator, whose GlobalKey go_router creates once. Pushing a sheet while the
    // previous one still plays its close animation moves that navigator into the new sheet, which breaks it for every
    // later sheet. So wait until the closing sheet's route is disposed. A sheet that is still open (a sheet opened
    // from a sheet) is left alone.
    final previous = _lastSheetRoute;
    if (previous != null && !previous.isActive) {
      await previous.completed;
    }

    // talker.info('Showing bottom sheet: ${config.type} with scrollControlled: ${config.isScrollControlled}');

    final pushed = goRouter.pushNamed<BottomSheetResult>(config.type.name, extra: config.data);
    WidgetsBinding.instance.endOfFrame.whenComplete(() => _showPending = false);
    final result = await pushed;

    return result ?? BottomSheetResult.dismissed();
  }
}
