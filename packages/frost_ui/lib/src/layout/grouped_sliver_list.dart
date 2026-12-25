import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '_chrome_scroll_away.dart';
import 'pinned_chrome.dart';

/// Library-only: one lazy list in groups. The heading of the group at the top
/// of the scroll area stays there and is pushed off by the next one, below the
/// page header lying over the scroll view and the pinned slivers before it.
///
/// A heading scrolls as an entry of the list, where it is read and focused. A
/// second copy, for the pointer only, stands in for it once it has scrolled
/// past the pin line. The entries are not painted and take no pointer under
/// that copy, so it needs no background of its own.
class FrostGroupedSliverList extends StatelessWidget {
  const FrostGroupedSliverList({
    required this.itemCount,
    required this.starts,
    required this.itemBuilder,
    required this.headingBuilder,
    this.itemKey,
    this.groupKey,
    super.key,
  });
  final int itemCount;

  /// The index of each group's first item, ascending from 0.
  final List<int> starts;
  final IndexedWidgetBuilder itemBuilder;

  /// Builds the heading of a group by its position in [starts].
  final IndexedWidgetBuilder headingBuilder;

  /// The identity of an item by its index, and with it that of a group by its
  /// position in [starts]: entries then keep their State when they move.
  final Object? Function(int index)? itemKey, groupKey;

  @override
  Widget build(BuildContext context) => _PinnedHeading(
    // An entry is a heading or an item: each heading moves the items after it
    // one entry on.
    headings: [for (final (group, start) in starts.indexed) start + group],
    top: MediaQuery.paddingOf(context).top,
    chrome: frostPinnedBodyChrome(context),
    list: SliverList(
      delegate: frostKeyedDelegate(
        count: itemCount + starts.length,
        builder: (context, entry) {
          final group = _groupOf(entry);
          return _isHeading(entry, group) ? headingBuilder(context, group) : itemBuilder(context, entry - group - 1);
        },
        keyOf: itemKey == null
            ? null
            : (entry) {
                final group = _groupOf(entry), heading = _isHeading(entry, group);
                return (heading, heading ? groupKey?.call(group) : itemKey!(entry - group - 1));
              },
      ),
    ),
    heading: _copy(),
    measured: TickerMode(enabled: false, child: _copy()),
  );

  /// The heading of the group that its constraints name, for the pointer only.
  Widget _copy() => ExcludeFocus(
    child: LayoutBuilder(
      builder: (context, constraints) => switch ((constraints as _HeadingConstraints).group) {
        final group? when group < starts.length => KeyedSubtree(key: ValueKey(group), child: headingBuilder(context, group)),
        _ => const SizedBox.shrink(),
      },
    ),
  );

  bool _isHeading(int entry, int group) => entry == starts[group] + group;

  int _groupOf(int entry) => _lastWhere(starts.length, (group) => starts[group] + group <= entry);
}

/// Library-only: a lazy list's children, which with [keyOf] keep their State
/// when the order changes. Several children may have equal keys: they are told
/// apart by their order. A key is asked for once per child and build of the
/// list, and only as far down as a child is built or looked for.
SliverChildBuilderDelegate frostKeyedDelegate({required int count, required IndexedWidgetBuilder builder, Object? Function(int index)? keyOf}) {
  if (keyOf == null) return SliverChildBuilderDelegate(builder, childCount: count);
  final keys = <Key>[], indexes = <Key, int>{}, seen = <Object?, int>{};
  void add() {
    final id = keyOf(keys.length);
    final key = ValueKey((id, seen.update(id, (before) => before + 1, ifAbsent: () => 0)));
    indexes[key] = keys.length;
    keys.add(key);
  }

  return SliverChildBuilderDelegate(
    (context, index) {
      while (keys.length <= index) {
        add();
      }
      return KeyedSubtree(key: keys[index], child: builder(context, index));
    },
    childCount: count,
    findChildIndexCallback: (key) {
      while (!indexes.containsKey(key) && keys.length < count) {
        add();
      }
      return indexes[key];
    },
  );
}

/// The last index below [count] that passes [test], when those that pass come
/// first; 0 when none does.
int _lastWhere(int count, bool Function(int index) test) {
  var low = 0, high = count;
  while (high - low > 1) {
    final middle = (low + high) ~/ 2;
    if (test(middle)) {
      low = middle;
    } else {
      high = middle;
    }
  }
  return low;
}

/// Carries the group whose heading a copy shows, so it is built in the frame
/// that needs it.
class _HeadingConstraints extends BoxConstraints {
  _HeadingConstraints(BoxConstraints box, this.group)
    : super(minWidth: box.minWidth, maxWidth: box.maxWidth, minHeight: box.minHeight, maxHeight: box.maxHeight);
  final int? group;
  @override
  bool operator ==(Object other) => other is _HeadingConstraints && super == other && group == other.group;
  @override
  int get hashCode => Object.hash(super.hashCode, group);
}

enum _Slot { list, heading, measured }

