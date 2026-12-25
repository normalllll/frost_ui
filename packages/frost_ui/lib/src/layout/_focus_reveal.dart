import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/_focus_modality.dart';
import '../foundation/metrics.dart';
import '../primitives/_focus_outline.dart';
import 'pinned_chrome.dart';

/// Library-only, once per app: gives a control that a key moved the focus to
/// room for its focus ring, clear of the bars lying over its scroll views.
///
/// Focus traversal scrolls the control's own box to the very edge of each
/// viewport, where the ring outside the box is cut off and a page header over
/// the body covers it. This finishes that scroll before the frame is drawn.
/// What is already in view with its ring does not move.
class FrostFocusReveal extends StatefulWidget {
  const FrostFocusReveal({required this.child, super.key});
  final Widget child;

  @override
  State<FrostFocusReveal> createState() => _FocusRevealState();
}

class _FocusRevealState extends State<FrostFocusReveal> {
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusMoved);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusMoved);
    super.dispose();
  }

  static final _arrows = {LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight};

  void _focusMoved() {
    final node = FocusManager.instance.primaryFocus, context = node?.context;
    if (node is FocusScopeNode || context == null || !context.mounted) return;
    if (!FrostInputModality.instance.keyboard || FocusManager.instance.highlightMode != FocusHighlightMode.traditional) return;
    // The focus moves while its key is still down. A focus the App sets on its
    // own, such as an autofocus, scrolls nothing.
    final keyboard = HardwareKeyboard.instance, keys = keyboard.logicalKeysPressed;
    // With one of these a key belongs to the system or the App, such as going
    // back or changing the tab, and the focus moves only as a result.
    if (keyboard.isControlPressed || keyboard.isAltPressed || keyboard.isMetaPressed) return;
    final tab = keys.contains(LogicalKeyboardKey.tab);
    if (tab || keys.any(_arrows.contains) && context.getInheritedWidgetOfExactType<FrostFocusRevealOwner>() == null) _reveal(context);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Marks a component whose arrow keys move the focus and which scrolls to it
/// itself, without moving the scroll views around it.
class FrostFocusRevealOwner extends InheritedWidget {
  const FrostFocusRevealOwner({required super.child, super.key});
  @override
  bool updateShouldNotify(FrostFocusRevealOwner oldWidget) => false;
}

void _reveal(BuildContext focused) {
  final box = focused.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return;
  RenderBox target = box;
  var rect = (Offset.zero & box.size).inflate(FrostFocusOutlinePainter.outsetOf(FrostMetrics.focusBorderWidth));
  for (var scrollable = Scrollable.maybeOf(focused); scrollable != null; scrollable = Scrollable.maybeOf(scrollable.context)) {
    final position = scrollable.position;
    final viewport = RenderAbstractViewport.maybeOf(target.parent);
    if (viewport is! RenderBox || !position.hasPixels || !position.hasContentDimensions || !position.hasViewportDimension) return;
    final view = viewport! as RenderBox;
    // A bar pinned in the scroll view does not move with it.
    for (RenderObject? node = target; node != null && !identical(node, view); node = node.parent) {
      if (node is RenderSliverPersistentHeader) return;
    }
    final extent = position.viewportDimension;
    final leading = viewport.getOffsetToReveal(target, 0, rect: rect), trailing = viewport.getOffsetToReveal(target, 1, rect: rect);
    final shape = MatrixUtils.transformRect(target.getTransformTo(view), rect);
    final vertical = position.axis == Axis.vertical;
    // Scroll offsets of the target's two ends. Paint positions would be those
    // from before traversal scrolled, as nothing is laid out since.
    final end = trailing.offset + extent, start = end - (vertical ? shape.height : shape.width);
    final bars = vertical ? _barsOver(scrollable.context, view) : (top: 0.0, topNow: 0.0, bottom: 0.0);
    final reversed = axisDirectionIsReversed(position.axisDirection);
    // Slivers pinned before the target, and the headings of a grouped list,
    // which count the page header themselves.
    final pinned = start - leading.offset;
    final before = math.max(reversed ? bars.bottom : bars.top, pinned);
    final beforeNow = reversed ? before : math.max(bars.topNow, pinned - (bars.top - bars.topNow));
    final after = reversed ? bars.top : bars.bottom;
    // Pages hold their place; a target too large for its room keeps the place
    // traversal gave it; and a scroll in progress is its owner's.
    final fits = end - start <= extent - before - after;
    if (fits && position is! PageMetrics && !position.isScrollingNotifier.value) {
      final offset = start - position.pixels < beforeNow
          ? start - before
          : end - position.pixels > extent - after
          ? end - extent + after
          : position.pixels;
      final to = offset.clamp(position.minScrollExtent, position.maxScrollExtent);
      if ((to - position.pixels).abs() > .01) position.jumpTo(to);
    }
    // Around this scroll view the target is where it will be laid out in it.
    final from = reversed ? extent - (end - position.pixels) : start - position.pixels;
    // Across the axis it keeps its ring, which an unclipped shelf shows.
    final near = math.max(0.0, from), far = math.min(extent, from + end - start);
    if (far <= near) return;
    rect = vertical ? Rect.fromLTRB(shape.left, near, shape.right, far) : Rect.fromLTRB(near, shape.top, far, shape.bottom);
    target = view;
  }
}

/// How much of [view]'s top and bottom the bars over the page cover: at the
/// top with its sliding row back, and as it shows now.
({double top, double topNow, double bottom}) _barsOver(BuildContext context, RenderBox view) {
  final top = view.localToGlobal(Offset.zero).dy, bottom = top + view.size.height;
  final chrome = frostPinnedChromeLine(context);
  final media = context.getInheritedWidgetOfExactType<MediaQuery>()?.data;
  return (
    top: chrome == null ? 0 : math.max(0, chrome.full - top),
    topNow: chrome == null ? 0 : math.max(0, chrome.shown - top),
    bottom: media == null || media.padding.bottom == 0 ? 0 : math.max(0, bottom - (media.size.height - media.padding.bottom)),
  );
}
