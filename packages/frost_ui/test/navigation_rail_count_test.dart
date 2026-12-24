import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/feedback/progress.dart' show frostProgressRingCompactDiameter;
import 'package:frost_ui/src/navigation/_destination_status.dart' show FrostDestinationRailCount, FrostDestinationTrailing;
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _above = FrostIconData.glyph(IconData(0xe101));
const _counted = FrostIconData.glyph(IconData(0xe102));
const _railWidth = 60.0;

Future<void> _pump(
  WidgetTester tester, {
  int badge = 0,
  double? progress,
  bool expanded = false,
  bool first = false,
  bool rtl = false,
  double scale = 1,
  String? openerLabel,
  double width = 1200,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final counted = FrostNavDestination(icon: _counted, label: 'Messages', badge: badge, progress: progress);
  await tester.pumpWidget(
    frostTestApp(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            child: FrostShell(
              destinations: [
                if (!first) const FrostNavDestination(icon: _above, label: 'Home'),
                counted,
              ],
              selectedIndex: first ? 0 : 1,
              atDestinationRoot: openerLabel == null,
              openerLabel: openerLabel,
              onDestinationSelected: (_) {},
              canGoBack: false,
              onBack: () {},
              showsMobileNavigation: true,
              initiallyExpanded: expanded,
              child: const FrostShellDestination(child: SizedBox.expand()),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _in(Finder of) => find.descendant(of: find.byWidgetPredicate((widget) => widget is FrostNavItem && widget.label == 'Messages'), matching: of);
Rect _icon(WidgetTester tester) => tester.getRect(_in(find.byWidgetPredicate((widget) => widget is FrostIcon && widget.icon == _counted)));
Rect _tile(WidgetTester tester) => tester.getRect(_in(find.byType(FrostClickSurface)));
Rect _count(WidgetTester tester) => tester.getRect(_in(find.byType(AnimatedContainer)).first);
double _opacity(WidgetTester tester) =>
    tester.widget<Opacity>(find.descendant(of: _in(find.byType(FrostDestinationRailCount)), matching: find.byType(Opacity)).first).opacity;

void main() {
  for (final rtl in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('a rail count leaves its icon in view, inside the rail and its own item rtl=$rtl scale=$scale', (tester) async {
        await _pump(tester, rtl: rtl, scale: scale);
        expect(_in(find.byType(FrostRollingText)), findsNothing);
        final icon = _icon(tester), tile = _tile(tester);
        for (final badge in [1, 9, 13, 99, 128, 100000]) {
          await _pump(tester, badge: badge, rtl: rtl, scale: scale);
          final count = _count(tester);
          expect(_icon(tester), icon, reason: '$badge moved the icon');
          expect(_tile(tester), tile, reason: '$badge moved the item');
          // Only the strip along the icon's top edge is ever covered.
          expect(count.bottom - icon.top, lessThanOrEqualTo(8), reason: '$badge');
          if (badge < 10) expect(count.intersect(icon).width, lessThanOrEqualTo(6));
          expect(count.top, greaterThanOrEqualTo(tile.top), reason: '$badge');
          final past = rtl ? count.left - (1200 - _railWidth) : _railWidth - count.right;
          expect(past, greaterThanOrEqualTo(2), reason: '$badge');
        }
        expect(tester.widget<FrostRollingText>(_in(find.byType(FrostRollingText))).text, '99+');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a count on the first item is not cut by the top of the list', (tester) async {
    await _pump(tester, badge: 128, first: true);
    final list = tester.getRect(find.ancestor(of: find.byType(FrostNavItem), matching: find.byType(ListView)).first);
    expect(_count(tester).top, greaterThanOrEqualTo(list.top));
    expect(list.right, greaterThanOrEqualTo(_count(tester).right));
  });

  testWidgets('the opener mark stays clear of a capped count', (tester) async {
    await _pump(tester, badge: 128, openerLabel: 'Opened from here');
    final mark = tester.getRect(_in(find.byWidgetPredicate((widget) => widget is SizedBox && widget.width == 3 && widget.height == 16)));
    expect(mark.overlaps(_count(tester)), isFalse);
  });

  testWidgets('expanding hands the number to the row beside the progress ring and back', (tester) async {
    await _pump(tester, badge: 128, progress: .4);
    expect(_opacity(tester), 1);
    expect(find.byType(FrostProgressRing), findsNothing);
    final offset = _count(tester).left - _icon(tester).left;
    await tester.tap(findFrostTooltip('L.expandNavigation'));
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(const Duration(milliseconds: 30));
      // It fades in place over the icon instead of travelling with the edge.
      expect(_count(tester).left - _icon(tester).left, closeTo(offset, .01));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0);
    expect(tester.getSize(find.byType(FrostProgressRing)).width, frostProgressRingCompactDiameter);
    final row = find.descendant(of: find.byType(FrostDestinationTrailing), matching: find.byType(FrostRollingText));
    expect(tester.widget<FrostRollingText>(row).text, '128');
    await tester.tap(findFrostTooltip('L.collapseNavigation'));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 1);
  });

  testWidgets('hovering a rail item and its semantics give the full count', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, badge: 128, progress: .4);
    const words = 'Messages, L.navigationStatus(128,40)';
    expect(find.bySemanticsLabel(words), findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(600, 700));
    await mouse.moveTo(_tile(tester).center);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text(words), findsOneWidget);
    await mouse.removePointer();
    await _pump(tester);
    expect(findFrostTooltip('Messages'), findsWidgets);
    semantics.dispose();
  });

  testWidgets('the bottom bar keeps its count centred on the icon corner', (tester) async {
    await _pump(tester, badge: 128, width: 390);
    expect(find.byType(FrostDestinationRailCount), findsNothing);
    final icon = tester.getRect(find.byWidgetPredicate((widget) => widget is FrostIcon && widget.icon == _counted));
    final center = tester.getCenter(find.byWidgetPredicate((widget) => widget is FrostCountBadge && widget.count == 128)) - icon.topRight;
    expect(center.dx, closeTo(-4, .01));
    expect(center.dy, closeTo(4, .01));
  });
}
