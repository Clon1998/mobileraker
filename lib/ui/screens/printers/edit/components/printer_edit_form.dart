/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';

import 'package:collection/collection.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:common/ui/components/responsive_limit.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../printer_edit_section.dart';
import 'printer_edit_scope.dart';
import 'printer_edit_save_bar.dart';

/// How long typing has to pause before the page reacts: the save bar after [bar], field errors after [errors].
/// Taps (switches, chips, drags, sheets) are finished changes and show at once.
class PrinterEditTypingDelays {
  const PrinterEditTypingDelays({
    this.bar = const Duration(milliseconds: 400),
    // Later than the bar: nobody wants to be told off for a half-typed number.
    this.errors = const Duration(milliseconds: 600),
  });

  final Duration bar;
  final Duration errors;
}

final printerEditTypingDelaysProvider = Provider<PrinterEditTypingDelays>((ref) => const PrinterEditTypingDelays());

/// One page of the printer settings: a form of its own with a save bar.
///
/// Nothing is saved by itself. Once a tracked field differs from what the page started with, the save bar shows up:
/// Discard puts the form back, Save validates and calls [onSave]. Leaving with unsaved changes (app bar, system back)
/// asks first.
class PrinterEditForm extends HookConsumerWidget {
  const PrinterEditForm({
    super.key,
    required this.section,
    required this.machineUUID,
    required this.machineName,
    required this.trackedFields,
    required this.onSave,
    required this.children,
    this.saveBlockedReason,
    this.notices = const [],
    this.onDiscarded,
    this.title,
  });

  final PrinterEditSection section;

  /// The app bar title and the name in the saved message, e.g. a webcam's name. Defaults to the section's title.
  final String? title;

  /// Shown below the title and in the save message.
  final String machineUUID;

  final String machineName;

  /// The form fields whose changes count as unsaved changes. Fields that only feed another field (e.g. the text fields
  /// inside a settings field) are left out.
  final List<String> trackedFields;

  /// Stores the validated form values. Throwing keeps the page open and shows the error.
  final Future<void> Function(Map<String, dynamic> values) onSave;

  final List<Widget> children;

  /// Why saving isn't possible right now, e.g. the printer is offline. Edits stay possible.
  final String? saveBlockedReason;

  /// Cards above the fields, e.g. a lost connection or a missing permission.
  final List<Widget> notices;

  /// Called when unsaved changes are dropped: Discard, or leaving the page without saving.
  final VoidCallback? onDiscarded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = PrinterEditScope.maybeOf(context);
    final embedded = scope != null;

    // A new generation rebuilds the form from its initial values (Discard).
    final generation = useState(0);
    final formKey = useMemoized(() => GlobalKey<FormBuilderState>(), [generation.value]);
    final initialValues = useRef<Map<String, dynamic>?>(null);
    final startFieldValues = useRef<Map<String, dynamic>>(const {});
    final delays = ref.watch(printerEditTypingDelaysProvider);
    // What the form holds right now. Leaving and switching sections go by these, so a quick edit can't slip past.
    final dirty = useState(false);
    final invalid = useState(false);
    // What the page shows: the same, but only once typing pauses.
    final shownDirty = useState(false);
    final shownErrors = useState(false);
    final barTimer = useRef<Timer?>(null);
    final errorTimer = useRef<Timer?>(null);
    final saving = useState(false);
    final saved = useRef(false);

    Map<String, dynamic> tracked(FormBuilderState state) => {
      for (final name in trackedFields) name: state.instantValue[name],
    };

    void showBar() {
      barTimer.value?.cancel();
      barTimer.value = null;
      if (context.mounted) shownDirty.value = dirty.value;
    }

    void showErrors() {
      errorTimer.value?.cancel();
      errorTimer.value = null;
      final state = formKey.currentState;
      if (!context.mounted || state == null) return;
      // Validating marks the fields; once everything is valid again it also clears their errors.
      if (invalid.value || shownErrors.value) state.validate(focusOnInvalid: false);
      shownErrors.value = invalid.value;
    }

    void showNow() {
      showBar();
      showErrors();
    }

    void refreshState() {
      final state = formKey.currentState;
      final initial = initialValues.value;
      if (state == null || initial == null) return;
      dirty.value = !const DeepCollectionEquality().equals(tracked(state), initial);
      // Only fields the person changed: a new item starts with an empty, required name, which is no edit yet. Save still
      // checks every field.
      // A field's initialValue can follow the draft, so the values as the form started are the reference. Fields that
      // appear later (e.g. a new step value) count as changed.
      final started = startFieldValues.value;
      invalid.value = state.fields.entries.any(
        (e) =>
            !e.value.isValid &&
            (!started.containsKey(e.key) || !const DeepCollectionEquality().equals(e.value.value, started[e.key])),
      );

      // A focused text field means the person is still typing; anything else is a finished change.
      final typing =
          FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;
      if (!typing) return showNow();

      barTimer.value?.cancel();
      barTimer.value = delays.bar == Duration.zero ? null : Timer(delays.bar, showBar);
      if (delays.bar == Duration.zero) showBar();
      // Errors already on screen follow every key, so fixing one clears it right away.
      errorTimer.value?.cancel();
      if (shownErrors.value || delays.errors == Duration.zero) {
        showErrors();
      } else {
        errorTimer.value = Timer(delays.errors, showErrors);
      }
    }

    // Leaving a field shows what was waiting for the pause.
    useEffect(() {
      void onFocusChange() {
        if (barTimer.value != null || errorTimer.value != null) showNow();
      }

      FocusManager.instance.addListener(onFocusChange);
      return () {
        FocusManager.instance.removeListener(onFocusChange);
        barTimer.value?.cancel();
        errorTimer.value?.cancel();
      };
    }, const []);

