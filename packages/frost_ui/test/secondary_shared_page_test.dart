import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/desktop.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// An app whose pages follow a declared stack above its destination page. The
/// secondary destinations show in one page, which it can declare as shared.
class _App extends StatefulWidget {
  const _App({required this.shared, this.tabs, super.key});
  final bool shared;
  final FrostTabsController<String>? tabs;
  @override
  State<_App> createState() => _AppState();
}

class _AppState extends State<_App> {
  final navigator = GlobalKey<NavigatorState>();
  final calls = <String>[];
  int primary = 0, asked = 0;
  int? list;

  /// A page of no destination between the destination page and the list.
  bool under = false;
  bool detail = false;
  FutureOr<bool> Function() confirm = () => true;

  /// Whether the list page was mounted when the last choice was reported.
  bool? hostMounted;

  void change(VoidCallback change) => setState(change);

  @override
  Widget build(BuildContext context) => frostTestApp(
    platform: TargetPlatform.windows,
    FrostShell(
      initiallyExpanded: true,
      destinations: [
        FrostNavDestination(icon: testIcons.image, label: 'Home'),
        FrostNavDestination(icon: testIcons.search, label: 'Library'),
      ],
      selectedIndex: primary,
      secondary: FrostShellSecondary(
        destinations: [
          FrostNavDestination(icon: testIcons.folder, label: 'History'),
          FrostNavDestination(icon: testIcons.clock, label: 'Later'),
        ],
        selectedIndex: list,
        onSelected: (index) {
          final host = find.byType(_Host, skipOffstage: false).evaluate();
          setState(() {
            hostMounted = host.isNotEmpty;
            calls.add('secondary $index');
            list = index;
            under = detail = false;
          });
        },
      ),
      atDestinationRoot: !detail && !under,
      confirmLeave: () {
        asked++;
        return confirm();
      },
      onDestinationSelected: (index) => setState(() {
        calls.add('primary $index');
        primary = index;
        list = null;
        under = detail = false;
      }),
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
      child: Navigator(
        key: navigator,
        pages: [
          const FrostDetailPage<void>(
            key: ValueKey('root'),
            child: FrostShellDestination(child: Center(child: Text('Root page'))),
          ),
          if (under)
            const FrostDetailPage<void>(
              key: ValueKey('under'),
              child: Center(child: Text('Under page')),
            ),
          if (list case final list?) FrostDetailPage<void>.secondaryDestination(key: const ValueKey('list'), shared: widget.shared, child: _Host(list)),
          if (detail)
            const FrostDetailPage<void>(
              key: ValueKey('detail'),
              child: Center(child: Text('Detail page')),
            ),
        ],
        onDidRemovePage: (_) {},
      ),
    ),
  );
}

class _Host extends StatefulWidget {
  const _Host(this.list);
  final int list;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final draft = TextEditingController();
  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    child: Column(
      children: [
        Text('list ${widget.list}'),
        TextField(controller: draft),
      ],
    ),
  );
}

Finder _item(String label) => find.byWidgetPredicate((widget) => widget is FrostNavItem && widget.label == label);
final _host = find.byType(_Host, skipOffstage: false);

Future<_AppState> _pump(WidgetTester tester, {bool shared = true, int? list = 0, Size size = const Size(1440, 900), FrostTabsController<String>? tabs}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey<_AppState>();
  await tester.pumpWidget(_App(key: key, shared: shared, tabs: tabs));
  key.currentState!.change(() => key.currentState!.list = list);
  await tester.pumpAndSettle();
  return key.currentState!;
}

/// Chooses [label] and runs frames until the motion of a page would be over.
/// The root page must stay offstage in each, and [text] be there from the first.
Future<void> _chooseSeamlessly(WidgetTester tester, String label, String text) async {
  await tester.tap(_item(label));
  for (var frame = 0; frame < 40; frame++) {
    await tester.pump(frame == 0 ? Duration.zero : const Duration(milliseconds: 16));
    expect(find.text('Root page'), findsNothing, reason: 'frame $frame');
    expect(find.text(text), findsOneWidget, reason: 'frame $frame');
  }
}

