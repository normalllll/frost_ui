import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show clampDouble, listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/metrics.dart';
import '../foundation/spacing.dart';
import '../foundation/tokens.dart';
import '../motion/_material_reveal.dart';
import '../primitives/_on_media_chrome_scope.dart';
import '../primitives/_page_outline.dart';
import '../primitives/surface.dart';
import '_chrome_body_scope.dart';
import '_chrome_scroll_away.dart';
import '_header_search_body.dart';
import '_page_scroll_behavior.dart';
import 'chrome_active_body.dart';
import 'content_viewport.dart';

part 'pinned_chrome_cover.dart';
part 'pinned_chrome_glass.dart';
part 'pinned_sections_sliver.dart';

/// A bar pinned over the top of a scrolling body. The body scrolls beneath
/// the bar, and the bar's glass material appears once content is actually
/// underneath it, so a page at rest keeps one continuous backdrop.
///
/// The body receives the bar's height as its top [MediaQuery] padding, which
/// insets the scrollbar; scroll views add [FrostChromeSpacer] as their first
/// sliver so the first item starts below the bar.
///
/// System top and horizontal safe areas surround chrome, without changing its
/// own height. Chrome descendants receive consumed MediaQuery padding. Nested
/// pinned bars do not mistake the body's reserved bar height for a system inset.
///
/// Scrolling over the bar scrolls the list beneath it: wheel and drag input
/// that no control in the bar takes goes to the vertical scroll view under
/// the pointer.
///
/// Chrome with two pinned rows, such as a page header above section tabs that
/// did not fit in its row, can let its top row slide away while the body
/// scrolls on and return when it scrolls back. The body keeps the full
/// reserved height, so its scroll position, spacer and refresh header do not
/// move; content shows through where the row was.
///
/// Tab goes through the controls of the bar before those of the body, wherever
/// the body has scrolled to.
///
/// On narrow windows a suggesting search field in the chrome's page header
/// lists its suggestions over the body: the body stays laid out underneath,
/// hidden, and comes back as it was when the suggestions close.
class FrostPinnedChrome extends StatefulWidget {
  const FrostPinnedChrome({required this.chrome, required this.body, this.extent, this.overMedia = false, super.key});

  /// Fixed height of the bar, including any top safe area it covers. When
  /// null the bar is measured during layout before the body is laid out.
  final double? extent;

  /// The bar lies over media at rest, such as a banner running behind it.
  ///
  /// Until the glass has fully appeared, icon-only buttons in the chrome, Back
  /// included, paint as on-media circles readable on any image; then they fade
  /// to their ordinary look. Text in the chrome stays in its usual colour, so
  /// a page keeps its title off the media until the glass is behind it.
  final bool overMedia;

  final Widget chrome;
  final Widget body;

  @override
  State<FrostPinnedChrome> createState() => _FpPinnedChromeState();
}

class _FpPinnedChromeState extends State<FrostPinnedChrome> with SingleTickerProviderStateMixin {
  /// How much of the glass is showing: it follows the first [_revealDistance]
  /// of scrolling, so the bar stops wherever the finger stops instead of
  /// snapping in at a threshold.
  double _coverage = 0;

  /// The chrome's top row that slides away by scroll direction, if it has one.
  late final _hidden = AnimationController(vsync: this);
  late final _away = FrostChromeScrollAway(_hidden)..addListener(_awayChanged);
  final _search = FrostHeaderSearchBody();
  late final _awayMotion = Listenable.merge([_hidden, _away, _search]);
  bool _hideTarget = false;

  /// Scrolling in one direction this far makes the top row follow, so a
  /// jitter or a slow drag does not make it flicker.
  static const _awayTravel = 16.0;
  double _travelled = 0;

  final _bodyKey = GlobalKey();

  /// Vertical scroll views in the body, gathered from their metrics
  /// notifications; input over the bar goes to the one under the pointer.
  final _scrollables = <ScrollableState>{};
  Drag? _drag;
  ScrollMetrics? _pendingMetrics;
  bool _coverageUpdateScheduled = false;

