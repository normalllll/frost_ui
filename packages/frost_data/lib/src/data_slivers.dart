import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'package:frost_ui/frost_ui.dart';
// ignore: implementation_imports -- same checkout; each such import is a layers row of the health gate.
import 'package:frost_ui/src/layout/content_viewport.dart' show FrostContentColumnBudget, FrostSliverFillPage;
// ignore: implementation_imports -- same checkout; each such import is a layers row of the health gate.
import 'package:frost_ui/src/layout/grouped_sliver_list.dart' show FrostGroupedSliverList, frostKeyedDelegate;
// ignore: implementation_imports -- same checkout; each such import is a layers row of the health gate.
import 'package:frost_ui/src/layout/waterfall_grid.dart' show FrostCrossAxisSliverBuilder, frostBrowseGridPadding, frostFittedColumnCount;

import 'list_source.dart';
import 'loading_more_indicator.dart';

export 'loading_more_indicator.dart' show FrostLoadingMoreIndicator;

typedef FrostLoadingItemBuilder<T> = Widget Function(BuildContext context, T item, int index);

/// The groups of a [FrostSliverDataList], such as the days of a history.
@immutable
class FrostListGroups<T> {
  const FrostListGroups({required this.groupOf, required this.headingBuilder});

  /// The group of an item. Items that follow one another with equal groups
  /// form one section, across pages too.
  final Object? Function(T item) groupOf;

  /// Builds a section's heading from its first item. The page's background
  /// shows through it, and the rows never do. While it stays at the top another
  /// copy is shown for it, so it takes no [GlobalKey], and what it shows comes
  /// from the App: the copies do not share State.
  final Widget Function(BuildContext context, T first) headingBuilder;
}

/// A source-owned paged list. Mix with arbitrary slivers in FrostLoadingScrollView.
/// The page creates/disposes [source]; this widget never copies its items.
class FrostSliverDataList<T> extends StatelessWidget {
  const FrostSliverDataList({
    required this.source,
    required this.itemBuilder,
    required this.firstLoadSkeleton,
    this.itemKey,
    this.empty,
    this.padding,
    this.itemExtent,
    this.groups,
    this.autoLoadMore = true,
    super.key,
  }) : assert(itemExtent == null || groups == null, 'Headings and rows of a grouped list take their own heights.');
  final FrostListSource<T> source;
  final FrostLoadingItemBuilder<T> itemBuilder;

  /// A stable identity for an item, such as its id. The State of a row (hover,
  /// focus, an open menu, loaded pictures) then follows the item when the order
  /// changes, and that of a heading its group; without it, State stays with the
  /// index. Items that share a key are told apart by their order.
  final Object Function(T item)? itemKey;

  /// Explicit first-load geometry; next pages use the shared three-dot footer.
  final Widget firstLoadSkeleton;

  /// App-owned empty-result content, normally FrostEmptyState. Null uses the
  /// generic localized noItems title; noMoreItems only describes a list's end.
  final Widget? empty;
  final EdgeInsetsGeometry? padding;
  final double? itemExtent;

  /// Sections with a heading above their first item. The heading of the rows in
  /// view stays at the top of the scroll area, below a page header lying over
  /// it, until the next one pushes it off. Null, the default, is a plain list.
  final FrostListGroups<T>? groups;
  final bool autoLoadMore;
  @override
  Widget build(BuildContext context) => _PagedSliver<T>(
    source: source,
    firstLoadSkeleton: firstLoadSkeleton,
    empty: empty,
    autoLoadMore: autoLoadMore,
    contentBuilder: (context) {
      final items = source.items, groups = this.groups, itemKey = this.itemKey;
      if (groups != null) {
        final keys = [for (final item in items) groups.groupOf(item)];
        final starts = [
          for (var i = 0; i < keys.length; i++)
            if (i == 0 || keys[i] != keys[i - 1]) i,
        ];
        final content = FrostGroupedSliverList(
          itemCount: items.length,
          starts: starts,
          itemBuilder: (context, index) => itemBuilder(context, items[index], index),
          headingBuilder: (context, group) => groups.headingBuilder(context, items[starts[group]]),
          itemKey: itemKey == null ? null : (index) => itemKey(items[index]),
          groupKey: (group) => keys[starts[group]],
        );
        return padding == null ? content : SliverPadding(padding: padding!, sliver: content);
      }
      final delegate = frostKeyedDelegate(
        count: items.length,
        builder: (context, index) => itemBuilder(context, source.items[index], index),
        keyOf: itemKey == null ? null : (index) => itemKey(items[index]),
      );
      final content = itemExtent == null ? SliverList(delegate: delegate) : SliverFixedExtentList(delegate: delegate, itemExtent: itemExtent!);
      return padding == null ? content : SliverPadding(padding: padding!, sliver: content);
    },
  );
}

