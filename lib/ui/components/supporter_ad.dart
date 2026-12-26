/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/service/app_router.dart';
import 'package:common/service/payment_service.dart';
import 'package:common/ui/components/mobileraker_icon_button.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker/routing/app_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'supporter_ad.g.dart';

@riverpod
class _SupporterAdController extends _$SupporterAdController {
  late final _boxSettings = Hive.box('settingsbox');

  static const _key = 'supporter_add';

  @override
  bool build() {
    var isSupporter = ref.watch(isSupporterProvider);

    if (isSupporter) return false;

    DateTime? stamp = _boxSettings.get(_key);

    talker.info('Last dismiss of Supporter AD: $stamp');

    return stamp == null || DateTime.now().difference(stamp).inDays > 20;
  }

  dismissAd() {
    _boxSettings.put(_key, DateTime.now());
    state = false;
  }

  navigateToSupporterPage() {
    ref.read(goRouterProvider).pushNamed(AppRoute.supportDev.name, queryParameters: SupporterPerk.adFree.paywallQuery);
  }
}

class SupporterAd extends ConsumerWidget {
  const SupporterAd({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AnimatedSwitcher(
      duration: kThemeAnimationDuration,
      switchInCurve: Curves.easeInCubic,
      switchOutCurve: Curves.easeOutCubic,
      transitionBuilder: (child, anim) => SizeTransition(
        sizeFactor: anim,
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: (ref.watch(_supporterAdControllerProvider))
          ? Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    onTap: ref.read(_supporterAdControllerProvider.notifier).navigateToSupporterPage,
                    contentPadding: const EdgeInsets.only(top: 3, left: 16, right: 12),
                    leading: const Icon(FontAwesome5Solid.hand_holding_heart),
                    title: const Text('components.supporter_add.title').tr(),
                    subtitle: const Text('components.supporter_add.subtitle').tr(),
                    trailing: MobilerakerIconButton(
                      padding: const EdgeInsets.all(0),
                      onPressed: ref.read(_supporterAdControllerProvider.notifier).dismissAd,
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
