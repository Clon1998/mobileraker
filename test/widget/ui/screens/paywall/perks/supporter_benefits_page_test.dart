/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:cached_network_image/cached_network_image.dart';
import 'package:common/service/perk_preview_service.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobileraker/ui/screens/paywall/perks/supporter_benefits_page.dart';
import 'package:test_support/test_support.dart';

/// A cache in which every download fails, like a phone without network.
class _OfflineCacheManager extends Fake implements CacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream.error(const HttpExceptionWithStatus(404, 'not found'));
}

void main() {
  setUpWidgetTests();

  Future<void> pumpPage(
    WidgetTester tester,
    Map<String, PerkPreview> previews, {
    Map<String, bool> remoteBools = const {},
  }) async {
    await tester.pumpRouterApp(
      GoRouter(
        routes: [GoRoute(path: '/', builder: (_, _) => const SupporterBenefitsPage())],
      ),
      device: TestDevice.phone,
      overrides: [
        ...remoteConfigOverrides(bools: remoteBools),
        perkPreviewsProvider.overrideWith((_) async => previews),
        perkPreviewCacheManagerProvider.overrideWithValue(_OfflineCacheManager()),
      ],
    );
    await tester.pumpAndSettle();
  }

  final dashboardTile = find.text('Custom Dashboard');

  testWidgets('without previews the perks expand as before, without an image', (tester) async {
    await pumpPage(tester, const {});

    await tester.tap(dashboardTile);
    await tester.pumpAndSettle();

    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a preview that cannot be loaded takes no space', (tester) async {
    await pumpPage(tester, {
      'custom_dashboard_perk': PerkPreview(image: Uri.parse('https://mobileraker.com/perks/img/dashboard.webp')),
    });

    await tester.tap(dashboardTile);
    await tester.pumpAndSettle();

    final image = find.byType(CachedNetworkImage);
    expect(image, findsOneWidget);
    expect(tester.getSize(image).height, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Spoolman and the temperature chart are not listed while their remote switches are off', (tester) async {
    await pumpPage(tester, const {});
    await tester.scrollUntilVisible(find.text('Developer Contact'), 200);

    expect(find.text('Spoolman-UI', skipOffstage: false), findsNothing);
    expect(find.text('Temperature History', skipOffstage: false), findsNothing);
  });

  testWidgets('Spoolman and the temperature chart are listed while their remote switches lock them', (tester) async {
    await pumpPage(tester, const {}, remoteBools: {'spoolman_page_pay': true, 'graph_page_pay': true});

    await tester.scrollUntilVisible(find.text('Spoolman-UI'), 200);
    await tester.scrollUntilVisible(find.text('Temperature History'), 200);
  });
}