/// The shared, state-preserving media waterfall with source-owned pagination.
class FrostSliverDataWaterfallGrid<T> extends StatelessWidget {
  const FrostSliverDataWaterfallGrid({
    required this.source,
    required this.itemBuilder,
    required this.firstLoadSkeleton,
    this.empty,
    this.preferredTileWidth = FrostMetrics.gridExtent,
    this.crossAxisSpacing = FrostGap.grid,
    this.mainAxisSpacing = FrostGap.grid,
    this.padding,
    this.columns,
    this.maxColumns,
    this.minTileWidth,
    this.autoLoadMore = true,
    this.controller,
    super.key,
  }) : assert(minTileWidth == null || minTileWidth > 0 && minTileWidth < double.infinity),
       assert(columns == null || minTileWidth == null, 'A waterfall takes either a fixed column count or a minimum tile width.');
  final FrostListSource<T> source;
  final FrostLoadingItemBuilder<T> itemBuilder;
  final Widget firstLoadSkeleton;

  /// Columns for cards rather than media: as many as keep a tile at least this
  /// wide, down to one; [maxColumns] still caps the count and
  /// [preferredTileWidth] is not used. See
  /// [FrostSliverWaterfallGrid.minTileWidth].
  final double? minTileWidth;

  /// Brings a loaded item into view by its index; see
  /// [FrostWaterfallController]. Unbound while the first page loads or the
  /// result is empty or an error.
  final FrostWaterfallController? controller;

  /// App-owned empty-result content, normally FrostEmptyState. Null uses the
  /// generic localized noItems title; noMoreItems only describes a list's end.
  final Widget? empty;
  final double preferredTileWidth, crossAxisSpacing, mainAxisSpacing;
  final EdgeInsetsGeometry? padding;
  final int? columns, maxColumns;
  final bool autoLoadMore;
  @override
  Widget build(BuildContext context) => _PagedSliver<T>(
    source: source,
    firstLoadSkeleton: firstLoadSkeleton,
    empty: empty,
    autoLoadMore: autoLoadMore,
    contentBuilder: (_) => FrostSliverWaterfallGrid<T>(
      items: source.items,
      itemBuilder: itemBuilder,
      preferredTileWidth: preferredTileWidth,
      crossAxisSpacing: crossAxisSpacing,
      mainAxisSpacing: mainAxisSpacing,
      padding: padding,
      columns: columns,
      maxColumns: maxColumns,
      minTileWidth: minTileWidth,
      controller: controller,
    ),
  );
}

/// A first row of fewer, larger cards above the ordinary rows of a
/// [FrostSliverDataGrid]. Its items are the first of the source: the ordinary
/// rows go on with the next index, on the same outer edges and spacing.
@immutable
class FrostGridLeadRow<T> {
  const FrostGridLeadRow({required this.columns, required this.tileHeight, required this.itemBuilder});

  /// The row's tile count, from the count of the ordinary columns at the
  /// grid's width. Zero shows no such row at that width. With fewer items than
  /// the count the rest of the row stays empty.
  final int Function(int columns) columns;

  /// As [FrostSliverDataGrid.tileHeight], for this row's wider tiles.
  final double Function(BuildContext context, double tileWidth) tileHeight;

  /// Builds the row's items, with their index in the source. An item moves
  /// between this row and the ordinary ones as the columns change, and keeps its
  /// State when both builders return the same widget type and key for it.
  final FrostLoadingItemBuilder<T> itemBuilder;
}

/// Equal-height cards in fixed rows; the footer always spans the whole row.
class FrostSliverDataGrid<T> extends StatelessWidget {
  const FrostSliverDataGrid({
    required this.source,
    required this.itemBuilder,
    required this.firstLoadSkeleton,
    this.itemKey,
    this.empty,
    required this.minTileWidth,
    required this.tileHeight,
    this.spacing = FrostGap.grid,
    this.leadRow,
    super.key,
  });
  final FrostListSource<T> source;
  final FrostLoadingItemBuilder<T> itemBuilder;
  final Widget firstLoadSkeleton;

  /// As [FrostSliverDataList.itemKey], for the cards.
  final Object Function(T item)? itemKey;