class _PinnedHeading extends SlottedMultiChildRenderObjectWidget<_Slot, RenderObject> {
  const _PinnedHeading({required this.headings, required this.top, required this.chrome, required this.list, required this.heading, required this.measured});
  final List<int> headings;
  final double top;
  final ({double rowRoom, FrostChromeScrollAway away})? chrome;
  final Widget list, heading, measured;

  @override
  Iterable<_Slot> get slots => _Slot.values;

  @override
  Widget childForSlot(_Slot slot) => switch (slot) {
    _Slot.list => list,
    _Slot.heading => heading,
    _Slot.measured => measured,
  };

  @override
  _RenderPinnedHeading createRenderObject(BuildContext context) => _RenderPinnedHeading(headings, top + (chrome?.rowRoom ?? 0), chrome?.away);

  @override
  void updateRenderObject(BuildContext context, _RenderPinnedHeading renderObject) => renderObject
    ..headings = headings
    ..top = top + (chrome?.rowRoom ?? 0)
    ..away = chrome?.away;
}

class _RenderPinnedHeading extends RenderSliver
    with SlottedContainerRenderObjectMixin<_Slot, RenderObject>, RenderSliverHelpers
    implements RenderAbstractViewport {
  _RenderPinnedHeading(this._headings, this._top, this._away);

  /// The entry of each group's heading.
  List<int> _headings;
  set headings(List<int> value) {
    _headings = value;
    markNeedsLayout();
  }

  /// How far a page header reaches over the top of the scroll view.
  double _top;
  set top(double value) {
    if (_top == value) return;
    _top = value;
    markNeedsLayout();
  }

  /// The header's row that slides away; the heading follows it.
  FrostChromeScrollAway? _away;
  set away(FrostChromeScrollAway? value) {
    if (identical(_away, value)) return;
    if (attached) _listen(false);
    _away = value;
    if (attached) _listen(true);
    markNeedsLayout();
  }

  void _listen(bool on) {
    for (final Listenable? link in [_away, _away?.hidden]) {
      on ? link?.addListener(markNeedsLayout) : link?.removeListener(markNeedsLayout);
    }
  }

  /// Where the second copy lies from this sliver's visible start, or null
  /// while the group's own heading is in view.
  double? _pinned;
  final _clip = LayerHandle<ClipPathLayer>();

  RenderSliverMultiBoxAdaptor get _list => childForSlot(_Slot.list)! as RenderSliverMultiBoxAdaptor;
  RenderBox get _heading => childForSlot(_Slot.heading)! as RenderBox;

  /// Never shown: the heading of the first laid-out entry's group while that
  /// group's own and shown headings are not laid out, for its extent alone.
  RenderBox get _measured => childForSlot(_Slot.measured)! as RenderBox;
  int _shownGroup = 0;
  double _extentOf(RenderBox box) => constraints.axis == Axis.vertical ? box.size.height : box.size.width;
  double get _headingExtent => _extentOf(_heading);
  int _groupAt(RenderBox? entry) {
    final index = entry == null ? 0 : _list.indexOf(entry);
    return _lastWhere(_headings.length, (group) => _headings[group] <= index);
  }

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! SliverPhysicalParentData) child.parentData = SliverPhysicalParentData();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _listen(true);
  }

  @override
  void detach() {
    _listen(false);
    super.detach();
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }

  /// How much of the page header, [reach] deep, lies over this sliver.
  double _covered(double reach) => constraints.axisDirection == AxisDirection.down && constraints.growthDirection == GrowthDirection.forward
      ? math.max(0, reach - (constraints.viewportMainAxisExtent - constraints.remainingPaintExtent))
      : 0;

  @override
  void performLayout() {
    final list = _list..layout(constraints, parentUsesSize: true);
    geometry = list.geometry;
    if (geometry!.scrollOffsetCorrection != null) return;
    final line = math.max(constraints.overlap, _covered(_top - (_away?.offset ?? 0)));
    var at = list.firstChild;
    for (var child = at; child != null && list.childMainAxisPosition(child) <= line; child = list.childAfter(child)) {
      at = child;
    }
    final box = constraints.asBoxConstraints(), group = _shownGroup = _groupAt(at), first = _groupAt(list.firstChild);
    _heading.layout(_HeadingConstraints(box, group), parentUsesSize: true);
    final measures = first != group && _entry(_headings[first]) == null;
    _measured.layout(_HeadingConstraints(box, measures ? first : null), parentUsesSize: true);

    final own = _positionOf(_headings.isEmpty ? 0 : _headings[group]);
    // An own heading that is not laid out has scrolled far past the line.
    if (at == null || !geometry!.visible || (own != null && own >= line)) {
      _pinned = null;
      return;
    }
    final end = (group + 1 < _headings.length ? _positionOf(_headings[group + 1]) : null) ?? geometry!.scrollExtent - constraints.scrollOffset;
    _pinned = math.min(line, end - _headingExtent);
  }

  RenderBox? _entry(int index) {
    final list = _list;
    for (var child = list.firstChild; child != null; child = list.childAfter(child)) {
      if (list.indexOf(child) == index) return child;
    }
    return null;
  }

  /// Where a laid-out entry begins, from this sliver's visible start.
  double? _positionOf(int index) => switch (_entry(index)) {
    final entry? => _list.childMainAxisPosition(entry),
    null => null,
  };

  /// How much the heading of a laid-out item's group will cover at the top.
  double _extentAbove(RenderBox item) {
    final group = _groupAt(item);
    return _extentOf(_entry(_headings[group]) ?? (group == _shownGroup ? _heading : _measured));
  }

  @override
  double childMainAxisPosition(RenderObject child) => identical(child, _heading) ? _pinned ?? 0 : 0;

  @override
  double? childScrollOffset(RenderObject child) => identical(child, _heading) ? constraints.scrollOffset + childMainAxisPosition(child) : 0;

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    if (child is RenderBox) applyPaintTransformForBoxChild(child, transform);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void list(PaintingContext context, Offset offset) => context.paintChild(_list, offset);
    final pinned = _pinned;
    if (pinned == null) {
      _clip.layer = null;
      if (geometry!.visible) list(context, offset);
      return;
    }
    final transform = Matrix4.identity();
    applyPaintTransform(_heading, transform);
    final at = MatrixUtils.transformPoint(transform, Offset.zero);
    // Only the heading's own band is cut out: a translucent page header above
    // it still has the entries behind it, and their ink may leave the column.
    final reach = constraints.crossAxisExtent + constraints.viewportMainAxisExtent;
    final around = (Offset.zero & getAbsoluteSize()).inflate(reach), size = _heading.size;
    final band = constraints.axis == Axis.vertical
        ? Rect.fromLTRB(around.left, at.dy, around.right, at.dy + size.height)
        : Rect.fromLTRB(at.dx, around.top, at.dx + size.width, around.bottom);
    _clip.layer = context.pushClipPath(
      needsCompositing,
      offset,
      around,
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(around)
        ..addRect(band),
      list,
      clipBehavior: Clip.hardEdge,
      oldLayer: _clip.layer,
    );
    context.paintChild(_heading, offset + at);
  }

  @override
  bool hitTestChildren(SliverHitTestResult result, {required double mainAxisPosition, required double crossAxisPosition}) {
    if (_pinned case final pinned? when mainAxisPosition >= pinned && mainAxisPosition < pinned + _headingExtent) {
      return hitTestBoxChild(BoxHitTestResult.wrap(result), _heading, mainAxisPosition: mainAxisPosition, crossAxisPosition: crossAxisPosition);
    }
    return _list.hitTest(result, mainAxisPosition: mainAxisPosition, crossAxisPosition: crossAxisPosition);
  }

  // The entry itself is read, so the copy would repeat it.
  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) => visitor(_list);

  /// [target] as the entry holding it, reaching back over what lies on the
  /// entries at the top, so a reveal stops below the pinned heading.
  (RenderObject, Rect?) _clearOfHeading(RenderObject target, Rect? rect) {
    if (target is! RenderBox) return (target, rect);
    RenderObject entry = target;
    while (!identical(entry.parent, _list)) {
      final parent = entry.parent;
      if (parent == null || identical(parent, this)) return (target, rect);
      entry = parent;
    }
    final box = entry as RenderBox, heading = _headings.contains(_list.indexOf(box));
    final before = math.max(0.0, _covered(_top) - constraints.overlap) + (heading ? 0 : _extentAbove(box));
    final shown = MatrixUtils.transformRect(target.getTransformTo(box), rect ?? target.paintBounds);
    return (
      box,
      switch (applyGrowthDirectionToAxisDirection(constraints.axisDirection, constraints.growthDirection)) {
        AxisDirection.down => Rect.fromLTRB(shown.left, shown.top - before, shown.right, shown.bottom),
        AxisDirection.up => Rect.fromLTRB(shown.left, shown.top, shown.right, shown.bottom + before),
        AxisDirection.right => Rect.fromLTRB(shown.left - before, shown.top, shown.right, shown.bottom),
        AxisDirection.left => Rect.fromLTRB(shown.left, shown.top, shown.right + before, shown.bottom),
      },
    );
  }

  @override
  RevealedOffset getOffsetToReveal(RenderObject target, double alignment, {Rect? rect, Axis? axis}) {
    final viewport = RenderAbstractViewport.of(parent);
    final (entry, shown) = _clearOfHeading(target, rect);
    return viewport.getOffsetToReveal(entry, alignment, rect: shown, axis: axis);
  }

  @override
  void showOnScreen({RenderObject? descendant, Rect? rect, Duration duration = Duration.zero, Curve curve = Curves.ease}) {
    if (descendant == null || identical(descendant, this)) {
      super.showOnScreen(descendant: descendant, rect: rect, duration: duration, curve: curve);
      return;
    }
    final (entry, shown) = _clearOfHeading(descendant, rect);
    super.showOnScreen(descendant: entry, rect: shown, duration: duration, curve: curve);
  }
}