    // The form's own values after the first frame are the starting point, so they are compared in the same shape
    // (e.g. after a field's value transformer) as the later values.
    useEffect(() {
      initialValues.value = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final state = formKey.currentState;
        if (state == null) return;
        initialValues.value = tracked(state);
        startFieldValues.value = {for (final e in state.fields.entries) e.key: e.value.value};
        refreshState();
      });
      return null;
    }, [formKey]);

    // An invalid entry counts as an edit even when it maps to the stored value (e.g. an emptied field that falls back
    // to its default): the bar explains why Save is blocked, and leaving asks before the entry is dropped.
    final edited = dirty.value || invalid.value;

    // Tells the list-detail layout about unsaved changes, so switching sections can ask first.
    useEffect(() {
      scope?.dirty.value = edited;
      return null;
    }, [edited]);

    // Leaving with unsaved changes drops them, e.g. a previewed theme goes back.
    final latestDirty = useRef(false);
    latestDirty.value = dirty.value;
    useEffect(() {
      return () {
        // Not while the tree is being torn down: the listeners may rebuild.
        if (scope != null) Future.microtask(() => scope.dirty.value = false);
        if (latestDirty.value && !saved.value) onDiscarded?.call();
      };
    }, const []);

    void discard() {
      onDiscarded?.call();
      barTimer.value?.cancel();
      errorTimer.value?.cancel();
      barTimer.value = errorTimer.value = null;
      dirty.value = invalid.value = shownDirty.value = shownErrors.value = false;
      generation.value++;
    }

    Future<void> save() async {
      final state = formKey.currentState;
      if (state == null || saving.value) return;
      final snackBarService = ref.read(snackBarServiceProvider);
      barTimer.value?.cancel();
      errorTimer.value?.cancel();
      barTimer.value = errorTimer.value = null;
      if (!state.saveAndValidate(autoScrollWhenFocusOnInvalid: true)) {
        invalid.value = shownErrors.value = true;
        snackBarService.show(
          SnackBarConfig(
            type: SnackbarType.warning,
            title: tr('pages.printer_edit.store_error.title'),
            message: tr('pages.printer_edit.store_error.message'),
          ),
        );
        return;
      }
      saving.value = true;
      try {
        await onSave(Map.of(state.value));
        saved.value = true;
        snackBarService.show(
          SnackBarConfig(
            type: SnackbarType.info,
            title: tr(
              section.onPrinter ? 'pages.printer_edit.hub.saved_on_printer' : 'pages.printer_edit.hub.saved',
              args: [title ?? section.title, machineName],
            ),
          ),
        );
        if (!context.mounted) return;
        if (embedded) {
          // Next to the list there is nothing to go back to: start over from the saved values.
          scope.onSaved();
        } else {
          Navigator.of(context).pop(true);
        }
      } catch (e, s) {
        talker.error('[PrinterEditForm] Saving ${section.name} failed', e, s);
        snackBarService.show(
          SnackBarConfig.stacktraceDialog(
            dialogService: ref.read(dialogServiceProvider),
            exception: e,
            stack: s,
            snackTitle: tr('pages.printer_edit.store_error.title'),
            snackMessage: tr('pages.printer_edit.store_error.unexpected_error'),
            dialogTitle: tr('pages.printer_edit.store_error.title'),
          ),
        );
      } finally {
        if (context.mounted) saving.value = false;
      }
    }

    final themeData = Theme.of(context);
    final body = FormBuilder(
      key: formKey,
      enabled: !saving.value,
      // Fields are validated by the page, after a typing pause (see refreshState).
      autovalidateMode: AutovalidateMode.disabled,
      onChanged: refreshState,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
        children: [
          PrinterEditScopeHint(section: section, machineUUID: machineUUID, machineName: machineName),
          for (final notice in notices) Padding(padding: const EdgeInsets.only(bottom: 12), child: notice),
          ...children,
        ],
      ),
    );

    return PopScope(
      canPop: !edited && !saving.value,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || saving.value) return;
        final res = await ref
            .read(dialogServiceProvider)
            .showDangerConfirm(
              title: tr('pages.printer_edit.hub.discard_title'),
              body: tr('pages.printer_edit.hub.discard_body', args: [title ?? section.title]),
              actionLabel: tr('general.discard'),
              dismissLabel: tr('pages.printer_edit.hub.keep_editing'),
            );
        if (res?.confirmed != true || !context.mounted) return;
        // Navigator.pop skips the PopScope; dropping the changes happens when the page is disposed.
        Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !embedded,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title ?? section.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(
                machineName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        body: Center(child: ResponsiveLimit(child: body)),
        bottomNavigationBar: PrinterEditSaveBar(
          visible: shownDirty.value || shownErrors.value || saving.value,
          onPrinter: section.onPrinter,
          saving: saving.value,
          hasErrors: shownErrors.value,
          blockedReason: saveBlockedReason,
          onDiscard: discard,
          onSave: save,
        ),
      ),
    );
  }
}

/// The line on top of a printer edit page that says where its settings are stored.
class PrinterEditScopeHint extends ConsumerWidget {
  const PrinterEditScopeHint({super.key, required this.section, required this.machineUUID, required this.machineName});

  final PrinterEditSection section;
  final String machineUUID;
  final String machineName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeData = Theme.of(context);
    final scopeIcon = section.onPrinter ? watchPrinterIcon(ref, machineUUID) : Icons.smartphone;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
      child: Row(
        spacing: 8,
        children: [
          Icon(scopeIcon, size: 16, color: themeData.colorScheme.onSurfaceVariant),
          Flexible(
            child: Text(
              tr(section.scopeKey, args: [machineName]),
              style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