  /// App-owned empty-result content, normally FrostEmptyState. Null uses the
  /// generic localized noItems title; noMoreItems only describes a list's end.
  final Widget? empty;
  final double minTileWidth, spacing;
  final double Function(BuildContext context, double tileWidth) tileHeight;

  /// A first row of fewer, larger cards. Null, the default, gives every item
  /// the ordinary columns.
  final FrostGridLeadRow<T>? leadRow;

  /// What the grid lays out in [crossAxisExtent], for a loading skeleton of the
  /// same shape. Pass the lead row's [FrostGridLeadRow.columns] as
  /// [leadColumns]; without a lead row at this width both of its values are 0.
  static ({EdgeInsets padding, int columns, double tileWidth, int leadColumns, double leadTileWidth}) geometry(
    BuildContext context,
    double crossAxisExtent, {
    required double minTileWidth,
    double spacing = FrostGap.grid,
    int Function(int columns)? leadColumns,
  }) {
    final padding = frostBrowseGridPadding(context, crossAxisExtent);
    final width = crossAxisExtent - padding.horizontal;
    final count = frostFittedColumnCount(
      width: FrostContentColumnBudget.columnWidth(context, width),
      minTileWidth: minTileWidth,
      gap: spacing,
      textScale: MediaQuery.textScalerOf(context).scale(14) / 14,
    );
    double tileWidth(int columns) => (width - spacing * (columns - 1)) / columns;
    final lead = leadColumns?.call(count) ?? 0;
    assert(lead >= 0, 'A lead row takes a tile count of zero or more.');
    return (padding: padding, columns: count, tileWidth: tileWidth(count), leadColumns: lead, leadTileWidth: lead == 0 ? 0 : tileWidth(lead));
  }

