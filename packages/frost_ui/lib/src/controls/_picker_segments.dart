part of 'picker.dart';

class _SegmentedPicker<T> extends _PickerImpl<T> {
  const _SegmentedPicker(super.picker);
  @override
  State<_PickerImpl<T>> createState() => _SegmentedPickerState<T>();
}

class _SegmentedPickerState<T> extends State<_PickerImpl<T>> with _PickerGroupFocus<T>, _PickerSegmentThumb<T>, _PickerField<T> {
  @override
  FocusNode? get _focusTarget => _groupFocus;
  @override
  Widget build(BuildContext context) => FrostControlScope(
    size: widget.picker.size,
    child: _PickerGroupField<T>(
      owner: this,
      child: _PickerSegments<T>(owner: this),
    ),
  );
}

/// Mutually exclusive modes on an inset track with one raised sliding thumb.
class _PickerSegments<T> extends StatelessWidget {
  const _PickerSegments({required this.owner, this.measurement = false});
  final _PickerSegmentThumb<T> owner;
  final bool measurement;
  List<FrostPickerOption<T>> get segments => owner.widget.picker.options;
  ValueChanged<T>? get onChanged => owner._enabled ? owner.widget.picker.onChanged : null;
  FrostControlSize? get size => owner.widget.picker.size;

  static const _trackPadding = FrostGap.inline;

