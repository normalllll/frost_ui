import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_data/frost_data.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../frost_ui/test/support.dart';

/// Pages of [pageSize]; [fails] makes the next request throw.
class _Source extends FrostListSource<int> {
  _Source(this.pageSize, {this.pages = 1});
  final int pageSize, pages;
  int nextCalls = 0;
  bool fails = false;

  @override
  bool get hasMore => items.length < pageSize * pages;

  @override
  Future<List<int>> initList() async => fails ? throw StateError('refused') : List.generate(pageSize, (index) => index);

  @override
  Future<List<int>> nextList() async {
    nextCalls++;
    return fails ? throw StateError('refused') : List.generate(pageSize, (index) => items.length + index);
  }
}

const _spacing = 16.0, _minTileWidth = 220.0;

int _leads(int columns) => columns < 3 ? 0 : columns ~/ 2 + 1;
double _height(BuildContext context, double width) => width * 9 / 16 + 60;
double _leadHeight(BuildContext context, double width) => width * 9 / 16 + 72;

/// Holds State of its own, and says which row built it.
class _Card extends StatefulWidget {
  const _Card(this.item, {required this.lead, super.key});
  final int item;
  final bool lead;
  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  @override
  Widget build(BuildContext context) => FrostClickSurface(onPressed: () {}, child: const SizedBox.expand());
}

FrostSliverDataGrid<int> _grid(_Source source, {bool lead = true, int Function(int columns) columns = _leads}) => FrostSliverDataGrid<int>(
  source: source,
  minTileWidth: _minTileWidth,
  spacing: _spacing,
  firstLoadSkeleton: const SizedBox(),
  tileHeight: _height,
  itemBuilder: (_, item, index) {
    expect(item, index);
    return _Card(item, lead: false, key: ValueKey(item));
  },
  leadRow: lead
      ? FrostGridLeadRow<int>(
          columns: columns,
          tileHeight: _leadHeight,
          itemBuilder: (_, item, index) {
            expect(item, index);
            return _Card(item, lead: true, key: ValueKey(item));
          },
        )
      : null,
);

