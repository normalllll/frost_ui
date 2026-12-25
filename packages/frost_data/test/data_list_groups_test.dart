import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_data/frost_data.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../frost_ui/test/support.dart';

/// Twenty items a page; [fails] makes the next request throw.
class _Source extends FrostListSource<int> {
  _Source(this.pages);
  final int pages;
  int nextCalls = 0;
  bool fails = false;

  @override
  bool get hasMore => nextCalls < pages - 1;

  @override
  Future<List<int>> initList() async {
    nextCalls = 0;
    return List.generate(20, (index) => index);
  }

  @override
  Future<List<int>> nextList() async {
    if (fails) throw StateError('refused');
    nextCalls++;
    return List.generate(20, (index) => nextCalls * 20 + index);
  }
}

/// Seven items, forty over two page borders, then one each.
String _group(int item) => item < 7
    ? 'A'
    : item < 47
    ? 'B'
    : 'C$item';

const _ink = Color(0xFFFF0000);

class _Row extends StatefulWidget {
  const _Row(this.item, {super.key});
  final int item;
  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _ink,
    child: FrostClickSurface(
      onPressed: () {},
      child: SizedBox(height: 50 + widget.item % 3 * 20, child: Text('row ${widget.item}')),
    ),
  );
}

void main() {
  late ScrollController scroll;
  setUp(() => scroll = ScrollController());
  tearDown(() => scroll.dispose());

  Future<_Source> open(
    WidgetTester tester, {
    int pages = 4,
    Size size = const Size(1100, 700),
    double scale = 1,
    TextDirection direction = TextDirection.ltr,
    ValueChanged<String>? onHeading,
    String Function(int item) group = _group,
    double Function(String group)? headingHeight,
    Widget Function(Widget list)? around,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final source = _Source(pages);
    addTearDown(source.dispose);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await source.refresh(true);
    final list = FrostSliverDataList<int>(
      source: source,
      firstLoadSkeleton: const SizedBox(),
      groups: FrostListGroups(
        groupOf: group,
        headingBuilder: (context, first) {
          expect(source.items.firstWhere((item) => group(item) == group(first)), first);
          return Listener(
            key: const ValueKey('heading'),
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => onHeading?.call(group(first)),
            child: SizedBox(
              height: headingHeight?.call(group(first)),
              child: Padding(padding: const EdgeInsets.all(8), child: Text('day ${group(first)}')),
            ),
          );
        },
      ),
      itemBuilder: (_, item, index) {
        expect(item, source.items[index]);
        return _Row(item, key: ValueKey(item));
      },
    );
    await tester.pumpWidget(
      frostTestApp(
        Material(
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: Directionality(
              textDirection: direction,
              child: around?.call(list) ?? CustomScrollView(controller: scroll, slivers: [list]),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return source;
  }

  Rect view(WidgetTester tester) => tester.getRect(find.byType(CustomScrollView));

  /// The rows in view with the rectangles they are laid out at.
  Map<int, Rect> rows(WidgetTester tester) => {
    for (final element in find.byType(_Row).evaluate()) (element.widget as _Row).item: tester.getRect(find.byElementPredicate((e) => e == element)),
  };

  /// The headings shown, from the top: where one is in view it takes a pointer.
  Map<String, Rect> headings(WidgetTester tester) {
    final shown = <String, Rect>{};
    for (final element in find.byKey(const ValueKey('heading')).evaluate()) {
      final box = element.renderObject! as RenderBox, rect = box.localToGlobal(Offset.zero) & box.size, visible = rect.intersect(view(tester));
      if (visible.height < 1) continue;
      final hits = tester.hitTestOnBinding(visible.bottomLeft + const Offset(20, -.5));
      if (!hits.path.any((entry) => entry.target == box)) continue;
      final name = (tester.widget<Text>(find.descendant(of: find.byElementPredicate((e) => e == element), matching: find.byType(Text)))).data!.substring(4);
      expect(shown.containsKey(name), isFalse, reason: '$name is shown twice');
      shown[name] = rect;
    }
    return Map.fromEntries(shown.entries.toList()..sort((a, b) => a.value.top.compareTo(b.value.top)));
  }

  /// The heading over the pin line [top] belongs to the first row below it, and
  /// nothing of a row is over a heading.
  void expectHeading(WidgetTester tester, double top) {
    final shown = headings(tester), laid = rows(tester);
    final under = laid.entries.where((row) => row.value.bottom > top + .01).reduce((a, b) => a.value.top < b.value.top ? a : b);
    final own = shown[_group(under.key)], reason = 'row ${under.key} at ${under.value}, $shown';
    if (own == null) {
      // Pushed out: less of the group is left than its heading is high.
      expect(under.value.bottom - top, lessThan(shown.values.first.height), reason: reason);
      expect(shown.values.first.top, moreOrLessEquals(under.value.bottom), reason: reason);
      return;
    }
    expect(own.top, moreOrLessEquals(math.max(math.min(top, own.top), under.value.top - own.height)), reason: reason);
    expect(own.bottom, greaterThan(top), reason: reason);
    for (final rect in shown.values) {
      expect(
        find.byType(_Row).hitTestable(at: Alignment.topCenter).evaluate().where((row) {
          final at = tester.getRect(find.byElementPredicate((e) => e == row));
          return at.top > rect.top - .01 && at.top < rect.bottom - .01;
        }),
        isEmpty,
      );
    }
  }

  for (final size in const [Size(1100, 700), Size(411, 900)]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('the heading of the rows in view stays at the top, ${size.width} wide, scale=$scale', (tester) async {
        await open(tester, size: size, scale: scale);
        expect(headings(tester).keys.first, 'A');
        final seen = <String>[];
        while (scroll.position.pixels < scroll.position.maxScrollExtent) {
          scroll.jumpTo(math.min(scroll.position.pixels + 23, scroll.position.maxScrollExtent));
          await tester.pump();
          await tester.pump();
          expectHeading(tester, 0);
          final top = headings(tester).entries.where((h) => h.value.top <= 0).firstOrNull;
          if (top != null && !seen.contains(top.key)) seen.add(top.key);
        }
        expect(seen.take(4), ['A', 'B', 'C47', 'C48']);
        while (scroll.position.pixels > 0) {
          scroll.jumpTo(math.max(scroll.position.pixels - 31, 0));
          await tester.pump();
          expectHeading(tester, 0);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the next heading pushes the one at the top off', (tester) async {
    await open(tester);
    final next = tester.getTopLeft(find.text('day B')).dy - 8;
    final height = headings(tester)['A']!.height;
    scroll.jumpTo(next - height);
    await tester.pump();
    expect(headings(tester)['A']!.top, 0);
    scroll.jumpTo(next - height + 10);
    await tester.pump();
    expect(headings(tester)['A']!.top, moreOrLessEquals(-10));
    expect(headings(tester)['B']!.top, moreOrLessEquals(height - 10));
  });

  testWidgets('no row paints under the heading at the top, which has no background', (tester) async {
    final key = GlobalKey();
    await open(
      tester,
      around: (list) => RepaintBoundary(
        key: key,
        child: CustomScrollView(controller: scroll, slivers: [list]),
      ),
    );
    scroll.jumpTo(150);
    await tester.pump();
    final heading = headings(tester)['A']!;
    expect(rows(tester).values.any((row) => row.top < heading.bottom && row.bottom > heading.top), isTrue);
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final (image, pixels) = (await tester.runAsync(() async {
      final image = await boundary.toImage();
      return (image, (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!);
    }))!;
    addTearDown(image.dispose);
    int red(double y) => pixels.getUint32((y.floor() * image.width + 900) * 4);
    final ink = red(heading.bottom + 1);
    for (var y = heading.top; y < heading.bottom; y++) {
      expect(red(y), isNot(ink), reason: 'at $y');
    }
  });

  testWidgets('a pointer over the heading at the top reaches it and no row', (tester) async {
    final pressed = <String>[];
    await open(tester, onHeading: pressed.add);
    scroll.jumpTo(150);
    await tester.pump();
    await tester.tapAt(headings(tester)['A']!.center);
    expect(pressed, ['A']);
  });

  /// The focused row clears the headings and lies inside the view.
  void expectClear(WidgetTester tester, {double top = 0}) {
    final focused = tester.binding.focusManager.primaryFocus!.context!;
    final row = tester.getRect(find.ancestor(of: find.byElementPredicate((e) => e == focused), matching: find.byType(_Row)).first);
    expect(row.top, greaterThanOrEqualTo(top - .01));
    expect(row.bottom, lessThanOrEqualTo(view(tester).bottom + .01));
    for (final heading in headings(tester).values) {
      expect(heading.overlaps(row.deflate(.01)), isFalse, reason: '$row under $heading');
    }
  }

  for (final (name, forward, back) in [
    (
      'Tab and Shift+Tab',
      (WidgetTester t) => t.sendKeyEvent(LogicalKeyboardKey.tab),
      (WidgetTester t) async {
        await t.sendKeyDownEvent(LogicalKeyboardKey.shift);
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.sendKeyUpEvent(LogicalKeyboardKey.shift);
      },
    ),
    ('the arrow keys', (WidgetTester t) => t.sendKeyEvent(LogicalKeyboardKey.arrowDown), (WidgetTester t) => t.sendKeyEvent(LogicalKeyboardKey.arrowUp)),
  ]) {
    testWidgets('a row reached by $name is not under the heading', (tester) async {
      await open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      for (var i = 0; i < 55; i++) {
        await forward(tester);
        await tester.pumpAndSettle();
        expectClear(tester);
      }
      expect(scroll.position.pixels, greaterThan(1000));
      for (var i = 0; i < 54; i++) {
        await back(tester);
        await tester.pumpAndSettle();
        expectClear(tester);
      }
      expect(scroll.position.pixels, lessThan(100));
    });
  }

  testWidgets('ensureVisible stops below the heading, up and down', (tester) async {
    await open(tester);
    scroll.jumpTo(900);
    await tester.pump();
    final heading = headings(tester)['B']!;
    final above = rows(tester).entries.where((row) => row.value.top < 0).last.key;
    for (final (alignment, policy) in [(0.0, ScrollPositionAlignmentPolicy.explicit), (0.0, ScrollPositionAlignmentPolicy.keepVisibleAtStart)]) {
      scroll.jumpTo(900);
      await tester.pump();
      await Scrollable.ensureVisible(tester.element(find.text('row $above')), alignment: alignment, alignmentPolicy: policy);
      await tester.pump();
      expect(rows(tester)[above]!.top, moreOrLessEquals(heading.bottom), reason: '$policy');
    }
    final below = rows(tester).entries.where((row) => row.value.bottom > 700).first.key;
    await Scrollable.ensureVisible(tester.element(find.byKey(ValueKey(below))), alignment: 1);
    await tester.pump();
    expect(rows(tester)[below]!.bottom, moreOrLessEquals(700));
    scroll.jumpTo(900);
    await tester.pump();
    tester.renderObject(find.byKey(ValueKey(above))).showOnScreen();
    await tester.pump();
    expect(rows(tester)[above]!.top, moreOrLessEquals(heading.bottom));
  });

  for (final tall in ['A', 'B']) {
    testWidgets('a row of the group before is revealed below its own heading, higher or lower: $tall is high', (tester) async {
      double height(String group) => group == tall ? 120 : 36;
      await open(tester, group: (item) => item < 12 ? 'A' : 'B', headingHeight: height);
      scroll.jumpTo(780);
      await tester.pump();
      final start = tester.getRect(find.byKey(const ValueKey(12))).top - height('B') + scroll.position.pixels;
      for (final offset in [start + 20, start + 90, start + 150]) {
        for (final reveal in <Future<void> Function(Element row)>[
          (row) => Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart),
          (row) async => row.renderObject!.showOnScreen(),
        ]) {
          scroll.jumpTo(offset);
          await tester.pump();
          expect(headings(tester).keys, ['B']);
          // Its own heading is too far above to be laid out in the list.
          expect(find.descendant(of: find.byType(SliverList), matching: find.text('day A')), findsNothing);
          await reveal(tester.element(find.byKey(const ValueKey(11), skipOffstage: false)));
          await tester.pump();
          expect(headings(tester)['A'], const Rect.fromLTWH(0, 0, 1100, 0).topLeft & Size(1100, height('A')));
          expect(rows(tester)[11]!.top, moreOrLessEquals(height('A')), reason: 'from $offset');
        }
      }
    });
  }

  testWidgets('a group whose items are all removed loses its heading; a border moves with its items', (tester) async {
    final source = await open(tester);
    source.removeWhere((item) => item >= 4 && item < 9);
    await tester.pump();
    await tester.pump();
    expect(rows(tester)[0]!.top, headings(tester)['A']!.bottom);
    expect(headings(tester)['B']!.top, rows(tester)[3]!.bottom);
    expect(rows(tester)[9]!.top, headings(tester)['B']!.bottom);
    source.removeWhere((item) => item < 9);
    await tester.pump();
    await tester.pump();
    expect(headings(tester)['B']!.top, 0);
    expect(rows(tester)[9]!.top, headings(tester)['B']!.bottom);
  });

  testWidgets('a page that goes on with the last group adds rows under the same heading', (tester) async {
    final source = await open(tester);
    await tester.pumpAndSettle();
    final states = <int, State>{for (final element in find.byType(_Row).evaluate()) (element.widget as _Row).item: (element as StatefulElement).state};
    source.nextCalls = 0;
    scroll.jumpTo(700);
    await tester.pump();
    final before = rows(tester), pixels = scroll.position.pixels;
    await tester.pumpAndSettle();
    expect(source.items.length, greaterThanOrEqualTo(40));
    expect(scroll.position.pixels, pixels);
    for (final MapEntry(key: item, value: rect) in before.entries) {
      if (rows(tester)[item] case final now?) expect(now, rect);
    }
    expect(headings(tester).keys, ['B']);
    for (final element in find.byType(_Row).evaluate()) {
      final item = (element.widget as _Row).item;
      if (item > 10 && states[item] != null) expect((element as StatefulElement).state, same(states[item]));
    }
  });

  testWidgets('a refresh and a failed page keep rows, headings and position', (tester) async {
    final source = await open(tester);
    scroll.jumpTo(200);
    await tester.pump();
    final before = (headings(tester), rows(tester));
    final refresh = source.refresh();
    await tester.pump();
    expect((headings(tester).toString(), rows(tester).toString()), (before.$1.toString(), before.$2.toString()));
    await refresh;
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, 200);
    expect(headings(tester).keys, before.$1.keys);

    source.fails = true;
    while (source.lastError == null) {
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final count = source.items.length;
    expect(headings(tester), isNotEmpty);
    final retry = find
        .descendant(of: find.byWidgetPredicate((widget) => widget is FrostLoadingMoreIndicator), matching: find.byType(FrostButton))
        .hitTestable();
    expect(retry, findsOneWidget);
    source.fails = false;
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(source.items.length, greaterThan(count));
    expect(source.lastError, isNull);
  });

  testWidgets('a row keeps its State while its group grows', (tester) async {
    final source = await open(tester);
    final state = tester.state(find.byKey(const ValueKey(8)));
    await source.loadMore();
    source.removeWhere((item) => item == 12);
    await tester.pump();
    await tester.pump();
    expect(source.items, hasLength(39));
    expect(tester.state(find.byKey(const ValueKey(8))), same(state));
  });

  testWidgets('each heading is read once, before its rows', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    for (final offset in [0.0, 60.0, 440.0]) {
      scroll.jumpTo(offset);
      await tester.pump();
      final read = tester.semantics.simulatedAccessibilityTraversal(view: tester.view).map((node) => node.label).where((label) => label.isNotEmpty).toList();
      final days = read.where((label) => label.contains('day ')).toList();
      expect(days.toSet(), hasLength(days.length), reason: '$offset: $read');
      final b = read.indexWhere((label) => label.contains('day B')), first = read.indexWhere((label) => label.contains('row 7'));
      if (b >= 0 && first >= 0) expect(b, first - 1, reason: '$read');
    }
    semantics.dispose();
  });

  for (final direction in TextDirection.values) {
    testWidgets('in a content column, a group and below other slivers, ${direction.name}', (tester) async {
      await open(
        tester,
        direction: direction,
        around: (list) => CustomScrollView(
          controller: scroll,
          slivers: [
            const PinnedHeaderSliver(child: SizedBox(height: 40, child: Text('bar'))),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
            FrostSliverContentColumn(
              maxWidth: 600,
              sliver: SliverMainAxisGroup(
                slivers: [
                  const SliverToBoxAdapter(child: SizedBox(height: 30)),
                  list,
                ],
              ),
            ),
          ],
        ),
      );
      final heading = headings(tester)['A']!;
      expect(heading.left, rows(tester)[0]!.left);
      expect(heading.top, 190);
      scroll.jumpTo(140);
      await tester.pump();
      expect(headings(tester)['A']!.top, 50);
      for (final offset in [160.0, 300.0, 900.0]) {
        scroll.jumpTo(offset);
        await tester.pump();
        expectHeading(tester, 40);
        expect(headings(tester).values.first.top, 40);
        expect(headings(tester).values.first.left, heading.left);
      }
    });
  }

  testWidgets('below a refresh header it is pulled down with the page', (tester) async {
    await open(
      tester,
      around: (list) => FrostRefreshView(
        onRefresh: () async => true,
        builder: (context, physics, locators) => CustomScrollView(controller: scroll, physics: physics, slivers: [?locators.sliverHeader, list]),
      ),
    );
    expect(headings(tester)['A']!.top, 0);
    final drag = await tester.startGesture(const Offset(400, 300));
    await drag.moveBy(const Offset(0, 40));
    await drag.moveBy(const Offset(0, 80));
    await tester.pump();
    // A scroll view being dragged takes no pointer, so the headings are read
    // from their rectangles.
    final copies = tester.widgetList(find.text('day A')).length;
    final tops = {for (var i = 0; i < copies; i++) tester.getRect(find.byKey(const ValueKey('heading')).at(i)).bottom};
    expect(rows(tester)[0]!.top, greaterThan(60));
    expect(tops, contains(rows(tester)[0]!.top));
    await drag.up();
    await tester.pumpAndSettle();
    scroll.jumpTo(150);
    await tester.pump();
    expectHeading(tester, 0);
    expect(headings(tester)['A']!.top, 0);
  });

  testWidgets('under a page header over the page it stays below the header, and so do revealed rows', (tester) async {
    await open(
      tester,
      around: (list) => FrostPinnedChrome(
        chrome: const SizedBox(height: 64, child: Text('header')),
        body: CustomScrollView(controller: scroll, slivers: [const FrostChromeSpacer(), list]),
      ),
    );
    expect(headings(tester)['A']!.top, 64);
    for (final offset in [20.0, 150.0, 900.0]) {
      scroll.jumpTo(offset);
      await tester.pump();
      expectHeading(tester, 64);
      expect(headings(tester).values.first.top, 64);
    }
    Focus.of(tester.element(find.descendant(of: find.byType(_Row), matching: find.byType(Text)).hitTestable().last)).requestFocus();
    await tester.pumpAndSettle();
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expectClear(tester, top: 64);
    }
  });

  testWidgets('a row partly behind the heading comes out below it when the arrow reaches it from the next one', (tester) async {
    await open(
      tester,
      around: (list) => FrostPinnedChrome(
        chrome: const SizedBox(height: 64, child: Text('header')),
        body: CustomScrollView(controller: scroll, slivers: [const FrostChromeSpacer(), list]),
      ),
    );
    for (final offset in [600.0, 625.0, 650.0, 700.0, 760.0]) {
      scroll.jumpTo(offset);
      await tester.pumpAndSettle();
      final heading = headings(tester)['B']!;
      final hidden = rows(tester).entries.lastWhere((row) => row.value.top < heading.bottom).key;
      Focus.of(tester.element(find.text('row ${hidden + 1}'))).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(rows(tester)[hidden]!.top, greaterThanOrEqualTo(heading.bottom - .01), reason: '$offset');
    }
  });

  testWidgets('it follows a header row that slides away and comes back', (tester) async {
    final tabs = FrostTabController(length: 2, vsync: tester);
    addTearDown(tabs.dispose);
    await open(
      tester,
      size: const Size(412, 900),
      around: (list) => FrostPinnedChrome(
        chrome: FrostHeaderSections(
          header: const FrostPageHeader(title: Text('History')),
          tabs: FrostTabBar(
            controller: tabs,
            scrollable: true,
            tabs: const [
              FrostTab(label: 'Videos and episodes'),
              FrostTab(label: 'Live broadcasts'),
            ],
          ),
        ),
        body: CustomScrollView(controller: scroll, slivers: [const FrostChromeSpacer(), list]),
      ),
    );
    final bar = find.byType(FrostTabBar), resting = tester.getRect(bar).bottom;
    await tester.dragFrom(const Offset(200, 700), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getRect(bar).bottom, lessThan(resting));
    expect(headings(tester)['A']!.top, moreOrLessEquals(tester.getRect(bar).bottom, epsilon: .5));
    await tester.dragFrom(const Offset(200, 500), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(tester.getRect(bar).bottom, resting);
    expect(headings(tester)['A']!.top, moreOrLessEquals(resting, epsilon: .5));
  });
}
