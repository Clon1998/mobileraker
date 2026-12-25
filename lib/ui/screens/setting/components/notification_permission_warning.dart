/*
 * Copyright (c) 2025-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/notification_service.dart';
import 'package:common/ui/components/notice_card.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'notification_permission_warning.g.dart';

/// Whether the warning below is shown. Watches, so call it during build.
bool notificationPermissionMissing(WidgetRef ref) => ref.watch(_hasNotifcationPermissionProvider).value == false;

class NotificationPermissionWarning extends ConsumerWidget {
  const NotificationPermissionWarning({super.key, this.margin = EdgeInsets.zero});

  final EdgeInsets margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return NoticeCard(
      severity: NoticeSeverity.error,
      show: notificationPermissionMissing(ref),
      margin: margin,
      onTap: () async {
        final service = ref.read(notificationServiceProvider);
        try {
          await service.requestNotificationPermission();
        } finally {
          ref.invalidate(_hasNotifcationPermissionProvider);
        }
      },
      icon: const Icon(Icons.notifications_off_outlined),
      title: const Text('pages.setting.notification.no_permission_title').tr(),
      body: const Text('pages.setting.notification.no_permission_desc').tr(),
      actionLabel: const Text('general.grant_permission').tr(),
    );
  }
}

@riverpod
Future<bool> _hasNotifcationPermission(Ref ref) {
  final notificationService = ref.watch(notificationServiceProvider);

  return notificationService.hasNotificationPermission();
}
