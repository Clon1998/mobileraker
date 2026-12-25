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

part 'notification_firebase_warning.g.dart';

/// Whether the warning below is shown. Watches, so call it during build.
bool notificationFirebaseMissing(WidgetRef ref) => ref.watch(notificationFirebaseAvailableProvider).value == false;

class NotificationFirebaseWarning extends ConsumerWidget {
  const NotificationFirebaseWarning({super.key, this.margin = EdgeInsets.zero});

  final EdgeInsets margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return NoticeCard(
      severity: NoticeSeverity.error,
      show: notificationFirebaseMissing(ref),
      margin: margin,
      icon: const Icon(Icons.notifications_paused),
      title: const Text('pages.setting.notification.no_firebase_title').tr(),
      body: const Text('pages.setting.notification.no_firebase_desc').tr(),
    );
  }
}

@riverpod
Future<bool> notificationFirebaseAvailable(Ref ref) {
  var notificationService = ref.watch(notificationServiceProvider);
  return notificationService.isFirebaseAvailable();
}
