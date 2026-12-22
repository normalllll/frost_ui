import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/desktop.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _sidebar = Size(1147, 717), _bottom = Size(395, 793);

/// A shell around a destination page with an editor above its root that ordinary
/// Back cannot leave, recording what the shell reports. With [inner] the editor
/// is in a Navigator inside the destination page, where the bottom bar stays
/// uncovered and the app clears the pages itself.
class _App extends StatefulWidget {
  const _App({required this.confirm, this.expanded = false, this.inner = false, this.tabs, super.key});
  final FutureOr<bool> Function(BuildContext context)? confirm;
  final bool expanded, inner;
  final FrostTabsController<String>? tabs;
  @override
  State<_App> createState() => _AppState();
}

class _AppState extends State<_App> {
  final navigator = GlobalKey<NavigatorState>();
  final chosen = <String>[];
  final draft = TextEditingController();
  int selected = 0;
  int asked = 0;
  bool editor = false;
  int depth = 0;
  List<String> labels = ['Home', 'Other'];

  void change(VoidCallback change) => setState(change);

  /// Opens the page with the draft.
  void openEditor() {
    setState(() => editor = true);
    _push(
      PopScope(
        canPop: false,
        child: Scaffold(
          body: Center(child: TextField(controller: draft)),
        ),
      ),
    );
  }

  void openExtra() => _push(const Scaffold(body: Text('Extra page')));

  void closeTop() => navigator.currentState!.pop();

  void _push(Widget page) => unawaited(navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => page)));

  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }

  FrostNavDestination _destination(String label) => FrostNavDestination(
    icon: testIcons.image,
    label: label,
    builder: (_, child) => KeyedSubtree(key: ValueKey('nav $label'), child: child),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.tabs]),
    builder: (context, _) => FrostShell(
      initiallyExpanded: widget.expanded,
      tabs: widget.tabs == null
          ? null
          : FrostShellTabs<String>(
              controller: widget.tabs!,
              label: (_, tab) => FrostTabLabel(title: tab),
              countLabel: (count) => '$count tabs',
              closeTooltip: 'Close tab',
              newTabTooltip: 'New tab',
            ),
      destinations: [for (final label in labels) _destination(label)],
      selectedIndex: selected,
      secondary: FrostShellSecondary(destinations: [_destination('Settings')], onSelected: (index) => chosen.add('secondary $index')),
      atDestinationRoot: !editor,
      routeDepth: depth,
      canGoBack: editor,
      onBack: () => navigator.currentState!.maybePop(),
      showsMobileNavigation: true,
      confirmLeave: widget.confirm == null
          ? null
          : () {
              asked++;
              return widget.confirm!(context);
            },
      onDestinationSelected: (index) {
        chosen.add('primary $index');
        if (widget.inner) navigator.currentState!.popUntil((route) => route.isFirst);
        setState(() {
          selected = index;
          editor = false;
        });
      },
      child: Navigator(
        key: widget.inner ? null : navigator,
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => FrostShellDestination(
            child: widget.inner
                ? Navigator(
                    key: navigator,
                    onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const Center(child: Text('Root page'))),
                  )
                : const Center(child: Text('Root page')),
          ),
        ),
      ),
    ),
  );
}

final _editor = find.byType(TextField);

