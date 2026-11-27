import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/primitives/_page_outline.dart';

import 'support.dart';

const _bar = ValueKey('full-width row');

/// A full-width row over a waterfall grid, in a page whose outline keeps a
/// scrollbar channel at its physical right.
Widget _page(TextDirection direction) => frostTestApp(
  Directionality(
    textDirection: direction,
    child: FrostPageOutline(
      radius: BorderRadius.zero,
      scrollbarChannel: 8,
      child: CustomScrollView(
        slivers: [
          const FrostSliverContentColumn(
            maxWidth: double.infinity,
            sliver: SliverToBoxAdapter(child: SizedBox(key: _bar, height: 40)),
          ),
          FrostSliverWaterfallGrid<int>(
            items: List.generate(12, (i) => i),
            minTileWidth: 240,
            itemBuilder: (_, _, index) => SizedBox(key: ValueKey('tile $index'), height: 120),
          ),
        ],
      ),
    ),
  ),
);

void main() {
  for (final width in [400.0, 1200.0]) {
    for (final direction in TextDirection.values) {
      testWidgets('a full-width column and a waterfall grid share both edges at $width/${direction.name}', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_page(direction));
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
      });
    }
  }
}