  @override
  Widget build(BuildContext context) => _PagedSliver<T>(
    source: source,
    firstLoadSkeleton: firstLoadSkeleton,
    empty: empty,
    autoLoadMore: true,
    contentBuilder: (_) => FrostCrossAxisSliverBuilder(
      builder: (context, crossAxisExtent) {
        final leadRow = this.leadRow, itemKey = this.itemKey;
        final layout = geometry(context, crossAxisExtent, minTileWidth: minTileWidth, spacing: spacing, leadColumns: leadRow?.columns);
        SliverGridDelegateWithFixedCrossAxisCount rows(int columns, double height) =>
            SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, crossAxisSpacing: spacing, mainAxisSpacing: spacing, mainAxisExtent: height);
        final ordinary = rows(layout.columns, tileHeight(context, layout.tileWidth));
        final leads = layout.leadColumns;
        return _GridCacheExtent(
          sliver: SliverPadding(
            padding: layout.padding,
            sliver: SliverGrid(
              gridDelegate: leads == 0 ? ordinary : _LeadRowDelegate(lead: rows(leads, leadRow!.tileHeight(context, layout.leadTileWidth)), rows: ordinary),
              // One child list for both kinds of row, so an item keeps its
              // element when the columns change which row holds it.
              delegate: frostKeyedDelegate(
                count: source.items.length,
                builder: (context, index) => (index < leads ? leadRow!.itemBuilder : itemBuilder)(context, source.items[index], index),
                keyOf: itemKey == null ? null : (index) => itemKey(source.items[index]),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// One row laid out by [lead], then the rest of the items by [rows].
class _LeadRowDelegate extends SliverGridDelegate {
  const _LeadRowDelegate({required this.lead, required this.rows});
  final SliverGridDelegateWithFixedCrossAxisCount lead, rows;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) => _LeadRowLayout(
    lead: lead.getLayout(constraints),
    rows: rows.getLayout(constraints),
    leadCount: lead.crossAxisCount,
    rowsStart: lead.mainAxisExtent! + rows.mainAxisSpacing,
  );

  @override
  bool shouldRelayout(_LeadRowDelegate oldDelegate) => lead.shouldRelayout(oldDelegate.lead) || rows.shouldRelayout(oldDelegate.rows);
}

class _LeadRowLayout extends SliverGridLayout {
  const _LeadRowLayout({required this.lead, required this.rows, required this.leadCount, required this.rowsStart});
  final SliverGridLayout lead, rows;
  final int leadCount;

  /// Where the ordinary rows begin.
  final double rowsStart;

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) =>
      scrollOffset < rowsStart ? 0 : leadCount + rows.getMinChildIndexForScrollOffset(scrollOffset - rowsStart);

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) =>
      scrollOffset <= rowsStart ? leadCount - 1 : leadCount + rows.getMaxChildIndexForScrollOffset(scrollOffset - rowsStart);

  @override
  SliverGridGeometry getGeometryForChildIndex(int index) {
    if (index < leadCount) return lead.getGeometryForChildIndex(index);
    final tile = rows.getGeometryForChildIndex(index - leadCount);
    return SliverGridGeometry(
      scrollOffset: rowsStart + tile.scrollOffset,
      crossAxisOffset: tile.crossAxisOffset,
      mainAxisExtent: tile.mainAxisExtent,
      crossAxisExtent: tile.crossAxisExtent,
    );
  }

  @override
  double computeMaxScrollOffset(int childCount) =>
      childCount <= leadCount ? lead.computeMaxScrollOffset(childCount) : rowsStart + rows.computeMaxScrollOffset(childCount - leadCount);
}

/// Reports all of a padded grid that lies in the scroll cache. [SliverGrid]
/// reports only up to the end of its last laid-out row, and a scrolled
/// [SliverPadding] shortens its child's cache by the leading padding. The
/// unreported rest would pass to the sliver after the grid: with the cache
/// ending in a gap between rows, the footer would count as near however many
/// rows are still ahead.
class _GridCacheExtent extends SingleChildRenderObjectWidget {
  const _GridCacheExtent({required SliverPadding sliver}) : super(child: sliver);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGridCacheExtent();
}

class _RenderGridCacheExtent extends RenderProxySliver {
  @override
  void performLayout() {
    super.performLayout();
    final grid = geometry!;
    // Rows of a fixed height make the scroll extent exact, never an estimate.
    // The cache begins at scrollOffset + cacheOrigin.
    final ahead = grid.scrollExtent - constraints.scrollOffset - constraints.cacheOrigin;
    geometry = grid.copyWith(cacheExtent: clampDouble(ahead, 0, constraints.remainingCacheExtent));
  }
}

class _PagedSliver<T> extends StatefulWidget {
  const _PagedSliver({required this.source, required this.contentBuilder, required this.firstLoadSkeleton, this.empty, required this.autoLoadMore});
  final FrostListSource<T> source;
  final WidgetBuilder contentBuilder;
  final Widget firstLoadSkeleton;

  /// App-owned empty-result content, normally FrostEmptyState. Null uses the
  /// generic localized noItems title; noMoreItems only describes a list's end.
  final Widget? empty;
  final bool autoLoadMore;
  @override
  State<_PagedSliver<T>> createState() => _PagedSliverState<T>();
}

class _PagedSliverState<T> extends State<_PagedSliver<T>> {
  FrostListSource<T>? _scheduled;

  void _load({required bool initial}) {
    final source = widget.source;
    if (identical(_scheduled, source)) return;
    _scheduled = source;
    // Geometry decides when the footer enters the scroll cache. Network and
    // provider writes run after layout, and an old source cannot start work
    // after this sliver is removed or retargeted.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (identical(_scheduled, source)) _scheduled = null;
      if (!mounted || !identical(widget.source, source) || source.busy || source.lastError != null) return;
      if (initial) {
        if (!source.initialized) source.refresh(true);
      } else if (widget.autoLoadMore && source.hasMore) {
        source.loadMore();
      }
    });
  }

  // Keep the source's public rebuild stream, including explicit setState(),
  // without importing a second viewport/renderer just for registration.
  @override
  Widget build(BuildContext context) => StreamBuilder<Iterable<T>>(stream: widget.source.rebuild, builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final source = widget.source;
    switch (source.phase) {
      case FrostLoadPhase.loading:
        if (!source.busy) _load(initial: true);
        return SliverToBoxAdapter(child: widget.firstLoadSkeleton);
      case FrostLoadPhase.error:
        return FrostSliverFillPage(
          child: FrostPagedError(key: ObjectKey(source), source: source, placement: FrostPagedErrorPlacement.page),
        );
      case FrostLoadPhase.empty:
        return FrostSliverFillPage(
          child: widget.empty ?? FrostEmptyState(icon: FrostIconSet.of(context).empty, title: FrostScope.labelsOf(context).noItems),
        );
      case FrostLoadPhase.content:
        return SliverMainAxisGroup(
          slivers: [
            widget.contentBuilder(context),
            SliverLayoutBuilder(
              builder: (context, constraints) {
                final near = constraints.remainingCacheExtent > 0;
                if (near && widget.autoLoadMore && source.hasMore && !source.busy && source.lastError == null) _load(initial: false);
                return SliverToBoxAdapter(
                  child: TickerMode(
                    enabled: near,
                    child: FrostLoadingMoreIndicator(source: source),
                  ),
                );
              },
            ),
          ],
        );
    }
  }
}
