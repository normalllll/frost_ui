import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/navigation/_labelled_navigation_tile.dart';
import 'package:frost_ui/src/overlays/tooltip.dart' show FrostTooltipVisibility;
import 'package:material_ui/material_ui.dart';

import 'support.dart';
import 'window_caption_test.dart' show FakeWindow;

const _icon = FrostIconData.glyph(IconData(0xe001));
const _opened = 'Opened from here';

const _chinese = (['首页', '动态', '消息', '资料库', '我的'], ['历史记录', '稍后再看', '收藏', '离线缓存']);
const _japanese = (['ホーム', 'ダイナミクス', 'メッセージ', 'ライブラリ', 'マイページ'], ['履歴', '後で見る', 'お気に入り', 'オフライン保存']);
const _english = (['Home', 'Feed', 'Messages', 'Library', 'Me'], ['History', 'Watch later', 'Favorites', 'Offline']);

class _Page extends StatefulWidget {
  const _Page();
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  Widget build(BuildContext context) => FrostClickSurface(onPressed: () {}, child: const SizedBox.expand());
}

void main() {
  Future<void> pump(
    WidgetTester tester, {
    (List<String>, List<String>) names = _chinese,
    Size size = const Size(1280, 800),
    double textScale = 1,
    int badge = 0,
    bool fixesLast = true,
    bool rail = true,
    bool dark = false,
    TextDirection direction = TextDirection.ltr,
    int? selected = 0,
    int? selectedSecondary,
    bool root = true,
    FrostShellAction? notice,
    ValueChanged<int>? onPrimary,
    ValueChanged<int>? onSecondary,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final window = FakeWindow();
    addTearDown(window.dispose);
    await tester.pumpWidget(
      frostTestApp(
        brightness: dark ? Brightness.dark : Brightness.light,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: Directionality(
              textDirection: direction,
              child: FrostWindowCaptionScope(
                window: window,
                child: FrostShell(
                  destinations: [for (final (index, name) in names.$1.indexed) FrostNavDestination(icon: _icon, label: name, badge: index == 2 ? badge : 0)],
                  secondary: FrostShellSecondary(
                    destinations: [for (final name in names.$2) FrostNavDestination(icon: _icon, label: name)],
                    selectedIndex: selectedSecondary,
                    onSelected: onSecondary ?? (_) {},
                  ),
                  labelledRail: rail ? FrostShellLabelledRail(fixesLast: fixesLast) : null,
                  selectedIndex: selected,
                  atDestinationRoot: root,
                  openerLabel: root ? null : _opened,
                  onDestinationSelected: onPrimary ?? (_) {},
                  canGoBack: false,
                  onBack: () {},
                  showsMobileNavigation: true,
                  noticeEntry: notice,
                  child: const FrostShellDestination(child: _Page()),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder tile(String label) => find.byWidgetPredicate((widget) => widget is FrostLabelledNavigationTile && widget.label == label, skipOffstage: false);
  Rect rect(WidgetTester tester, String label) => tester.getRect(tile(label));
  double railWidth(WidgetTester tester) => tester.getRect(find.byType(_Page)).left;

  testWidgets('every name is whole on one or two lines, or cut with a tooltip, across sizes, scales and languages', (tester) async {
    for (final names in [_chinese, _japanese, _english]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final size in const [Size(1000, 480), Size(1280, 720), Size(1920, 1080)]) {
          await pump(tester, names: names, size: size, textScale: scale, dark: size.width > 1000);
          expect(tester.takeException(), isNull);
          final width = railWidth(tester);
          expect(width, inInclusiveRange(76, 112));
          for (final name in [...names.$1, ...names.$2]) {
            expect(tile(name), findsOneWidget);
            final tooltip = tester.widget<FrostTooltipVisibility>(find.descendant(of: tile(name), matching: find.byType(FrostTooltipVisibility))).visible;
            final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: tile(name), matching: find.text(name), skipOffstage: false));
            expect(paragraph.didExceedMaxLines, tooltip, reason: '$name at $scale');
            expect(rect(tester, name).right, lessThanOrEqualTo(width));
          }
        }
      }
    }
  });

  testWidgets('the longest name sets the width, and a count never does', (tester) async {
    await pump(tester, names: (const ['A', 'B', 'C'], const ['D']));
    expect(railWidth(tester), 76);
    await pump(tester, names: (const ['A', 'Seven77', 'C'], const ['D']));
    final wide = railWidth(tester);
    expect(wide, greaterThan(76));
    for (final badge in [5, 12, 120]) {
      await pump(tester, names: (const ['A', 'Seven77', 'C'], const ['D']), badge: badge);
      expect(railWidth(tester), wide);
      final count = tester.getRect(find.descendant(of: tile('C'), matching: find.byType(FrostCountBadge)));
      final icon = tester.getRect(find.descendant(of: tile('C'), matching: find.byType(FrostIcon)));
      expect(count.right, lessThanOrEqualTo(wide));
      expect(count.top, greaterThanOrEqualTo(rect(tester, 'C').top));
      expect(count.left, greaterThan(icon.left));
    }
    await pump(tester, names: (const ['A', 'A name far too long for the rail', 'C'], const ['D']));
    expect(railWidth(tester), 112);
    expect(findFrostTooltip('A name far too long for the rail'), findsOneWidget);
  });

  testWidgets('the brand axis, the title row and the page follow the width', (tester) async {
    await pump(tester, names: _japanese, textScale: 1.3);
    final width = railWidth(tester);
    expect(tester.getCenter(find.byKey(const ValueKey('frost-shell-back'))).dx, width / 2);
    expect(tester.getCenter(find.descendant(of: tile('ホーム'), matching: find.byType(FrostIcon))).dx, width / 2);
    expect(find.bySemanticsLabel('L.more'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('L.(expand|collapse)Navigation')), findsNothing);
  });

  testWidgets('in a short window the last destination stays and the rest scrolls under a hairline', (tester) async {
    await pump(tester, size: const Size(1000, 480));
    final fixed = rect(tester, '我的');
    expect(fixed.bottom, 480 - FrostGap.related);
    final line = find.ancestor(of: find.byType(FrostDivider), matching: find.byType(Opacity)).last;
    expect(tester.widget<Opacity>(line).opacity, 1);
    await tester.drag(tile('消息'), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(rect(tester, '我的'), fixed);
    expect(rect(tester, '离线缓存').bottom, lessThanOrEqualTo(fixed.top));
    expect(tester.widget<Opacity>(line).opacity, 0);

    // Without the option it scrolls with the others, after the secondary group's divider.
    await pump(tester, size: const Size(1000, 480), fixesLast: false);
    await tester.pumpAndSettle();
    expect(rect(tester, '我的').top, lessThan(rect(tester, '历史记录').top));
  });

  testWidgets('Tab reaches every entry once in visual order and brings it into view, then goes to the page', (tester) async {
    await pump(tester, size: const Size(1000, 480));
    final order = <String>[];
    // The title row's window buttons come first.
    for (var step = 0; step < 12; step++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final entry = FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<FrostLabelledNavigationTile>();
      if (entry == null) continue;
      order.add(entry.label);
      final at = rect(tester, entry.label);
      expect(at.top, greaterThanOrEqualTo(40));
      expect(at.bottom, lessThanOrEqualTo(entry.label == '我的' ? 480 : rect(tester, '我的').top));
    }
    expect(order, ['首页', '动态', '消息', '资料库', '历史记录', '稍后再看', '收藏', '离线缓存', '我的']);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<_Page>(), isNotNull);
  });

  for (final rail in [true, false]) {
    testWidgets('in a short window every entry shows its whole focus ring, labelled=$rail', (tester) async {
      await pump(tester, size: const Size(1000, 360), rail: rail);
      final entries = find.byWidgetPredicate((widget) => rail ? widget is FrostLabelledNavigationTile : widget is FrostNavItem, skipOffstage: false);
      var seen = 0;
      for (final back in [false, true]) {
        for (var step = 0; step < 14; step++) {
          if (back) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          if (back) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          await tester.pumpAndSettle();
          final context = FocusManager.instance.primaryFocus!.context!;
          final view = Scrollable.maybeOf(context)?.context.findRenderObject();
          if (view is! RenderBox || find.ancestor(of: find.byWidget(context.widget), matching: entries).evaluate().isEmpty) continue;
          final clip = view.localToGlobal(Offset.zero) & view.size;
          final ring = FocusManager.instance.primaryFocus!.rect.inflate(3.5);
          expect(ring.top, greaterThanOrEqualTo(clip.top - .01), reason: 'step $step, back=$back');
          expect(ring.bottom, lessThanOrEqualTo(clip.bottom + .01), reason: 'step $step, back=$back');
          expect(ring.left, greaterThanOrEqualTo(clip.left));
          expect(ring.right, lessThanOrEqualTo(clip.right));
          seen++;
        }
      }
      expect(seen, greaterThan(8));
    });
  }

  testWidgets('each entry is announced once with its count and state, and chooses its destination', (tester) async {
    final semantics = tester.ensureSemantics();
    final chosen = <String>[];
    await pump(tester, badge: 120, onPrimary: (index) => chosen.add('primary $index'), onSecondary: (index) => chosen.add('secondary $index'));
    for (final name in [..._chinese.$1, ..._chinese.$2]) {
      final node = find.bySemanticsLabel(RegExp('^$name'));
      expect(node, findsOneWidget, reason: name);
      expect(tester.getSemantics(node).flagsCollection.isSelected, name == '首页' ? Tristate.isTrue : Tristate.isFalse);
    }
    expect(tester.getSemantics(find.bySemanticsLabel(RegExp('^消息'))).label, contains('120'));
    await tester.tap(tile('资料库'));
    await tester.tap(tile('稍后再看'));
    await tester.tap(tile('我的'));
    expect(chosen, ['primary 3', 'secondary 1', 'primary 4']);
    semantics.dispose();
  });

  for (final direction in TextDirection.values) {
    testWidgets('the opener is marked on a primary and on a secondary entry, never selected, in $direction', (tester) async {
      final semantics = tester.ensureSemantics();
      for (final (secondary, name) in [(null, '首页'), (2, '收藏')]) {
        await pump(tester, root: false, selectedSecondary: secondary, direction: direction);
        final mark = find.byWidgetPredicate((widget) => widget is SizedBox && widget.width == 3 && widget.height == 16);
        expect(mark, findsOneWidget);
        expect(find.descendant(of: tile(name), matching: mark), findsOneWidget);
        final at = tester.getRect(mark), entry = rect(tester, name);
        expect(direction == TextDirection.ltr ? at.left - entry.left : entry.right - at.right, 0);
        final node = tester.getSemantics(find.bySemanticsLabel('$name, $_opened'));
        expect(node.flagsCollection.isSelected, Tristate.isFalse);
      }
      expect(rect(tester, '首页').center.dx, direction == TextDirection.ltr ? lessThan(100) : greaterThan(1180));
      semantics.dispose();
    });
  }

  testWidgets('the notice keeps its place above the fixed destination', (tester) async {
    await pump(
      tester,
      notice: FrostShellAction(label: 'Update', icon: _icon, onPressed: () {}),
    );
    final notice = tester.getRect(find.byWidgetPredicate((widget) => widget is FrostNavItem && widget.label == 'Update'));
    expect(notice.bottom, lessThanOrEqualTo(rect(tester, '我的').top));
    expect(notice.center.dx, railWidth(tester) / 2);
  });

  testWidgets('switching to the bottom bar and back keeps the page', (tester) async {
    await pump(tester);
    final page = tester.state(find.byType(_Page));
    await pump(tester, size: const Size(420, 800));
    expect(find.byType(FrostLabelledNavigationTile), findsNothing);
    expect(tester.state(find.byType(_Page)), same(page));
    await pump(tester);
    expect(tester.state(find.byType(_Page)), same(page));
  });
}
