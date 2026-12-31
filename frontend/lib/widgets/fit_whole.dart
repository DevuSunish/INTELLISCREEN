import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Shows all of [child] in the space there is, without scrolling: as large as
/// possible, up to [largest] times its own size. Unlike a FittedBox, the text
/// wraps again at each size, so it fills the width.
class FitWhole extends SingleChildRenderObjectWidget {
  const FitWhole({super.key, this.largest = 1, required Widget super.child});

  final double largest;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderFitWhole(largest);

  @override
  void updateRenderObject(BuildContext context, RenderFitWhole renderObject) =>
      renderObject.largest = largest;
}

class RenderFitWhole extends RenderProxyBox {
  RenderFitWhole(this._largest);

  double _largest;
  set largest(double value) {
    if (value == _largest) return;
    _largest = value;
    markNeedsLayout();
  }

  /// How large the child is drawn.
  double scale = 1;
  Offset _offset = Offset.zero;

  @override
  void performLayout() {
    size = constraints.biggest;
    final child = this.child!;
    // A word wider than the line would be broken in two.
    final word = child.getMinIntrinsicWidth(double.infinity);
    final most = word > 0 ? math.min(_largest, size.width / word) : _largest;

    bool fits(double value) {
      child.layout(
        BoxConstraints.tightFor(width: size.width / value),
        parentUsesSize: true,
      );
      return child.size.height * value <= size.height;
    }

    var high = most;
    if (!fits(high)) {
      var low = high / 8;
      for (var i = 0; i < 9; i++) {
        final middle = (low + high) / 2;
        fits(middle) ? low = middle : high = middle;
      }
      high = low;
      fits(high);
    }
    scale = high;
    _offset = Offset(
      0,
      math.max(0, (size.height - child.size.height * scale) / 2),
    );
  }

  Matrix4 get _transform =>
      Matrix4.translationValues(_offset.dx, _offset.dy, 0)
        ..scaleByDouble(scale, scale, 1, 1);

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);

  @override
  void paint(PaintingContext context, Offset offset) {
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      super.paint,
      oldLayer: layer as TransformLayer?,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (result, position) =>
            super.hitTestChildren(result, position: position),
      );
}
