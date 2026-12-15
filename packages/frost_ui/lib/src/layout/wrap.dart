import 'package:flutter/widgets.dart';

import '../foundation/spacing.dart';
import '../primitives/_spaced_wrap.dart';

/// A token-spaced, direction-aware flow layout.
class FrostWrap extends StatelessWidget {
  const FrostWrap({required this.children, this.compact = false, this.crossAxisAlignment = WrapCrossAlignment.start, super.key});
  final List<Widget> children;
  final bool compact;

  /// Where items of different heights sit within their run. Centre a text
  /// line and a button so they share a centre line while they fit on one run.
  final WrapCrossAlignment crossAxisAlignment;
  @override
  Widget build(BuildContext context) {
    final gaps = FrostGap.of(context), gap = compact ? gaps.inline : gaps.related;
    return FrostSpacedWrap(spacing: gap, runSpacing: gap, alignment: WrapAlignment.start, crossAxisAlignment: crossAxisAlignment, children: children);
  }
}
