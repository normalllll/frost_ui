part of 'shell.dart';

// The labelled rail follows its longest name between these widths.
const _labelledRailMinWidth = 76.0;
const _labelledRailMaxWidth = 112.0;

/// The sidebar as one rail with every destination's name under its icon, at
/// every width of a sidebar layout. The secondary destinations follow the
/// primary ones after a divider, so nothing is left for a More menu, and
/// there is nothing to expand.
///
/// The rail is as wide as its longest name needs, between 76 and 112; a longer
/// name takes a second line, and one longer still ends in an ellipsis with the
/// whole name in a tooltip. Counts do not change the width. In a short window
/// the destinations scroll.
@immutable
class FrostShellLabelledRail {
  const FrostShellLabelledRail({this.fixesLast = false});

  /// Keeps the last of [FrostShell.destinations] at the bottom of the rail,
  /// where it stays while the others scroll.
  final bool fixesLast;
}

class _LabelledRail extends StatelessWidget {
  const _LabelledRail({
    required this.destinations,
    required this.selectedIndex,
    required this.secondary,
    required this.openerLabel,
    required this.openerIndex,
    required this.secondaryOpenerIndex,
    required this.fixesLast,
    required this.width,
    required this.expandedWidth,
    required this.bottomAligned,
    required this.onDestinationSelected,
    this.header,
    this.footer,
  });
  final List<FrostNavDestination> destinations;
  final int? selectedIndex, openerIndex, secondaryOpenerIndex;
  final FrostShellSecondary? secondary;
  final String? openerLabel;
  final bool fixesLast, bottomAligned;
  final double width;

  /// The layout width the footer's icon rows are built for.
  final double expandedWidth;
  final ValueChanged<int> onDestinationSelected;
  final Widget? header, footer;

  static const _tileInsets = EdgeInsets.symmetric(horizontal: _SidebarNavigation._innerPadding);

  /// The rail width for these names.
  static double widthFor(BuildContext context, List<FrostNavDestination> destinations, List<FrostNavDestination> secondary) {
    double widest(List<FrostNavDestination> entries, {required bool secondary}) =>
        entries.map((entry) => FrostLabelledNavigationTile.widthFor(context, entry.label, secondary: secondary)).fold(0.0, math.max);
    final tile = math.max(widest(destinations, secondary: false), widest(secondary, secondary: true));
    return (tile + _tileInsets.horizontal).ceilToDouble().clamp(_labelledRailMinWidth, _labelledRailMaxWidth);
  }

  @override
  Widget build(BuildContext context) {
    Widget entry(FrostNavDestination destination, {required bool selected, required bool opener, required VoidCallback onTap, bool secondary = false}) =>
        _DestinationItem(
          destination: destination,
          openerLabel: opener ? openerLabel : null,
          child: FrostLabelledNavigationTile(
            label: destination.label,
            icon: destination.icon,
            selected: selected,
            secondary: secondary,
            width: width - _tileInsets.horizontal,
            onTap: onTap,
          ),
        );
    final primaries = [
      for (final (index, destination) in destinations.indexed)
        entry(destination, selected: index == selectedIndex, opener: index == openerIndex, onTap: () => onDestinationSelected(index)),
    ];
    final fixed = fixesLast && primaries.isNotEmpty ? primaries.removeLast() : null;
    final group = secondary;
    final secondaries = [
      if (group != null)
        for (final (index, destination) in group.destinations.indexed)
          entry(
            destination,
            selected: index == group.selectedIndex,
            opener: index == secondaryOpenerIndex,
            onTap: () => group.onSelected(index),
            secondary: true,
          ),
    ];
    // Entries scrolled under the fixed one must not come after it in Tab order,
    // and the whole rail comes before the page beside it.
    return FocusTraversalGroup(
      child: _SidebarIconAxis(
        value: width / 2 - _SidebarNavigation._innerPadding,
        itemWidth: expandedWidth - _tileInsets.horizontal,
        ellipsizes: false,
        child: MediaQuery.removePadding(
          context: context,
          removeLeft: Directionality.of(context) == TextDirection.ltr,
          removeRight: Directionality.of(context) == TextDirection.rtl,
          removeTop: true,
          removeBottom: true,
          child: Padding(
            padding: const EdgeInsets.only(bottom: FrostGap.related),
            child: Column(
              children: [
                ?header,
                Expanded(
                  child: _EdgeFadeScrollView(
                    bottomAligned: bottomAligned,
                    // Every entry is built, so Tab reaches the ones out of view.
                    buildsAll: true,
                    // The gap above the first entry is inside the clip, for its focus ring.
                    padding: _tileInsets.copyWith(top: FrostGap.inline, bottom: fixed == null ? FrostGap.section : FrostGap.inline),
                    below: fixed == null
                        ? null
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: FrostGap.inline),
                              if (footer case final footer?) ...[footer, const SizedBox(height: FrostGap.inline)],
                              Padding(padding: _tileInsets, child: fixed),
                            ],
                          ),
                    children: [
                      for (final (index, tile) in primaries.indexed) ...[if (index > 0) const SizedBox(height: FrostGap.inline), tile],
                      if (secondaries.isNotEmpty) ...[
                        if (primaries.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: FrostGap.group, vertical: FrostGap.related),
                            child: FrostDivider(),
                          ),
                        for (final (index, tile) in secondaries.indexed) ...[if (index > 0) const SizedBox(height: FrostGap.inline), tile],
                      ],
                    ],
                  ),
                ),
                if (fixed == null) ?footer,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
