import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// The ring's outer edge outside a surface: a gap of 2 and a line of 1.5.
const _ring = 3.5;

void _disposeNode(FocusNode node) => node.dispose();

void main() {
  late ScrollController scroll;
  setUp(() => scroll = ScrollController());
  tearDown(() => scroll.dispose());

  Future<void> open(WidgetTester tester, Widget body, {double height = 600}) async {
    tester.view
      ..devicePixelRatio = 1.5
      ..physicalSize = Size(800 * 1.5, height * 1.5);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(frostTestApp(Material(child: body)));
    await tester.pumpAndSettle();
  }

  Widget card(String name, {double height = 130, double? width, FocusNode? node}) => FrostClickSurface(
    key: ValueKey(name),
    focusNode: node,
    onPressed: () {},
    child: SizedBox(height: height, width: width, child: Text(name)),
  );
  Widget grid({int count = 40, ScrollController? controller, bool spacer = false}) => CustomScrollView(
    controller: controller ?? scroll,
    slivers: [
      if (spacer) const FrostChromeSpacer(),
      SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisExtent: 130, mainAxisSpacing: 16, crossAxisSpacing: 16),
        itemCount: count,
        itemBuilder: (_, index) => card('$index'),
      ),
    ],
  );
  Rect focused() => FocusManager.instance.primaryFocus!.rect;
  Future<void> tab(WidgetTester tester, {bool back = false}) async {
    if (back) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    if (back) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    // One frame: the focus never shows without its room first.
    await tester.pump();
  }

  testWidgets('Tab and Shift+Tab keep the whole ring in the viewport, and only scroll for it', (tester) async {
    await open(tester, grid());
    for (var i = 0; i < 40; i++) {
      final from = scroll.offset;
      await tab(tester);
      final rect = focused();
      // At the end of the list there is no more room to scroll for.
      if (scroll.offset < scroll.position.maxScrollExtent) expect(rect.bottom + _ring, lessThanOrEqualTo(600.01), reason: '$i');
      if (rect.shift(Offset(0, scroll.offset - from)).bottom + _ring <= 600) expect(scroll.offset, from, reason: '$i was in view');
      expect(scroll.offset, inInclusiveRange(0, scroll.position.maxScrollExtent));
    }
    for (var i = 38; i >= 0; i--) {
      final from = scroll.offset;
      await tab(tester, back: true);
      final rect = focused(), before = rect.shift(Offset(0, scroll.offset - from));
      if (scroll.offset > 0) expect(rect.top - _ring, greaterThanOrEqualTo(-.01), reason: '$i');
      if (before.top >= _ring && before.bottom + _ring <= 600) expect(scroll.offset, from, reason: '$i was in view');
    }
    expect(scroll.offset, 0);
  });

  for (final sections in [false, true]) {
    testWidgets('going back up a card stands clear of the pinned header, with a sliding row=$sections', (tester) async {
      final header = FrostPageHeader(
        title: const FrostText('Home of a page with a long title'),
        actions: [FrostToolbarItem.action(icon: testIcons.filter, label: 'Filter', showsLabel: true, onPressed: () {})],
      );
      await open(
        tester,
        FrostDefaultTabController(
          length: 8,
          child: Padding(
            padding: const EdgeInsets.only(top: 40),
            child: FrostPinnedChrome(
              chrome: sections
                  ? FrostHeaderSections(
                      header: header,
                      tabs: FrostTabBar(scrollable: true, tabs: [for (var i = 0; i < 8; i++) FrostTab(label: 'Section number $i')]),
                    )
                  : header,
              body: grid(spacer: true),
            ),
          ),
        ),
      );
      double line() => tester.getRect(find.byType(sections ? FrostTabBar : FrostPageHeader)).bottom;
      Finder isCard() => find.ancestor(of: find.byWidget(FocusManager.instance.primaryFocus!.context!.widget), matching: find.byType(FrostClickSurface));
      bool onCard() => isCard().evaluate().isNotEmpty && focused().height == 130;
      for (var i = 0; i < 40; i++) {
        await tab(tester);
        await tester.pumpAndSettle();
      }
      expect(scroll.offset, greaterThan(600));
      var cleared = 0;
      for (var i = 0; i < 36; i++) {
        await tab(tester, back: true);
        await tester.pumpAndSettle();
        if (!onCard() || scroll.offset == 0) break;
        cleared++;
        expect(focused().top - _ring, greaterThanOrEqualTo(line() - .01), reason: '$i');
      }
      expect(cleared, greaterThan(20));
    });
  }

  for (final nested in [false, true]) {
    testWidgets('a page is entered at its pinned header wherever its list stands, nested=$nested', (tester) async {
      final before = FocusNode(), first = FocusNode(), last = FocusNode();
      addTearDown(before.dispose);
      addTearDown(first.dispose);
      addTearDown(last.dispose);
      final page = FrostPinnedChrome(
        extent: 56,
        chrome: Row(
          children: [
            for (final (node, name) in [(first, 'first'), (last, 'last')]) card(name, height: 40, width: 100, node: node),
          ],
        ),
        body: grid(spacer: true),
      );
      final outer = FocusNode();
      addTearDown(outer.dispose);
      await open(
        tester,
        Row(
          children: [
            // A rail, down to the foot of the window.
            Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [FocusTraversalGroup(child: card('rail', height: 40, width: 60, node: before))],
            ),
            Expanded(
              child: nested
                  ? FrostPinnedChrome(
                      extent: 48,
                      chrome: card('outer', height: 40, node: outer),
                      body: Padding(padding: const EdgeInsets.only(top: 48), child: page),
                    )
                  : page,
            ),
          ],
        ),
      );
      for (final share in [0.0, .5, 1.0]) {
        scroll.jumpTo(scroll.position.maxScrollExtent * share);
        await tester.pumpAndSettle();
        final offset = scroll.offset;
        before.requestFocus();
        await tester.pump();
        for (final node in [if (nested) outer, first, last]) {
          await tab(tester);
          expect(node.hasPrimaryFocus, isTrue, reason: '$share');
        }
        for (final node in [first, if (nested) outer, before]) {
          await tab(tester, back: true);
          expect(node.hasPrimaryFocus, isTrue, reason: 'back at $share');
        }
        expect(scroll.offset, offset);
        last.requestFocus();
        await tester.pump();
        await tab(tester);
        expect(focused().height, 130, reason: 'a card at $share');
      }
    });
  }

  testWidgets('pages side by side are walked one after the other, on to what follows and back', (tester) async {
    final names = ['before', 'a', 'a0', 'a1', 'a2', 'a3', 'b', 'b0', 'b1', 'b2', 'b3', 'after'];
    final nodes = {for (final name in names) name: FocusNode()};
    addTearDown(() => nodes.values.forEach(_disposeNode));
    Widget page(String name) => Expanded(
      child: FrostPinnedChrome(
        extent: 48,
        chrome: card(name, height: 40, node: nodes[name]),
        body: ListView(
          primary: false,
          padding: const EdgeInsets.only(top: 48),
          children: [for (var i = 0; i < 4; i++) card('$name$i', height: 60, node: nodes['$name$i'])],
        ),
      ),
    );
    await open(
      tester,
      Column(
        children: [
          card('before', height: 40, node: nodes['before']),
          Expanded(child: Row(children: [page('a'), page('b')])),
          card('after', height: 40, node: nodes['after']),
        ],
      ),
    );
    nodes['before']!.requestFocus();
    await tester.pump();
    for (final name in names.skip(1)) {
      await tab(tester);
      expect(nodes[name]!.hasPrimaryFocus, isTrue, reason: name);
    }
    for (final name in names.reversed.skip(1)) {
      await tab(tester, back: true);
      expect(nodes[name]!.hasPrimaryFocus, isTrue, reason: 'back to $name');
    }
  });

  testWidgets('a card in a shelf gets its room in both scroll views', (tester) async {
    await open(
      tester,
      ListView(
        controller: scroll,
        children: [
          for (var row = 0; row < 8; row++)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: SizedBox(
                height: 200,
                child: ListView(scrollDirection: Axis.horizontal, children: [for (var i = 0; i < 6; i++) card('$row/$i', width: 250)]),
              ),
            ),
        ],
      ),
    );
    for (var i = 0; i < 24; i++) {
      await tab(tester);
      final rect = focused();
      expect(rect.bottom + _ring, lessThanOrEqualTo(600.01), reason: '$i');
      if (i % 6 < 5) expect(rect.right + _ring, lessThanOrEqualTo(800.01), reason: '$i');
    }
  });

  testWidgets('the arrow keys of a section list do not move the page around it', (tester) async {
    await open(
      tester,
      ListView(
        controller: scroll,
        children: [
          const SizedBox(height: 480),
          SizedBox(
            height: 400,
            child: FrostSectionList(
              groups: [
                FrostSectionListGroup(labels: [for (var i = 0; i < 9; i++) 'Name $i']),
              ],
              selectedIndex: 0,
              onSelected: (_) {},
            ),
          ),
          const SizedBox(height: 800),
        ],
      ),
    );
    await tab(tester);
    final from = scroll.offset;
    for (var i = 0; i < 8; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    expect(scroll.offset, from);
  });

  testWidgets('the arrow keys of a tab bar slide its strip once and leave the page alone', (tester) async {
    await open(
      tester,
      FrostDefaultTabController(
        length: 20,
        child: ListView(
          controller: scroll,
          children: [
            // The bar lies partly past the end of the view.
            const SizedBox(height: 580),
            FrostTabBar(scrollable: true, tabs: [for (var i = 0; i < 20; i++) FrostTab(label: 'Section number $i')]),
            const SizedBox(height: 800),
          ],
        ),
      ),
    );
    final strip = tester.state<ScrollableState>(find.descendant(of: find.byType(FrostTabBar), matching: find.byType(Scrollable))).position;
    Focus.of(tester.element(find.text('Section number 0'))).requestFocus();
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      final from = strip.pixels;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(strip.pixels, from, reason: '$i: the strip starts from where it was');
      var last = from;
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(strip.pixels, greaterThanOrEqualTo(last - .01), reason: '$i: it moves one way');
        last = strip.pixels;
      }
      expect(scroll.offset, 0);
    }
    expect(strip.pixels, greaterThan(0));
  });

  for (final modifier in [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.altLeft, LogicalKeyboardKey.metaLeft]) {
    testWidgets('a focus the App moves on ${modifier.keyLabel}+Tab does not scroll', (tester) async {
      final low = FocusNode();
      addTearDown(low.dispose);
      await open(
        tester,
        CallbackShortcuts(
          bindings: {
            for (final (control, alt, meta) in [(true, false, false), (false, true, false), (false, false, true)])
              SingleActivator(LogicalKeyboardKey.tab, control: control, alt: alt, meta: meta): low.requestFocus,
          },
          child: ListView(
            controller: scroll,
            children: [
              card('first', height: 300),
              card('low', height: 320, node: low),
              card('last', height: 300),
            ],
          ),
        ),
      );
      Focus.of(tester.element(find.text('first'))).requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(modifier);
      await tester.pump();
      expect(low.hasPrimaryFocus, isTrue);
      expect(scroll.offset, 0);
    });
  }

  testWidgets('pages keep their place', (tester) async {
    final pages = PageController();
    addTearDown(pages.dispose);
    await open(
      tester,
      PageView(
        controller: pages,
        children: [for (var i = 0; i < 2; i++) Center(child: card('$i', width: 800))],
      ),
    );
    await tab(tester);
    expect(pages.offset, 0);
  });

  testWidgets('a reversed list and one with a pinned bar', (tester) async {
    await open(
      tester,
      ListView(
        controller: scroll,
        reverse: true,
        children: [for (var i = 0; i < 20; i++) Padding(padding: const EdgeInsets.only(bottom: 16), child: card('$i'))],
      ),
    );
    for (final back in [true, false]) {
      for (var i = 0; i < 12; i++) {
        await tab(tester, back: back);
        final rect = focused();
        if (scroll.offset > 0 && scroll.offset < scroll.position.maxScrollExtent) {
          expect(rect.top, greaterThanOrEqualTo(_ring - .01), reason: '$i $back');
          expect(rect.bottom, lessThanOrEqualTo(600 - _ring + .01), reason: '$i $back');
        }
      }
    }
    await open(
      tester,
      CustomScrollView(
        slivers: [
          SliverPersistentHeader(pinned: true, delegate: _Bar()),
          SliverList.builder(itemCount: 20, itemBuilder: (_, i) => card('$i')),
        ],
      ),
    );
    for (final back in [false, true]) {
      for (var i = 0; i < 15; i++) {
        await tab(tester, back: back);
        final rect = focused();
        if (rect.height == 130 && back) expect(rect.top, greaterThanOrEqualTo(60 - .01), reason: '$i');
      }
    }
  });

  testWidgets('a press, a focus set by the App and a target taller than the view do not scroll', (tester) async {
    final last = FocusNode(), tall = FocusNode();
    addTearDown(last.dispose);
    addTearDown(tall.dispose);
    await open(
      tester,
      ListView(
        controller: scroll,
        children: [
          card('first', height: 300),
          card('last', height: 300, node: last),
          card('tall', height: 900, node: tall),
        ],
      ),
    );
    last.requestFocus();
    await tester.pump();
    expect(scroll.offset, 0);
    await tester.tap(find.byKey(const ValueKey('last')));
    await tester.pump();
    expect(scroll.offset, 0);
    await tab(tester);
    expect(tall.hasPrimaryFocus, isTrue);
    expect(focused().top, lessThanOrEqualTo(0));
  });
}

class _Bar extends SliverPersistentHeaderDelegate {
  @override
  double get minExtent => 60;
  @override
  double get maxExtent => 60;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => SizedBox.expand(
    child: FrostButton.plain(label: 'Bar', onPressed: () {}),
  );
  @override
  bool shouldRebuild(_Bar oldDelegate) => false;
}
