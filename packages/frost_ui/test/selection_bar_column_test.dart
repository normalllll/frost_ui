import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  Future<void> open(
    WidgetTester tester, {
    double width = 1364,
    double pane = 0,
    double maxWidth = 1128,
    double scale = 1,
    TextDirection direction = TextDirection.ltr,
    FrostColumnAlignment alignment = FrostColumnAlignment.start,
    bool plain = false,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    final selection = FrostSelection<int>()..toggle(1);
    addTearDown(selection.dispose);
    final actions = [
      FrostSelectionAction(label: 'Move', icon: testIcons.folder, onPressed: () {}),
      FrostSelectionAction(label: 'Delete', icon: testIcons.delete, onPressed: () {}, destructive: true),
    ];
    await tester.pumpWidget(
      frostTestApp(
        Material(
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: Directionality(
              textDirection: direction,
              child: FrostColumnPlacement(
                alignment: alignment,
                child: Column(
                  children: [
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (pane > 0) SizedBox(width: pane),
                          Expanded(
                            child: FrostContentColumn(
                              maxWidth: maxWidth,
                              child: const SizedBox.expand(key: ValueKey('row')),
                            ),
                          ),
                        ],
                      ),
                    ),
                    plain
                        ? FrostSelectionBar(selection: selection, allItems: const [1, 2], actions: actions)
                        : FrostSelectionBar(selection: selection, allItems: const [1, 2], actions: actions, maxWidth: maxWidth, startInset: pane),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final count = find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.liveRegion == true);
  // The button's box: its label keeps the button's own inset.
  final done = find.widgetWithText(FrostButton, 'L.done');
  Rect row(WidgetTester tester) => tester.getRect(find.byKey(const ValueKey('row')));

  for (final pane in [0.0, 336.0]) {
    for (final scale in [1.0, 1.3]) {
      for (final direction in TextDirection.values) {
        for (final alignment in FrostColumnAlignment.values) {
          testWidgets('count and Done stand on the lines of the rows, pane=$pane scale=$scale ${direction.name} ${alignment.name}', (tester) async {
            await open(tester, pane: pane, scale: scale, direction: direction, alignment: alignment);
            final rows = row(tester), first = tester.getRect(count), end = tester.getRect(done);
            if (direction == TextDirection.ltr) {
              expect(first.left, moreOrLessEquals(rows.left, epsilon: .5));
              expect(end.right, moreOrLessEquals(rows.right, epsilon: .5));
            } else {
              expect(first.right, moreOrLessEquals(rows.right, epsilon: .5));
              expect(end.left, moreOrLessEquals(rows.left, epsilon: .5));
            }
            expect(first.center.dy, moreOrLessEquals(end.center.dy, epsilon: 1));
            // The surface and its line still span the page.
            final bar = find.byType(FrostSelectionBar<int>);
            expect(tester.getRect(find.descendant(of: bar, matching: find.byType(FrostSurface)).first).width, 1364);
            expect(tester.getRect(find.descendant(of: bar, matching: find.byType(FrostDivider))).width, 1364);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  }

  testWidgets('in a narrow column the actions go below the count', (tester) async {
    await open(tester, width: 640, pane: 336, scale: 1.3);
    expect(tester.getRect(done).top, greaterThan(tester.getRect(count).bottom));
    expect(tester.getRect(done).right, lessThanOrEqualTo(640));
    expect(tester.takeException(), isNull);
  });

  testWidgets('by default the controls span the page', (tester) async {
    await open(tester, maxWidth: double.infinity, plain: true);
    expect(tester.getRect(count).left, moreOrLessEquals(row(tester).left, epsilon: .5));
    expect(tester.getRect(done).right, moreOrLessEquals(row(tester).right, epsilon: .5));
  });
}
