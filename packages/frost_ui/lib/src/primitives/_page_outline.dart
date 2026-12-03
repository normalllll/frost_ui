import 'package:flutter/widgets.dart';

/// The outline of the page area pages move inside, and which surface is the
/// shell's content sheet. [sheet] is that surface widget itself, so only it,
/// not a panel nested inside it, paints as the content sheet.
class FrostPageOutline extends InheritedWidget {
  const FrostPageOutline({super.key, required this.radius, this.sheet, required super.child});
  final BorderRadius radius;
  final Widget? sheet;
  static FrostPageOutline? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostPageOutline>();
  static BorderRadius of(BuildContext context) => maybeOf(context)?.radius ?? BorderRadius.zero;
  @override
  bool updateShouldNotify(FrostPageOutline oldWidget) => radius != oldWidget.radius || sheet != oldWidget.sheet;
}

/// Images keep the panel's curved corners while a page moves inside it.
class FrostPageViewportClip extends CustomClipper<Path> {
  const FrostPageViewportClip({required this.radius, required this.continuous});
  final BorderRadius radius;
  final bool continuous;
  @override
  Path getClip(Size size) {
    final shape = continuous ? RoundedSuperellipseBorder(borderRadius: radius) : RoundedRectangleBorder(borderRadius: radius);
    return shape.getOuterPath(Offset.zero & size);
  }

  @override
  bool shouldReclip(FrostPageViewportClip oldClipper) => radius != oldClipper.radius || continuous != oldClipper.continuous;
}
