/*
 * Copyright (c) 2023-2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/supporter_perk.dart';
import 'package:common/util/extensions/go_router_extension.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_vector_icons/flutter_vector_icons.dart';
import 'package:go_router/go_router.dart';

class SupporterOnlyFeature extends StatelessWidget {
  const SupporterOnlyFeature({super.key, required this.text, this.header, this.perk, this.onOpenPaywall});

  final Widget text;
  final Widget? header;

  /// The perk this gate locks. The paywall then opens with that perk's showcase.
  final SupporterPerk? perk;

  /// Replaces opening the paywall, e.g. for a dialog that has to close first.
  final VoidCallback? onOpenPaywall;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        header ??
            const Padding(
              padding: EdgeInsets.only(bottom: 8.0),
              child: Icon(
                FontAwesome5Solid.hand_holding_heart,
                size: 32,
              ),
            ),
        DefaultTextStyle(textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall!, child: text),
        TextButton(
            onPressed: onOpenPaywall ?? () => GoRouter.of(context).pushPaywall(perk: perk),
            child: const Text('components.supporter_only_feature.button').tr())
      ],
    );
  }
}
