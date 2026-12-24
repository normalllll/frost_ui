import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../feedback/_skeleton_geometry.dart';
import '../foundation/_touch_targets.dart';
import '../foundation/control_scope.dart';
import '../foundation/density.dart';
import '../foundation/radius.dart';
import '../foundation/spacing.dart';
import '../foundation/tokens.dart';
import '../foundation/typography.dart';
import '../motion/_selection_feedback.dart';
import '../overlays/tooltip.dart';
import '../primitives/click_surface.dart';
import '../primitives/icon.dart';
import '../primitives/presence.dart';
import '_destination_status.dart';
import '_navigation_tile.dart';

/// Internal sidebar tile with the destination's name under its icon.
class FrostLabelledNavigationTile extends StatelessWidget {
  const FrostLabelledNavigationTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.width,
    required this.onTap,
    this.secondary = false,
    super.key,
  });
  final String label;
  final FrostIconData icon;
  final bool selected;

  /// The tile's own width, which decides how the name breaks.
  final double width;
  final VoidCallback onTap;

  /// A step quieter, for the group below the primary destinations.
  final bool secondary;

  static const _iconSize = 20.0;
  static const _labelInset = 4.0;
  static const _labelLines = 2;
  // The count starts beside the icon and, past [_countRoom], grows back over
  // its top end corner. The room ends inside the narrowest rail.
  static const _countStart = 18.0, _countTop = -6.0, _countRoom = 25.0;

  static TextStyle _style(BuildContext context, {required bool secondary}) =>
      FrostTypography.of(context).style(secondary ? FrostTextRole.footnote : FrostTextRole.subheadline);

  static TextPainter _painter(BuildContext context, String label, {required bool secondary, required int lines}) => TextPainter(
    text: TextSpan(
      text: label,
      style: _style(context, secondary: secondary),
    ),
    textScaler: MediaQuery.textScalerOf(context),
    textDirection: Directionality.of(context),
    maxLines: lines,
  );

  /// The tile width that keeps [label] on one line.
  static double widthFor(BuildContext context, String label, {required bool secondary}) {
    final painter = _painter(context, label, secondary: secondary, lines: 1)..layout();
    final width = painter.width + 2 * _labelInset;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = FrostThemeTokens.of(context);
    final status = FrostDestinationStatus.of(context);
    final style = _style(context, secondary: secondary);
    final painter = _painter(context, label, secondary: secondary, lines: _labelLines)..layout(maxWidth: math.max(0, width - 2 * _labelInset));
    final cut = painter.didExceedMaxLines;
    painter.dispose();
    final radius = BorderRadius.circular(FrostRadius.md);
    final enabled = FrostControlScope.enabledOf(context);
    final spoken = FrostDestinationStatus.labelOf(context, label);
    return FrostSelectionFeedback(
      selected: selected,
      foreground: selected
          ? tokens.selectionInk
          : secondary
          ? tokens.textTertiary
          : tokens.textSecondary,
      background: selected ? tokens.selectionFill : tokens.selectionFill.withValues(alpha: 0),
      builder: (context, ink, fill, _) => FrostTooltipVisibility(
        visible: cut,
        child: FrostTooltip(
          message: spoken,
          excludeFromSemantics: true,
          child: Semantics(
            button: true,
            selected: selected,
            enabled: enabled ? null : false,
            onTap: enabled ? onTap : null,
            label: spoken,
            excludeSemantics: true,
            child: DecoratedBox(
              decoration: BoxDecoration(color: fill, borderRadius: radius),
              child: FrostTouchTarget(
                enabled: enabled,
                child: FrostClickSurface(
                  shape: FrostClickShape.rounded(radius),
                  onPressed: onTap,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: FrostDensity.of(context).targetHeight),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: IgnorePointer(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FrostPresence(visible: status?.openerLabel != null, child: const FrostOpenerMark()),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: _labelInset, vertical: FrostGap.related),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: SizedBox.square(
                                  dimension: _iconSize,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      FrostIcon(icon, size: _iconSize, color: ink),
                                      if (status != null)
                                        PositionedDirectional(
                                          end: _iconSize - _countStart - _countRoom,
                                          top: _countTop,
                                          child: FrostDestinationRailCount(status: status, expansion: 0, room: _countRoom),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: FrostGap.inline),
                              FrostSkeletonText(
                                child: Text(
                                  label,
                                  textAlign: TextAlign.center,
                                  maxLines: _labelLines,
                                  overflow: TextOverflow.ellipsis,
                                  style: style.copyWith(color: ink),
                                ),
                              ),
                            ],
                          ),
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
