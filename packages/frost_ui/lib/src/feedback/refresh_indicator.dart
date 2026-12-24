import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderSliverToBoxAdapter, SliverGeometry;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import '../foundation/metrics.dart';
import '../foundation/scope.dart';
import '../foundation/spacing.dart';
import '../foundation/tokens.dart';
import '../foundation/typography.dart';
import '../layout/content_viewport.dart' show FrostSliverFillPage;
import '../primitives/icon.dart';
import '../primitives/text.dart';
import '_pull_refresh.dart';
import 'refresh_dots.dart';

const frostRefreshPhysics = FrostRefreshPhysics();

/// A refresh viewport's scrollbar over the surrounding drag devices, so an app
/// that wants mouse drag configures it in its own [ScrollBehavior].
Widget frostRefreshScrollConfiguration(BuildContext context, {required Widget child, bool scrollbars = false}) => ScrollConfiguration(
  behavior: _DataRefreshScrollBehavior(scrollbars: scrollbars, parent: ScrollConfiguration.of(context)),
  child: child,
);

class _DataRefreshScrollBehavior extends ScrollBehavior {
  const _DataRefreshScrollBehavior({required this.parent, this.scrollbars = false});
  final ScrollBehavior parent;
  final bool scrollbars;

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) =>
      scrollbars ? parent.buildScrollbar(context, child, details) : child;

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
  bool shouldNotify(_DataRefreshScrollBehavior oldDelegate) => scrollbars != oldDelegate.scrollbars || parent != oldDelegate.parent;
}

class FrostRefreshSliverHeader extends StatelessWidget {
  const FrostRefreshSliverHeader({super.key});

  static const refreshOffset = FrostPullRefresh.holdExtent;
  static const maxDragOffset = FrostPullRefresh.maxExtent;

  @override
  Widget build(BuildContext context) {
    final state = FrostPullRefresh.maybeOf(context);
    if (state == null) return _RefreshExtentSliver(extent: 0);
    return ValueListenableBuilder<FrostPullRefreshValue>(
      valueListenable: state.value,
      builder: (context, value, _) => _RefreshExtentSliver(
        extent: value.extent,
        child: value.phase == FrostPullRefreshPhase.idle && value.extent <= 0 ? null : _RefreshHeaderBody(value: value, onRetry: state.refresh),
      ),
    );
  }
}

/// A box of [extent] that keeps the content below it still: while its start is
/// scrolled past the top, a change of extent moves the scroll offset instead.
class _RefreshExtentSliver extends SingleChildRenderObjectWidget {
  _RefreshExtentSliver({required this.extent, Widget? child})
    : super(
        child: child == null ? null : SizedBox(height: extent, child: child),
      );

  final double extent;

  @override
  _RenderRefreshExtent createRenderObject(BuildContext context) => _RenderRefreshExtent(extent);

  @override
  void updateRenderObject(BuildContext context, _RenderRefreshExtent renderObject) => renderObject.extent = extent;
}

class _RenderRefreshExtent extends RenderSliverToBoxAdapter {
  _RenderRefreshExtent(this._extent);

  double _extent;
  set extent(double value) {
    if (value == _extent) return;
    _extent = value;
    markNeedsLayout();
  }

  // The extent the current scroll offset accounts for.
  double _placed = 0;

  @override
  void performLayout() {
    final change = _extent - _placed;
    _placed = _extent;
    if (change != 0 && constraints.scrollOffset > 0) {
      geometry = SliverGeometry(scrollOffsetCorrection: math.max(change, -constraints.scrollOffset));
      return;
    }
    super.performLayout();
  }
}

class _RefreshHeaderBody extends StatefulWidget {
  const _RefreshHeaderBody({required this.value, required this.onRetry});

  final FrostPullRefreshValue value;
  final Future<void> Function() onRetry;

  @override
  State<_RefreshHeaderBody> createState() => _RefreshHeaderBodyState();
}

class _RefreshHeaderBodyState extends State<_RefreshHeaderBody> {
  static const _glyph = 22.0;
  static const _role = FrostTextRole.footnote;

