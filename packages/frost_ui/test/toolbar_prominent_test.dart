import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _label = 'Create and download';
final _field = find.byType(FrostTextField);

Finder _visible(String text) => find.text(text).hitTestable();

Widget _page({double scale = 1, FrostToolbarPriority priority = FrostToolbarPriority.normal}) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: FrostPinnedChrome(
      chrome: FrostContentColumn(
        child: FrostPageHeader(
          title: const FrostText('New instance'),
          actions: [
            FrostToolbarItem.action(icon: testIcons.refresh, label: 'Refresh', showsLabel: true, priority: FrostToolbarPriority.low, onPressed: () {}),
            FrostToolbarItem.prominent(label: _label, priority: priority, onPressed: () {}),
          ],
        ),
      ),
      body: CustomScrollView(
        slivers: [
          const FrostChromeSpacer(),
          FrostSliverContentColumn(
            sliver: SliverToBoxAdapter(
              child: FrostTextField(label: 'Name', controller: TextEditingController()),
            ),
          ),
        ],
      ),
    ),
  ),
);

Future<void> _pump(WidgetTester tester, double width, {double scale = 1, FrostToolbarPriority priority = FrostToolbarPriority.normal}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(frostTestApp(_page(scale: scale, priority: priority)));
  await tester.pumpAndSettle();
}

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('a high-priority prominent action shows its whole label at text scale $scale and ends on the column edge', (tester) async {
      await _pump(tester, 1280, scale: scale, priority: FrostToolbarPriority.high);
      expect(_visible(_label), findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(_visible(_label));
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(paragraph.size.width, moreOrLessEquals(paragraph.getMaxIntrinsicWidth(double.infinity), epsilon: .5));
      final button = find.ancestor(of: _visible(_label), matching: find.byType(FrostButton));
      // A More button after it, once the lower-priority action has gone, owns the edge.
      if (findFrostTooltip('L.more').hitTestable().evaluate().isEmpty) expect(tester.getTopRight(button).dx, tester.getTopRight(_field).dx);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a narrow header moves the lower-priority action to the overflow menu before the prominent one', (tester) async {
    // Room for the prominent action, but not for both.
    await _pump(tester, 800);
    expect(_visible(_label), findsOneWidget);
    expect(_visible('Refresh'), findsNothing);
    expect(tester.takeException(), isNull);

    await _pump(tester, 600);
    expect(_visible(_label), findsNothing);
    await tester.tap(findFrostTooltip('L.more').hitTestable());
    await tester.pumpAndSettle();
    // The menu lists both; the row keeps unpainted measuring copies.
    expect(_visible(_label), findsOneWidget);
    expect(_visible('Refresh'), findsOneWidget);
  });
}