Future<_AppState> _pump(
  WidgetTester tester, {
  required FutureOr<bool> Function(BuildContext context)? confirm,
  Size size = _sidebar,
  bool expanded = false,
  bool inner = false,
  FrostTabsController<String>? tabs,
  bool editor = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = GlobalKey<_AppState>();
  await tester.pumpWidget(
    frostTestApp(
      _App(key: app, confirm: confirm, expanded: expanded, inner: inner, tabs: tabs),
      platform: size == _bottom ? TargetPlatform.android : TargetPlatform.windows,
    ),
  );
  await tester.pumpAndSettle();
  if (editor) {
    app.currentState!.openEditor();
    await tester.pumpAndSettle();
    await tester.enterText(_editor, 'draft');
    await tester.pump();
  }
  return app.currentState!;
}

enum _Input { mouse, touch, enter, space, semantics }

/// Activates the navigation item [label] by [input].
Future<void> _choose(WidgetTester tester, String label, _Input input) async {
  final item = find.byKey(ValueKey('nav $label'));
  switch (input) {
    case _Input.mouse:
      await tester.tap(item, kind: PointerDeviceKind.mouse);
    case _Input.touch:
      await tester.tap(item);
    case _Input.enter || _Input.space:
      Focus.of(tester.element(find.descendant(of: item, matching: find.byType(FrostIcon)).first)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(input == _Input.enter ? LogicalKeyboardKey.enter : LogicalKeyboardKey.space);
    case _Input.semantics:
      final node = tester.getSemantics(find.bySemanticsLabel(label).first);
      tester.binding.performSemanticsAction(SemanticsActionEvent(type: SemanticsAction.tap, viewId: tester.view.viewId, nodeId: node.id));
  }
  await tester.pumpAndSettle();
}

void main() {
  for (final (place, size, expanded, label, report) in [
    ('the icon rail', _sidebar, false, 'Other', 'primary 1'),
    ('the expanded sidebar', _sidebar, true, 'Other', 'primary 1'),
    ('the expanded secondary group', _sidebar, true, 'Settings', 'secondary 0'),
    ('the bottom bar', _bottom, false, 'Other', 'primary 1'),
  ]) {
    for (final input in _Input.values) {
      testWidgets('$place asks before leaving pages, by ${input.name}', (tester) async {
        final semantics = tester.ensureSemantics();
        var agrees = false;
        final app = await _pump(tester, confirm: (_) async => agrees, size: size, expanded: expanded, inner: size == _bottom);
        final state = tester.state(_editor);
        await _choose(tester, label, input);
        expect(app.asked, 1);
        expect(app.chosen, isEmpty);
        expect(app.selected, 0);
        expect(tester.state(_editor), same(state));
        expect(app.draft.text, 'draft');

        agrees = true;
        await _choose(tester, label, input);
        expect(app.asked, 2);
        expect(app.chosen, [report]);
        expect(_editor, findsNothing);
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }
  }

  testWidgets('the More menu asks through a dialog that keeps the focus, and gives it back when declined', (tester) async {
    final app = await _pump(
      tester,
      confirm: (context) => showFrostConfirm(context: context, title: 'Discard?', message: 'The draft is lost.', confirmLabel: 'Discard', cancelLabel: 'Keep'),
    );
    Future<void> more() async {
      await tester.tap(find.bySemanticsLabel(RegExp(r'^L\.more')).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings').hitTestable());
      await tester.pumpAndSettle();
    }

    await more();
    expect(find.text('Discard?'), findsOneWidget);
    expect(app.chosen, isEmpty);
    expect(_editor, findsOneWidget);
    // Escape reaches the dialog, not the page behind it.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Discard?'), findsNothing);
    expect(app.chosen, isEmpty);
    expect(_editor, findsOneWidget);
    expect(FocusManager.instance.primaryFocus!.debugLabel, 'More navigation');

    await more();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(app.chosen, ['secondary 0']);
    expect(_editor, findsNothing);
    expect(app.asked, 2);
  });

  testWidgets('a declined choice leaves the keyboard focus on the destination', (tester) async {
    await _pump(tester, confirm: (_) async => false);
    await _choose(tester, 'Other', _Input.enter);
    expect(FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<KeyedSubtree>()?.key, isNotNull);
    final item = Focus.of(tester.element(find.descendant(of: find.byKey(const ValueKey('nav Other')), matching: find.byType(FrostIcon)).first));
    expect(item.hasFocus, isTrue);
  });

  testWidgets('further choices are ignored while an answer is pending, and accepted after it', (tester) async {
    var answer = Completer<bool>();
    final app = await _pump(tester, confirm: (_) => answer.future);
    await _choose(tester, 'Other', _Input.mouse);
    await _choose(tester, 'Other', _Input.mouse);
    await _choose(tester, 'Home', _Input.enter);
    expect(app.asked, 1);
    expect(app.chosen, isEmpty);
    expect(app.selected, 0);
    expect(_editor, findsOneWidget);
    answer.complete(false);
    await tester.pumpAndSettle();
    expect(app.chosen, isEmpty);
    answer = Completer<bool>();
    await _choose(tester, 'Other', _Input.mouse);
    answer.complete(true);
    await tester.pumpAndSettle();
    expect(app.asked, 2);
    expect(app.chosen, ['primary 1']);
    expect(_editor, findsNothing);
  });

  testWidgets('an immediate answer proceeds within the same press', (tester) async {
    final app = await _pump(tester, confirm: (_) => true);
    await tester.tap(find.byKey(const ValueKey('nav Other')));
    expect(app.chosen, ['primary 1']);
    await tester.pumpAndSettle();
    expect(_editor, findsNothing);
  });

  testWidgets('nothing is asked with no page to lose or without a provider', (tester) async {
    var app = await _pump(tester, confirm: (_) => false, editor: false);
    // The More sheet itself is not a page to lose.
    await tester.tap(find.bySemanticsLabel(RegExp(r'^L\.more')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').hitTestable());
    await tester.pumpAndSettle();
    expect(app.asked, 0);
    expect(app.chosen, ['secondary 0']);
    app.chosen.clear();
    await _choose(tester, 'Other', _Input.mouse);
    expect(app.asked, 0);
    expect(app.chosen, ['primary 1']);

    await tester.pumpWidget(const SizedBox());
    app = await _pump(tester, confirm: null);
    await _choose(tester, 'Other', _Input.mouse);
    expect(app.chosen, ['primary 1']);
    expect(_editor, findsNothing);
  });

  group('an agreement that arrives after a change', () {
    Future<_AppState> pending(WidgetTester tester, Completer<bool> answer, void Function(_AppState app) change) async {
      final app = await _pump(tester, confirm: (_) => answer.future);
      await _choose(tester, 'Other', _Input.mouse);
      change(app);
      await tester.pumpAndSettle();
      answer.complete(true);
      await tester.pumpAndSettle();
      return app;
    }

    testWidgets('does not remove a page opened meanwhile', (tester) async {
      final app = await pending(tester, Completer(), (app) => app.openExtra());
      expect(app.chosen, isEmpty);
      expect(find.text('Extra page'), findsOneWidget);
      app.closeTop();
      await tester.pumpAndSettle();
      expect(_editor, findsOneWidget);
    });

    testWidgets('does not leave a page opened meanwhile inside the destination page', (tester) async {
      final answer = Completer<bool>();
      final app = await _pump(tester, confirm: (_) => answer.future, inner: true);
      await _choose(tester, 'Other', _Input.mouse);
      app.change(() => app.depth = 2);
      await tester.pumpAndSettle();
      answer.complete(true);
      await tester.pumpAndSettle();
      expect(app.chosen, isEmpty);
      expect(_editor, findsOneWidget);
    });

    testWidgets('does not leave a destination selected meanwhile', (tester) async {
      final app = await pending(tester, Completer(), (app) => app.change(() => app.selected = 1));
      expect(app.chosen, isEmpty);
      expect(_editor, findsOneWidget);
    });

    testWidgets('does not open a different destination that took the place of the chosen one', (tester) async {
      final app = await pending(tester, Completer(), (app) => app.change(() => app.labels = ['Home', 'New', 'Other']));
      expect(app.chosen, isEmpty);
      expect(_editor, findsOneWidget);
    });

    testWidgets('still opens the destination when the page closed by itself', (tester) async {
      final app = await pending(tester, Completer(), (app) => app.closeTop());
      expect(app.chosen, ['primary 1']);
    });

    testWidgets('does nothing once the shell is gone', (tester) async {
      final answer = Completer<bool>();
      final app = await _pump(tester, confirm: (_) => answer.future);
      final chosen = app.chosen;
      await _choose(tester, 'Other', _Input.mouse);
      await tester.pumpWidget(const SizedBox());
      answer.complete(true);
      await tester.pumpAndSettle();
      expect(chosen, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a failed answer keeps the pages, is reported and does not block the next choice', (tester) async {
    var fails = true;
    final app = await _pump(tester, confirm: (_) async => fails ? throw StateError('guard failed') : true);
    final errors = <Object>[];
    await runZonedGuarded(() => _choose(tester, 'Other', _Input.mouse), (error, _) => errors.add(error));
    expect(errors, [isStateError]);
    expect(app.chosen, isEmpty);
    expect(_editor, findsOneWidget);
    fails = false;
    await _choose(tester, 'Other', _Input.mouse);
    expect(app.chosen, ['primary 1']);
  });

  testWidgets('a declined choice keeps the content tab in front', (tester) async {
    final tabs = FrostTabsController<String>.withBaseTab(baseTab: 'Base');
    addTearDown(tabs.dispose);
    var agrees = false;
    final app = await _pump(tester, confirm: (_) async => agrees, tabs: tabs);
    tabs.open('Video');
    await tester.pumpAndSettle();
    await _choose(tester, 'Other', _Input.mouse);
    expect(app.asked, 1);
    expect(tabs.isBaseTabActive, isFalse);
    expect(app.chosen, isEmpty);
    // Returning to the current destination removes nothing, so it asks nothing.
    await _choose(tester, 'Home', _Input.mouse);
    expect(app.asked, 1);
    expect(tabs.isBaseTabActive, isTrue);
    expect(_editor, findsOneWidget);
    tabs.activate(1);
    await tester.pumpAndSettle();
    agrees = true;
    await _choose(tester, 'Other', _Input.mouse);
    expect(tabs.isBaseTabActive, isTrue);
    expect(app.chosen, ['primary 1']);
    expect(_editor, findsNothing);
  });
}
