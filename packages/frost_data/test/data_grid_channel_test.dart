import 'package:flutter_test/flutter_test.dart';
import 'package:frost_data/frost_data.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/primitives/_page_outline.dart';
import 'package:material_ui/material_ui.dart';

import '../../frost_ui/test/support.dart';

class _Source extends FrostListSource<int> {
  @override
  Future<List<int>> initList() => Future.value(List.generate(12, (i) => i));
  @override
  Future<List<int>> nextList() => Future.value([]);
}

const _bar = ValueKey('full-width row');

void main() {
  for (final width in [400.0, 1200.0]) {
    testWidgets('a full-width column and a data grid share both edges, and the geometry reports that padding, at $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final source = _Source();
      addTearDown(source.dispose);
      await source.refresh(true);
      EdgeInsets? reported;
      await tester.pumpWidget(
        frostTestApp(
          Material(
            child: FrostPageOutline(
              radius: BorderRadius.zero,
              scrollbarChannel: 8,
              child: CustomScrollView(
                slivers: [
                  const FrostSliverContentColumn(
                    maxWidth: double.infinity,
                    sliver: SliverToBoxAdapter(child: SizedBox(key: _bar, height: 40)),
                  ),
                  FrostSliverDataGrid<int>(
                    source: source,
                    firstLoadSkeleton: const SizedBox(),
                    minTileWidth: 240,
                    tileHeight: (_, tileWidth) => tileWidth * .75,
                    itemBuilder: (context, _, index) {
                      reported ??= FrostSliverDataGrid.geometry(context, width, minTileWidth: 240).padding;
                      return SizedBox(key: ValueKey('tile $index'));
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byKey(_bar));
      final tiles = [
        for (var index = 0; index < 12; index++)
          if (find.byKey(ValueKey('tile $index')).evaluate().isNotEmpty) tester.getRect(find.byKey(ValueKey('tile $index'))),
      ];
      final left = tiles.map((tile) => tile.left).reduce((a, b) => a < b ? a : b);
      final right = tiles.map((tile) => tile.right).reduce((a, b) => a > b ? a : b);
      expect(left, moreOrLessEquals(bar.left), reason: 'start edges');
      expect(right, moreOrLessEquals(bar.right), reason: 'end edges');
      expect(right, lessThanOrEqualTo(width - 8), reason: 'the channel stays clear of the cards');
      expect(reported!.left, moreOrLessEquals(left), reason: 'an app skeleton laid out from the geometry matches the grid');
      expect(width - reported!.right, moreOrLessEquals(right));
    });
  }
}
