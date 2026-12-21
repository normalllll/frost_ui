import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../feedback/progress.dart';
import '../foundation/_key_bindings.dart';
import '../foundation/control_scope.dart';
import '../foundation/density.dart';
import '../foundation/metrics.dart';
import '../foundation/tokens.dart';
import '../foundation/typography.dart';
import '../layout/_labeled_track.dart';
import '../motion/_layout_identity.dart';
import '../motion/layout_crossfade.dart';
import '../motion/rolling_text.dart';
import '../motion/spring.dart';
import '../primitives/_click_feedback.dart';
import '../primitives/_click_surface_visuals.dart';
import '../primitives/_local_scroll_view.dart';
import '../primitives/_measured_layout_builder.dart';
import '_control_surfaces.dart';
import '_input_surface.dart';
import '_slider_media_scope.dart';

// Thumb geometry matches Switch, reserving the pressed radius at both ends.
const _thumbDiameter = 20.0, _pressedDiameter = 24.0, _trackHeight = 4.0;
// Continuous keyboard increments are fractions of the complete range.
const _arrowFraction = .01, _pageFraction = .1, _disabledOpacity = .38;
// Punctuation is kept separate from application-localized value labels.
const _percentSign = '%';
// The narrowest value slot: a percentage with one decimal, which also holds a
// two-decimal multiplier, so the usual value labels end on one line.
const _valueSlotTemplate = '100.0%';
const _valueSlotSamples = 100;
final _anyDigit = RegExp(r'\d');
// Shared minimum for the same track in normal controls and media bars.
const frostSliderMinimumTrackWidth = frostMinimumTrackWidth + _pressedDiameter;

/// A controlled slider. Drag updates follow the pointer; track clicks and
/// external values settle on the snappy spring. Values are clamped to bounds.
class FrostSlider extends StatefulWidget {
  const FrostSlider({
    required this.value,
    this.min = 0,
    this.max = 1,
    this.divisions,
    required this.onChanged,
    this.onChangeEnd,
    required this.semanticLabel,
    this.valueLabel,
    super.key,
  }) : assert(min > double.negativeInfinity && max < double.infinity && max > min),
       assert(value > double.negativeInfinity && value < double.infinity),
       assert(divisions == null || divisions > 0);
  final double value, min, max;
  final int? divisions;
  final ValueChanged<double>? onChanged, onChangeEnd;
  final String semanticLabel;
  final String Function(double value)? valueLabel;
  @override
  State<FrostSlider> createState() => _SliderState();
}

class _SliderState extends State<FrostSlider> with SingleTickerProviderStateMixin {
  late final _position = AnimationController.unbounded(vsync: this, value: _unit(widget.value));
  final _focus = FocusNode(), _identity = FrostLayoutIdentity();
  bool _dragging = false, _pointerActive = false;
  double _pointerX = 0, _slotWidth = 0, _requested = 0;
  FrostSliderMediaScope? get _media => FrostSliderMediaScope.of(context);
  bool get _enabled => widget.onChanged != null && FrostControlScope.enabledOf(context);
  double _unit(double value) => (value.clamp(widget.min, widget.max) - widget.min) / (widget.max - widget.min);
  double _snap(double value) {
    final fraction = _unit(value);
    return widget.min + (widget.max - widget.min) * (widget.divisions == null ? fraction : (fraction * widget.divisions!).round() / widget.divisions!);
  }

  double _at(double x) {
    final inset = _media == null ? math.min(_pressedDiameter / 2, _slotWidth / 2) : 0.0, travel = math.max(0.0, _slotWidth - inset * 2);
    final fraction = travel == 0 ? 0.0 : ((x - inset) / travel).clamp(0.0, 1.0);
    return _snap(widget.min + (widget.max - widget.min) * (Directionality.of(context) == TextDirection.rtl ? 1 - fraction : fraction));
  }

