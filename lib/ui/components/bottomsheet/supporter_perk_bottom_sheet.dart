/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/service/perk_preview_service.dart';
import 'package:common/service/ui/bottom_sheet_service_interface.dart';
import 'package:common/ui/components/sheet_search_header.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

import '../../screens/paywall/components/perk_preview_image.dart';

/// Arguments of the Supporter perk sheet: the perk, and the label of the button that opens its closest place in the
/// app, if it has one. Confirming the sheet means that button was pressed.
typedef SupporterPerkSheetArgs = ({SupporterPerk perk, String? openLabel});

/// What a Supporter perk does, its preview screenshot and where to find it in the app.
class SupporterPerkBottomSheet extends ConsumerWidget {
  const SupporterPerkBottomSheet({super.key, required this.args});

  final SupporterPerkSheetArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perk = args.perk;
    final openLabel = args.openLabel;
    final preview = ref.watch(perkPreviewsProvider.select((d) => d.value?[perk.previewKey]));
    final themeData = Theme.of(context);

    return SheetContentScaffold(
      topBar: SheetSearchHeader(
        title: tr('${perk.translationPrefix}.title'),
        subtitle: tr('${perk.translationPrefix}.subtitle'),
        // The header expects an icon button with its own 12dp padding before the leading.
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: 12),
          child: CircleAvatar(backgroundColor: perk.color, foregroundColor: Colors.white, child: Icon(perk.icon)),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${perk.translationPrefix}.detail', style: themeData.textTheme.bodyMedium).tr(),
            // Developer Contact is a button on the Supporter page itself.
            if (perk != SupporterPerk.contact) ...[const Gap(16), _WhereToFind(perk: perk)],
            if (preview != null) ...[const Gap(16), PerkPreviewImage(preview: preview)],
          ],
        ),
      ),
      bottomBar: openLabel == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: () => context.pop(BottomSheetResult.confirmed()),
                  child: Text(openLabel),
                ),
              ),
            ),
    );
  }
}

/// Where [perk] is in the app (a path like "Menu › Spoolman"), and what it needs, if anything.
class _WhereToFind extends StatelessWidget {
  const _WhereToFind({required this.perk});

  final SupporterPerk perk;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final scheme = themeData.colorScheme;
    final key = 'pages.paywall.perk_where.${perk.id}';
    final hasNote = '$key.note'.trExists();

    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'pages.paywall.perk_where.title',
              style: themeData.textTheme.labelLarge?.copyWith(color: scheme.primary),
            ).tr(),
            const Gap(8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.place_outlined, size: 20, color: scheme.onSurface),
                const Gap(8),
                Expanded(child: Text('$key.path', style: themeData.textTheme.bodyLarge).tr()),
              ],
            ),
            if (hasNote) ...[
              const Gap(8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 20, color: scheme.onSurfaceVariant),
                  const Gap(8),
                  Expanded(
                    child: Text(
                      '$key.note',
                      style: themeData.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ).tr(),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