  static const _revealDistance = 24.0;

  /// The grouped bodies with content under the bar, each with the glass its
  /// own scrolling shows; null while no scroll view belongs to a group.
  List<(RenderBox, double)>? _bodies;
  final _bodiesMoved = _BodiesMoved();
  bool _bodiesUpdateScheduled = false;

  void _refreshBodies() {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      if (_bodiesUpdateScheduled) return;
      _bodiesUpdateScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _bodiesUpdateScheduled = false;
        if (mounted) _refreshBodies();
      });
      return;
    }
    final bodies = _bodyCovers();
    if (!listEquals(bodies, _bodies)) setState(() => _bodies = bodies);
  }

  // Scroll views taken out of the tree in this frame are still mounted.
  Iterable<ScrollableState> get _attachedScrollables =>
      _scrollables.where((scrollable) => scrollable.mounted && ((scrollable.context as Element).renderObject?.attached ?? false));

  static double _amount(ScrollPosition position) => position.hasContentDimensions ? (position.extentBefore / _revealDistance).clamp(0.0, 1.0) : 0.0;

  List<(RenderBox, double)>? _bodyCovers() {
    final grouped = <RenderBox, double>{};
    var loose = 0.0;
    for (final scrollable in _attachedScrollables) {
      final amount = _amount(scrollable.position);
      final body = FrostChromeBodyScope.boxOf(scrollable.context);
      if (body == null) {
        // A pane outside the group shares the band with every body.
        if (FrostChromeActiveBody.isActive(scrollable.context)) loose = math.max(loose, amount);
      } else {
        grouped[body] = math.max(grouped[body] ?? 0, amount);
      }
    }
    if (grouped.isEmpty) return null;
    return [
      for (final MapEntry(key: body, value: amount) in grouped.entries)
        if (math.max(amount, loose) > 0) (body, math.max(amount, loose)),
    ];
  }

  // Independently scrolling panes share one band. A pane returning to zero
  // must not hide glass while another pane still has content under the bar.
  double _sharedCover() {
    var coverage = 0.0;
    for (final scrollable in _attachedScrollables) {
      if (FrostChromeActiveBody.isActive(scrollable.context)) coverage = math.max(coverage, _amount(scrollable.position));
    }
    return coverage;
  }

  late final _GlassCover _cover = _GlassCover(
    // The header sits on the suggestions page, not over scrolled content. A
    // sections header draws one glass for both bars.
    () => _search.showing || _band.reveal != null ? (opacity: 0, bodies: null) : (opacity: _coverage, bodies: _bodies),
  );
  bool _coverSettles = false;

  void _viewportCame(ScrollableState scrollable) {
    _scrollables.add(scrollable);
    // One moved here with its layout reports nothing further.
    if (scrollable.position.hasContentDimensions) _coverFromBodies();
  }

  void _viewportLeft(ScrollableState scrollable) {
    _scrollables.remove(scrollable);
    _coverFromBodies();
  }

  /// Takes the glass from where the bodies are now. Runs while the tree is
  /// built or laid out, so only the glass follows in this frame.
  void _coverFromBodies() {
    if (!mounted) return;
    final coverage = _sharedCover(), bodies = _bodyCovers();
    if (coverage == _coverage && listEquals(bodies, _bodies)) return;
    _coverage = coverage;
    _bodies = bodies;
    _cover.changed();
    if (_coverSettles || (!widget.overMedia && _heldExtent == null)) return;
    // The look of the bar's controls and the body's top are built from it too.
    _coverSettles = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _coverSettles = false;
      if (!mounted) return;
      setState(() {
        if (_coverage == 0) _heldExtent = null;
      });
    });
  }

  bool _handleMetrics(ScrollMetricsNotification notification) {
    _track(notification.context);
    _refreshBodies();
    if (!FrostChromeActiveBody.isActive(notification.context)) return false;
    _refreshCoverage(notification.metrics);
    // A list that appears or changes near its top (another section's list,
    // say) cannot fill the place of the row, so the row returns.
    final metrics = notification.metrics;
    if (metrics.axis == Axis.vertical && metrics.extentBefore < _away.extent) _setHidden(false);
    return false;
  }

  void _awayChanged() {
    if (_away.extent <= 0) {
      // Nothing slides away any more (the rows merged): restore at once.
      _hideTarget = false;
      _travelled = 0;
      _hidden.value = 0;
    } else if (_away.held) {
      _setHidden(false);
    }
  }

  void _followDirection(ScrollNotification notification) {
    final metrics = notification.metrics;
    final away = _away.extent;
    if (away <= 0 || metrics.axis != Axis.vertical || notification is! ScrollUpdateNotification) return;
    final delta = notification.scrollDelta ?? 0;
    if (metrics.extentBefore <= 0 || _away.held) {
      _travelled = 0;
      _setHidden(false);
      return;
    }
    // A change of direction starts the count again.
    _travelled = (_travelled.sign == delta.sign ? _travelled : 0) + delta;
    if (_travelled <= -_awayTravel) {
      _setHidden(false);
    } else if (_travelled >= _awayTravel && metrics.extentBefore >= away) {
      // Only once content can fill the row's place; nearer the top the row
      // would leave an empty band above the first item.
      _setHidden(true);
    }
  }

  void _setHidden(bool hidden) {
    if (_hideTarget == hidden) return;
    _hideTarget = hidden;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      // A metrics change inside layout: move the row once the frame ends.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _hideTarget == hidden) FrostMotion.springTo(context, _hidden, hidden ? 1 : 0, FrostMotion.standard);
      });
      return;
    }
    FrostMotion.springTo(context, _hidden, hidden ? 1 : 0, FrostMotion.standard);
  }

  void _track(BuildContext? context) {
    final scrollable = context?.findAncestorStateOfType<ScrollableState>();
    if (scrollable != null && scrollable.position.axis == Axis.vertical) _scrollables.add(scrollable);
  }

  /// The deepest visible vertical scroll view in the body at [global].
  ScrollPosition? _scrollTargetAt(Offset global) {
    final body = _bodyKey.currentContext?.findRenderObject();
    if (body is! RenderBox || !body.hasSize) return null;
    final result = BoxHitTestResult();
    if (!body.hitTest(result, position: body.globalToLocal(global))) return null;
    final depth = <HitTestTarget, int>{};
    for (final (index, entry) in result.path.indexed) {
      depth.putIfAbsent(entry.target, () => index);
    }
    _scrollables.removeWhere((scrollable) => !scrollable.mounted);
    ScrollableState? target;
    var targetDepth = result.path.length;
    for (final scrollable in _scrollables) {
      final index = depth[scrollable.context.findRenderObject()];
      if (index != null && index < targetDepth && scrollable.position.axis == Axis.vertical) {
        target = scrollable;
        targetDepth = index;
      }
    }
    return target?.position;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final position = _scrollTargetAt(event.position);
    if (position == null || !position.hasPixels) return;
    final delta = axisDirectionIsReversed(position.axisDirection) ? -event.scrollDelta.dy : event.scrollDelta.dy;
    final target = (position.pixels + delta).clamp(position.minScrollExtent, position.maxScrollExtent);
    if (delta == 0 || target == position.pixels) return;
    // A control in the bar that scrolls registered first and keeps the event.
    GestureBinding.instance.pointerSignalResolver.register(event, (_) => position.pointerScroll(delta));
  }

  void _handleDragStart(DragStartDetails details) {
    final position = _scrollTargetAt(details.globalPosition);
    if (position == null) return;
    _drag = position.drag(details, () => _drag = null);
  }

  late final _SectionsBand _band = _SectionsBand(_cover.changed);
  late final _traversal = _ChromeFirstTraversalPolicy(_away);

  @override
  void dispose() {
    _drag?.cancel();
    _band.dispose();
    _cover.dispose();
    _bodiesMoved.dispose();
    _away.dispose();
    _hidden.dispose();
    _search.dispose();
    super.dispose();
  }

  bool _handleScroll(ScrollNotification notification) {
    _track(notification.context);
    if (notification.metrics.axis == Axis.horizontal) {
      _bodiesMoved.notify();
    } else {
      _refreshBodies();
    }
    // A section kept off screen scrolls (or settles) without moving the bar.
    if (!FrostChromeActiveBody.isActive(notification.context)) return false;
    _refreshCoverage(notification.metrics);
    _followDirection(notification);
    return false;
  }

  void _refreshCoverage(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      // Restoring a scrolled pane or changing its content can start/end a
      // ballistic activity inside applyContentDimensions. Do not interrupt that
      // layout with setState: only the paint-only glass coverage needs updating.
      _pendingMetrics = metrics;
      if (!_coverageUpdateScheduled) {
        _coverageUpdateScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _coverageUpdateScheduled = false;
          final pending = _pendingMetrics;
          _pendingMetrics = null;
          if (mounted && pending != null) _applyCoverage(pending);
        });
      }
      return;
    }
    // A newer input/metrics event supersedes any queued layout notification.
    _pendingMetrics = null;
    _applyCoverage(metrics);
  }

  /// Another body came on screen. It may be at rest, so no scrolling reports
  /// its position: the glass and the sliding row take it from there.
  bool _handleBodyActivated(FrostChromeBodyActivated notification) {
    _pendingMetrics = null;
    _travelled = 0;
    _applyCoverage(null);
    _refreshBodies();
    _scrollables.removeWhere((scrollable) => !scrollable.mounted);
    final near = _scrollables.where((scrollable) => FrostChromeActiveBody.isActive(scrollable.context) && scrollable.position.hasContentDimensions);
    if (near.isEmpty || near.any((scrollable) => scrollable.position.extentBefore < _away.extent)) _setHidden(false);
    return true;
  }

  void _applyCoverage(ScrollMetrics? metrics) {
    _scrollables.removeWhere((scrollable) => !scrollable.mounted);
    final coverage = math.max(metrics == null ? 0.0 : (metrics.extentBefore / _revealDistance).clamp(0.0, 1.0), _sharedCover());
    // Back at the top nothing is under the bar to hold still.
    final release = coverage == 0 && _heldExtent != null;
    if (coverage != _coverage || release) {
      setState(() {
        _coverage = coverage;
        if (release) _heldExtent = null;
      });
    }
  }

  /// The body's top while a page header's empty row comes and goes under a
  /// scrolled body: it stays where it was instead of moving with the row.
  double? _heldExtent, _lastExtent;
  bool _rowWasLeftOut = false;

  /// Runs during layout, after the chrome reported its row and was measured.
  double _reservedFor(double extent) {
    final leftOut = _away.leftOutRow > 0;
    if (leftOut != _rowWasLeftOut) {
      _rowWasLeftOut = leftOut;
      if (_coverage > 0) _heldExtent ??= _lastExtent;
    }
    if (_heldExtent == extent) _heldExtent = null;
    _lastExtent = extent;
    return _heldExtent ?? extent;
  }

  @override
  Widget build(BuildContext context) {
    _away.rowMayCollapse = widget.extent == null;
    final media = MediaQuery.of(context);
    // Body top padding describes chrome, not the system status bar. Only the
    // outer pinned bar consumes the system top; side insets remain local.
    final systemTop = _PinnedBodyScope.isInside(context) ? 0.0 : media.padding.top;
    final safeInsets = EdgeInsets.only(top: systemTop, left: media.padding.left, right: media.padding.right);
    final chrome = Padding(
      padding: safeInsets,
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        removeLeft: true,
        removeRight: true,
        child: FrostChromeScrollAwayScope(
          link: _away,
          child: widget.extent != null ? SizedBox.expand(child: widget.chrome) : widget.chrome,
        ),
      ),
    );

    final bars = CustomMultiChildLayout(
      delegate: _PinnedLayoutDelegate(widget.extent),
      children: [
        LayoutId(
          id: _PinnedSlot.body,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // The delegate lays out chrome first and encodes its measured
              // height in minHeight, so this body builds correctly in this frame.
              final measured = constraints.minHeight, extent = _reservedFor(measured);
              return SizedBox.expand(
                child: MediaQuery(
                  key: _bodyKey,
                  data: media.copyWith(
                    padding: media.padding.copyWith(top: extent),
                    viewPadding: media.viewPadding.copyWith(top: extent),
                  ),
                  child: _PinnedBodyScope(
                    band: _band,
                    rowRoom: measured + _away.rowRoomKept - extent,
                    away: _away,
                    child: NotificationListener<ScrollMetricsNotification>(
                      onNotification: _handleMetrics,
                      child: NotificationListener<ScrollNotification>(
                        onNotification: _handleScroll,
                        child: NotificationListener<FrostChromeBodyActivated>(
                          onNotification: _handleBodyActivated,
                          child: FrostHeaderSearchConcealed(
                            link: _search,
                            child: ListenableBuilder(
                              listenable: _search,
                              builder: (context, body) => ExcludeFocus(excluding: _search.showing, child: body!),
                              child: ScrollConfiguration(behavior: _BodyScrollBehavior(ScrollConfiguration.of(context), this), child: widget.body),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        LayoutId(
          id: _PinnedSlot.chrome,
          child: Listener(
            onPointerSignal: _handlePointerSignal,
            child: RawGestureDetector(
              gestures: {
                VerticalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<VerticalDragGestureRecognizer>(
                  () => VerticalDragGestureRecognizer(supportedDevices: ScrollConfiguration.of(context).dragDevices),
                  (recognizer) => recognizer
                    ..supportedDevices = ScrollConfiguration.of(context).dragDevices
                    ..onStart = _handleDragStart
                    ..onUpdate = ((details) => _drag?.update(details))
                    ..onEnd = ((details) => _drag?.end(details))
                    ..onCancel = (() => _drag?.cancel()),
                ),
              },
              child: AnimatedBuilder(
                animation: Listenable.merge([_awayMotion, _band]),
                builder: (context, chrome) => _ChromeHitArea(
                  exposed: _away.offset,
                  child: Stack(
                    fit: StackFit.passthrough,
                    children: [
                      Positioned.fill(
                        // The glass ends where the visible rows end once the top
                        // row has slid away; content shows below it.
                        bottom: _away.offset,
                        child: _CoverLayout(
                          cover: _cover,
                          builder: (context, cover) => FrostPinnedChromeGlass._(cover, bodiesMoved: _bodiesMoved),
                        ),
                      ),
                      FrostChromeOverMedia(
                        declared: widget.overMedia,
                        active: widget.overMedia && !_search.showing && (_band.reveal ?? _coverage) < 1,
                        child: chrome!,
                      ),
                    ],
                  ),
                ),
                child: chrome,
              ),
            ),
          ),
        ),
      ],
    );
    return FrostHeaderSearchBodyScope(
      link: _search,
      child: FocusTraversalGroup(
        policy: _traversal,
        child: FrostHeaderSearchPage(link: _search, child: bars),
      ),
    );
  }
}

/// Reading order with the bar before the body. By position alone, what a lazy
/// list keeps built above the viewport would come before the bar.
class _ChromeFirstTraversalPolicy extends ReadingOrderTraversalPolicy {
  _ChromeFirstTraversalPolicy(this.away);

  /// Tells this bar's body from that of a pinned bar around it.
  final FrostChromeScrollAway away;

  bool _inBody(FocusNode node) => identical(node.context?.getInheritedWidgetOfExactType<_PinnedBodyScope>()?.away, away);

  @override
  Iterable<FocusNode> sortDescendants(Iterable<FocusNode> descendants, FocusNode currentNode) {
    final sorted = super.sortDescendants(descendants, currentNode).toList();
    return [...sorted.where((node) => !_inBody(node)), ...sorted.where(_inBody)];
  }
}

// The shown chrome is solid to taps, blank parts included, so a tap on it
// never reaches the content scrolled beneath. The band at its bottom that a
// slid-away row left open shows the body, and taps there reach the body.
class _ChromeHitArea extends SingleChildRenderObjectWidget {
  const _ChromeHitArea({required this.exposed, required super.child});
  final double exposed;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderChromeHitArea(exposed);
  @override
  void updateRenderObject(BuildContext context, _RenderChromeHitArea renderObject) => renderObject.exposed = exposed;
}

class _RenderChromeHitArea extends RenderProxyBox {
  _RenderChromeHitArea(this.exposed);
  double exposed;

  // Children still take their own taps first; blank chrome takes the rest.
  @override
  bool hitTestSelf(Offset position) => position.dy < size.height - exposed;
}

// The body keeps the public MediaQuery/spacer contract, but its top padding
// must never be consumed as another system safe area by a nested pinned bar.
class _PinnedBodyScope extends InheritedWidget {
  const _PinnedBodyScope({required this.band, required this.rowRoom, required this.away, required super.child});
  final _SectionsBand band;
  final FrostChromeScrollAway away;

  /// How much taller the bar is, or will be with its row, than the body's top.
  final double rowRoom;
  static _PinnedBodyScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_PinnedBodyScope>();
  static bool isInside(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_PinnedBodyScope>() != null;
  @override
  bool updateShouldNotify(_PinnedBodyScope oldWidget) => rowRoom != oldWidget.rowRoom;
}

/// Library-only: what a sliver that sticks under the pinned bar adds to the
/// body's top padding to follow the bar; null outside a pinned body.
({double rowRoom, FrostChromeScrollAway away})? frostPinnedBodyChrome(BuildContext context) => switch (_PinnedBodyScope.maybeOf(context)) {
  final scope? => (rowRoom: scope.rowRoom, away: scope.away),
  null => null,
};

/// Library-only, for event handlers: where the pinned bar over [context] ends,
/// as a global y, with its sliding row back and as it shows now; null outside a
/// pinned body.
({double full, double shown})? frostPinnedChromeLine(BuildContext context) {
  final chrome = context.getInheritedWidgetOfExactType<_PinnedBodyScope>();
  final scope = context.getElementForInheritedWidgetOfExactType<_PinnedBodyScope>(), body = scope?.findRenderObject();
  if (chrome == null || body is! RenderBox || !body.hasSize) return null;
  final reserved = scope!.getInheritedWidgetOfExactType<MediaQuery>()!.data.padding.top;
  final full = body.localToGlobal(Offset.zero).dy + reserved + chrome.rowRoom;
  return (full: full, shown: full - chrome.away.offset);
}

enum _PinnedSlot { body, chrome }

class _PinnedLayoutDelegate extends MultiChildLayoutDelegate {
  _PinnedLayoutDelegate(this.extent);
  final double? extent;

  @override
  void performLayout(Size size) {
    final fixed = extent?.clamp(0.0, size.height);
    final chromeSize = layoutChild(
      _PinnedSlot.chrome,
      BoxConstraints(minWidth: size.width, maxWidth: size.width, minHeight: fixed ?? 0, maxHeight: fixed ?? size.height),
    );
    positionChild(_PinnedSlot.chrome, Offset.zero);
    layoutChild(_PinnedSlot.body, BoxConstraints(minWidth: size.width, maxWidth: size.width, minHeight: chromeSize.height, maxHeight: size.height));
    positionChild(_PinnedSlot.body, Offset.zero);
  }

  @override
  bool shouldRelayout(_PinnedLayoutDelegate oldDelegate) => extent != oldDelegate.extent;
}

class _BodiesMoved extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// First sliver of a scroll view under [FrostPinnedChrome].
class FrostChromeSpacer extends StatelessWidget {
  const FrostChromeSpacer({super.key});

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).top));
}