  String _label(double value) => widget.valueLabel?.call(value) ?? '${(_unit(value) * 100).round()}$_percentSign';

  String? _valueSlotKey;
  double _valueSlot = 0;

  /// The value label's slot: as wide as the widest label the slider can show
  /// and at least as wide as [_valueSlotTemplate], so the track keeps one
  /// length while the value changes and sliders whose labels fit the template
  /// end on one line. Labels are sampled at every division, or at a hundred
  /// steps, and grouped by shape, since every digit position takes the widest
  /// digit.
  double _valueSlotWidth(BuildContext context, double value, TextStyle style) {
    final label = widget.valueLabel!, steps = math.min(widget.divisions ?? _valueSlotSamples, _valueSlotSamples * 10);
    String shape(double at) => label(at).replaceAll(_anyDigit, '0');
    final shapes = <String>{
      _valueSlotTemplate,
      shape(value),
      for (var step = 0; step <= steps; step++) shape(widget.min + (widget.max - widget.min) * step / steps),
    };
    final key = '${shapes.join('\u0000')}\u0001$style\u0001${MediaQuery.textScalerOf(context)}';
    if (key != _valueSlotKey) {
      _valueSlotKey = key;
      _valueSlot = shapes.map((shape) => frostRollingTextWidth(context, shape, style)).reduce(math.max);
    }
    return _valueSlot;
  }
  // A page key is never smaller than an arrow key, so coarse divisions still move.
  double _next(int direction, {bool page = false}) {
    final arrow = 1 / (widget.divisions ?? (1 / _arrowFraction).round());
    return _snap(widget.value + direction * (_media?.step ?? (widget.max - widget.min) * (page ? math.max(_pageFraction, arrow) : arrow)));
  }

  void _adjust(double value) {
    if (!_enabled) return;
    value = _snap(value);
    if (value == widget.value.clamp(widget.min, widget.max)) return;
    widget.onChanged!(value);
    widget.onChangeEnd?.call(value);
  }

  /// Arrows, Page Up/Down, Home and End step the value. On media, Left and
  /// Right stay with the player.
  Map<ShortcutActivator, bool Function()> get _keys {
    bool to(double Function() value) {
      if (!_enabled) return false;
      _adjust(value());
      return true;
    }

    bool rtl() => Directionality.of(context) == TextDirection.rtl;
    return {
      if (_media == null) ...{
        const FrostKeyPress(LogicalKeyboardKey.arrowLeft): () => to(() => _next(rtl() ? 1 : -1)),
        const FrostKeyPress(LogicalKeyboardKey.arrowRight): () => to(() => _next(rtl() ? -1 : 1)),
      },
      const FrostKeyPress(LogicalKeyboardKey.arrowUp): () => to(() => _next(1)),
      const FrostKeyPress(LogicalKeyboardKey.arrowDown): () => to(() => _next(-1)),
      const FrostKeyPress(LogicalKeyboardKey.pageUp): () => to(() => _next(1, page: true)),
      const FrostKeyPress(LogicalKeyboardKey.pageDown): () => to(() => _next(-1, page: true)),
      const FrostKeyPress(LogicalKeyboardKey.home): () => to(() => widget.min),
      const FrostKeyPress(LogicalKeyboardKey.end): () => to(() => widget.max),
    };
  }

  void _settle() => FrostMotion.springTo(context, _position, _unit(widget.value), FrostMotion.snappy);
  void _dragTo(double x) {
    if (!_enabled || !_pointerActive) return;
    _requested = _at(x);
    _position.value = _unit(_requested);
    widget.onChanged!(_requested);
  }

  void _end({bool cancelled = false}) {
    if (!_pointerActive) return;
    _pointerActive = false;
    setState(() => _dragging = false);
    if (!cancelled && _enabled) widget.onChangeEnd?.call(_requested);
    _media?.onInteractionChanged(false);
    _settle();
  }