void main() {
  void size(WidgetTester tester, double width, [double height = 900]) {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<_Source> loaded(int count, {int pages = 1}) async {
    final source = _Source(count, pages: pages);
    addTearDown(source.dispose);
    await source.refresh(true);
    return source;
  }

  Widget page(Widget sliver, {ScrollController? controller, double textScale = 1, TextDirection? direction, double cache = 0}) => frostTestApp(
    Material(
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: Directionality(
            textDirection: direction ?? Directionality.of(context),
            child: FrostLoadingScrollView(controller: controller, preloadExtent: cache, slivers: [sliver]),
          ),
        ),
      ),
    ),
  );

  Rect card(WidgetTester tester, int item) => tester.getRect(find.byKey(ValueKey(item), skipOffstage: false));
  _Card widgetOf(WidgetTester tester, int item) => tester.widget<_Card>(find.byKey(ValueKey(item), skipOffstage: false));

  for (final textScale in [1.0, 1.3]) {
    testWidgets('both kinds of row share the outer edges, and the rest matches the geometry and an ordinary grid, at text scale $textScale', (tester) async {
      for (var width = 700.0; width <= 1844; width += 52) {
        size(tester, width, 2400);
        final source = await loaded(20);
        await tester.pumpWidget(page(_grid(source, lead: false), textScale: textScale));
        await tester.pumpAndSettle();
        final plain = [for (var item = 0; item < 8; item++) card(tester, item)];

        await tester.pumpWidget(page(_grid(source), textScale: textScale));
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(FrostSliverDataGrid<int>));
        final layout = FrostSliverDataGrid.geometry(context, width, minTileWidth: _minTileWidth, spacing: _spacing, leadColumns: _leads);
        final leads = layout.leadColumns, columns = layout.columns;
        expect(leads, _leads(columns));
        if (leads == 0) {
          expect([for (var item = 0; item < 8; item++) card(tester, item)], plain);
          expect(layout.leadTileWidth, 0);
          continue;
        }
        for (var item = 0; item < leads; item++) {
          expect(widgetOf(tester, item).lead, isTrue);
          expect(card(tester, item).width, moreOrLessEquals(layout.leadTileWidth, epsilon: .01));
          expect(card(tester, item).top, layout.padding.top);
        }
        expect(widgetOf(tester, leads).lead, isFalse);
        final below = card(tester, leads).top;
        expect(below, moreOrLessEquals(card(tester, 0).bottom + _spacing, epsilon: .01));
        for (var column = 0; column < columns; column++) {
          final tile = card(tester, leads + column);
          expect(tile.top, below);
          expect(tile.left, moreOrLessEquals(plain[column].left, epsilon: .01), reason: 'width $width column $column');
          expect(tile.size, within(distance: .01, from: plain[column].size));
        }
        expect(card(tester, leads - 1).right, moreOrLessEquals(card(tester, leads + columns - 1).right, epsilon: .01));
        expect(card(tester, leads + columns).top, moreOrLessEquals(card(tester, leads).bottom + _spacing, epsilon: .01));
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('a right-to-left grid starts both kinds of row at the right', (tester) async {
    size(tester, 1100);
    await tester.pumpWidget(page(_grid(await loaded(20)), direction: TextDirection.rtl));
    await tester.pumpAndSettle();
    expect(card(tester, 0).right, card(tester, 3).right);
    expect(card(tester, 1).left, lessThan(card(tester, 0).left));
    expect(card(tester, 4).left, lessThan(card(tester, 3).left));
  });

  testWidgets('a short first page leaves the end of the row empty', (tester) async {
    // Four columns: three leading tiles.
    size(tester, 1100);
    Rect? first;
    for (final count in [1, 2, 3, 4]) {
      await tester.pumpWidget(page(_grid(await loaded(count))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      first ??= card(tester, 0);
      expect(card(tester, 0), first);
      for (var item = 1; item < count; item++) {
        expect(card(tester, item).top, item < 3 ? first.top : greaterThan(first.bottom));
      }
      // The footer follows the last row that has an item.
      final footer = tester.getRect(find.byType(FrostLoadingMoreIndicator<int>, skipOffstage: false));
      expect(footer.top, greaterThanOrEqualTo(card(tester, count - 1).bottom));
      expect(footer.top - card(tester, count - 1).bottom, lessThan(60));
    }
  });

  testWidgets('crossing a column threshold keeps the items, their State and the scroll offset', (tester) async {
    final source = await loaded(120);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    size(tester, 1000, 800);
    await tester.pumpWidget(page(_grid(source), controller: controller));
    await tester.pumpAndSettle();
    // Item 3 is ordinary with four columns, and leads with six.
    final state = tester.state(find.byKey(const ValueKey(3)));
    expect(widgetOf(tester, 3).lead, isFalse);
    size(tester, 1600, 800);
    await tester.pump();
    expect(widgetOf(tester, 3).lead, isTrue);
    expect(tester.state(find.byKey(const ValueKey(3))), same(state));

    controller.jumpTo(700);
    await tester.pump();
    for (final width in [1000.0, 700.0, 400.0, 1600.0]) {
      size(tester, width, 800);
      await tester.pump();
      expect(controller.offset, 700);
      expect(source.items, hasLength(120));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Tab, the arrow keys and ensureVisible cross from the first row to the next', (tester) async {
    size(tester, 1100, 420);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(page(_grid(await loaded(40)), controller: controller, cache: 1200));
    await tester.pumpAndSettle();
    int focused() => FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<_Card>()!.item;
    for (var item = 0; item < 9; item++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(focused(), item);
      final tile = card(tester, item);
      expect(tile.bottom, lessThanOrEqualTo(420.5), reason: 'item $item is in view');
      expect(tile.top, greaterThanOrEqualTo(-.5));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(focused(), inInclusiveRange(3, 6));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(focused(), lessThan(3));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(), inInclusiveRange(3, 6));

    controller.jumpTo(0);
    await tester.pump();
    await Scrollable.ensureVisible(tester.element(find.byKey(const ValueKey(8), skipOffstage: false)));
    await tester.pumpAndSettle();
    expect(card(tester, 8).top, moreOrLessEquals(0, epsilon: .5));
  });

  Future<void> frames(WidgetTester tester, [int count = 8]) async {
    for (var frame = 0; frame < count; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('a resting grid loads nothing wherever its scroll cache ends, and one page once its footer is near', (tester) async {
    size(tester, 1100, 600);
    for (var cache = 150.0; cache < 520; cache += 11) {
      final source = _Source(60, pages: 5);
      await source.refresh(true);
      final controller = ScrollController();
      await tester.pumpWidget(page(_grid(source), controller: controller, cache: cache));
      await frames(tester);
      expect(source.nextCalls, 0, reason: 'cache $cache');
      controller.jumpTo(controller.position.maxScrollExtent);
      await frames(tester);
      expect(source.nextCalls, 1, reason: 'cache $cache');
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      source.dispose();
    }
  });

  testWidgets('a failed page and a failed refresh keep the rows and the position', (tester) async {
    size(tester, 1100, 600);
    final source = await loaded(40, pages: 3);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(page(_grid(source), controller: controller));
    await frames(tester);
    source.fails = true;
    controller.jumpTo(controller.position.maxScrollExtent);
    await frames(tester);
    expect(source.nextCalls, 1);
    expect(source.items, hasLength(40));
    expect(find.byKey(const ValueKey(39)), findsOneWidget);

    controller.jumpTo(300);
    await source.refresh();
    await frames(tester);
    expect(source.items, hasLength(40));
    expect(controller.offset, 300);
    expect(find.byKey(const ValueKey(4)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
