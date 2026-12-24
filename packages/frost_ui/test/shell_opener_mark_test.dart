import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/desktop.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/navigation/_navigation_tile.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _words = 'Opened from here';
const _icon = FrostIconData.glyph(IconData(0xe001));

/// The shell of a page two destinations could have opened, with every value the
/// mark depends on open to change.
class _Shell extends StatefulWidget {
  const _Shell({
    this.expanded = false,
    this.root = false,
    this.secondary,
    this.opener = _words,
    this.badge = 0,
    this.tabs,
    this.onPrimary,
    this.onSecondary,
    super.key,
  });
  final bool expanded, root;
  final int? secondary;
  final String? opener;
  final int badge;
  final FrostTabsController<String>? tabs;
  final ValueChanged<int>? onPrimary, onSecondary;
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  late bool root = widget.root;
  int? primary = 0;
  late int? secondary = widget.secondary;
  late String? opener = widget.opener;
  void change(VoidCallback change) => setState(change);

  @override
  Widget build(BuildContext context) => FrostShell(
    destinations: [
      FrostNavDestination(icon: _icon, label: 'Home', badge: widget.badge),
      const FrostNavDestination(icon: _icon, label: 'Library'),
    ],
    selectedIndex: primary,
    atDestinationRoot: root,
    openerLabel: opener,
    onDestinationSelected: widget.onPrimary ?? (_) {},
    secondary: FrostShellSecondary(
      destinations: const [
        FrostNavDestination(icon: _icon, label: 'Files'),
        FrostNavDestination(icon: _icon, label: 'Settings'),
      ],
      selectedIndex: secondary,
      onSelected: widget.onSecondary ?? (_) {},
    ),
    tabs: switch (widget.tabs) {
      final tabs? => FrostShellTabs<String>(
        controller: tabs,
        label: (_, tab) => FrostTabLabel(title: tab),
        countLabel: (count) => '$count tabs',
        closeTooltip: 'Close tab',
        newTabTooltip: 'New tab',
      ),
      null => null,
    },
    canGoBack: !root,
    onBack: () {},
    showsMobileNavigation: true,
    initiallyExpanded: widget.expanded,
    child: const FrostShellDestination(child: SizedBox.expand()),
  );
}