void main() {
  testWidgets('from one secondary destination to another the shared page stays in front with its State', (tester) async {
    final app = await _pump(tester);
    final host = tester.state<_HostState>(_host);
    await tester.enterText(find.byType(TextField), 'draft');
    app.confirm = () => false;
    await _chooseSeamlessly(tester, 'Later', 'list 1');
    expect(tester.state(_host), same(host));
    expect(host.draft.text, 'draft');
    expect(app.hostMounted, isTrue);
    expect(app.asked, 0, reason: 'nothing is left');
    await _chooseSeamlessly(tester, 'History', 'list 0');
    expect(tester.state(_host), same(host));
    // The current one again calls nothing.
    await _chooseSeamlessly(tester, 'History', 'list 0');
    expect(app.calls, ['secondary 1', 'secondary 0']);
  });

  testWidgets('a page and modals above the shared page go without motion and it stays', (tester) async {
    final app = await _pump(tester);
    final host = tester.state(_host);
    app.change(() => app.detail = true);
    await tester.pumpAndSettle();
    final detail = tester.element(find.text('Detail page'));
    for (final root in [false, true]) {
      unawaited(
        Navigator.of(detail, rootNavigator: root).push(
          PageRouteBuilder<void>(
            opaque: false,
            pageBuilder: (_, _, _) => IgnorePointer(child: Center(child: Text('Modal $root'))),
          ),
        ),
      );
    }
    await tester.pumpAndSettle();
    expect(find.text('Modal false'), findsOneWidget);
    expect(find.text('Modal true'), findsOneWidget);
    _choice(tester, 'Later');
    for (var frame = 0; frame < 40; frame++) {
      await tester.pump(frame == 0 ? Duration.zero : const Duration(milliseconds: 16));
      expect(find.text('Root page'), findsNothing, reason: 'frame $frame');
      expect(find.text('Detail page', skipOffstage: false), findsNothing, reason: 'frame $frame');
      expect(find.textContaining('Modal', skipOffstage: false), findsNothing, reason: 'frame $frame');
      expect(find.text('list 1'), findsOneWidget, reason: 'frame $frame');
    }
    expect(tester.state(_host), same(host));
    expect(app.asked, 1);
    expect(app.calls, ['secondary 1']);
  });

  testWidgets('from a page above it the current destination goes back to the shared page', (tester) async {
    final app = await _pump(tester);
    final host = tester.state(_host);
    app.change(() => app.detail = true);
    await tester.pumpAndSettle();
    await _chooseSeamlessly(tester, 'History', 'list 0');
    expect(find.text('Detail page', skipOffstage: false), findsNothing);
    expect(tester.state(_host), same(host));
    expect(app.calls, ['secondary 0']);
  });

  for (final later in [false, true]) {
    testWidgets('refusing to leave a page above the shared one keeps everything, later=$later', (tester) async {
      final app = await _pump(tester);
      final host = tester.state(_host);
      app.change(() => app.detail = true);
      await tester.pumpAndSettle();
      final answer = Completer<bool>();
      app.confirm = () => later ? answer.future : false;
      await tester.tap(_item('Later'));
      await tester.pump();
      if (later) answer.complete(false);
      await tester.pumpAndSettle();
      expect(app.asked, 1);
      expect(app.calls, isEmpty);
      expect(find.text('Detail page'), findsOneWidget);
      expect(tester.state(_host), same(host));
      app.confirm = () async => true;
      await tester.tap(_item('Later'));
      await tester.pumpAndSettle();
      expect(app.calls, ['secondary 1']);
      expect(find.text('list 1'), findsOneWidget);
      expect(tester.state(_host), same(host));
    });
  }

  testWidgets('to a primary destination the shared page goes, and from one it opens anew', (tester) async {
    final app = await _pump(tester);
    final host = tester.state(_host);
    app.confirm = () => false;
    await tester.tap(_item('Library'));
    await tester.pumpAndSettle();
    expect(app.asked, 1);
    expect(tester.state(_host), same(host));
    app.confirm = () => true;
    await tester.tap(_item('Library'));
    await tester.pumpAndSettle();
    expect(_host, findsNothing);
    expect(find.text('Root page'), findsOneWidget);
    await tester.tap(_item('Later'));
    await tester.pumpAndSettle();
    expect(find.text('list 1'), findsOneWidget);
    expect(tester.state(_host), isNot(same(host)));
    expect(app.calls, ['primary 1', 'secondary 1']);
    expect(app.hostMounted, isFalse);
  });

  testWidgets('from a content tab another secondary destination comes forward in the shared page', (tester) async {
    final tabs = FrostTabsController<String>.withBaseTab(baseTab: 'Base');
    addTearDown(tabs.dispose);
    final app = await _pump(tester, tabs: tabs);
    final host = tester.state(_host);
    for (final detail in [false, true]) {
      app.change(() => app.detail = detail);
      await tester.pumpAndSettle();
      tabs.open('Video $detail');
      await tester.pumpAndSettle();
      app.asked = 0;
      app.confirm = () => false;
      await tester.tap(_item(detail ? 'History' : 'Later'));
      await tester.pumpAndSettle();
      expect(app.asked, detail ? 1 : 0);
      if (detail) {
        expect(tabs.isBaseTabActive, isFalse, reason: 'a refusal keeps the tab in front');
        app.confirm = () => true;
        await _chooseSeamlessly(tester, 'History', 'list 0');
      }
      expect(tabs.isBaseTabActive, isTrue);
      expect(tester.state(_host), same(host));
    }
    expect(app.calls, ['secondary 1', 'secondary 0']);
    expect(find.text('Detail page', skipOffstage: false), findsNothing);
  });

  testWidgets('a shared page opened under the bottom bar stays once the window is wide', (tester) async {
    final app = await _pump(tester, size: const Size(400, 800));
    expect(find.byType(FrostNavItem).hitTestable(), findsNothing, reason: 'the page covers the bar');
    final host = tester.state(_host);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(tester.state(_host), same(host));
    await _chooseSeamlessly(tester, 'Later', 'list 1');
    expect(tester.state(_host), same(host));
    app.change(() => app.detail = true);
    await tester.pumpAndSettle();
    await _chooseSeamlessly(tester, 'History', 'list 0');
    expect(tester.state(_host), same(host));
  });

  testWidgets('a page that is not shared, or lies on another page, is removed first', (tester) async {
    for (final (shared, under) in [(false, false), (true, true)]) {
      final app = await _pump(tester, shared: shared, list: null);
      app.change(() => app.under = under);
      await tester.pumpAndSettle();
      app.change(() => app.list = 0);
      await tester.pumpAndSettle();
      final host = tester.state(_host);
      await tester.tap(_item('Later'));
      await tester.pumpAndSettle();
      expect(app.asked, 1);
      expect(find.text('Under page', skipOffstage: false), findsNothing);
      expect(tester.state(_host), isNot(same(host)), reason: 'shared=$shared under=$under');
      expect(app.calls, ['secondary 1']);
      await tester.pumpWidget(const SizedBox());
    }
  });
}

/// Chooses [label] while a modal of the root Navigator lies over the sidebar.
void _choice(WidgetTester tester, String label) => tester.widget<FrostNavItem>(_item(label)).onPressed!();
