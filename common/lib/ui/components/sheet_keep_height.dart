/*
 * Copyright (c) 2026. Patrick Schmidt.
 * All rights reserved.
 */

import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps a content-sized sheet from shrinking while [hold] is true, e.g. while a search is active: the body keeps the
/// tallest height it had since [hold] turned on, so the search field the user types in doesn't jump down when fewer
/// (or no) results show. The child sits at the top of that space. Once [hold] is false, the body follows its child
/// again.
class SheetKeepHeight extends SingleChildRenderObjectWidget {
  const SheetKeepHeight({super.key, required this.hold, required super.child});

  final bool hold;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSheetKeepHeight(hold);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderSheetKeepHeight).hold = hold;
}

class _RenderSheetKeepHeight extends RenderProxyBox {
  _RenderSheetKeepHeight(this._hold);

  bool _hold;
  double _kept = 0;

  set hold(bool value) {
    if (value == _hold) return;
    _hold = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints.loosen(), parentUsesSize: true);
    final height = _hold ? max(child.size.height, _kept) : child.size.height;
    size = constraints.constrain(Size(constraints.maxWidth.isFinite ? constraints.maxWidth : child.size.width, height));
    _kept = size.height;
  }

  @override
  double computeMinIntrinsicHeight(double width) => max(super.computeMinIntrinsicHeight(width), _hold ? _kept : 0);

  @override
  double computeMaxIntrinsicHeight(double width) => max(super.computeMaxIntrinsicHeight(width), _hold ? _kept : 0);
}
