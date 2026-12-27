/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/ui/components/notice_card.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import 'connection_tester.dart';

/// The "Test connection" button and what the last test found out.
class ConnectionTestView extends StatelessWidget {
  const ConnectionTestView({super.key, required this.running, required this.result, required this.onTest});

  final bool running;
  final ConnectionTestResult? result;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: running ? null : onTest,
              icon: running
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.network_check),
              label: Text(tr(running ? 'pages.printer_edit.hub.testing' : 'pages.printer_edit.hub.test_connection')),
            ),
          ),
          AnimatedSize(
            duration: kThemeAnimationDuration,
            alignment: Alignment.topCenter,
            child: switch (result) {
              null => const SizedBox(width: double.infinity),
              ConnectionTestPassed(:final uri, :final latency, :final moonrakerVersion, :final klippyState) =>
                NoticeCard(
                  severity: NoticeSeverity.info,
                  icon: const Icon(Icons.check_circle_outline),
                  title: Text(
                    tr('pages.printer_edit.hub.test_passed', args: [uri.toString(), '${latency.inMilliseconds}']),
                  ),
                  body: Text(
                    [
                      if (moonrakerVersion != null)
                        tr('pages.printer_edit.hub.test_moonraker', args: [moonrakerVersion]),
                      if (klippyState != null) tr('pages.printer_edit.hub.test_klipper', args: [klippyState]),
                    ].join('\n'),
                  ),
                ),
              ConnectionTestUnauthorized() => NoticeCard(
                icon: const Icon(Icons.key_off_outlined),
                title: const Text('pages.printer_edit.hub.test_unauthorized').tr(),
                body: const Text('pages.printer_edit.hub.test_unauthorized_body').tr(),
              ),
              ConnectionTestFailed(:final uri, :final reason, :final timedOut, :final timeout) => NoticeCard(
                icon: const Icon(Icons.portable_wifi_off),
                title: Text(tr('pages.printer_edit.hub.test_failed', args: [uri.toString()])),
                body: Text(
                  timedOut
                      ? tr('pages.printer_edit.hub.test_timeout', args: ['${timeout.inSeconds}'])
                      : tr('pages.printer_edit.hub.test_failed_body', args: [reason]),
                ),
              ),
            },
          ),
        ],
      ),
    );
  }
}
