/*
 * Copyright (c) 2024-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'dart:io';

import 'package:common/common.dart';
import 'package:common/data/dto/files/folder.dart';
import 'package:common/data/dto/files/gcode_file.dart';
import 'package:common/data/dto/files/moonraker/file_item.dart';
import 'package:common/data/dto/files/remote_file_mixin.dart';
import 'package:common/data/dto/machine/print_state_enum.dart';
import 'package:common/data/enums/file_action_sheet_action_enum.dart';
import 'package:common/data/enums/gcode_file_action_sheet_action_enum.dart';
import 'package:common/data/model/file_destination_selection_result.dart';
import 'package:common/data/model/file_interaction_menu_event.dart';
import 'package:common/data/model/file_operation.dart';
import 'package:common/exceptions/file_fetch_exception.dart';
import 'package:common/exceptions/mobileraker_exception.dart';
import 'package:common/data/model/sheet_action_mixin.dart';
import 'package:common/network/json_rpc_client.dart';
import 'package:common/service/app_router.dart';
import 'package:common/service/machine_service.dart';
import 'package:common/service/moonraker/file_service.dart';
import 'package:common/service/moonraker/klippy_service.dart';
import 'package:common/service/moonraker/printer_service.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:common/util/logger.dart';
import 'package:common/util/misc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:go_router/go_router.dart';
import 'package:mobileraker_pro/job_queue/service/job_queue_service.dart';
import 'package:mobileraker_pro/service/ui/pro_routes.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:share_plus/share_plus.dart';

import '../../routing/app_router.dart';
import 'package:common/ui/bottomsheet/action_bottom_sheet.dart';
import '../../ui/components/dialog/text_input/text_input_dialog.dart';
import '../../ui/screens/files/components/remote_file_icon.dart';
import '../../ui/screens/files/fleet_print/fleet_print_controller.dart';
import 'dialog_service_impl.dart';

part 'file_interaction_service.g.dart';

final _zipDateFormat = DateFormat('yyyy-MM-dd_HH-mm-ss');

@riverpod
FileInteractionService fileInteractionService(Ref ref, String machineUUID) {
  return FileInteractionService(
    machineUUID,
    ref,
    ref.watch(bottomSheetServiceProvider),
    ref.watch(dialogServiceProvider),
    ref.watch(snackBarServiceProvider),
    ref.watch(fileServiceProvider(machineUUID)),
    ref.watch(jobQueueServiceProvider(machineUUID)),
    ref.watch(printerServiceProvider(machineUUID)),
    ref.watch(goRouterProvider),
    ref.watch(canUseProFeaturesProvider(machineUUID)),
  );
}

class FileInteractionService {
  final String _machineUUID;
  final Ref _ref;
  final BottomSheetService _bottomSheetService;
  final DialogService _dialogService;
  final SnackBarService _snackBarService;
  final FileService _fileService;
  final JobQueueService _jobQueueService;
  final PrinterService _printerService;
  final GoRouter _goRouter;

  final bool _isSupporter;

  const FileInteractionService(
    this._machineUUID,
    this._ref,
    this._bottomSheetService,
    this._dialogService,
    this._snackBarService,
    this._fileService,
    this._jobQueueService,
    this._printerService,
    this._goRouter,
    this._isSupporter,
  );

  Stream<FileInteractionMenuEvent> showFileActionMenu(
    RemoteFile file,
    Rect origin,
    String machineUUID, [
    List<String>? usedNames,
    bool useHero = true,
  ]) {
    // keepAlive() must be called synchronously here, not inside async*, because async* bodies
    // are lazy (only run on first subscription). By then the provider may already be
    // auto-disposed (caller uses ref.read, not ref.watch), making keepAlive() throw.
    final keepAlive = _ref.keepAlive();

    Stream<FileInteractionMenuEvent> inner() async* {
      try {
        yield* _showFileActionMenu(file, origin, machineUUID, usedNames, useHero);
      } finally {
        keepAlive.close();
      }
    }

    return inner();
  }

  Stream<FileInteractionMenuEvent> _showFileActionMenu(
    RemoteFile file,
    Rect origin,
    String machineUUID, [
    List<String>? usedNames,
    bool useHero = true,
  ]) async* {
    final printer = _ref.read(printerProvider(_machineUUID)).value;
    final canStartPrint =
        printer != null && printer.print.state != PrintState.printing && printer.print.state != PrintState.paused;
    final klippyReady = _ref.read(klipperProvider(_machineUUID)).value?.klippyCanReceiveCommands == true;
    final allMachines = await _ref.read(allMachinesProvider.future);
    final otherMachineCount = allMachines.where((m) => m.uuid != _machineUUID).length;

    final arg = ActionBottomSheetArgs(
      title: Tooltip(
        message: file.name,
        child: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      subtitle: switch (file) {
        Folder() => Text('@.upper:general.folder', maxLines: 1, overflow: TextOverflow.ellipsis).tr(),
        RemoteFile(fileExtension: final ext?) => Text(ext.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis),
        _ => null,
      },
      leading: SizedBox.square(
        dimension: 33,
        child: RemoteFileIcon(
          machineUUID: machineUUID,
          file: file,
          useHero: useHero,
          alignment: Alignment.centerLeft,
          imageBuilder: (BuildContext context, ImageProvider imageProvider) {
            return Container(
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(Radius.circular(7)),
                image: DecorationImage(image: imageProvider, fit: BoxFit.cover),
              ),
            );
          },
        ),
      ),
      actions: _getFileActions(file, canStartPrint, klippyReady, otherMachineCount),
    );

    talker.info('[FileInteractionService($_machineUUID)] showing file action menu for ${file.name}');

    final resp = await _bottomSheetService.show(BottomSheetConfig(type: CommonSheetType.actions, data: arg));

    talker.info('[FileInteractionService($_machineUUID)] file action menu response: $resp');
    if (!resp.confirmed) return;

    yield FileActionSelected(action: resp.data, files: [file]);
    await Future.delayed(kThemeAnimationDuration);
    yield* _handleFileAction(resp.data, file, origin, machineUUID, usedNames);
  }

  Stream<FileInteractionMenuEvent> showMultiFileActionMenu(
    List<RemoteFile> files,
    Rect origin,
    String machineUUID,
  ) async* {
    final gcodeFiles = files.whereType<GCodeFile>().toList();

    final arg = ActionBottomSheetArgs(
      title: Text(
        '${files.length} ${plural('pages.files.element', files.length)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        if (gcodeFiles.isNotEmpty) ...[GcodeFileSheetAction.addToQueue, DividerSheetAction.divider],
        FileSheetAction.zipFile,
        FileSheetAction.download,
        DividerSheetAction.divider,
        FileSheetAction.move,
        FileSheetAction.delete,
      ],
    );

    talker.info('[FileInteractionService($_machineUUID)] showing multi file action menu for ${files.length} files');

    final resp = await _bottomSheetService.show(BottomSheetConfig(type: CommonSheetType.actions, data: arg));

    talker.info('[FileInteractionService($_machineUUID)] multi file action menu response: $resp');
    if (!resp.confirmed) return;

    yield FileActionSelected(action: resp.data, files: files);
    await Future.delayed(kThemeAnimationDuration);
    yield* _handleMutliFileAction(resp.data, files, gcodeFiles, origin, machineUUID);
  }

  Stream<FileInteractionMenuEvent> showNewFileOptionsMenu(
    String parentPath,
    Rect origin,
    String machineUUID, [
    List<String> allowedTypes = const [],
    List<String>? usedNames,
  ]) async* {
    const args = ActionBottomSheetArgs(
      actions: [
        FileSheetAction.newFolder,
        FileSheetAction.newFile,
        DividerSheetAction.divider,
        FileSheetAction.uploadFile,
        FileSheetAction.uploadFiles,
      ],
    );

    final resp = await _bottomSheetService.show(BottomSheetConfig(type: CommonSheetType.actions, data: args));

    if (!resp.confirmed) return;

    yield FileActionSelected(action: resp.data, files: []);
    await Future.delayed(kThemeAnimationDuration);
    yield* _handleNewFileAction(resp.data, parentPath, origin, machineUUID, allowedTypes, usedNames);
  }

  //////////////////// ACTIONS ////////////////////

  Stream<FileInteractionMenuEvent> deleteFilesAction(List<RemoteFile> files) async* {
    if (files.isEmpty) return;
    String body;
    if (files.length == 1) {
      final file = files.first;
      body = tr(
        file is Folder ? 'dialogs.delete_folder.description' : 'dialogs.delete_file.description',
        args: [file.name],
      );
    } else {
      body = tr('dialogs.delete_files.description', args: [files.length.toString()]);
    }

    var dialogResponse = await _dialogService.showDangerConfirm(
      title: tr('dialogs.delete_folder.title'),
      body: body,
      actionLabel: tr('general.delete'),
    );

    if (dialogResponse?.confirmed == true) {
      // state = FilePageState.loading(state.path);

      yield FileOperationTriggered(action: FileSheetAction.delete, files: files);

      Future<void> delete(RemoteFile file) async {
        try {
          if (file is Folder) {
            await _fileService.deleteDirForced(file.absolutPath);
          } else {
            await _fileService.deleteFile(file.absolutPath);
          }
        } catch (e) {
          talker.warning('[FileInteractionService($_machineUUID)] Could not delete ${file.name}', e);
          _snackBarService.show(
            SnackBarConfig(type: SnackbarType.error, message: 'Could not delete ${file.name}.\n${_errorDetail(e)}'),
          );
        }
      }

      await Future.wait(files.map(delete));
    }
  }

  Stream<FileInteractionMenuEvent> renameFileAction(RemoteFile file, List<String>? usedNames) async* {
    usedNames ??= await _fileService.fetchDirectoryInfo(file.parentPath).then((e) => e.folderFileNames);
    // A copy, the list belongs to the caller.
    final otherNames = {...usedNames!}..remove(file.name);
    // The dialog asks for the name without the extension (it is the suffix), the used names have it.
    final extension = file.fileExtension?.let((it) => '.$it') ?? '';

    var dialogResponse = await _dialogService.show(
      DialogRequest(
        type: DialogType.textInput,
        title: file is Folder ? tr('dialogs.rename_folder.title') : tr('dialogs.rename_file.title'),
        actionLabel: tr('general.rename'),
        data: TextInputDialogArguments(
          initialValue: file.fileName,
          labelText: file is Folder ? tr('dialogs.rename_folder.label') : tr('dialogs.rename_file.label'),
          suffixText: file.fileExtension?.let((it) => '.$it'),
          validator: FormBuilderValidators.compose([
            FormBuilderValidators.required(),
            FormBuilderValidators.match(
              RegExp(r'^\w?[\w .-]*[\w-]$'),
              errorText: tr('pages.files.no_matches_file_pattern'),
            ),
            (String? value) =>
                value != null && otherNames.contains('$value$extension') ? tr('form_validators.file_name_in_use') : null,
          ]),
        ),
      ),
    );

    if (dialogResponse?.confirmed == true) {
      String newName = dialogResponse!.data;
      if (file.fileExtension != null) newName = '$newName.${file.fileExtension!}';
      if (newName == file.name) return;

      try {
        yield FileOperationTriggered(action: FileSheetAction.rename, files: [file]);
        await _fileService.moveFile(file.absolutPath, '${file.parentPath}/$newName');
      } catch (e) {
        talker.error('Could not perform rename.', e);
        _snackBarService.show(
          SnackBarConfig(type: SnackbarType.error, message: 'Could not rename File.\n${_errorDetail(e)}'),
        );
      }
    }
  }

  Stream<FileInteractionMenuEvent> moveFilesAction(List<RemoteFile> files) async* {
    if (files.isEmpty) return;
    // await _printerService.startPrintFile(file);
    var first = files.first;
    final res = await _goRouter.pushNamed(
      AppRoute.fileManager_exlorer_move.name,
      pathParameters: {'path': first.parentPath.split('/').first},
      queryParameters: {'machineUUID': _machineUUID, 'submitLabel': tr('pages.files.move_here')},
    );

    if (res case MoveHereFileDestinationResult(path: final String selectedPath)) {
      if (first.parentPath == selectedPath) return;
      final newPath = selectedPath;
      talker.info('[FileInteractionService($_machineUUID)] moving files to $selectedPath');

      final waitFor = <Future>[];
      for (var file in files) {
        final f = _fileService.moveFile(file.absolutPath, '$newPath/${file.name}');
        waitFor.add(f);
      }
      try {
        await Future.wait(waitFor);
        _snackBarService.show(
          SnackBarConfig(
            type: SnackbarType.info,
            title: tr('pages.files.file_operation.move_success.title'),
            message: tr('pages.files.file_operation.move_success.body', args: [newPath]),
          ),
        );
      } catch (e, s) {
        _onOperationError(e, s, 'move');
      }
    }
  }

  Stream<FileInteractionMenuEvent> copyFileAction(RemoteFile file) async* {
    // First name of the new copy
    var dialogResponse = await _dialogService.show(
      DialogRequest(
        type: DialogType.textInput,
        title: file is Folder ? tr('dialogs.copy_folder.title') : tr('dialogs.copy_file.title'),
        actionLabel: tr('pages.files.file_actions.copy'),
        data: TextInputDialogArguments(
          initialValue: '${file.fileName}_copy${file.fileExtension?.let((it) => '.$it') ?? ''}',
          labelText: file is Folder ? tr('dialogs.copy_file.label') : tr('dialogs.copy_file.label'),
          validator: FormBuilderValidators.compose([
            FormBuilderValidators.required(),
            FormBuilderValidators.match(
              RegExp(r'^\w?[\w .-]*[\w-]$'),
              errorText: tr('pages.files.no_matches_file_pattern'),
            ),
          ]),
        ),
      ),
    );

    // Cancelled or dismissed (no response).
    if (dialogResponse?.confirmed != true) return;
    final copyName = dialogResponse!.data;

    final res = await _goRouter.pushNamed(
      AppRoute.fileManager_exlorer_move.name,
      pathParameters: {'path': file.parentPath.split('/').first},
      queryParameters: {'machineUUID': _machineUUID, 'submitLabel': tr('pages.files.copy_here')},
    );

    if (res case MoveHereFileDestinationResult(path: final String selectedPath)) {
      //TODO: Verify toLoading:true is not required...
      // state = state.copyWith(folderContent: state.folderContent.toLoading(true));
      yield FileOperationTriggered(action: FileSheetAction.copy, files: [file]);

      final copyPath = '$selectedPath/$copyName';
      talker.info('[FileInteractionService($_machineUUID)] creating copy of file ${file.name} at $copyPath');
      await _fileService.copyFile(file.absolutPath, copyPath);
      _snackBarService.show(
        SnackBarConfig(
          title: tr('pages.files.file_operation.copy_created.title'),
          message: tr('pages.files.file_operation.copy_created.body', args: [copyPath]),
        ),
      );
    }
  }

  Stream<FileInteractionMenuEvent> previewGCodeAction(GCodeFile file) async* {
    _goRouter.pushNamed(
      ProRoutes.fileManager_exlorer_gcodePreview.name,
      pathParameters: {'path': file.parentPath},
      queryParameters: {'machineUUID': _machineUUID},
      extra: file,
    );
  }

  Stream<FileInteractionMenuEvent> addFilesToQueueAction(List<GCodeFile> files) async* {
    if (!_isSupporter) {
      _snackBarService.show(
        SnackBarConfig(
          type: SnackbarType.warning,
          title: tr('components.supporter_only_feature.dialog_title'),
          message: tr('components.supporter_only_feature.job_queue'),
          mainButtonTitle: tr('pages.paywall.benefits.become_supporter'),
          onMainButtonTapped: () =>
              _goRouter.pushNamed(AppRoute.supportDev.name, queryParameters: SupporterPerk.jobQueue.paywallQuery),
          closeOnMainButtonTapped: true,
          duration: const Duration(seconds: 5),
        ),
      );
      return;
    }
    if (files.isEmpty) return;

    try {
      final futures = files.map((e) => _jobQueueService.enqueueJob(e.pathForPrint));
      await Future.wait(futures);

      _snackBarService.show(
        SnackBarConfig(
          title: tr('pages.files.details.print_queue_snackbar.title'),
          message: plural('pages.files.details.print_queue_snackbar.body', files.length),
        ),
      );
    } catch (e) {
      talker.warning('[FileInteractionService($_machineUUID)] Could not add files to the queue', e);
      _snackBarService.show(
        SnackBarConfig(type: SnackbarType.error, message: 'Could not add Files to Queue.\n${_errorDetail(e)}'),
      );
    }
  }

  Stream<FileInteractionMenuEvent> preheatAction(GCodeFile file) async* {
    final hasHeaterBed = _ref.read(printerProvider(_machineUUID)).value?.heaterBed != null;
    final tempArgs = ['170', file.firstLayerTempBed?.toStringAsFixed(0) ?? '60'];
    final resp = await _dialogService.showConfirm(
      title: 'pages.files.details.preheat_dialog.title'.tr(),
      body: tr('pages.files.details.preheat_dialog.body', args: tempArgs),
      actionLabel: 'pages.files.gcode_file_actions.preheat'.tr(),
    );
    if (resp?.confirmed != true) return;
    _printerService.setHeaterTemperature('extruder', 170);

    if (hasHeaterBed) {
      _printerService.setHeaterTemperature('heater_bed', (file.firstLayerTempBed ?? 60.0).toInt());
    }
    _snackBarService.show(
      SnackBarConfig(
        title: tr('pages.files.details.preheat_snackbar.title'),
        message: tr('pages.files.details.preheat_snackbar.body', args: tempArgs),
      ),
    );
  }

  Stream<FileInteractionMenuEvent> submitJobAction(GCodeFile file) async* {
    await _printerService.startPrintFile(file);
    _goRouter.goNamed(AppRoute.dashBoard.name);
  }

  Stream<FileInteractionMenuEvent> fleetPrintAction(GCodeFile file) async* {
    if (!_isSupporter) {
      _snackBarService.show(
        SnackBarConfig(
          type: SnackbarType.warning,
          title: tr('components.supporter_only_feature.dialog_title'),
          message: tr('components.supporter_only_feature.fleet_print'),
          mainButtonTitle: tr('pages.paywall.benefits.become_supporter'),
          onMainButtonTapped: () =>
              _goRouter.pushNamed(AppRoute.supportDev.name, queryParameters: SupporterPerk.fleetPrint.paywallQuery),
          closeOnMainButtonTapped: true,
          duration: const Duration(seconds: 5),
        ),
      );
      return;
    }

    final allMachines = await _ref.read(allMachinesProvider.future);
    final sourceMachine = allMachines.firstWhere((m) => m.uuid == _machineUUID);
    final otherMachines = allMachines.where((m) => m.uuid != _machineUUID).toList();

    if (otherMachines.isEmpty) {
      _snackBarService.show(
        SnackBarConfig(type: SnackbarType.warning, message: tr('pages.files.fleet_print.no_machines')),
      );
      return;
    }

    _goRouter.pushNamed(
      AppRoute.fileManager_fleetPrint.name,
      pathParameters: {'path': file.parentPath.split('/').first},
      extra: FleetPrintArgs(sourceMachineUUID: _machineUUID, sourceMachineName: sourceMachine.name, file: file),
    );
  }

  Stream<FileInteractionMenuEvent> downloadFileAction(List<RemoteFile> files, Rect origin) async* {
    if (!_isSupporter) {
      _snackBarService.show(
        SnackBarConfig(
          type: SnackbarType.warning,
          title: tr('components.supporter_only_feature.dialog_title'),
          message: tr('components.supporter_only_feature.full_file_management'),
          mainButtonTitle: tr('pages.paywall.benefits.become_supporter'),
          onMainButtonTapped: () =>
              _goRouter.pushNamed(
                AppRoute.supportDev.name,
                queryParameters: SupporterPerk.fullFileManagement.paywallQuery,
              ),
          closeOnMainButtonTapped: true,
          duration: const Duration(seconds: 5),
        ),
      );
      return;
    }
    if (files.isEmpty) return;

    try {
      final zipName = '${_zipDateFormat.format(DateTime.now())}.zip';
      String fileToDownload;
      int? fileToDownloadSize;
      String subject;
      String mimeType;
      if (files.length == 1) {
        final file = files.first;
        if (file case Folder()) {
          final zipPath = '${file.absolutPath}-$zipName.zip';
          yield FileOperationTriggered(action: FileSheetAction.download, files: files);

          final res = await _handleZipOperation(zipPath, [file.absolutPath], false);
          if (res == null) return;
          fileToDownload = res.fullPath;
          fileToDownloadSize = res.size;
          mimeType = 'application/zip';
          subject = '${file.name}-$zipName.zip';
        } else {
          fileToDownload = file.absolutPath;
          fileToDownloadSize = file.size;
          mimeType = switch (file.fileExtension) {
            'png' => 'image/png',
            'gif' => 'image/gif',
            'jpg' || 'jpeg' => 'image/jpeg',
            'mp4' => 'video/mp4',
            _ => 'text/plain',
          };
          subject = file.name;
        }
      } else {
        final zipPath = '${files.first.parentPath}/$zipName';
        yield FileOperationTriggered(action: FileSheetAction.download, files: files);

        final res = await _handleZipOperation(zipPath, files.map((e) => e.absolutPath).toList(), false);
        if (res == null) return;
        fileToDownload = res.fullPath;
        fileToDownloadSize = res.size;
        mimeType = 'application/zip';
        subject = zipName;
      }

      final token = CancelToken();

      final downloadStream = _fileService
          .downloadFile(filePath: fileToDownload, expectedFileSize: fileToDownloadSize, cancelToken: token)
          .distinct((a, b) {
            // If both are Download Progress, only update in 0.01 steps:
            const epsilon = 0.01;
            if (a is FileOperationProgress && b is FileOperationProgress) {
              return (b.progress - a.progress) < epsilon;
            }

            return a == b;
          });

      FileTransferOperationProgress? last;
      await for (var download in downloadStream) {
        last = FileTransferOperationProgress(
          action: FileSheetAction.download,
          files: files,
          event: download,
          token: token,
        );
        yield last;
      }

      if (last?.event is FileOperationCanceled) {
        _onOperationCanceled(false);
        return;
      }

      final downloadedFilePath = (last?.event as FileDownloadComplete).file.path;

      try {
        await SharePlus.instance.share(
          ShareParams(
            subject: subject,
            files: [XFile(downloadedFilePath, mimeType: mimeType)],
            sharePositionOrigin: origin,
          ),
        );
      } catch (e) {
        talker.error('Could not share file', e);
      }
    } catch (e, s) {
      talker.error('[FileInteractionService($_machineUUID)] Could not download file.', e, s);
      _onOperationError(e, s, 'download');
    }
  }

  Stream<FileInteractionMenuEvent> zipFilesAction(List<RemoteFile> toZip) async* {
    talker.info('[FileInteractionService($_machineUUID)] creating new archive for files');

    final initialName = toZip.length == 1 ? toZip.first.name : _zipDateFormat.format(DateTime.now());

    final res = await _dialogService.show(
      DialogRequest(
        type: DialogType.textInput,
        title: tr('dialogs.create_archive.title'),
        actionLabel: tr('general.create'),
        data: TextInputDialogArguments(
          initialValue: initialName,
          labelText: tr('dialogs.create_archive.label'),
          suffixText: '.zip',
          valueTransformer: (value) => value?.let((it) => '$it.zip'),
          validator: FormBuilderValidators.compose([
            FormBuilderValidators.required(),
            FormBuilderValidators.match(
              RegExp(r'^\w?[\w .-]*[\w-]$'),
              errorText: tr('pages.files.no_matches_file_pattern'),
            ),
          ]),
        ),
      ),
    );

    if (res?.confirmed != true) return;
    yield FileOperationTriggered(action: FileSheetAction.zipFile, files: toZip);

    final archiveDest = '${toZip.first.parentPath}/${res!.data as String}';
    await _handleZipOperation(archiveDest, toZip.map((e) => e.absolutPath).toList());
  }

  Stream<FileInteractionMenuEvent> createEmptyFolderAction(String parentPath, List<String>? usedNames) async* {
    usedNames ??= await _fileService.fetchDirectoryInfo(parentPath).then((e) => e.folderFileNames);

    talker.info('[FileInteractionService($_machineUUID)] creating new folder');

    var dialogResponse = await _dialogService.show(
      DialogRequest(
        type: DialogType.textInput,
        title: tr('dialogs.create_folder.title'),
        actionLabel: tr('general.create'),
        data: TextInputDialogArguments(
          initialValue: '',
          labelText: tr('dialogs.create_folder.label'),
          validator: FormBuilderValidators.compose([
            FormBuilderValidators.required(),
            FormBuilderValidators.match(
              RegExp(r'^\w?[\w .-]*[\w-]$'),
              errorText: tr('pages.files.no_matches_file_pattern'),
            ),
            notContains(usedNames!, errorText: tr('form_validators.file_name_in_use')),
          ]),
        ),
      ),
    );

    if (dialogResponse?.confirmed == true) {
      yield const FileOperationTriggered(action: FileSheetAction.newFolder, files: []);

      String newName = dialogResponse!.data;
      _fileService.createDir('$parentPath/$newName').ignore();
    }
  }

  Stream<FileInteractionMenuEvent> uploadFileAction(
    String parentPath,
    List<String> allowedFileTypes, [
    bool multiple = false,
  ]) async* {
    if (!_isSupporter) {
      _snackBarService.show(
        SnackBarConfig(
          type: SnackbarType.warning,
          title: tr('components.supporter_only_feature.dialog_title'),
          message: tr('components.supporter_only_feature.full_file_management'),
          mainButtonTitle: tr('pages.paywall.benefits.become_supporter'),
          onMainButtonTapped: () =>
              _goRouter.pushNamed(
                AppRoute.supportDev.name,
                queryParameters: SupporterPerk.fullFileManagement.paywallQuery,
              ),
          closeOnMainButtonTapped: true,
          duration: const Duration(seconds: 5),
        ),
      );
      return;
    }

    talker.info('[FileInteractionService($_machineUUID)] uploading file. Allowed: $allowedFileTypes');

    bool useAny = kDebugMode || Platform.isAndroid;

    final type = useAny ? FileType.any : FileType.custom;
    final allowedExtensions = allowedFileTypes.unless(useAny);
    final List<PlatformFile> result = multiple
        ? await FilePicker.pickFiles(type: type, allowedExtensions: allowedExtensions)
        : [?await FilePicker.pickFile(type: type, allowedExtensions: allowedExtensions)];

    talker.info('[FileInteractionService($_machineUUID)] FilePicker result: $result');
    if (result.isEmpty) return;

    // If we did not filter by OS, we need to check the file extension manually here

    if (useAny) {
      final invalidFiles = result.where((e) => !allowedFileTypes.contains(e.extension));
      if (invalidFiles.isNotEmpty) {
        _snackBarService.show(
          SnackBarConfig(
            type: SnackbarType.error,
            title: tr('pages.files.file_operation.upload_failed.reasons.type_mismatch.title'),
            message: tr(
              'pages.files.file_operation.upload_failed.reasons.type_mismatch.body',
              args: [allowedFileTypes.map((e) => '.$e').join(', ')],
            ),
          ),
        );
        yield const FileActionFailed(action: FileSheetAction.uploadFile, files: [], error: 'Invalid file type');
        return;
      }
    }

    for (var toUpload in result) {
      talker.info('[FileInteractionService($_machineUUID)] Selected file: ${toUpload.name}');

      final length = await toUpload.length();
      if (length == null) {
        talker.warning('[FileInteractionService($_machineUUID)] Could not determine length of ${toUpload.name}');
        yield FileActionFailed(action: FileSheetAction.uploadFile, files: [], error: 'Could not read file');
        continue;
      }

      final relativeToRoot = parentPath.split('/').skip(1).join('/');

      final mPrt = MultipartFile.fromStream(
        () => toUpload.readAsByteStream(),
        length,
        filename: '$relativeToRoot/${toUpload.name}',
      );
      yield* _handleFileUpload(parentPath, mPrt);
    }
  }

  Stream<FileInteractionMenuEvent> newFileAction(String parentPath, List<String>? usedNames) async* {
    talker.info('[FileInteractionService($_machineUUID)] creating new file');

    usedNames ??= await _fileService.fetchDirectoryInfo(parentPath).then((e) => e.folderFileNames);

    // final allowedExtensions = _root == 'gcodes' ? [...gcodeFileExtensions] : [...configFileExtensions, ...textFileExtensions];

    final res = await _dialogService.show(
      DialogRequest(
        type: DialogType.textInput,
        title: tr('dialogs.create_file.title'),
        actionLabel: tr('general.create'),
        data: TextInputDialogArguments(
          initialValue: '',
          labelText: tr('dialogs.create_file.label'),
          validator: FormBuilderValidators.compose([
            FormBuilderValidators.required(),
            FormBuilderValidators.match(
              RegExp(r'^\w?[\w .-]*[\w-]$'),
              errorText: tr('pages.files.no_matches_file_pattern'),
            ),
            notContains(usedNames!, errorText: tr('form_validators.file_name_in_use')),
          ]),
        ),
      ),
    );

    if (res?.confirmed != true) return;
    final fileName = res!.data;
    final relativeToRoot = parentPath.split('/').skip(1).join('/');
    final multipartFile = MultipartFile.fromString('', filename: '$relativeToRoot/$fileName');

    yield* _handleFileUpload(parentPath, multipartFile);
  }

  //////////////////// END ACTIONS ////////////////////

  //////////////////// MISC ////////////////////

  List<BottomSheetAction> _getFileActions(
    RemoteFile file,
    bool canStartPrint,
    bool klippyReady,
    int otherMachineCount,
  ) {
    final actions = <BottomSheetAction>[];

    if (file is GCodeFile) {
      actions.addAll([
        GcodeFileSheetAction.submitPrintJob.let((t) => canStartPrint && klippyReady ? t : t.disable),
        GcodeFileSheetAction.preheat.let(
          (t) => file.firstLayerTempBed != null && canStartPrint && klippyReady ? t : t.disable,
        ),
        GcodeFileSheetAction.preview,
        GcodeFileSheetAction.addToQueue,
        if (otherMachineCount > 0) GcodeFileSheetAction.fleetPrint,
        DividerSheetAction.divider,
      ]);
    }

    actions.addAll([
      if (!file.isArchive) FileSheetAction.zipFile,
      FileSheetAction.download,
      DividerSheetAction.divider,
      FileSheetAction.rename,
      FileSheetAction.copy,
      FileSheetAction.move,
      FileSheetAction.delete,
    ]);

    return actions;
  }

  Stream<FileInteractionMenuEvent> _handleFileAction(
    BottomSheetAction action,
    RemoteFile file,
    Rect origin,
    String machineUUID,
    List<String>? usedNames,
  ) async* {
    try {
      switch (action) {
        case FileSheetAction.delete:
          yield* deleteFilesAction([file]);
          break;
        case FileSheetAction.rename:
          yield* renameFileAction(file, usedNames);
          break;
        case GcodeFileSheetAction.preview when file is GCodeFile:
          yield* previewGCodeAction(file);
          break;
        case GcodeFileSheetAction.addToQueue when file is GCodeFile:
          yield* addFilesToQueueAction([file]);
          break;
        case GcodeFileSheetAction.preheat when file is GCodeFile:
          yield* preheatAction(file);
          break;
        case GcodeFileSheetAction.submitPrintJob when file is GCodeFile:
          yield* submitJobAction(file);
          break;
        case GcodeFileSheetAction.fleetPrint when file is GCodeFile:
          yield* fleetPrintAction(file);
          break;
        case FileSheetAction.download:
          yield* downloadFileAction([file], origin);
          break;
        case FileSheetAction.move:
          yield* moveFilesAction([file]);
          break;
        case FileSheetAction.copy:
          yield* copyFileAction(file);
          break;
        case FileSheetAction.zipFile:
          yield* zipFilesAction([file]);
          break;
        default:
          talker.warning('Action not implemented: $action');
          yield FileActionFailed(action: action, files: [file], error: 'Action not implemented');
      }
      yield FileOperationCompleted(action: action, files: [file]);
    } catch (e) {
      yield FileActionFailed(action: action, files: [file], error: e.toString());
    }
  }

  Stream<FileInteractionMenuEvent> _handleMutliFileAction(
    BottomSheetAction action,
    List<RemoteFile> files,
    List<GCodeFile> gcodeFiles,
    Rect origin,
    String machineUUID,
  ) async* {
    try {
      switch (action) {
        case FileSheetAction.delete:
          yield* deleteFilesAction(files);
          break;
        case FileSheetAction.move:
          yield* moveFilesAction(files);
          break;
        case FileSheetAction.zipFile:
          yield* zipFilesAction(files);
          break;
        case FileSheetAction.download:
          yield* downloadFileAction(files, origin);
          break;
        case GcodeFileSheetAction.addToQueue:
          yield* addFilesToQueueAction(gcodeFiles);
          break;
      }
      yield FileOperationCompleted(action: action, files: files);
    } catch (e) {
      yield FileActionFailed(action: action, files: files, error: e.toString());
    }
  }

  Stream<FileInteractionMenuEvent> _handleNewFileAction(
    BottomSheetAction action,
    String parentPath,
    Rect origin,
    String machineUUID,
    List<String> allowedTypes,
    List<String>? usedNames,
  ) async* {
    try {
      switch (action) {
        case FileSheetAction.newFolder:
          yield* createEmptyFolderAction(parentPath, usedNames);
          break;
        case FileSheetAction.uploadFiles:
        case FileSheetAction.uploadFile:
          yield* uploadFileAction(parentPath, allowedTypes, action == FileSheetAction.uploadFiles);
          break;
        case FileSheetAction.newFile:
          yield* newFileAction(parentPath, usedNames ?? []);
          break;
      }
      yield FileOperationCompleted(action: action, files: []);
    } catch (e) {
      yield FileActionFailed(action: action, files: [], error: e.toString());
    }
  }

  Future<FileItem?> _handleZipOperation(String dest, List<String> targets, [bool showSnack = true]) async {
    try {
      final zipFile = await _fileService.zipFiles(dest, targets);

      talker.info('[FileInteractionService($_machineUUID)] Files zipped');

      if (showSnack) {
        _snackBarService.show(
          SnackBarConfig(
            type: SnackbarType.info,
            title: tr('pages.files.file_operation.zipping_success.title'),
            message: tr('pages.files.file_operation.zipping_success.body'),
          ),
        );
      }
      return zipFile;
    } catch (e, s) {
      talker.error('[FileInteractionService($_machineUUID)] Could not zip files.', e, s);
      _onOperationError(e, s, 'zipping');
    }
    return null;
  }

  Stream<FileInteractionMenuEvent> _handleFileUpload(String parentPath, MultipartFile toUpload) async* {
    try {
      final token = CancelToken();
      final uploadStream = _fileService.uploadFile(parentPath, toUpload, token);

      FileTransferOperationProgress? last;
      await for (var update in uploadStream) {
        last = FileTransferOperationProgress(
          action: FileSheetAction.uploadFile,
          files: [],
          event: update,
          token: token,
        );
        yield last;
      }

      if (last?.event is FileOperationCanceled) {
        _onOperationCanceled(true);
        return;
      }

      talker.info('[FileInteractionService($_machineUUID)] File uploaded');

      _snackBarService.show(
        SnackBarConfig(
          type: SnackbarType.info,
          title: tr('pages.files.file_operation.upload_success.title'),
          message: tr('pages.files.file_operation.upload_success.body'),
        ),
      );
    } catch (e, s) {
      talker.error('[FileInteractionService($_machineUUID)] Could not upload file.', e, s);
      _onOperationError(e, s, 'upload');
      yield const FileActionFailed(action: FileSheetAction.uploadFile, files: [], error: 'Upload failed');
    }
  }

  //////////////////// END MISC ////////////////////

  //////////////////// UI-Notificaiton ////////////////////

  /// Moonraker's message for [error]: the services wrap the JSON-RPC errors.
  static String _errorDetail(Object error) => switch (error) {
    JRpcError(:final message) => message,
    FileActionException(parent: JRpcError(:final message)) => message,
    MobilerakerException(parentException: JRpcError(:final message)) => message,
    MobilerakerException(:final message) => message,
    _ => error.toString(),
  };

  void _onOperationCanceled(bool isUpload) {
    final prefix = isUpload ? 'upload' : 'download';
    _snackBarService.show(
      SnackBarConfig(
        type: SnackbarType.warning,
        title: tr('pages.files.file_operation.${prefix}_canceled.title'),
        message: tr('pages.files.file_operation.${prefix}_canceled.body'),
      ),
    );
  }

  void _onOperationError(Object error, StackTrace stack, String operation) {
    _snackBarService.show(
      SnackBarConfig.stacktraceDialog(
        dialogService: _dialogService,
        snackTitle: tr('pages.files.file_operation.${operation}_failed.title'),
        snackMessage: tr('pages.files.file_operation.${operation}_failed.body'),
        exception: error,
        stack: stack,
      ),
    );
  }

  //////////////////// END UI-Notificaiton ////////////////////
}
