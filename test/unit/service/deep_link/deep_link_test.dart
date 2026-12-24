/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/service/deep_link/deep_link.dart';

DeepLink? parse(String link) => DeepLink.tryParse(Uri.parse(link));

void main() {
  group('add-printer', () {
    test('reads the values after #', () {
      final link = parse('https://mobileraker.com/add-printer#url=http%3A%2F%2F192.0.2.10&name=Workshop&apikey=abc123');

      expect(link, AddPrinterLink(url: Uri.parse('http://192.0.2.10'), name: 'Workshop', apiKey: 'abc123'));
    });

    test('accepts query parameters, the ones after # win', () {
      final link = parse('https://mobileraker.com/add-printer?url=192.0.2.10&name=Query#name=Fragment');

      expect(link, AddPrinterLink(url: Uri.parse('http://192.0.2.10'), name: 'Fragment'));
    });

    test('works with the custom scheme', () {
      final link = parse('mobileraker://add-printer#url=https%3A%2F%2Fprinter.local');

      expect(link, AddPrinterLink(url: Uri.parse('https://printer.local')));
    });

    test('only url is required', () {
      expect(parse('https://mobileraker.com/add-printer#url=192.0.2.10'), isA<AddPrinterLink>());
      expect(parse('https://mobileraker.com/add-printer#name=Workshop'), isNull);
      expect(parse('https://mobileraker.com/add-printer'), isNull);
    });

    test('a bare host or host:port becomes http', () {
      expect(
        (parse('https://mobileraker.com/add-printer#url=printer.local%3A7125') as AddPrinterLink).url,
        Uri.parse('http://printer.local:7125'),
      );
      expect(
        (parse('https://mobileraker.com/add-printer#url=192.0.2.10%3A7125') as AddPrinterLink).url,
        Uri.parse('http://192.0.2.10:7125'),
      );
    });

    test('a WebSocket address becomes the printer address', () {
      final link = parse('https://mobileraker.com/add-printer#url=ws%3A%2F%2F192.0.2.10%3A7125%2Fwebsocket');

      expect((link as AddPrinterLink).url, Uri.parse('http://192.0.2.10:7125'));
    });

    test('rejects other schemes', () {
      expect(parse('https://mobileraker.com/add-printer#url=javascript%3Aalert(1)'), isNull);
      expect(parse('https://mobileraker.com/add-printer#url=file%3A%2F%2F%2Fetc%2Fpasswd'), isNull);
      expect(parse('https://mobileraker.com/add-printer#url=ftp%3A%2F%2F192.0.2.10'), isNull);
    });

    test('drops optional values that are too long or empty, strips control characters', () {
      final longName = 'a' * (DeepLink.maxNameLength + 1);
      final link =
          parse('https://mobileraker.com/add-printer#url=192.0.2.10&name=$longName&apikey=%20') as AddPrinterLink;

      expect(link.name, isNull);
      expect(link.apiKey, isNull);
      expect(
        (parse('https://mobileraker.com/add-printer#url=192.0.2.10&name=Work%0Ashop') as AddPrinterLink).name,
        'Workshop',
      );
    });

    test('rejects a url that is too long', () {
      final url = 'http://192.0.2.10/${'a' * DeepLink.maxUrlLength}';
      expect(parse('https://mobileraker.com/add-printer#url=${Uri.encodeComponent(url)}'), isNull);
    });

    test('invalid percent encoding is not a crash', () {
      expect(parse('https://mobileraker.com/add-printer#url=%E0%A4%A'), isNull);
    });

    test('needsExpertForm only with a path', () {
      expect(AddPrinterLink(url: Uri.parse('http://192.0.2.10:7125')).needsExpertForm, isFalse);
      expect(AddPrinterLink(url: Uri.parse('https://example.com/printer')).needsExpertForm, isTrue);
    });

    test('toString hides the API key', () {
      final link = AddPrinterLink(url: Uri.parse('http://192.0.2.10'), apiKey: 'secret');
      expect(link.toString(), isNot(contains('secret')));
    });
  });

  group('printer', () {
    const uuid = '4f1c2c8e-7d3a-4b8e-9a5e-1f2e3d4c5b6a';

    test('https and custom scheme', () {
      expect(parse('https://mobileraker.com/printer/$uuid'), const OpenPrinterLink(uuid));
      expect(parse('mobileraker://printer/$uuid'), const OpenPrinterLink(uuid));
    });

    test('needs exactly one id', () {
      expect(parse('https://mobileraker.com/printer'), isNull);
      expect(parse('https://mobileraker.com/printer/$uuid/files'), isNull);
      expect(parse('mobileraker://printer/not%20an%20id'), isNull);
    });
  });

  test('ignores other hosts, schemes and paths', () {
    expect(parse('https://example.com/add-printer#url=192.0.2.10'), isNull);
    expect(parse('http://mobileraker.com/add-printer#url=192.0.2.10'), isNull);
    expect(parse('https://mobileraker.com/'), isNull);
    expect(parse('https://mobileraker.com/eula.html'), isNull);
    expect(parse('mobileraker://octoeverywhere?appApiToken=x'), isNull);
    expect(parse('mobileraker://obico?tunnel_endpoint=x'), isNull);
  });
}
