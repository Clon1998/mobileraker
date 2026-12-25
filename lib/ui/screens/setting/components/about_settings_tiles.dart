/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/service/firebase/remote_config.dart';
import 'package:common/service/misc_providers.dart';
import 'package:common/util/logger.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobileraker_pro/ads/admobs.dart';
import 'package:mobileraker_pro/ads/ui/data_and_privacy_text_button.dart' show DataAndPrivacyTile;
import 'package:url_launcher/url_launcher_string.dart';

import 'settings_tiles.dart';

/// Opens [url] outside the app.
Future<void> launchExternal(String url) async {
  if (await canLaunchUrlString(url)) {
    await launchUrlString(url, mode: LaunchMode.externalApplication);
  } else {
    talker.warning('Could not launch $url');
  }
}

class CrashReportsSettingTile extends HookWidget {
  const CrashReportsSettingTile({super.key});

  @override
  Widget build(BuildContext context) {
    final enabled = useState(FirebaseCrashlytics.instance.isCrashlyticsCollectionEnabled);
    return SwitchListTile(
      title: const Text('pages.setting.developer.crashlytics').tr(),
      value: enabled.value,
      // Debug builds never report crashes.
      onChanged: kDebugMode
          ? null
          : (b) {
              enabled.value = b;
              FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(b);
            },
    );
  }
}

/// Whether Google's UMP consent form applies to the user. Watched, as the provider is auto-dispose and async: a plain
/// read would dispose it again before it has a value.
bool isConsentFormAvailable(BuildContext context, WidgetRef ref) =>
    ref.watch(isConsentFormAvailableProvider).value == true;

/// The privacy options form of Google's UMP SDK (GDPR consent), where it applies to the user. The tile comes from the
/// pro package, as the app itself doesn't depend on the ads SDK.
class ConsentFormSettingTile extends ConsumerWidget {
  const ConsentFormSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isConsentFormAvailable(context, ref)) return const SizedBox.shrink();
    return DataAndPrivacyTile(subtitle: const Text('pages.setting.consent_hint').tr());
  }
}

class VersionSettingTile extends ConsumerWidget {
  const VersionSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(versionInfoProvider).value;
    return ListTile(
      title: const Text('components.app_version_display.version').tr(),
      subtitle: Text(version == null ? '…' : '${version.version}-${version.buildNumber}'),
    );
  }
}

class EulaSettingTile extends ConsumerWidget {
  const EulaSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SettingsLinkTile(title: 'EULA', external: true, onTap: () => launchExternal(ref.read(eulaUrlProvider)));
  }
}

class LicensesSettingTile extends ConsumerWidget {
  const LicensesSettingTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SettingsLinkTile(
      title: 'pages.setting.about.licenses'.tr(),
      onTap: () {
        final version = ref
            .read(versionInfoProvider)
            .maybeWhen(orElse: () => 'unavailable', data: (d) => '${d.version}-${d.buildNumber}');
        showLicensePage(
          context: context,
          applicationVersion: version,
          applicationLegalese: 'Copyright (c) 2021 - ${DateTime.now().year} Patrick Schmidt',
          applicationIcon: Center(child: SvgPicture.asset('assets/vector/mr_logo.svg', width: 80, height: 80)),
        );
      },
    );
  }
}
