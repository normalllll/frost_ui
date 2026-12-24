import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/desktop.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// An app that pushes a secondary destination above its destination page, as
/// one whose lists cover the page in front does.
class _App extends StatefulWidget {
  const _App({required this.expanded, this.tabs, super.key});
  final bool expanded;
  final FrostTabsController<String>? tabs;
  @override
  State<_App> createState() => _AppState();
}

class _AppState extends State<_App> {
  final navigator = GlobalKey<NavigatorState>();
  final calls = <String>[];
  int? list;
  bool detail = false;
  int asked = 0, signals = 0;
  bool leaves = true;

  void _push(Widget page) => navigator.currentState!.push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => Material(child: page)));

  void openDetail() {
    setState(() => detail = true);
    _push(const Text('Detail page'));
  }

  @override
  Widget build(BuildContext context) => FrostShell(
    destinations: [
      FrostNavDestination(icon: testIcons.image, label: 'Home'),
      FrostNavDestination(icon: testIcons.search, label: 'Library'),
    ],
    selectedIndex: 0,
    atDestinationRoot: !detail,
    confirmLeave: () {
      asked++;
      return leaves;
    },
    onDestinationSelected: (index) => setState(() {
      calls.add('primary $index');
      list = null;
      detail = false;
    }),
    secondary: FrostShellSecondary(
      destinations: [
        FrostNavDestination(icon: testIcons.folder, label: 'History'),
        FrostNavDestination(icon: testIcons.clock, label: 'Later'),
      ],
      selectedIndex: list,
      onSelected: (index) {
        setState(() {
          calls.add('secondary $index');
          list = index;
          detail = false;
        });
        _push(_ListPage('list $index', key: ValueKey(index)));
      },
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
    canGoBack: list != null || detail,
    onBack: () {},
    showsMobileNavigation: true,
    initiallyExpanded: widget.expanded,
    child: Builder(
      builder: (context) => _Signals(
        onSignal: () => signals++,
        child: Navigator(
          key: navigator,
          onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, _, _) => const FrostShellDestination(child: Text('Home page'))),
        ),
      ),
    ),
  );
}

/// Counts the shell's primary reselection signals.
class _Signals extends StatefulWidget {
  const _Signals({required this.onSignal, required this.child});
  final VoidCallback onSignal;
  final Widget child;
  @override
  State<_Signals> createState() => _SignalsState();
}

class _SignalsState extends State<_Signals> {
  bool _listening = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_listening) return;
    _listening = true;
    FrostShellNavigationScope.maybeOf(context)!.primaryReselection.addListener(widget.onSignal);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ListPage extends StatefulWidget {
  const _ListPage(this.name, {super.key});
  final String name;
  @override
  State<_ListPage> createState() => _ListPageState();
}

class _ListPageState extends State<_ListPage> {
  final filter = TextEditingController();
  final scroll = ScrollController();
  @override
  void dispose() {
    filter.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(widget.name),
      TextField(controller: filter),
      Expanded(
        child: ListView(
          controller: scroll,
          primary: false,
          children: [for (var i = 0; i < 100; i++) SizedBox(height: 50, child: Text('row $i'))],
        ),
      ),
    ],
  );
}

Finder _item(String label) => find.byWidgetPredicate((widget) => widget is FrostNavItem && widget.label == label);

Future<_AppState> _pump(WidgetTester tester, {required bool expanded, FrostTabsController<String>? tabs}) async {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey<_AppState>();
  await tester.pumpWidget(frostTestApp(_App(key: key, expanded: expanded, tabs: tabs)));
  await tester.pumpAndSettle();
  return key.currentState!;
}

