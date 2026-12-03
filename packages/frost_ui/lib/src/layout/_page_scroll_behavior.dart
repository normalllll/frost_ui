import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Vertical scroll views keep their own normal decoration and controller, with
/// the scrollbar at the viewport's end edge (the left in right-to-left text),
/// over the content column's end inset. Horizontal ones draw no scrollbar,
/// which would lie over the content. Input, physics and explicit scrollbars
/// survive.
class FrostPageScrollBehavior extends ScrollBehavior {
  const FrostPageScrollBehavior(this.parent);
  final ScrollBehavior parent;
  @override
  TargetPlatform getPlatform(BuildContext context) => parent.getPlatform(context);
  @override
  Set<PointerDeviceKind> get dragDevices => parent.dragDevices;
  @override
  Set<LogicalKeyboardKey> get pointerAxisModifiers => parent.pointerAxisModifiers;
  @override
  MultitouchDragStrategy getMultitouchDragStrategy(BuildContext context) => parent.getMultitouchDragStrategy(context);
  @override
  GestureVelocityTrackerBuilder velocityTrackerBuilder(BuildContext context) => parent.velocityTrackerBuilder(context);
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => parent.getScrollPhysics(context);
  @override
  ScrollViewKeyboardDismissBehavior getKeyboardDismissBehavior(BuildContext context) => parent.getKeyboardDismissBehavior(context);
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => parent.buildOverscrollIndicator(context, child, details);
  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) =>
      axisDirectionToAxis(details.direction) == Axis.vertical ? parent.buildScrollbar(context, child, details) : child;
  @override
  bool shouldNotify(FrostPageScrollBehavior oldDelegate) => parent != oldDelegate.parent;
}
