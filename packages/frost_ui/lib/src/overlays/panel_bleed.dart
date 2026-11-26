import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Spans a body's own scroll view to the side edges of its sheet or dialog, so
/// the scrollbar sits on the panel's edge.
///
/// It applies to a body that Frost does not scroll: `scrollable: false` on
/// `showFrostSheet` or `FrostDialog`. [builder] receives the panel's horizontal
/// inset, which the scroll view takes inside its viewport (as the `padding` of a
/// `ListView`, or a `SliverPadding` around each sliver of a `CustomScrollView`),
/// so its content stays in line with the rest of the body. The scroll view may
/// share the height with other parts of the body, but must be as wide as the
/// body itself.
///
/// Anywhere else, including inside another [FrostPanelBleed], the padding is
/// zero and the child keeps its place.
class FrostPanelBleed extends StatelessWidget {
  const FrostPanelBleed({required this.builder, super.key});

  final Widget Function(BuildContext context, EdgeInsets padding) builder;

  @override
  Widget build(BuildContext context) {
    final room = context.dependOnInheritedWidgetOfExactType<_PanelRoom>();
    final inset = room == null ? 0.0 : room.inset;
    return _Spread(
      inset: inset,
      child: _PanelRoom(
        inset: 0,
        child: Builder(builder: (context) => builder(context, EdgeInsets.symmetric(horizontal: inset))),
      ),
    );
  }
}

/// Library-only: a panel body held [inset] from the panel's sides, which a
/// [FrostPanelBleed] in it may take back. An inset of zero offers no room.
class FrostPanelBody extends StatelessWidget {
  const FrostPanelBody({required this.inset, required this.child, super.key});
  final double inset;
  final Widget child;

  @override
  Widget build(BuildContext context) => _PanelRoom(
    inset: inset,
    child: _Sides(
      inset: inset,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: inset),
        child: child,
      ),
    ),
  );
}

class _PanelRoom extends InheritedWidget {
  const _PanelRoom({required this.inset, required super.child});
  final double inset;
  @override
  bool updateShouldNotify(_PanelRoom oldWidget) => inset != oldWidget.inset;
}

class _Spread extends SingleChildRenderObjectWidget {
  const _Spread({required this.inset, required super.child});
  final double inset;
  @override
  _RenderSpread createRenderObject(BuildContext context) => _RenderSpread(inset);
  @override
  void updateRenderObject(BuildContext context, _RenderSpread renderObject) => renderObject.inset = inset;
}

/// Lays its child out [inset] past each side of its own box.
class _RenderSpread extends RenderShiftedBox {
  _RenderSpread(this._inset) : super(null);
  double _inset;
  double get inset => _inset;
  set inset(double value) {
    if (value == _inset) return;
    _inset = value;
    markNeedsLayout();
  }

  // An unbounded width has no sides to reach past.
  double _reach(BoxConstraints constraints) => constraints.hasBoundedWidth ? _inset : 0;

  BoxConstraints _childConstraints(BoxConstraints constraints) {
    final reach = _reach(constraints);
    if (reach == 0) return constraints;
    final width = constraints.maxWidth + reach * 2;
    return constraints.copyWith(minWidth: width, maxWidth: width);
  }

  Size _sizeFor(BoxConstraints constraints, Size child) => constraints.constrain(Size(child.width - _reach(constraints) * 2, child.height));

  @override
  double computeMinIntrinsicWidth(double height) => math.max(0, child!.getMinIntrinsicWidth(height) - _inset * 2);
  @override
  double computeMaxIntrinsicWidth(double height) => math.max(0, child!.getMaxIntrinsicWidth(height) - _inset * 2);
  @override
  double computeMinIntrinsicHeight(double width) => child!.getMinIntrinsicHeight(width + _inset * 2);
  @override
  double computeMaxIntrinsicHeight(double width) => child!.getMaxIntrinsicHeight(width + _inset * 2);

  @override
  Size computeDryLayout(BoxConstraints constraints) => _sizeFor(constraints, child!.getDryLayout(_childConstraints(constraints)));

  @override
  void performLayout() {
    final child = this.child!;
    child.layout(_childConstraints(constraints), parentUsesSize: true);
    size = _sizeFor(constraints, child.size);
    (child.parentData! as BoxParentData).offset = Offset(-_reach(constraints), 0);
  }
}

class _Sides extends SingleChildRenderObjectWidget {
  const _Sides({required this.inset, required super.child});
  final double inset;
  @override
  _RenderSides createRenderObject(BuildContext context) => _RenderSides(inset);
  @override
  void updateRenderObject(BuildContext context, _RenderSides renderObject) => renderObject.inset = inset;
}

/// Routes hits beside the body to the spread child at that height. Every box
/// between the two ends at the body's edge and would reject them.
class _RenderSides extends RenderProxyBox {
  _RenderSides(this.inset);
  double inset;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTestChildren(result, position: position)) return true;
    if (position.dx >= inset && position.dx < size.width - inset) return false;
    // Looking just inside the same edge goes through the body, so a hidden or
    // pointer-ignoring subtree is never reached from beside it.
    final edge = position.dx < inset ? inset : size.width - inset - .5;
    final probe = BoxHitTestResult();
    super.hitTestChildren(probe, position: Offset(edge, position.dy));
    // The path runs from the deepest target outwards: the last one that spreads
    // belongs to this body, and any within it to a panel body nested in it.
    _RenderSpread? spread;
    for (final entry in probe.path) {
      if (entry.target case final _RenderSpread found when found.inset > 0) spread = found;
    }
    final target = spread?.child;
    if (target == null) return false;
    // The spread box ends at the body's edge too; its child reaches past it.
    return result.addWithPaintTransform(
      transform: target.getTransformTo(this),
      position: position,
      hitTest: (result, point) => target.hitTest(result, position: point),
    );
  }
}
