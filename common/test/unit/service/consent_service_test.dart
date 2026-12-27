/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:common/data/enums/consent_entry_type.dart';
import 'package:common/data/enums/consent_status.dart';
import 'package:common/data/model/firestore/consent.dart';
import 'package:common/data/model/firestore/consent_entry.dart';
import 'package:common/data/repository/firebase/consent_repository.dart';
import 'package:common/service/consent_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:test_support/test_support.dart';

/// Records the stored consents instead of writing to Firestore.
class _FakeConsentRepository extends Fake implements ConsentRepository {
  final List<Consent> updated = [];

  @override
  Future<void> update(Consent entity) async => updated.add(entity);
}

void main() {
  setUpAll(setUpTestLogger);

  late _FakeConsentRepository repository;
  late ConsentService service;

  setUp(() {
    repository = _FakeConsentRepository();
    service = ConsentService(consentRepository: repository);
  });

  tearDown(() => service.dispose());

  Consent consent({Map<ConsentEntryType, ConsentEntry> entries = const {}}) =>
      Consent(idHash: 'hash', created: DateTime(2026), lastUpdate: DateTime(2026), entries: entries);

  group('updateConsentEntry', () {
    test('changes the status and keeps the old one in the history', () async {
      final entry = ConsentEntry(
        type: ConsentEntryType.marketingNotifications,
        version: 1,
        status: ConsentStatus.DENIED,
        lastUpdate: DateTime(2026),
      );
      service.currentConsent = consent(entries: {ConsentEntryType.marketingNotifications: entry});

      await service.updateConsentEntry(ConsentEntryType.marketingNotifications, ConsentStatus.GRANTED);

      final stored = repository.updated.single.entries[ConsentEntryType.marketingNotifications]!;
      expect(stored.status, ConsentStatus.GRANTED);
      expect(stored.history.single.status, ConsentStatus.DENIED);
      expect(service.currentConsent, repository.updated.single);
    });

    test('a consent stored without the entry gets it, without a history', () async {
      service.currentConsent = consent();

      await service.updateConsentEntry(ConsentEntryType.marketingNotifications, ConsentStatus.GRANTED);

      final stored = repository.updated.single.entries[ConsentEntryType.marketingNotifications]!;
      expect(stored.type, ConsentEntryType.marketingNotifications);
      expect(stored.version, 1);
      expect(stored.status, ConsentStatus.GRANTED);
      expect(stored.history, isEmpty);
    });
  });
}
