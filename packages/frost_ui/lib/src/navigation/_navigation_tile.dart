import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../feedback/_skeleton_geometry.dart';
import '../foundation/_control_geometry.dart';
import '../foundation/_touch_targets.dart';
import '../foundation/control_scope.dart';
import '../foundation/density.dart';
import '../foundation/radius.dart';
import '../foundation/tokens.dart';
import '../foundation/typography.dart';
import '../motion/_selection_feedback.dart';
import '../overlays/tooltip.dart';
import '../primitives/_measured_layout_builder.dart';
import '../primitives/click_surface.dart';
import '../primitives/icon.dart';
import '../primitives/presence.dart';
import '_destination_status.dart';

/// Internal tile shared by the shell rail and the settings section list.
class FrostNavigationTile extends StatelessWidget {
  const FrostNavigationTile({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.focusNode,
    this.progress = 1,
    this.labelOpacity = 1,
    this.showsLabel = true,
    this.iconAxis = 24,
    this.physicalIconAxis = false,
    this.expandedLayoutWidth,
    this.labelOverflow = TextOverflow.fade,
    this.tooltipWhenCut = false,
    super.key,
  });
  final String label;
  final FrostIconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final FocusNode? focusNode;
  final double progress, labelOpacity, iconAxis;
  final bool showsLabel, physicalIconAxis;

  /// Shell-only fixed text layout; the animated target reveals this rectangle.
  final double? expandedLayoutWidth;

  /// How a label too long for its row ends.
  final TextOverflow labelOverflow;

  /// A label too long for its row, without an icon, shows in a tooltip.
  final bool tooltipWhenCut;

  // Preserve the shell's icon axis and its collapsed square during expansion.
  static const _collapsedExtent = 40.0;
  static const _collapsedIconStart = 10.0;
  double get _expandedIconStart => iconAxis - _iconSize / 2;
  static const _iconSize = 20.0;
  static const _iconLabelGap = 12.0;
  static const _labelEndInset = 8.0;

  /// The expanded row width that fits [content] (a label and its status)
  /// beside an icon centred on [iconAxis], with the row's own insets.
  static double expandedWidthFor({required double iconAxis, required double content}) =>
      iconAxis - _iconSize / 2 + _iconSize + _iconLabelGap + content + _labelEndInset;

  /// Where the name of a row without an icon starts, on the default axis.
  static const labelStart = 24 - _iconSize / 2;

  double _width(BoxConstraints constraints, double progress) => lerpDouble(_collapsedExtent, expandedLayoutWidth ?? constraints.maxWidth, progress)!;
  double _iconLeft(BoxConstraints constraints, double progress) {
    if (expandedLayoutWidth != null) return _expandedIconStart;
    if (physicalIconAxis) return iconAxis - (constraints.maxWidth - _width(constraints, progress)) / 2 - _iconSize / 2;
    return lerpDouble(_collapsedIconStart, _expandedIconStart, progress)!;
  }

  /// How far the content viewport is shifted to keep the icon on its axis.
  double _contentOffset(BoxConstraints constraints, double progress) =>
      expandedLayoutWidth == null ? 0 : -(constraints.maxWidth - _width(constraints, progress)) / 2;