  void _tap() {
    if (!_enabled || !_pointerActive) return;
    _pointerActive = false;
    final value = _at(_pointerX);
    widget.onChanged!(value);
    widget.onChangeEnd?.call(value);
    _media?.onInteractionChanged(false);
  }

  // Disabling ends a drag whose pointer-up will never count. This runs during a
  // build, so whoever watches the drag hears about it after the frame.
  void _stopWhenDisabled() {
    if (_enabled) return;
    final media = _dragging ? _media : null;
    _dragging = false;
    _pointerActive = false;
    if (media == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) media.onInteractionChanged(false);
    });
  }

  @override
  void didUpdateWidget(FrostSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _stopWhenDisabled();
    if (!_dragging) _settle();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_enabled) {
      _stopWhenDisabled();
      _settle();
    }
    if (MediaQuery.disableAnimationsOf(context)) _position.value = _unit(widget.value);
  }

  @override
  void deactivate() {
    _pointerActive = false;
    _dragging = false;
    super.deactivate();
  }

  @override
  void dispose() {
    _position.dispose();
    _focus.dispose();
    _identity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = FrostThemeTokens.of(context), direction = Directionality.of(context);
    final value = widget.value.clamp(widget.min, widget.max), target = FrostDensity.of(context).targetHeight;
    final media = _media;
    final label = media == null ? widget.valueLabel?.call(value) : null;
    return Semantics(
      slider: true,
      enabled: _enabled,
      label: widget.semanticLabel,
      value: _label(value),
      increasedValue: _enabled && value < widget.max ? _label(_next(1)) : null,
      decreasedValue: _enabled && value > widget.min ? _label(_next(-1)) : null,
      onIncrease: _enabled && value < widget.max ? () => _adjust(_next(1)) : null,
      onDecrease: _enabled && value > widget.min ? () => _adjust(_next(-1)) : null,
      excludeSemantics: true,
      child: AnimatedOpacity(
        opacity: _enabled ? 1 : _disabledOpacity,
        duration: FrostMotion.duration(context, FrostMotion.hover),
        child: FrostMotionSize(
          duration: FrostMotion.duration(context, FrostMotion.layoutFade),
          alignment: AlignmentDirectional.topStart,
          child: FrostTimedLayoutCrossfade(
            layoutIdentity: _identity,
            settleDuration: Duration.zero,
            child: FrostLabeledTrackLayout(
              identity: _identity,
              direction: direction,
              hasLeading: false,
              hasTrailing: label != null,
              trackHeight: target,
              minimumTrackWidth: frostSliderMinimumTrackWidth,
              children: [
                FrostKeyBindings(
                  bindings: _keys,
                  child: FrostMeasuredLayoutBuilder(
                    naturalSize: Size(frostSliderMinimumTrackWidth, target),
                    builder: (context, constraints) {
                      _slotWidth = constraints.maxWidth;
                      return Listener(
                        onPointerDown: _enabled
                            ? (event) {
                                _pointerActive = true;
                                _pointerX = event.localPosition.dx;
                                _requested = value;
                              }
                            : null,
                        onPointerCancel: (_) {
                          // The drag recognizer ends a cancelled drag as if
                          // released; a media seek commits only on release.
                          if (_dragging && media != null) {
                            _end(cancelled: true);
                          } else if (!_dragging) {
                            _pointerActive = false;
                          }
                        },
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragStart: _enabled
                              ? (event) {
                                  if (!_pointerActive) return;
                                  _focus.requestFocus();
                                  setState(() => _dragging = true);
                                  _media?.onInteractionChanged(true);
                                  _dragTo(event.localPosition.dx);
                                }
                              : null,
                          onHorizontalDragUpdate: _enabled ? (event) => _dragTo(event.localPosition.dx) : null,
                          onHorizontalDragEnd: _enabled ? (_) => _end() : null,
                          onHorizontalDragCancel: () {
                            if (_dragging) _end(cancelled: true);
                          },
                          child: FrostClickKeyboardScope(
                            passThrough: media == null ? const {} : {LogicalKeyboardKey.space},
                            child: FrostInputSurface(
                              onTap: _enabled ? _tap : null,
                              focusNode: _focus,
                              builder: (context, states) => TweenAnimationBuilder<(Color, Color)>(
                                tween: FrostProgressPaletteTween(
                                  end: media == null
                                      ? (tokens.fillStrong, tokens.actionFill)
                                      : (media.ink.withValues(alpha: frostVideoTrackOpacity), tokens.accent),
                                ),
                                duration: FrostMotion.duration(context, FrostMotion.hover),
                                curve: FrostMotion.hoverCurve,
                                builder: (context, colors, _) => AnimatedBuilder(
                                  animation: _position,
                                  builder: (context, _) {
                                    final fraction = _position.value.clamp(0.0, 1.0),
                                        inset = media == null ? math.min(_pressedDiameter / 2, constraints.maxWidth / 2) : 0.0;
                                    final travel = math.max(0.0, constraints.maxWidth - inset * 2);
                                    return SizedBox(
                                      height: target,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        alignment: Alignment.center,
                                        children: [
                                          if (media?.trackDecoration case final decoration?)
                                            Positioned(
                                              left: inset,
                                              right: inset,
                                              height: 3,
                                              child: IgnorePointer(child: LayoutBuilder(builder: (context, box) => decoration(context, box.biggest))),
                                            ),
                                          Positioned(
                                            left: inset,
                                            right: inset,
                                            height: media == null ? _trackHeight : 3,
                                            child: CustomPaint(
                                              painter: FrostProgressPainter(
                                                fraction,
                                                colors.$1,
                                                colors.$2,
                                                null,
                                                direction,
                                                buffered: media?.buffered,
                                                bufferedInk: media?.ink.withValues(alpha: frostVideoBufferedOpacity),
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            left: inset + travel * (direction == TextDirection.ltr ? fraction : 1 - fraction) - _pressedDiameter / 2,
                                            width: _pressedDiameter,
                                            height: _pressedDiameter,
                                            child: Center(
                                              child: FrostSpringBuilder(
                                                value: _enabled && (_dragging || states.contains(WidgetState.pressed))
                                                    ? (media == null ? _pressedDiameter : 13.0)
                                                    : (media == null ? _thumbDiameter : 11.0),
                                                spring: FrostMotion.snappy,
                                                builder: (context, diameter, _) => SizedBox.square(
                                                  dimension: diameter,
                                                  child: Stack(
                                                    fit: StackFit.expand,
                                                    children: [
                                                      if (media == null)
                                                        FrostControlThumb(height: diameter, showsEdge: true)
                                                      else
                                                        DecoratedBox(
                                                          decoration: BoxDecoration(
                                                            color: tokens.controlThumbFill,
                                                            shape: BoxShape.circle,
                                                            boxShadow: [BoxShadow(color: tokens.accent.withValues(alpha: .35), spreadRadius: 3)],
                                                          ),
                                                        ),
                                                      FrostClickFeedbackVisual(
                                                        states: {...states, if (_dragging) WidgetState.pressed},
                                                        shape: const CircleBorder(),
                                                        scalesOnPress: false,
                                                        clipsContent: false,
                                                        child: const SizedBox.expand(),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox.shrink(),
                if (label == null)
                  const SizedBox.shrink()
                else
                  Builder(
                    builder: (context) {
                      final style = FrostTypography.of(context).style(FrostTextRole.callout, tabular: true).copyWith(color: tokens.textPrimary);
                      return SizedBox(
                        width: _valueSlotWidth(context, value, style),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FrostLocalScrollView(
                            scrollDirection: Axis.horizontal,
                            reverse: direction == TextDirection.rtl,
                            child: FrostRollingText(label, style: style),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