Future<_ShellState> _pump(
  WidgetTester tester,
  _Shell Function(Key key) shell, {
  Size size = const Size(1200, 800),
  bool rtl = false,
  bool reduceMotion = false,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final key = GlobalKey<_ShellState>();
  await tester.pumpWidget(
    frostTestApp(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion, textScaler: TextScaler.linear(textScale)),
          child: Directionality(textDirection: rtl ? TextDirection.rtl : TextDirection.ltr, child: shell(key)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return key.currentState!;
}

Finder _item(String label) => find.byWidgetPredicate((widget) => widget is FrostNavItem && widget.label == label);

/// The bar itself, wherever it is on screen.
Finder _mark([Finder? of]) {
  final marks = find.byWidgetPredicate((widget) => widget is SizedBox && widget.width == 3 && widget.height == 16);
  return of == null ? marks : find.descendant(of: of, matching: marks);
}

/// The painted square or row of an item, which its fill and hover layer cover.
Rect _tile(WidgetTester tester, String label) => tester.getRect(find.descendant(of: _item(label), matching: find.byType(FrostClickSurface)));

/// Every item announced as selected, by the first word of its label.
List<String> _selected(WidgetTester tester) => [
  for (final label in ['Home', 'Library', 'Files', 'Settings', 'L.more'])
    for (final element in find.bySemanticsLabel(RegExp('^$label')).evaluate())
      if (tester.getSemantics(find.byElementPredicate((e) => e == element)).flagsCollection.isSelected == Tristate.isTrue) label,
];

void main() {
  for (final expanded in [false, true]) {
    final form = expanded ? 'expanded' : 'on the rail';

    testWidgets('$form: a page marks its primary opener without selecting it', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await _pump(tester, (key) => _Shell(key: key, expanded: expanded));
      expect(_mark(), findsOneWidget);
      expect(_mark(_item('Home')), findsOneWidget);
      expect(find.bySemanticsLabel('Home, $_words'), findsOneWidget);
      expect(_selected(tester), isEmpty);
      final tokens = FrostThemeTokens.of(tester.element(_item('Home')));
      final fill = tester.widget<DecoratedBox>(find.descendant(of: _item('Home'), matching: find.byType(DecoratedBox)).first).decoration as BoxDecoration;
      expect(fill.color!.a, 0);
      expect(tester.widget<FrostIcon>(find.descendant(of: _item('Home'), matching: find.byType(FrostIcon))).color, tokens.textSecondary);

      // On the root the destination is current: selected, and no longer an opener.
      app.change(() => app.root = true);
      await tester.pumpAndSettle();
      expect(_mark(), findsNothing);
      expect(_selected(tester), ['Home']);
      expect(find.bySemanticsLabel(RegExp(_words)), findsNothing);
      semantics.dispose();
    });

    testWidgets('$form: a secondary opener is the only one marked', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, (key) => _Shell(key: key, expanded: expanded, secondary: 1));
      // The other form of the group stays mounted out of sight.
      expect(_mark(_item('Home')), findsNothing);
      expect(_mark(_item('Files')), findsNothing);
      expect(_mark(_item(expanded ? 'Settings' : 'L.more')), findsOneWidget);
      expect(find.bySemanticsLabel('${expanded ? 'Settings' : 'L.more'}, $_words'), findsOneWidget);
      expect(_selected(tester), isEmpty);
      semantics.dispose();
    });

    testWidgets('$form: without words or without an opener nothing is marked', (tester) async {
      final app = await _pump(tester, (key) => _Shell(key: key, expanded: expanded, opener: null));
      expect(_mark(), findsNothing);
      app.change(() {
        app.opener = _words;
        app.primary = null;
      });
      await tester.pumpAndSettle();
      expect(_mark(), findsNothing);
      // The page decides, not the index: the same index with and without words.
      app.change(() => app.primary = 1);
      await tester.pumpAndSettle();
      expect(_mark(_item('Library')), findsOneWidget);
      app.change(() => app.opener = null);
      await tester.pumpAndSettle();
      expect(_mark(), findsNothing);
    });

    for (final rtl in [false, true]) {
      testWidgets('$form, ${rtl ? 'right to left' : 'left to right'}: the mark sits on the start edge, clear of the icon and the count', (tester) async {
        for (final scale in [1.0, 2.0]) {
          await _pump(
            tester,
            (key) => _Shell(key: key, expanded: expanded, badge: 12),
            rtl: rtl,
            textScale: scale,
          );
          final tile = _tile(tester, 'Home'), mark = tester.getRect(_mark());
          expect(rtl ? mark.right : mark.left, closeTo(rtl ? tile.right : tile.left, .01));
          expect(mark.center.dy, closeTo(tile.center.dy, .01));
          final icon = tester.getRect(find.descendant(of: _item('Home'), matching: find.byType(FrostIcon)));
          expect(mark.inflate(4).overlaps(icon), isFalse);
          if (!expanded) expect(mark.inflate(2).overlaps(tester.getRect(find.descendant(of: _item('Home'), matching: find.byType(FrostCountBadge)))), isFalse);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  }

  testWidgets('the mark keeps to the edge of its tile while the sidebar expands', (tester) async {
    await _pump(tester, (key) => _Shell(key: key));
    await tester.tap(findFrostTooltip('L.expandNavigation'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getRect(_mark()).left, closeTo(_tile(tester, 'Home').left, .01));
    }
    await tester.pumpAndSettle();
    expect(_mark(), findsOneWidget);
  });

  testWidgets('opening and leaving a page fades the mark; reduced motion does not scale it', (tester) async {
    for (final reduced in [false, true]) {
      final app = await _pump(tester, (key) => _Shell(key: key, root: true), reduceMotion: reduced);
      app.change(() => app.root = false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(_mark(), findsOneWidget);
      final scaled = find.ancestor(
        of: _mark(),
        matching: find.descendant(of: find.byType(FrostPresence), matching: find.byType(ScaleTransition)),
      );
      expect(scaled, reduced ? findsNothing : findsOneWidget);
      // Turning back mid-way ends without a mark.
      app.change(() => app.root = true);
      await tester.pumpAndSettle();
      expect(_mark(), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a marked opener takes a click, a key and focus as before and reports its own index', (tester) async {
    final primary = <int>[], secondary = <int>[];
    final app = await _pump(tester, (key) => _Shell(key: key, expanded: true, onPrimary: primary.add, onSecondary: secondary.add));
    expect(tester.binding.focusManager.primaryFocus?.context?.findAncestorWidgetOfExactType<FrostNavItem>(), isNull);
    await tester.tapAt(tester.getCenter(_mark()));
    expect(primary, [0]);
    await tester.tap(_item('Library'));
    expect(primary, [0, 1]);
    Focus.of(tester.element(find.descendant(of: _item('Home'), matching: find.text('Home')))).requestFocus();
    await tester.pump();
    app.change(() => app.opener = null);
    await tester.pumpAndSettle();
    app.change(() => app.opener = _words);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(primary, [0, 1, 0]);
    app.change(() => app.secondary = 0);
    await tester.pumpAndSettle();
    await tester.tap(_item('Files'));
    expect(secondary, [0]);
  });

  testWidgets('the More menu names the opener and checks nothing', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, (key) => _Shell(key: key, secondary: 1));
    await tester.tap(_item('L.more'));
    await tester.pumpAndSettle();
    expect(find.text(_words), findsOneWidget);
    for (final label in ['Files', 'Settings']) {
      final node = tester.getSemantics(find.bySemanticsLabel(RegExp('^$label')).last);
      expect(node.flagsCollection.isChecked, isNot(CheckedState.isTrue), reason: label);
    }
    semantics.dispose();
  });

  testWidgets('the bottom bar carries no mark and keeps its selected item', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, (key) => _Shell(key: key), size: const Size(390, 800));
    expect(_mark(), findsNothing);
    expect(find.bySemanticsLabel(RegExp(_words)), findsNothing);
    expect(_selected(tester), ['Home']);
    semantics.dispose();
  });

  testWidgets('a content tab in front marks nothing until the base tab returns', (tester) async {
    final tabs = FrostTabsController<String>.withBaseTab(baseTab: 'Base')..open('Video');
    addTearDown(tabs.dispose);
    for (final secondary in [null, 1]) {
      tabs.activate(1);
      await _pump(tester, (key) => _Shell(key: key, expanded: true, secondary: secondary, tabs: tabs));
      expect(_mark(), findsNothing);
      tabs.activate(0);
      await tester.pumpAndSettle();
      expect(_mark(_item(secondary == null ? 'Home' : 'Settings')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a settings category list never carries the mark', (tester) async {
    await tester.pumpWidget(
      frostTestApp(
        Material(
          child: FrostNavigationTile(label: 'General', selected: false, onTap: () {}),
        ),
      ),
    );
    expect(_mark(), findsNothing);
  });
}