  @override
  Widget build(BuildContext context) {
    if (segments.isEmpty) return const SizedBox.shrink();
    final tokens = FrostThemeTokens.of(context);
    final selectedIndex = owner._selected;
    final controlSize = size ?? FrostControlScope.sizeOf(context);
    final geometry = frostControlTextGeometry(
      baseHeight: controlSize.height(context),
      style: FrostTypography.of(context).style(FrostTextRole.callout),
      textScaler: MediaQuery.textScalerOf(context),
    );
    final height = geometry.height;
    final hitInset = math.max(0.0, (FrostDensity.of(context).targetHeight - height) / 2);
    final innerRadius = BorderRadius.circular(FrostRadius.inner(FrostRadius.forHeight(height), _trackPadding));
    final systemMaterial = frostShowsSystemMaterial(context);
    // An icon or a one-line toolbar label has no words to keep whole.
    final labels = owner.widget.picker._iconOnly || FrostControlScope.toolbarOf(context)
        ? null
        : _SegmentLabels(
            [
              for (final segment in segments)
                (
                  label: segment.label,
                  beside: _Segment.paddingOf(controlSize) * 2 + (segment.leading.icon == null ? 0 : controlSize.iconSize + _Segment.iconGapOf(controlSize)),
                ),
            ],
            style: FrostTypography.of(context).style(FrostTextRole.callout),
            scaler: MediaQuery.textScalerOf(context),
            direction: Directionality.of(context),
          );
    final thumb = AnimatedOpacity(
      opacity: selectedIndex != null ? 1 : 0,
      duration: FrostMotion.duration(context, FrostMotion.hover),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          // Over a system material the thumb is ink on the track, like the
          // track itself, so the platform's blending keeps it the lighter.
          color: systemMaterial
              ? (tokens.isDark ? tokens.fillStrong : tokens.surfaceRaised.withValues(alpha: .7))
              : tokens.isDark
              ? Color.alphaBlend(tokens.fillStrong.withValues(alpha: .16), tokens.surfaceRaised)
              : tokens.surfaceRaised,
          shape: FrostScope.configOf(context).continuousCorners
              ? RoundedSuperellipseBorder(borderRadius: innerRadius)
              : RoundedRectangleBorder(borderRadius: innerRadius),
          shadows: systemMaterial ? null : tokens.shadowContact,
        ),
      ),
    );
    List<Widget> layers(double overallOpacity) => [
      thumb,
      for (final (index, segment) in segments.indexed)
        ExcludeFocusTraversal(
          excluding: measurement || index != owner._tabIndex,
          child: _Segment(
            segment: segment,
            iconOnly: owner.widget.picker._iconOnly,
            focusNode: measurement ? null : owner._nodes[index],
            selected: index == selectedIndex,
            size: controlSize,
            borderRadius: innerRadius,
            onTap: segment.enabled && onChanged != null && index != selectedIndex ? () => owner._choose(index) : null,
            interactive: segment.enabled && onChanged != null,
            overallOpacity: overallOpacity,
            hitInset: hitInset + _trackPadding,
          ),
        ),
    ];
    return TweenAnimationBuilder<double>(
      tween: Tween(end: onChanged == null ? .38 : 1),
      duration: FrostMotion.duration(context, FrostMotion.hover),
      builder: (context, overallOpacity, _) {
        final children = layers(overallOpacity);
        return Opacity(
          opacity: overallOpacity,
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            child: FrostControlTrack(
              height: height,
              verticalPaintInset: hitInset,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: height + hitInset * 2),
                // Every segment is as wide as the widest label needs; a tight
                // parent width still stretches the track. When the width is too
                // small (large text, narrow phones) labels wrap to a second line,
                // and where that would break a word the segments stack.
                child: IntrinsicWidth(
                  child: IntrinsicHeight(
                    // The pill slides on a spring: a quick second tap redirects it
                    // from where it is, at its speed.
                    child: FrostSpringBuilder(
                      value: owner._thumbIndex.toDouble(),
                      spring: FrostMotion.snappy,
                      builder: (context, position, _) => _SegmentTrack(
                        position: position,
                        inset: EdgeInsets.symmetric(horizontal: _trackPadding, vertical: hitInset + _trackPadding),
                        direction: Directionality.of(context),
                        labels: labels,
                        children: children,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Whether the labels stay readable side by side, asked only where there is
/// less than their natural width.
@immutable
class _SegmentLabels {
  const _SegmentLabels(this.entries, {required this.style, required this.scaler, required this.direction});

  /// Each label, with the width its padding and icon take beside it.
  final List<({String label, double beside})> entries;
  final TextStyle style;
  final TextScaler scaler;
  final TextDirection direction;

  static const _maxLines = 2;

  /// Whether every label takes at most two lines, breaking between words, in a
  /// segment this wide.
  bool fit(double segmentWidth) {
    final painter = TextPainter(textDirection: direction, textScaler: scaler);
    try {
      return entries.every((entry) {
        final room = segmentWidth - entry.beside;
        painter
          ..text = TextSpan(text: entry.label, style: style)
          ..layout();
        // Measured before wrapping: a paragraph too narrow for its longest word
        // reports the broken pieces.
        if (painter.minIntrinsicWidth > room + precisionErrorTolerance) return false;
        painter.layout(maxWidth: room);
        return painter.computeLineMetrics().length <= _maxLines;
      });
    } finally {
      painter.dispose();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is _SegmentLabels && listEquals(entries, other.entries) && style == other.style && scaler == other.scaler && direction == other.direction;
  @override
  int get hashCode => Object.hash(Object.hashAll(entries), style, scaler, direction);
}

/// The thumb, then equal segments: side by side, or one under the other where
/// [labels] do not fit their share of the width.
class _SegmentTrack extends MultiChildRenderObjectWidget {
  const _SegmentTrack({required this.position, required this.inset, required this.direction, required this.labels, required super.children});

  /// The segment the thumb is at; a fraction while it slides.
  final double position;

  /// Around the thumb in its segment, and at the ends of the track.
  final EdgeInsets inset;
  final TextDirection direction;

  /// Null where the segments never stack.
  final _SegmentLabels? labels;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSegmentTrack(this);
  @override
  void updateRenderObject(BuildContext context, _RenderSegmentTrack renderObject) => renderObject.config = this;
}

class _SegmentParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderSegmentTrack extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _SegmentParentData>, RenderBoxContainerDefaultsMixin<RenderBox, _SegmentParentData> {
  _RenderSegmentTrack(this._config);
  _SegmentTrack _config;
  set config(_SegmentTrack value) {
    final old = _config;
    _config = value;
    if (old.position != value.position || old.inset != value.inset || old.direction != value.direction || old.labels != value.labels) markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SegmentParentData) child.parentData = _SegmentParentData();
  }

  Iterable<RenderBox> get _segments => getChildrenAsList().skip(1);
  int get _count => childCount - 1;

  double _widest(double Function(RenderBox segment) width) => _segments.map(width).fold(0, math.max);
  double get _natural => _widest((segment) => segment.getMaxIntrinsicWidth(double.infinity)) * _count;

  bool _stacks(double width) => _config.labels != null && width < _natural - precisionErrorTolerance && !_config.labels!.fit(width / _count);

  /// The size of one segment, the tallest deciding for all.
  Size _cell(double width, double Function(RenderBox segment, double width) height) {
    final cell = _stacks(width) ? width : width / _count;
    return Size(cell, _segments.map((segment) => height(segment, cell)).fold(0, math.max));
  }

  Size _sizeFor(BoxConstraints constraints) {
    final width = constraints.constrainWidth(constraints.hasBoundedWidth ? constraints.maxWidth : _natural);
    return constraints.constrain(Size(width, _heightFor(width)));
  }

  double _heightFor(double width) => _cell(width, (segment, width) => segment.getMaxIntrinsicHeight(width)).height * (_stacks(width) ? _count : 1);

  @override
  double computeMinIntrinsicWidth(double height) => _natural;
  @override
  double computeMaxIntrinsicWidth(double height) => _natural;
  @override
  double computeMinIntrinsicHeight(double width) => _heightFor(width.isFinite ? width : _natural);
  @override
  double computeMaxIntrinsicHeight(double width) => computeMinIntrinsicHeight(width);
  @override
  Size computeDryLayout(BoxConstraints constraints) => _sizeFor(constraints);

  @override
  void performLayout() {
    size = _sizeFor(constraints);
    final stacks = _stacks(size.width);
    final cell = stacks ? Size(size.width, size.height / _count) : Size(size.width / _count, size.height);
    final ltr = _config.direction == TextDirection.ltr;
    for (final (index, segment) in _segments.indexed) {
      segment.layout(BoxConstraints.tight(cell));
      (segment.parentData! as _SegmentParentData).offset = stacks ? Offset(0, index * cell.height) : Offset((ltr ? index : _count - 1 - index) * cell.width, 0);
    }
    final inset = _config.inset, thumb = firstChild!;
    // Side by side the track's own ends take the inset once; stacked, every
    // segment keeps it, as its hover and press paint do.
    final along = (size.width - inset.horizontal) / _count;
    final box = stacks ? Size(size.width - inset.horizontal, cell.height - inset.vertical) : Size(along, size.height - inset.vertical);
    thumb.layout(BoxConstraints.tight(Size(math.max(0, box.width), math.max(0, box.height))));
    final position = _config.position;
    (thumb.parentData! as _SegmentParentData).offset =
        inset.topLeft + (stacks ? Offset(0, position * cell.height) : Offset((ltr ? position : _count - 1 - position) * along, 0));
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => defaultComputeDistanceToHighestActualBaseline(baseline);
  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}

class _Segment<T> extends StatelessWidget {
  const _Segment({
    required this.segment,
    required this.iconOnly,
    required this.focusNode,
    required this.selected,
    required this.size,
    required this.borderRadius,
    required this.onTap,
    required this.interactive,
    required this.overallOpacity,
    required this.hitInset,
  });

  final FrostPickerOption<T> segment;
  final bool iconOnly;
  final FocusNode? focusNode;
  final bool selected;
  final FrostControlSize size;
  final BorderRadius borderRadius;
  final VoidCallback? onTap;
  final bool interactive;
  final double overallOpacity;
  final double hitInset;

  /// Reserve selected-weight text so changing modes cannot resize the track.
  double _selectedContentWidth(BuildContext context, TextStyle selectedStyle) {
    final label = iconOnly ? null : segment.label;
    var width = 0.0;
    if (label != null) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: selectedStyle),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      width = painter.width.ceilToDouble();
      painter.dispose();
    }
    if (segment.leading.icon != null) width += size.iconSize + (label != null ? _iconGap : 0);
    return width;
  }

  // Text-to-icon gaps follow the control size, not the layout spacing scale.
  static const _compactIconGap = 4.0, _regularIconGap = 6.0;
  static bool _isTight(FrostControlSize size) => size == FrostControlSize.small || size == FrostControlSize.compact;
  static double iconGapOf(FrostControlSize size) => _isTight(size) ? _compactIconGap : _regularIconGap;

  /// At each side of the content.
  static double paddingOf(FrostControlSize size) => _isTight(size) ? 8 : 10;
  double get _iconGap => iconGapOf(size);

  @override
  Widget build(BuildContext context) {
    final tokens = FrostThemeTokens.of(context);
    final selectedStyle = FrostTypography.of(context).style(FrostTextRole.callout);
    final duration = FrostMotion.duration(context, FrostMotion.hover);
    final content = TweenAnimationBuilder<double>(
      tween: Tween(end: segment.enabled ? 1 : .38),
      duration: duration,
      // Avoid dimming a disabled segment twice when the whole control dims.
      // The composed opacity is the lower of the two animated opacities.
      builder: (context, segmentOpacity, child) => Opacity(opacity: math.min(1, segmentOpacity / overallOpacity), child: child),
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: selected ? tokens.textPrimary : tokens.textSecondary),
        duration: duration,
        curve: FrostMotion.hoverCurve,
        builder: (context, foreground, _) => Padding(
          padding: EdgeInsets.symmetric(horizontal: paddingOf(size), vertical: _isTight(size) ? 0 : 2),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: _selectedContentWidth(context, selectedStyle)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (segment.leading.icon case final icon?) FrostIcon(icon, size: size.iconSize, color: foreground),
                if (segment.leading.icon != null && !iconOnly) SizedBox(width: _iconGap),
                if (!iconOnly)
                  Flexible(
                    child: FrostSkeletonText(
                      child: Text(
                        segment.label,
                        style: selectedStyle.copyWith(
                          color: foreground,
                          fontWeight: selected ? selectedStyle.fontWeight : FrostTypography.of(context).style(FrostTextRole.body).fontWeight,
                        ),
                        maxLines: FrostControlScope.toolbarOf(context) ? 1 : null,
                        textAlign: TextAlign.center,
                        overflow: FrostControlScope.toolbarOf(context) ? TextOverflow.ellipsis : TextOverflow.visible,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    Widget result = Semantics(
      button: true,
      label: iconOnly ? segment.label : null,
      selected: selected,
      enabled: interactive,
      inMutuallyExclusiveGroup: true,
      child: FrostInputSurface(
        focusNode: focusNode,
        // The selected segment keeps focus traversal but has nothing to do.
        onTap: onTap ?? (interactive ? () {} : null),
        builder: (context, states) => ConstrainedBox(
          constraints: BoxConstraints(minWidth: FrostDensity.of(context).targetHeight),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: hitInset),
            // Keep hover/press/focus paint inside the visual track, while the
            // input surface also owns the transparent platform target padding.
            child: FrostClickFeedbackVisual(
              states: states,
              feedback: FrostClickFeedback.quiet,
              shape: FrostScope.configOf(context).continuousCorners
                  ? RoundedSuperellipseBorder(borderRadius: borderRadius)
                  : RoundedRectangleBorder(borderRadius: borderRadius),
              child: Center(child: content),
            ),
          ),
        ),
      ),
    );
    if (iconOnly) result = FrostTooltip(message: segment.label, excludeFromSemantics: true, child: result);
    return result;
  }
}
