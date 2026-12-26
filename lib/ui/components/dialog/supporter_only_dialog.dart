/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/service/ui/dialog_service_interface.dart';
import 'package:common/ui/components/supporter_only_feature.dart';
import 'package:common/ui/dialog/mobileraker_dialog.dart';
import 'package:common/util/extensions/go_router_extension.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class SupporterOnlyDialog extends StatelessWidget {
  const SupporterOnlyDialog({
    super.key,
    required this.request,
    required this.completer,
  });
  final DialogRequest request;
  final Function(DialogResponse) completer;

  @override
  Widget build(BuildContext context) {
    final perk = request.data is SupporterPerk ? request.data as SupporterPerk : null;
    return MobilerakerDialog(
      padding: const EdgeInsets.only(top: 12.0, bottom: 6, left: 8, right: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min, // To make the card compact
        children: <Widget>[
          Text(
            'components.supporter_only_feature.dialog_title',
            style: Theme.of(context).textTheme.headlineSmall,
          ).tr(),
          const SizedBox(height: 16.0),
          // The gate passes the perk it locks as the request's data.
          SupporterOnlyFeature(
            text: Text(request.body!),
            perk: perk,
            // The dialog is on the root navigator, above every page: close it before the paywall opens.
            onOpenPaywall: () {
              final router = GoRouter.of(context);
              completer(DialogResponse());
              router.pushPaywall(perk: perk);
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: () => completer(DialogResponse()),
                child: Text(
                  MaterialLocalizations.of(context).closeButtonLabel,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