/// Chooses a secondary destination in its row, or through More on the rail.
Future<void> _choose(WidgetTester tester, String label, {required bool expanded}) async {
  if (expanded) {
    await tester.tap(_item(label));
  } else {
    await tester.tap(_item('L.more'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
  }
  await tester.pumpAndSettle();
}

/// Scrolls and types on the list page in front, and returns its State.
Future<_ListPageState> _use(WidgetTester tester) async {
  final page = tester.state<_ListPageState>(find.byType(_ListPage));
  await tester.enterText(find.byType(TextField), 'draft');
  page.scroll.jumpTo(1200);
  await tester.pumpAndSettle();
  return page;
}

void _expectKept(WidgetTester tester, _ListPageState page) {
  expect(tester.state<_ListPageState>(find.byType(_ListPage)), same(page));
  expect(page.scroll.offset, 1200);
  expect(page.filter.text, 'draft');
}

void main() {
  for (final expanded in [true, false]) {
    final form = expanded ? 'its row' : 'More';

    testWidgets('choosing the current secondary destination again in $form keeps its page as it is', (tester) async {
      final app = await _pump(tester, expanded: expanded);
      await _choose(tester, 'History', expanded: expanded);
      final page = await _use(tester);
      final asked = app.asked;
      // An app that would refuse to leave is not asked: nothing is left.
      app.leaves = false;
      for (var i = 0; i < 2; i++) {
        await _choose(tester, 'History', expanded: expanded);
        _expectKept(tester, page);
      }
      expect(app.calls, ['secondary 0']);
      expect(app.asked, asked);
      expect(app.signals, 0, reason: 'primary pages must not take it for theirs');
      expect(tester.takeException(), isNull);
    });

    testWidgets('from a page above it, $form still leaves for the root', (tester) async {
      final app = await _pump(tester, expanded: expanded);
      await _choose(tester, 'History', expanded: expanded);
      app.openDetail();
      await tester.pumpAndSettle();
      final asked = app.asked;
      app.leaves = false;
      await _choose(tester, 'History', expanded: expanded);
      expect(app.asked, asked + 1);
      expect(find.text('Detail page'), findsOneWidget);
      app.leaves = true;
      await _choose(tester, 'History', expanded: expanded);
      expect(find.text('Detail page'), findsNothing);
      expect(find.text('list 0'), findsOneWidget);
      expect(app.calls, ['secondary 0', 'secondary 0']);
    });

    testWidgets('another destination in $form still replaces the page', (tester) async {
      final app = await _pump(tester, expanded: expanded);
      await _choose(tester, 'History', expanded: expanded);
      await _choose(tester, 'Later', expanded: expanded);
      expect(find.text('list 0', skipOffstage: false), findsNothing);
      expect(find.text('list 1'), findsOneWidget);
      // The primary destination under the list is a way out of it, not a reselection.
      await tester.tap(_item('Home'));
      await tester.pumpAndSettle();
      expect(find.byType(_ListPage, skipOffstage: false), findsNothing);
      expect(app.calls, ['secondary 0', 'secondary 1', 'primary 0']);
      expect(app.signals, 0);
      // On its root, it is.
      await tester.tap(_item('Home'));
      await tester.pumpAndSettle();
      expect(app.calls, hasLength(3));
      expect(app.signals, 1);
    });
  }

  testWidgets('Enter on the focused current row keeps the page', (tester) async {
    final app = await _pump(tester, expanded: true);
    await _choose(tester, 'History', expanded: true);
    final page = await _use(tester);
    Focus.of(tester.element(find.descendant(of: _item('History'), matching: find.text('History')))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    _expectKept(tester, page);
    expect(app.calls, ['secondary 0']);
  });

  testWidgets('behind a content tab the first choice brings the page back, the second keeps it', (tester) async {
    final tabs = FrostTabsController<String>.withBaseTab(baseTab: 'Base');
    addTearDown(tabs.dispose);
    final app = await _pump(tester, expanded: true, tabs: tabs);
    await _choose(tester, 'History', expanded: true);
    final page = await _use(tester);
    tabs.open('Video');
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await _choose(tester, 'History', expanded: true);
      expect(tabs.isBaseTabActive, isTrue);
      _expectKept(tester, page);
    }
    expect(app.calls, ['secondary 0']);
  });
}
