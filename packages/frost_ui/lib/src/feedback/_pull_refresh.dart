import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../foundation/metrics.dart';

/// Where a pull-to-refresh is in its life.
///
/// [idle] is at rest; [drag] and [armed] are a finger pulling below and at or
/// above [FrostPullRefresh.holdExtent]; [refreshing] runs the refresh action;
/// [done] and [failed] are its outcome while the extent holds and retracts.
enum FrostPullRefreshPhase { idle, drag, armed, refreshing, done, failed }

/// The phase and the pulled-down extent, published together.
@immutable
class FrostPullRefreshValue {
  const FrostPullRefreshValue({required this.phase, required this.extent});

  final FrostPullRefreshPhase phase;
  final double extent;

  @override
  bool operator ==(Object other) => other is FrostPullRefreshValue && other.phase == phase && other.extent == extent;

  @override
  int get hashCode => Object.hash(phase, extent);

  @override
  String toString() => 'FrostPullRefreshValue($phase, $extent)';
}

/// Scroll physics of a refresh viewport: it never overscrolls, and it accepts
/// a drag even when the content is shorter than the viewport.
class FrostRefreshPhysics extends ClampingScrollPhysics {
  const FrostRefreshPhysics({super.parent});

  @override
  FrostRefreshPhysics applyTo(ScrollPhysics? ancestor) => FrostRefreshPhysics(parent: buildParent(ancestor));

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => true;
}

/// Owns the pull-to-refresh state machine of the scroll views below it.
///
/// A pull starts when a drag starts at the top; a wheel, a jump or an animation
/// that arrives there is not one. Each overscroll moves the extent by half its
/// distance, and dragging back up gives it back, so a pull past [holdExtent]
/// can still be cancelled, as it is when its pointer is or when another scroll
/// takes the position from a finger still down. Lifting past [holdExtent] runs
/// [onRefresh], and the extent stays at [holdExtent] until that completes. A
/// success then holds for [doneHold], long enough to be seen, and a failure for
/// [failedHold] so the header can be tapped to retry; scrolling down ends either
/// hold at once, and a new pull takes it over. Neither delays the caller: the
/// future of [FrostPullRefreshState.refresh] ends with the refresh itself. The
/// header reads [FrostPullRefreshState.value] through [maybeOf].
class FrostPullRefresh extends StatefulWidget {
  const FrostPullRefresh({required this.onRefresh, required this.child, this.enabled = true, this.nested = false, super.key});

  /// The extent a refresh holds, and the extent that arms a pull.
  static const holdExtent = 56.0;

  /// The farthest the header can be pulled.
  static const maxExtent = 120.0;

  /// How long a successful refresh stays before it retracts. It starts with the
  /// result, so it also covers the extent settling and the check fading in
  /// after a refresh that ends at once.
  static const doneHold = Duration(milliseconds: 450);

  /// How long a failed refresh stays before it retracts. With a screen reader's
  /// accessible navigation it stays until the page scrolls or it is retried.
  static const failedHold = Duration(seconds: 3);

  /// Completes with whether the refresh succeeded. A thrown error is reported
  /// and counts as a failure.
  final Future<bool> Function() onRefresh;
  final Widget child;
  final bool enabled;

  /// Whether scroll views below another scrollable also pull, such as the body
  /// of a nested scroll view. Otherwise only the nearest one does.
  final bool nested;

  /// The pull refresh above [context], or null; the caller depends on it.
  static FrostPullRefreshState? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_PullRefreshScope>()?.state;

  @override
  State<FrostPullRefresh> createState() => FrostPullRefreshState();
}

class FrostPullRefreshState extends State<FrostPullRefresh> with TickerProviderStateMixin {
  late final AnimationController _motion;

  // Runs through [FrostPullRefresh.doneHold]. It is reading time, not motion,
  // so reduced motion does not shorten it.
  late final AnimationController _doneHold;
  final _value = ValueNotifier<FrostPullRefreshValue>(const FrostPullRefreshValue(phase: FrostPullRefreshPhase.idle, extent: 0));

  FrostPullRefreshPhase _phase = FrostPullRefreshPhase.idle;
  bool _pulling = false;

  // The pointers down on the scroll views. The end of a drag alone does not say
  // whether it was lifted or interrupted.
  final _pointers = <int>{};

  // Whether a result is shown and has not begun to retract.
  bool _holding = false;

  // The extent the current pull began at. A pull that begins at or above the
  // hold extent (from a failed hold) arms only once pulled further down.
  double _pullStart = 0;
  Timer? _failedHold;
  Completer<void>? _pending;

