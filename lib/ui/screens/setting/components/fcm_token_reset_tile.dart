/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/device_fcm_settings_service.dart';
import 'package:common/service/notification_service.dart';
import 'package:common/service/setting_service.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/service/ui/snackbar_service_interface.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Deletes the device's push token so Firebase issues a new one. Limited to once a day.
class FcmTokenResetTile extends ConsumerStatefulWidget {
  const FcmTokenResetTile({super.key});

  @override
  ConsumerState<FcmTokenResetTile> createState() => FcmTokenResetTileState();
}

class FcmTokenResetTileState extends ConsumerState<FcmTokenResetTile> {
  // Shared with the automatic renewal after a companion reported the token as no longer registered
  static const _cooldown = fcmTokenRenewCooldown;

  DateTime? _lastReset;

  @override
  void initState() {
    super.initState();
    _lastReset = ref.read(settingServiceProvider).read<DateTime?>(UtilityKeys.fcmTokenLastReset, null);
  }

  bool get _onCooldown {
    if (_lastReset == null) return false;
    return DateTime.now().difference(_lastReset!) < _cooldown;
  }

  int get _hoursRemaining {
    final elapsed = DateTime.now().difference(_lastReset!);
    return (_cooldown.inHours - elapsed.inHours).clamp(1, _cooldown.inHours);
  }

  Future<void> _onTap() async {
    final res = await ref
        .read(dialogServiceProvider)
        .showDangerConfirm(
          title: tr('pages.setting.developer.reset_fcm_token.confirm_title'),
          body: tr('pages.setting.developer.reset_fcm_token.confirm_body'),
          actionLabel: tr('pages.setting.developer.reset_fcm_token.confirm_action'),
        );
    if (res?.confirmed != true) return;
    await ref.read(notificationServiceProvider).deleteFirebaseToken();
    final now = DateTime.now();
    await ref.read(settingServiceProvider).write(UtilityKeys.fcmTokenLastReset, now);
    if (!mounted) return;
    setState(() => _lastReset = now);
    ref
        .read(snackBarServiceProvider)
        .show(
          SnackBarConfig(
            title: tr('pages.setting.developer.reset_fcm_token.success_title'),
            message: tr('pages.setting.developer.reset_fcm_token.success'),
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final onCooldown = _onCooldown;
    return ListTile(
      enabled: !onCooldown,
      title: Text('pages.setting.developer.reset_fcm_token.title').tr(),
      subtitle: Text(
        onCooldown
            ? tr('pages.setting.developer.reset_fcm_token.cooldown', args: ['$_hoursRemaining'])
            : tr('pages.setting.developer.reset_fcm_token.subtitle'),
      ),
      onTap: onCooldown ? null : () => _onTap(),
    );
  }
}
