import 'package:flutter_test/flutter_test.dart';
import 'package:frost_data/frost_data.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../frost_ui/test/support.dart';

/// Always has another page.
class _Endless extends FrostListSource<int> {
  _Endless(this.pageSize);
  final int pageSize;
  int nextCalls = 0;

  List<int> _page() => List.generate(pageSize, (index) => items.length + index);

  @override
  Future<List<int>> initList() async => List.generate(pageSize, (index) => index);

  @override
  Future<List<int>> nextList() async {
    nextCalls++;
    return _page();
  }
}

const _tile = 100.0, _gap = 16.0, _stride = _tile + _gap, _viewport = 600.0;

void main() {
  /// [cache] past the viewport decides where the scroll cache ends.
  Widget page(String kind, _Endless source, ScrollController controller, double cache) {
    Widget tile(BuildContext context, int item, int index) => SizedBox(key: ValueKey(item), height: _tile);
    const skeleton = SizedBox();
    return frostTestApp(
      FrostLoadingScrollView(
        controller: controller,
        preloadExtent: cache,
        slivers: [
          switch (kind) {
            'list' => FrostSliverDataList<int>(source: source, itemBuilder: tile, firstLoadSkeleton: skeleton),
            'waterfall' => FrostSliverDataWaterfallGrid<int>(
              source: source,
              itemBuilder: tile,
              firstLoadSkeleton: skeleton,
              minTileWidth: 240,
              mainAxisSpacing: _gap,
            ),
            _ => FrostSliverDataGrid<int>(
              source: source,
              itemBuilder: tile,
              firstLoadSkeleton: skeleton,
              minTileWidth: 240,
              spacing: _gap,
              tileHeight: (_, _) => _tile,
            ),
          },
        ],
      ),
    );
  }

  void size(WidgetTester tester) {
    tester.view.physicalSize = const Size(1000, _viewport);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> frames(WidgetTester tester, [int count = 8]) async {
    for (var frame = 0; frame < count; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  /// Where the footer starts, exact once every item's extent is known.
  double footerStart(WidgetTester tester, ScrollController controller) =>
      controller.position.maxScrollExtent + _viewport - tester.getSize(find.byType(FrostLoadingMoreIndicator<int>, skipOffstage: false)).height;

  for (final kind in ['list', 'grid', 'waterfall']) {
    for (final offset in [0.0, 1000.0, 1050.5]) {
      testWidgets('a resting $kind at $offset loads nothing, wherever its scroll cache ends', (tester) async {
        size(tester);
        for (var cache = 150.0; cache < 150 + _stride; cache += 4) {
          final source = _Endless(200);
          await source.refresh(true);
          final controller = ScrollController(initialScrollOffset: offset);
          await tester.pumpWidget(page(kind, source, controller, cache));
          await frames(tester);
          expect(controller.offset, offset);
          expect(source.nextCalls, 0, reason: 'cache $cache');
          await tester.pumpWidget(const SizedBox());
          controller.dispose();
          source.dispose();
        }
      });
    }
  }

  // 61 items leave the last row short of a full one.
  for (final count in [60, 61]) {
    testWidgets('a grid of $count loads one page as its footer enters the scroll cache', (tester) async {
      size(tester);
      const cache = 200.0;
      // Steps of 7 cross the last rows, the gaps between them and the footer.
      for (var beyond = 2 * _stride; beyond > -40; beyond -= 7) {
        final source = _Endless(count);
        await source.refresh(true);
        final controller = ScrollController();
        await tester.pumpWidget(page('grid', source, controller, cache));
        await frames(tester, 2);
        expect(source.nextCalls, 0);
        controller.jumpTo(footerStart(tester, controller) - _viewport - cache - beyond);
        await frames(tester);
        expect(source.nextCalls, beyond < 0 ? 1 : 0, reason: 'footer $beyond past the cache');
        expect(source.items, hasLength(count * (source.nextCalls + 1)));
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
        source.dispose();
      }
    });
  }

  testWidgets('a short grid fills the scroll cache by itself and then rests', (tester) async {
    size(tester);
    for (var cache = 150.0; cache < 150 + _stride; cache += 4) {
      final source = _Endless(5);
      final controller = ScrollController();
      await tester.pumpWidget(page('grid', source, controller, cache));
      await frames(tester, 40);
      final filled = source.nextCalls, start = footerStart(tester, controller);
      expect(filled, greaterThan(0));
      expect(start, greaterThanOrEqualTo(_viewport + cache));
      // The page before the last one still left the footer in the cache.
      expect(start, lessThan(_viewport + cache + 2 * _stride));
      await frames(tester);
      expect(source.nextCalls, filled, reason: 'cache $cache');
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      source.dispose();
    }
  });
}
