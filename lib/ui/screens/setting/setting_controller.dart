/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:url_launcher/url_launcher_string.dart';

part 'setting_controller.g.dart';

@riverpod
class SettingPageController extends _$SettingPageController {
  @override
  void build() {
    return;
  }

  Future<void> openCompanion() async {
    const String url = 'https://github.com/Clon1998/mobileraker_companion#companion---installation';
    if (await canLaunchUrlString(url)) {
      await launchUrlString(url, mode: LaunchMode.externalApplication);
    } else {
      throw 'Could not launch $url';
    }
  }
}
