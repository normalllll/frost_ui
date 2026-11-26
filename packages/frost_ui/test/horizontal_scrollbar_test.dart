import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

// A behavior that, like Flutter's base one, bars both axes on desktop.
class _BothAxes extends ScrollBehavior {
  const _BothAxes();
  @override
  Set<ui.PointerDeviceKind> get dragDevices => {ui.PointerDeviceKind.touch, ui.PointerDeviceKind.mouse};
}

void main() {
  for (final inherited in <String, ScrollBehavior?>{'the app default': null, 'a behavior barring both axes': const _BothAxes()}.entries) {
    testWidgets('horizontal scrollers in a page draw no scrollbar under ${inherited.key}', (tester) async {
      tester.view.physicalSize = const Size(900, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final shelf = FrostShelf(title: 'Shelf', itemCount: 20, itemExtent: 120, height: 80, itemBuilder: (_, index) => Text('Item $index'));
      final own = ScrollController();
      addTearDown(own.dispose);
      Widget page = FrostContentViewport(
        child: Column(
          children: [
            shelf,
            FrostDefaultTabController(
              length: 12,
              child: FrostTabBar(tabs: [for (var i = 0; i < 12; i++) FrostTab(label: 'Section number $i')]),
            ),
            FrostFilterBar(chips: [for (var i = 0; i < 20; i++) FrostFilterChip(label: 'Filter $i')]),
            SizedBox(
              height: 40,
              child: ListView(
                controller: own,
                scrollDirection: Axis.horizontal,
                children: [for (var i = 0; i < 30; i++) SizedBox(width: 100, child: Text('Own $i'))],
              ),
            ),
          ],
        ),
      );
      if (inherited.value case final behavior?) page = ScrollConfiguration(behavior: behavior, child: page);
      await tester.pumpWidget(frostTestApp(page));
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate((widget) => widget is RawScrollbar), findsNothing);

      final strip = find.descendant(of: find.byType(FrostShelf), matching: find.byType(Scrollable));
      final position = tester.state<ScrollableState>(strip).position;
      // With no page to scroll, the vertical wheel moves the shelf.
      tester.binding.handlePointerEvent(PointerScrollEvent(position: tester.getCenter(strip), scrollDelta: const Offset(0, 90)));
      await tester.pump();
      expect(position.pixels, 90);
      await tester.drag(strip, const Offset(-120, 0), kind: ui.PointerDeviceKind.touch);
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(90));

      final list = find.byType(ListView).last;
      final centre = tester.getCenter(list);
      // An app's own list takes the horizontal wheel and a drag.
      tester.binding.handlePointerEvent(PointerScrollEvent(position: centre, scrollDelta: const Offset(90, 0)));
      await tester.pump();
      expect(own.offset, 90);
      await tester.drag(list, const Offset(-120, 0), kind: ui.PointerDeviceKind.touch);
      await tester.pumpAndSettle();
      expect(own.offset, greaterThan(90));
      expect(find.byWidgetPredicate((widget) => widget is RawScrollbar), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }
}
