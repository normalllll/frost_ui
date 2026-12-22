import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/feedback/progress.dart' show frostProgressRingCompactDiameter;
import 'package:material_ui/material_ui.dart';

import 'support.dart';

// The test font is as wide as it is high, so a label of eight letters is close
// to the width cap and one of nine passes it beside a two-digit count and ring.
const _short = 'Files', _task = 'Transfer', _long = 'Every download of this and all other accounts';

/// A shell whose app wraps the task button in a widget of its own.
class _Shell extends StatefulWidget {
  const _Shell({this.label = _task, this.reserves = true, this.expanded = true, this.entry = true, super.key});
  final String label;
  final bool reserves, expanded, entry;
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int badge = 1;
  double? progress = .23;
  bool visible = true;
  late String label = widget.label;
  void change(VoidCallback change) => setState(change);

  @override
  Widget build(BuildContext context) => FrostShell(
    destinations: [
      for (final label in ['Home', 'Newest', 'Me', 'FANBOX', 'Settings']) FrostNavDestination(icon: testIcons.image, label: label),
    ],
    selectedIndex: 0,
    atDestinationRoot: true,
    onDestinationSelected: (_) {},
    canGoBack: false,
    onBack: () {},
    showsMobileNavigation: true,
    initiallyExpanded: widget.expanded,
    taskEntry: !widget.entry
        ? null
        : FrostShellTaskEntry(
            visible: visible,
            sidebarLabel: widget.reserves ? label : null,
            builder: (_, _) => Builder(
              builder: (_) => FrostShellTaskButton(icon: testIcons.image, label: label, badge: badge, progress: progress, onPressed: null),
            ),
            panel: FrostShellTaskPanel(title: label, builder: (_) => const SizedBox.square(dimension: 40)),
          ),
    child: const FrostShellDestination(child: SizedBox.expand()),
  );
}

Future<_ShellState> _pump(WidgetTester tester, _Shell Function(Key key) shell, {double scale = 1, bool settle = true}) async {
  tester.view.devicePixelRatio = 1.5;
  tester.view.physicalSize = const Size(1147, 717) * 1.5;
  addTearDown(tester.view.reset);
  final key = GlobalKey<_ShellState>();
  await tester.pumpWidget(
    frostTestApp(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: shell(key),
        ),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return key.currentState!;
}

double _page(WidgetTester tester) => tester.getRect(find.byType(FrostContentViewport)).left;

RenderParagraph _paragraph(WidgetTester tester, String label) => tester.renderObject(
  find.descendant(
    of: find.descendant(of: find.byWidgetPredicate((widget) => widget is FrostNavItem && widget.label == label), matching: find.text(label)),
    matching: find.byType(RichText),
  ),
);

/// Whether the whole label fits the room its row leaves beside the status.
bool _fits(WidgetTester tester, String label) {
  final paragraph = _paragraph(tester, label);
  return !paragraph.didExceedMaxLines && paragraph.size.width >= paragraph.getMaxIntrinsicWidth(double.infinity);
}

void main() {
  testWidgets('a task label fits beside its count and progress from the first frame, on the axis of the destinations', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await _pump(tester, (key) => _Shell(key: key), settle: false);
    final page = _page(tester);
    await tester.pumpAndSettle();
    expect(_page(tester), page);
    expect(_fits(tester, _task), isTrue);
    expect(find.byType(FrostProgressRing), findsOneWidget);
    expect(tester.getSize(find.byType(FrostProgressRing)).width, frostProgressRingCompactDiameter);
    expect(find.semantics.byLabel(RegExp('^Transfer, ')), findsOne);
    expect(tester.getTopLeft(find.text(_task)).dx, tester.getTopLeft(find.text('Home')).dx);

    for (final change in <VoidCallback>[
      () => app.badge = 38,
      () => app.progress = .99,
      () => app.progress = null,
      () => app.badge = 0,
      () => app.visible = false,
      () => app.visible = true,
      () {
        app.badge = 7;
        app.progress = 0;
      },
    ]) {
      app.change(change);
      await tester.pump(const Duration(milliseconds: 50));
      expect(_page(tester), page);
      await tester.pumpAndSettle();
      expect(_page(tester), page);
      if (app.visible) expect(_fits(tester, _task), isTrue);
    }
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('a short task label leaves the sidebar as wide as without one', (tester) async {
    await _pump(tester, (key) => _Shell(key: key, entry: false));
    final page = _page(tester);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, (key) => _Shell(key: key, label: _short));
    expect(_page(tester), page);
    expect(_fits(tester, _short), isTrue);
  });

  testWidgets('a long task label stops at the width cap and ends in an ellipsis beside its status', (tester) async {
    await _pump(tester, (key) => _Shell(key: key, label: _long));
    expect(_page(tester), 240);
    expect(tester.widget<Text>(find.text(_long)).overflow, TextOverflow.ellipsis);
    final row = tester.getRect(find.byWidgetPredicate((widget) => widget is FrostNavItem && widget.label == _long));
    expect(tester.getRect(find.byType(FrostProgressRing)).right, lessThanOrEqualTo(row.right));
    expect(tester.getRect(find.byType(FrostProgressRing)).left, greaterThan(tester.getRect(find.text(_long)).right));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the collapsed rail keeps its width whatever the task label', (tester) async {
    for (final label in [_short, _long]) {
      await _pump(tester, (key) => _Shell(key: key, label: label, expanded: false));
      expect(_page(tester), 60);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('without a sidebar label the task button leaves the width to the destinations', (tester) async {
    await _pump(tester, (key) => _Shell(key: key, entry: false));
    final page = _page(tester);
    for (final label in [_task, _long]) {
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, (key) => _Shell(key: key, label: label, reserves: false));
      expect(_page(tester), page);
    }
  });

  testWidgets('the width follows a changed sidebar label', (tester) async {
    final app = await _pump(tester, (key) => _Shell(key: key, label: _short));
    app.change(() => app.label = _long);
    await tester.pumpAndSettle();
    expect(_page(tester), 240);
  });

  testWidgets('a task label fits at enlarged text until the cap', (tester) async {
    await _pump(tester, (key) => _Shell(key: key, label: _short), scale: 1.3);
    expect(_fits(tester, _short), isTrue);
    expect(tester.takeException(), isNull);
  });
}