  // Both change whenever something takes over the extent, so an older
  // animation or refresh that finishes later knows it was replaced.
  int _epoch = 0;
  int _run = 0;

  bool get _ended => _phase == FrostPullRefreshPhase.done || _phase == FrostPullRefreshPhase.failed;

  /// The current phase and extent. A late listener reads the current value at
  /// once.
  ValueListenable<FrostPullRefreshValue> get value => _value;

  /// Runs the refresh from the current extent, as if it had been pulled. While
  /// one runs it returns the same pending future. It completes when the
  /// refresh has ended, or when this state is disposed.
  Future<void> refresh() {
    if (!widget.enabled || !mounted) return Future<void>.value();
    final pending = _pending;
    if (_phase == FrostPullRefreshPhase.refreshing && pending != null) return pending.future;
    return _startRefresh();
  }

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(vsync: this, upperBound: FrostPullRefresh.maxExtent)..addListener(_publish);
    _doneHold = AnimationController(vsync: this, duration: FrostPullRefresh.doneHold, animationBehavior: AnimationBehavior.preserve)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) unawaited(_retract());
      });
  }

  @override
  void didUpdateWidget(FrostPullRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    final held = _phase == FrostPullRefreshPhase.drag || _phase == FrostPullRefreshPhase.armed || _phase == FrostPullRefreshPhase.failed;
    if (oldWidget.enabled && !widget.enabled && held) {
      _pulling = false;
      _endHold();
      _retract();
    }
  }

  @override
  void dispose() {
    _epoch++;
    _run++;
    _failedHold?.cancel();
    final pending = _pending;
    if (pending != null && !pending.isCompleted) pending.complete();
    _doneHold.dispose();
    _motion.dispose();
    _value.dispose();
    super.dispose();
  }

  void _publish() {
    if (!mounted) return;
    _value.value = FrostPullRefreshValue(phase: _phase, extent: _motion.value);
  }

  void _setPhase(FrostPullRefreshPhase phase) {
    _phase = phase;
    _publish();
  }

  Duration _duration(Duration value) => FrostMotion.duration(context, value);

  void _endHold() {
    _holding = false;
    _failedHold?.cancel();
    _doneHold.stop();
  }

  /// Takes the extent over from any running motion and sets it.
  void _setExtent(double extent, {FrostPullRefreshPhase? phase}) {
    _epoch++;
    _motion.stop();
    if (phase != null) _phase = phase;
    _motion.value = extent.clamp(0.0, FrostPullRefresh.maxExtent);
    _publish();
  }

  void _pull(double extent) {
    final clamped = extent.clamp(0.0, FrostPullRefresh.maxExtent);
    final armed = clamped >= FrostPullRefresh.holdExtent && clamped > _pullStart;
    _setExtent(clamped, phase: armed ? FrostPullRefreshPhase.armed : FrostPullRefreshPhase.drag);
  }

  void _holdExtent() {
    _epoch++;
    unawaited(_motion.animateTo(FrostPullRefresh.holdExtent, duration: _duration(FrostMotion.snappyDuration), curve: FrostMotion.enterCurve));
  }

  /// Retracts to zero and then rests at idle, unless something takes over.
  Future<void> _retract() async {
    _holding = false;
    // A hidden page's tickers are muted: animating there would leave the header
    // out until the page shows again.
    if (_motion.value == 0 || !TickerMode.getValuesNotifier(context).value.enabled) {
      _setExtent(0, phase: FrostPullRefreshPhase.idle);
      return;
    }
    final epoch = ++_epoch;
    await _motion.animateTo(0, duration: _duration(FrostMotion.exit), curve: FrostMotion.enterCurve);
    if (!mounted || epoch != _epoch) return;
    _setPhase(FrostPullRefreshPhase.idle);
  }

  Future<void> _startRefresh() {
    _endHold();
    _pulling = false;
    final run = ++_run;
    final pending = Completer<void>();
    _pending = pending;
    _setPhase(FrostPullRefreshPhase.refreshing);
    _holdExtent();
    Future<bool> result;
    try {
      result = widget.onRefresh();
    } catch (error, stack) {
      FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack, library: 'frost_ui', context: ErrorDescription('while refreshing')));
      _finish(run, false);
      return pending.future;
    }
    result.then<void>(
      (ok) => _finish(run, ok),
      onError: (Object error, StackTrace stack) {
        // A result for a view that is gone or a run that was replaced is stale.
        if (!mounted || run != _run) return;
        _report(error, stack);
        _finish(run, false);
      },
    );
    return pending.future;
  }

  void _report(Object error, StackTrace stack) {
    FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack, library: 'frost_ui', context: ErrorDescription('while refreshing')));
  }

  void _finish(int run, bool ok) {
    if (!mounted || run != _run) return;
    final pending = _pending;
    _holding = true;
    if (ok) {
      _setPhase(FrostPullRefreshPhase.done);
      if (TickerMode.getValuesNotifier(context).value.enabled) {
        unawaited(_doneHold.forward(from: 0));
      } else {
        unawaited(_retract());
      }
    } else {
      _setPhase(FrostPullRefreshPhase.failed);
      _failedHold?.cancel();
      if (!MediaQuery.accessibleNavigationOf(context)) _failedHold = Timer(FrostPullRefresh.failedHold, _endFailedHold);
    }
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  void _endFailedHold() {
    if (!mounted || _phase != FrostPullRefreshPhase.failed) return;
    unawaited(_retract());
  }

  void _begin() {
    _endHold();
    _pulling = true;
    _pullStart = _motion.value;
    if (_ended) {
      // The result stays named until the pull goes further down; a scroll away
      // from it is not a new pull.
      _setExtent(_motion.value);
    } else {
      _pull(_motion.value);
    }
  }

  /// Ends the pull: an armed one that was [lifted] refreshes, any other retracts.
  void _release({required bool lifted}) {
    _pulling = false;
    if (lifted && _phase == FrostPullRefreshPhase.armed) {
      unawaited(_startRefresh());
    } else {
      unawaited(_retract());
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (!widget.enabled || notification.metrics.axis != Axis.vertical) return false;
    if (!widget.nested && notification.depth != 0) return false;
    final metrics = notification.metrics;
    if (notification is ScrollStartNotification) {
      if (_pulling) {
        // The scrollable of the last pull went away without an end.
        _release(lifted: false);
      }
      // A wheel or a jump has already moved when it reports its start, so being
      // at the top says where it went, not where it began.
      if (notification.dragDetails != null && _phase != FrostPullRefreshPhase.refreshing && metrics.extentBefore == 0) _begin();
    } else if (notification is OverscrollNotification) {
      if (_pulling) _drag(-notification.overscroll / 2, dragged: notification.dragDetails != null);
    } else if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0, leftTop = metrics.extentBefore > 0;
      if (!_pulling) {
        // Whatever scrolls down, the result makes way; on the way up it stays.
        if (_holding && leftTop && delta > 0) {
          _endHold();
          unawaited(_retract());
        }
      } else if (leftTop && _ended) {
        _release(lifted: false);
      } else {
        // The finger pushes back up: the pull gives way first, and the header's
        // sliver takes the same distance off the scroll offset.
        _drag(-delta, dragged: notification.dragDetails != null);
        if (_pulling && leftTop && _motion.value == 0) _release(lifted: false);
      }
    } else if (notification is ScrollEndNotification && _pulling) {
      _release(lifted: notification.dragDetails != null || _pointers.isEmpty);
    }
    return false;
  }

  /// Moves the pull with its drag. A scroll that is not [dragged] has taken the
  /// position over: the coasting of a lifted finger, or the program's own while
  /// it is still down.
  void _drag(double distance, {required bool dragged}) {
    if (dragged) {
      _pull(_motion.value + distance);
    } else {
      _release(lifted: _pointers.isEmpty);
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (_pointers.remove(event.pointer) && _pulling) _release(lifted: false);
  }

  bool _onGlow(OverscrollIndicatorNotification notification) {
    if (!notification.leading || !_pulling || !widget.enabled) return false;
    if (!widget.nested && notification.depth != 0) return false;
    notification.disallowIndicator();
    return true;
  }

  @override
  Widget build(BuildContext context) => _PullRefreshScope(
    state: this,
    // Pointers reach a listener before the drag they end.
    child: Listener(
      onPointerDown: (event) => _pointers.add(event.pointer),
      onPointerUp: (event) => _pointers.remove(event.pointer),
      onPointerCancel: _onPointerCancel,
      onPointerPanZoomStart: (event) => _pointers.add(event.pointer),
      onPointerPanZoomEnd: (event) => _pointers.remove(event.pointer),
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: NotificationListener<OverscrollIndicatorNotification>(onNotification: _onGlow, child: widget.child),
      ),
    ),
  );
}

class _PullRefreshScope extends InheritedWidget {
  const _PullRefreshScope({required this.state, required super.child});

  final FrostPullRefreshState state;

  @override
  bool updateShouldNotify(_PullRefreshScope oldWidget) => state != oldWidget.state;
}