  @override
  Widget build(BuildContext context) {
    final tokens = FrostThemeTokens.of(context);
    final status = FrostDestinationStatus.of(context);
    final amount = progress.clamp(0.0, 1.0);
    final style = FrostTypography.of(context).style(FrostTextRole.callout);
    final expandedHeight = frostControlTextGeometry(
      baseHeight: FrostDensity.of(context).targetHeight,
      style: style,
      textScaler: MediaQuery.textScalerOf(context),
    ).height;
    final height = lerpDouble(_collapsedExtent, expandedHeight, amount)!;
    final radius = BorderRadius.circular(lerpDouble(FrostRadius.md, FrostRadius.sm, amount)!);
    final enabled = onTap != null && FrostControlScope.enabledOf(context);
    return FrostSelectionFeedback(
      selected: selected,
      foreground: selected ? tokens.selectionInk : tokens.textSecondary,
      background: selected ? tokens.selectionFill : tokens.selectionFill.withValues(alpha: 0),
      builder: (context, ink, fill, scale) => FrostMeasuredLayoutBuilder(
        naturalSize: Size(
          lerpDouble(
            _collapsedExtent,
            expandedLayoutWidth ??
                _expandedIconStart + (icon == null ? 0 : _iconSize + _iconLabelGap) + frostTextLineSize(context, label, style).width + _labelEndInset,
            amount,
          )!,
          height,
        ),
        builder: (context, constraints) => Align(
          alignment: AlignmentDirectional.center,
          child: SizedBox(
            width: _width(constraints, amount),
            height: height,
            child: FrostTooltipVisibility(
              visible:
                  !showsLabel ||
                  amount < .5 ||
                  tooltipWhenCut && _expandedIconStart + frostTextLineSize(context, label, style).width + _labelEndInset > constraints.maxWidth,
              child: FrostTooltip(
                // The rail shows a count without its label, and past 99 not in
                // full; the tooltip says both.
                message: FrostDestinationStatus.labelOf(context, label),
                excludeFromSemantics: true,
                child: Semantics(
                  button: true,
                  selected: showsLabel ? selected : null,
                  enabled: enabled ? (showsLabel ? null : true) : false,
                  onTap: enabled ? onTap : null,
                  label: FrostDestinationStatus.labelOf(context, label),
                  excludeSemantics: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: fill, borderRadius: radius),
                    child: Stack(
                      fit: StackFit.passthrough,
                      clipBehavior: Clip.none,
                      children: [
                        FrostTouchTarget(
                          enabled: enabled,
                          child: FrostClickSurface(
                            focusNode: focusNode,
                            shape: FrostClickShape.rounded(radius),
                            onPressed: onTap,
                            child: FrostNavigationContent(
                              expandedWidth: expandedLayoutWidth,
                              horizontalOffset: _contentOffset(constraints, amount),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  // Neutral ink and no fill: the accent and the
                                  // filled row belong to the current destination. First, so it
                                  // lies under a wide count.
                                  PositionedDirectional(
                                    start: -_contentOffset(constraints, amount),
                                    top: (height - FrostOpenerMark.size.height) / 2,
                                    child: IgnorePointer(
                                      child: FrostPresence(visible: status?.openerLabel != null, child: const FrostOpenerMark()),
                                    ),
                                  ),
                                  if (icon case final graphic?)
                                    PositionedDirectional(
                                      start: _iconLeft(constraints, amount),
                                      top: (height - _iconSize) / 2,
                                      child: ScaleTransition(
                                        scale: scale,
                                        child: status != null && status.dot
                                            ? FrostDestinationStatus.decorateIcon(
                                                context,
                                                FrostIcon(graphic, size: _iconSize, color: ink),
                                                expansion: amount,
                                              )
                                            : FrostIcon(graphic, size: _iconSize, color: ink),
                                      ),
                                    ),
                                  if (showsLabel && amount > 0)
                                    PositionedDirectional(
                                      start:
                                          (physicalIconAxis ? _iconLeft(constraints, amount) : _expandedIconStart) +
                                          (icon == null ? 0 : _iconSize + _iconLabelGap),
                                      end: _labelEndInset,
                                      top: 0,
                                      bottom: 0,
                                      child: Opacity(
                                        opacity: ((amount - .4) / .6).clamp(0.0, 1.0) * labelOpacity,
                                        child: LayoutBuilder(
                                          builder: (context, constraints) => Row(
                                            children: [
                                              Expanded(
                                                child: Align(
                                                  alignment: AlignmentDirectional.centerStart,
                                                  child: FrostSkeletonText(
                                                    child: Text(
                                                      label,
                                                      maxLines: 1,
                                                      softWrap: false,
                                                      overflow: labelOverflow,
                                                      style: style.copyWith(color: ink),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              if (status != null)
                                                ConstrainedBox(
                                                  constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                                                  child: FrostDestinationTrailing(status: status, ink: ink),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Outside the row's clip, so the count can use the room beside
                        // a collapsed item.
                        if (status != null && !status.dot && icon != null)
                          PositionedDirectional(
                            end:
                                _width(constraints, amount) -
                                (_iconLeft(constraints, amount) + _contentOffset(constraints, amount)) -
                                FrostDestinationRailCount.iconStart -
                                FrostDestinationRailCount.maxWidth,
                            top: (height - _iconSize) / 2 + FrostDestinationRailCount.iconTop,
                            child: FrostDestinationRailCount(status: status, expansion: amount),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Internal mark of the destination the current page was opened from: a short
/// bar for the start edge of its sidebar item, clear of the icon, of a count
/// over its trailing corner and of the status at the row's end.
class FrostOpenerMark extends StatelessWidget {
  const FrostOpenerMark({super.key});
  static const size = Size(3, 16);

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: size,
    child: DecoratedBox(
      decoration: BoxDecoration(color: FrostThemeTokens.of(context).textSecondary, borderRadius: BorderRadius.circular(FrostRadius.full(size.width))),
    ),
  );
}

/// Internal shared viewport for fixed sidebar content. Settings tiles omit the
/// expanded width and retain their ordinary local layout. The state layer and
/// hit target keep their animated width; only their content is revealed.
class FrostNavigationContent extends StatelessWidget {
  const FrostNavigationContent({required this.expandedWidth, required this.child, this.horizontalOffset = 0, super.key});
  final double? expandedWidth;
  final double horizontalOffset;
  final Widget child;
  @override
  Widget build(BuildContext context) => expandedWidth == null
      ? child
      : ClipRect(
          child: OverflowBox(
            alignment: AlignmentDirectional.topStart,
            minWidth: expandedWidth,
            maxWidth: expandedWidth,
            // The offset is measured from the start edge.
            child: Transform.translate(offset: Offset(Directionality.of(context) == TextDirection.rtl ? -horizontalOffset : horizontalOffset, 0), child: child),
          ),
        );
}
