import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../foundation/metrics.dart';
import '_content_padding.dart';
import 'column_placement.dart';

/// [FrostColumnPlacement.columnPadding] as a rule over the width, for layout to
/// apply: it reads the environment now and nothing later. The column sits in
/// the whole viewport; the page's scrollbar lies over its end inset, which is
/// always wider than the scrollbar.
EdgeInsets Function(double width) frostColumnPaddingRule(BuildContext context, {double maxWidth = FrostMetrics.contentMaxWidth}) {
  final placement = FrostColumnPlacement.maybeOf(context);
  final padding = FrostContentPadding.of(context);
  final rtl = Directionality.maybeOf(context) == TextDirection.rtl;
  final column = placement?.maxWidth == null ? maxWidth : math.min(maxWidth, placement!.maxWidth!);
  return (width) {
    final inset = padding ?? EdgeInsets.symmetric(horizontal: FrostMetrics.browseInset(width));
    // An unbounded width has no free space to share, whatever the column.
    final free = width.isFinite ? math.max(0.0, width - column) : 0.0;
    final (before, after) = switch (placement?.alignment ?? FrostColumnAlignment.center) {
      FrostColumnAlignment.center => (free / 2, free / 2),
      FrostColumnAlignment.start => (0.0, free),
      FrostColumnAlignment.end => (free, 0.0),
    };
    return EdgeInsets.only(left: inset.left + (rtl ? after : before), right: inset.right + (rtl ? before : after));
  };
}