  // The widest label but the failure, whose retry runs on past it, and the
  // height of a line of the header.
  Size _line = Size.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final labels = FrostScope.labelsOf(context);
    final painter = TextPainter(textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context), maxLines: 1);
    final style = DefaultTextStyle.of(context).style.merge(frostTextStyle(context, _role, FrostTextTone.secondary));
    var width = 0.0, height = _glyph;
    for (final label in [labels.pullToRefresh, labels.releaseToRefresh, labels.refreshing, labels.refreshComplete]) {
      painter
        ..text = TextSpan(text: label, style: style)
        ..layout();
      width = math.max(width, painter.width);
      height = math.max(height, painter.height);
    }
    painter.dispose();
    _line = Size(width, height);
  }

  /// How visible the header is at [extent]: nothing before the whole line fits,
  /// everything halfway from there to the extent that arms the pull.
  double _reveal(double extent) {
    final room = FrostRefreshSliverHeader.refreshOffset - _line.height;
    if (room <= 0) return extent < FrostRefreshSliverHeader.refreshOffset ? 0 : 1;
    return ((extent - _line.height) / (room / 2)).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final labels = FrostScope.labelsOf(context), icons = FrostIconSet.of(context), tokens = FrostThemeTokens.of(context);
    final phase = widget.value.phase, extent = widget.value.extent;
    final armed = phase == FrostPullRefreshPhase.armed, failed = phase == FrostPullRefreshPhase.failed;
    final status = switch (phase) {
      FrostPullRefreshPhase.armed => labels.releaseToRefresh,
      FrostPullRefreshPhase.refreshing => labels.refreshing,
      FrostPullRefreshPhase.done => labels.refreshComplete,
      FrostPullRefreshPhase.failed => labels.refreshFailed,
      FrostPullRefreshPhase.idle || FrostPullRefreshPhase.drag => labels.pullToRefresh,
    };
    final indicator = switch (phase) {
      FrostPullRefreshPhase.refreshing => const FrostRefreshDots(key: ValueKey(FrostPullRefreshPhase.refreshing)),
      FrostPullRefreshPhase.done => FrostIcon(icons.check, key: const ValueKey(FrostPullRefreshPhase.done), size: _glyph, color: tokens.textPrimary),
      FrostPullRefreshPhase.failed => FrostIcon(icons.error, key: const ValueKey(FrostPullRefreshPhase.failed), size: _glyph, color: tokens.negativeInk),
      FrostPullRefreshPhase.idle || FrostPullRefreshPhase.drag || FrostPullRefreshPhase.armed => AnimatedRotation(
        // Keep the same arrow mounted for drag <-> armed so interrupted
        // transitions continue from the currently painted angle.
        key: const ValueKey(FrostPullRefreshPhase.drag),
        turns: armed ? .5 : 0,
        duration: FrostMotion.duration(context, FrostMotion.hover),
        curve: FrostMotion.hoverCurve,
        child: FrostIcon(icons.arrowDown, size: _glyph, color: tokens.textPrimary),
      ),
    };
    final label = Row(
      key: ValueKey(status),
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: FrostText(status, role: _role, tone: FrostTextTone.secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        if (failed) ...[const SizedBox(width: FrostGap.related), FrostText(labels.retry, role: _role, tone: FrostTextTone.accent, maxLines: 1)],
      ],
    );

    final line = LayoutBuilder(
      builder: (context, constraints) => Padding(
        // The glyph starts at one place whatever the label says.
        padding: EdgeInsetsDirectional.only(start: math.max(0, (constraints.maxWidth - _glyph - FrostGap.related - _line.width) / 2)),
        child: Row(
          children: [
            SizedBox.square(
              dimension: _glyph,
              // The dots are wider than the glyphs.
              child: OverflowBox(
                maxWidth: double.infinity,
                child: _FadeThrough(alignment: Alignment.center, child: indicator),
              ),
            ),
            const SizedBox(width: FrostGap.related),
            Flexible(
              child: _FadeThrough(alignment: AlignmentDirectional.centerStart, child: label),
            ),
          ],
        ),
      ),
    );

    return Semantics(
      container: true,
      liveRegion: phase == FrostPullRefreshPhase.refreshing || phase == FrostPullRefreshPhase.done || failed,
      label: status,
      hint: failed ? labels.retry : null,
      button: failed ? true : null,
      onTap: failed ? _retry : null,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: failed ? SystemMouseCursors.click : MouseCursor.defer,
        child: GestureDetector(
          behavior: failed ? HitTestBehavior.opaque : HitTestBehavior.deferToChild,
          onTap: failed ? _retry : null,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              // Centred in the space there is, so the line is never cut.
              height: math.min(extent, FrostRefreshSliverHeader.refreshOffset),
              child: OverflowBox(
                minHeight: 0,
                maxHeight: FrostRefreshSliverHeader.refreshOffset,
                child: Opacity(opacity: _reveal(extent), child: line),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _retry() => unawaited(widget.onRetry());
}

/// Replaces its child by fading the old one out before the new one fades in,
/// from wherever an interrupted change stands. A state that passes sooner than
/// the first half never shows.
class _FadeThrough extends StatelessWidget {
  const _FadeThrough({required this.alignment, required this.child});

  final AlignmentGeometry alignment;
  final Widget child;

  static const _secondHalf = Interval(.5, 1);

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context) ? FrostMotion.reducedFade : FrostMotion.hover,
    switchInCurve: _secondHalf,
    switchOutCurve: _secondHalf,
    layoutBuilder: (current, previous) => Stack(alignment: alignment, children: [...previous, ?current]),
    child: child,
  );
}

class FrostLoadingScrollView extends StatelessWidget {
  const FrostLoadingScrollView({
    required this.slivers,
    this.controller,
    this.physics,
    this.primary,
    this.shrinkWrap = false,
    this.cacheExtent,
    this.preloadExtent = 480,
    this.clipBehavior = Clip.hardEdge,
    super.key,
  });

  final List<Widget> slivers;
  final ScrollController? controller;
  final ScrollPhysics? physics;
  final bool? primary;
  final bool shrinkWrap;
  final double? cacheExtent;
  final double preloadExtent;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    return frostRefreshScrollConfiguration(
      context,
      scrollbars: true,
      child: CustomScrollView(
        controller: controller,
        physics: physics ?? frostRefreshPhysics,
        primary: primary,
        shrinkWrap: shrinkWrap,
        scrollCacheExtent: ScrollCacheExtent.pixels(math.max(cacheExtent ?? 0, preloadExtent)),
        clipBehavior: clipBehavior,
        // Content scrolls beneath a floating bottom bar (mobile navigation),
        // but the last items and the load-more footer must end above it.
        slivers: [
          ...slivers,
          SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom)),
        ],
      ),
    );
  }
}

class FrostSliverFillBody extends StatelessWidget {
  const FrostSliverFillBody({required this.child, this.physics, this.sliverHeader, this.leadingSlivers = const [], super.key});

  final Widget child;
  final ScrollPhysics? physics;
  final Widget? sliverHeader;
  final List<Widget> leadingSlivers;

  @override
  Widget build(BuildContext context) {
    return FrostLoadingScrollView(
      physics: physics,
      slivers: [...leadingSlivers, ?sliverHeader, FrostSliverFillPage(child: child)],
    );
  }
}
