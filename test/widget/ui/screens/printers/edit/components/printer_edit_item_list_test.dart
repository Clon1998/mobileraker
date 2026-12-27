/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:mobileraker/ui/screens/printers/edit/components/printer_edit_item_list.dart';

/// How a reordered list meets items that were added or removed meanwhile, e.g. on another device.
void main() {
  group('mergeItemOrder', () {
    test('no draft is the stored order', () {
      expect(mergeItemOrder(null, ['a', 'b']), ['a', 'b']);
    });

    test('the draft order wins for items in both', () {
      expect(mergeItemOrder(['b', 'a'], ['a', 'b']), ['b', 'a']);
    });

    test('items added meanwhile go last, in their stored order', () {
      expect(mergeItemOrder(['b', 'a'], ['a', 'x', 'b', 'y']), ['b', 'a', 'x', 'y']);
    });

    test('items removed meanwhile leave the order', () {
      expect(mergeItemOrder(['c', 'b', 'a'], ['a', 'c']), ['c', 'a']);
    });

    test('an empty stored list is empty, whatever the draft', () {
      expect(mergeItemOrder(['a'], []), isEmpty);
    });

    test('a draft with a duplicate id keeps it only once', () {
      expect(mergeItemOrder(['a', 'a', 'b'], ['a', 'b']), ['a', 'b']);
    });
  });

  group('applyItemOrder', () {
    test('puts the items in the order; no order keeps them', () {
      final items = [(id: 'a', n: 1), (id: 'b', n: 2), (id: 'c', n: 3)];

      expect(applyItemOrder(items, ['c', 'a'], (i) => i.id).map((i) => i.n), [3, 1, 2]);
      expect(applyItemOrder(items, null, (i) => i.id), items);
    });
  });
}
