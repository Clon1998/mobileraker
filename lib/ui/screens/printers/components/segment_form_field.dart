/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:async';

import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:common/util/extensions/object_extension.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../edit/components/printer_edit_fields.dart';
import '../edit/components/printer_edit_form.dart';

/// A short list of numbers, e.g. the step buttons of the move card, as chips.
///
/// Each chip has a remove button (with Undo in a snackbar); the Add chip opens a field for a new value, which is checked
/// with [validator] and must not be in the list yet. [label] and [unit] are for that field.
class SegmentFormField extends HookConsumerWidget {
  const SegmentFormField({
    super.key,
    required this.name,
    required this.label,
    this.unit,
    this.initialValue,
    this.maxOptions = 5,
    this.validator,
    this.keyboardType = TextInputType.number,
    this.onChanged,
  });

  final String name;

  final List<num>? initialValue;

  final ValueChanged<List<num>?>? onChanged;

  final int maxOptions;

  final String label;

  final String? unit;

  final FormFieldValidator<String>? validator;

  final TextInputType keyboardType;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editing = useState(false);

    return FormBuilderField<List<num>>(
      name: name,
      onChanged: onChanged,
      initialValue: initialValue,
      builder: (field) {
        final enabled = field.widget.enabled && (FormBuilder.of(context)?.enabled ?? true);
        final options = field.value ?? [];

        // Chips and the input differ in height: grow or shrink instead of jumping.
        return AnimatedSize(
          duration: kThemeAnimationDuration,
          curve: Curves.easeInOut,
          alignment: AlignmentDirectional.topStart,
          child: AnimatedSwitcher(
            duration: kThemeAnimationDuration,
            // Start-aligned: the switcher would center the chips.
            layoutBuilder: (current, previous) =>
                Stack(alignment: AlignmentDirectional.topStart, children: [...previous, ?current]),
            child: editing.value
                ? _AddValue(
                    key: Key('add_value'),
                    decoration: printerEditInputDecoration(label: label, suffix: unit),
                    onAdded: (v) {
                      field.didChange(List.unmodifiable([...options, v]..sort()));
                      editing.value = false;
                    },
                    onAbort: () => editing.value = false,
                    keyboardType: keyboardType,
                    validator: (x) {
                      final res = validator?.call(x);
                      if (res != null) return res;
                      if (options.contains(x?.let(num.tryParse))) {
                        return tr('components.segment_form_field.duplicate_error');
                      }
                      return null;
                    },
                  )
                : _NonEditing(
                    key: Key('non_editing'),
                    options: options,
                    onRemove: ((v) {
                      field.didChange(List.unmodifiable([...options]..remove(v)));
                      final numberFormat = NumberFormat.decimalPattern(context.locale.toStringWithSeparator());
                      ref
                          .read(snackBarServiceProvider)
                          .show(
                            SnackBarConfig(
                              title: tr('components.segment_form_field.removed', args: [numberFormat.format(v)]),
                              mainButtonTitle: tr('general.undo'),
                              closeOnMainButtonTapped: true,
                              onMainButtonTapped: () {
                                // The page may be gone or the value added again in the meantime.
                                if (!field.mounted) return;
                                final current = field.value ?? [];
                                if (current.contains(v) || current.length >= maxOptions) return;
                                field.didChange(List.unmodifiable([...current, v]..sort()));
                              },
                            ),
                          );
                    }).only(enabled),
                    onAdd: (() => editing.value = true).only(options.length < maxOptions && enabled),
                  ),
          ),
        );
      },
    );
  }
}

class _AddValue extends HookConsumerWidget {
  const _AddValue({
    super.key,
    required this.onAdded,
    this.onAbort,
    required this.decoration,
    required this.validator,
    required this.keyboardType,
  });

  final Function(num) onAdded;
  final VoidCallback? onAbort;
  final InputDecoration decoration;
  final FormFieldValidator<String> validator;
  final TextInputType keyboardType;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error = useState<String?>(null);
    final errorDelay = ref.watch(printerEditTypingDelaysProvider).errors;
    final errorTimer = useRef<Timer?>(null);
    final textController = useTextEditingController();
    final node = useFocusNode();
    useEffect(() => () => errorTimer.value?.cancel(), const []);

    // Enter and the confirm button add only a valid value; an invalid one shows its error right away.
    void submit() {
      errorTimer.value?.cancel();
      final res = validator(textController.text);
      if (res != null) {
        error.value = res;
        return;
      }
      onAdded(num.parse(textController.text));
    }

    useEffect(() {
      node.requestFocus();
      return null;
    }, [node]);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        onAbort?.call();
      },
      child: TextField(
        focusNode: node,
        controller: textController,
        onEditingComplete: submit,
        onChanged: (val) {
          // An error waits for a typing pause; one already shown follows every key.
          errorTimer.value?.cancel();
          final res = validator(val);
          if (error.value != null || errorDelay == Duration.zero || res == null) {
            error.value = res;
          } else {
            errorTimer.value = Timer(errorDelay, () {
              if (context.mounted) error.value = validator(textController.text);
            });
          }
        },
        // The button sits inside the field, so an error line below it doesn't move it.
        decoration: decoration.copyWith(
          errorText: error.value,
          suffixIcon: HookBuilder(
            builder: (BuildContext context) {
              final showDone = useListenableSelector(textController, () => textController.text.isNotEmpty);

              return IconButton(
                color: Theme.of(context).colorScheme.primary,
                icon: AnimatedSwitcher(
                  duration: kThemeAnimationDuration,
                  transitionBuilder: (child, anim) => RotationTransition(
                    turns: Tween<double>(begin: 0.5, end: 1).animate(anim),
                    child: ScaleTransition(scale: anim, child: child),
                  ),
                  child: showDone
                      ? const Icon(Icons.done, key: ValueKey('done'))
                      : const Icon(Icons.close, key: ValueKey('close')),
                ),
                onPressed: showDone ? submit.only(error.value == null) : onAbort,
              );
            },
          ),
        ),
        // TODO: we can not use keyboard type number here/the passed one. Simply because for localization some countries use "." while others use "," as decimal separator. We need to find a way to support both. Maybe we can use the passed keyboard type for non-number types and for number types we can use a custom keyboard that supports both separators.
        // keyboardType: keyboardType,
      ),
    );
  }
}

class _NonEditing<T extends num> extends StatelessWidget {
  const _NonEditing({super.key, required this.options, this.onRemove, this.onAdd});

  final List<T> options;

  final Function(T)? onRemove;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final numberFormat = NumberFormat.decimalPattern(context.locale.toStringWithSeparator());

    final chips = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options)
          InputChip(
            label: Text(numberFormat.format(option)),
            isEnabled: onRemove != null,
            onDeleted: onRemove != null ? () => onRemove!(option) : null,
            deleteButtonTooltipMessage: tr('general.remove'),
          ),
        if (onAdd != null)
          ActionChip(avatar: const Icon(Icons.add), label: const Text('general.add').tr(), onPressed: onAdd),
      ],
    );
    if (options.isNotEmpty) return chips;

    final themeData = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        chips,
        Text(
          tr('components.segment_form_field.empty'),
          style: themeData.textTheme.bodySmall?.copyWith(color: themeData.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
