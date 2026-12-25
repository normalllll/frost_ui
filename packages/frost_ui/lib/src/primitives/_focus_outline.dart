import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Shared concentric keyboard outline, outside the control's feedback shape,
/// or as far [inside] it.
class FrostFocusOutlinePainter extends CustomPainter {
  const FrostFocusOutlinePainter(this.shape, this.color, this.width, this.direction, {this.inside = false});
  final ShapeBorder shape;
  final Color color;
  final double width;
  final TextDirection direction;
  final bool inside;

  // A gap between the hit surface and the keyboard ring.
  static const _gap = 2.0;

  /// How far a ring of [width] reaches outside its surface.
  static double outsetOf(double width) => _gap + width;

  @override
  void paint(Canvas canvas, Size size) {
    final gap = (width / 2 + _gap) * (inside ? -1 : 1);
    final rect = (Offset.zero & size).inflate(gap);
    if (rect.isEmpty) return;
    // Grow rounded corners with the ring so it stays concentric with the
    // surface instead of pinching tighter at each corner.
    Radius grown(Radius radius) => Radius.elliptical(math.max(0, radius.x + gap), math.max(0, radius.y + gap));
    BorderRadius corners(BorderRadiusGeometry radius) => switch (radius.resolve(direction)) {
      final at => BorderRadius.only(
        topLeft: grown(at.topLeft),
        topRight: grown(at.topRight),
        bottomLeft: grown(at.bottomLeft),
        bottomRight: grown(at.bottomRight),
      ),
    };
    final ringShape = switch (shape) {
      RoundedSuperellipseBorder(:final borderRadius) => RoundedSuperellipseBorder(borderRadius: corners(borderRadius)),
      RoundedRectangleBorder(:final borderRadius) => RoundedRectangleBorder(borderRadius: corners(borderRadius)),
      _ => shape,
    };
    canvas.drawPath(
      ringShape.getOuterPath(rect, textDirection: direction),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }

  @override
  bool shouldRepaint(FrostFocusOutlinePainter oldDelegate) =>
      shape != oldDelegate.shape ||
      color != oldDelegate.color ||
      width != oldDelegate.width ||
      direction != oldDelegate.direction ||
      inside != oldDelegate.inside;
}
