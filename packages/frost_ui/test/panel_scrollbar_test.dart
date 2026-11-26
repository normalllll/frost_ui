import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/foundation/_menu_metrics.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _body = ValueKey('body');
const _trigger = 'Open panel';

Widget _tall([double width = double.infinity]) => SizedBox(key: _body, width: width, height: 2000);

Finder _panelOf(Finder inside) => find.ancestor(of: inside, matching: find.byType(FrostSurface)).first;

/// The panel's scrollbar paints its thumb against the panel's right edge.
void _expectBarAtEdge(WidgetTester tester, Finder panel) {
  final bar = find.descendant(of: panel, matching: find.byWidgetPredicate((widget) => widget is RawScrollbar));
  expect(bar, findsOneWidget);
  expect(tester.getRect(bar).right, tester.getRect(panel).right);
  final paint = find.descendant(of: bar, matching: find.byWidgetPredicate((widget) => widget is CustomPaint && widget.foregroundPainter is ScrollbarPainter));
  expect((tester.widget<CustomPaint>(paint).foregroundPainter! as ScrollbarPainter).crossAxisMargin, 0);
}

void _expectContentInset(WidgetTester tester, Finder panel, Finder content, double inset) {
  final outer = tester.getRect(panel), inner = tester.getRect(content);
  expect(inner.left - outer.left, inset);
  expect(outer.right - inner.right, inset);
}

Future<void> _open(WidgetTester tester, Size size, Widget Function(BuildContext context) trigger) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    frostTestApp(
      Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: Builder(builder: trigger),
        ),
      ),
    ),
  );
  await tester.tap(find.text(_trigger));
  await tester.pumpAndSettle();
}

void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  for (final (form, size) in [('dialog', const Size(900, 600)), ('bottom sheet', const Size(420, 700))]) {
    testWidgets('a scrolling sheet body bars the panel edge in its $form form', (tester) async {
      await _open(
        tester,
        size,
        (context) => FrostButton(
          label: _trigger,
          onPressed: () => showFrostSheet<void>(context: context, title: 'Sheet', builder: (_) => _tall()),
        ),
      );
      final panel = _panelOf(find.byKey(_body));
      _expectBarAtEdge(tester, panel);
      _expectContentInset(tester, panel, find.byKey(_body), 20);
    }, variant: windows);
  }

  for (final direction in TextDirection.values) {
    testWidgets('a narrow body stays at the start edge under a full-width scroll view $direction', (tester) async {
      await _open(
        tester,
        const Size(900, 600),
        (context) => FrostButton(
          label: _trigger,
          onPressed: () => showFrostDialog<void>(
            context: context,
            builder: (_) => Directionality(
              textDirection: direction,
              child: FrostDialog(title: 'Dialog', content: _tall(40)),
            ),
          ),
        ),
      );
      final panel = tester.getRect(_panelOf(find.byKey(_body))), body = tester.getRect(find.byKey(_body));
      expect(body.width, 40);
      expect(direction == TextDirection.ltr ? body.left - panel.left : panel.right - body.right, 20);
      final bar = find.descendant(of: _panelOf(find.byKey(_body)), matching: find.byWidgetPredicate((widget) => widget is RawScrollbar));
      expect(tester.getRect(bar).width, panel.width);
    }, variant: windows);
  }

  testWidgets('a scrolling dialog keeps its parts inset and bars the panel edge', (tester) async {
    await _open(
      tester,
      const Size(900, 600),
      (context) => FrostButton(
        label: _trigger,
        onPressed: () => showFrostDialog<void>(
          context: context,
          builder: (_) => FrostDialog(
            title: 'Dialog',
            content: _tall(),
            actions: [FrostDialogAction(label: 'Done', isDefault: true)],
          ),
        ),
      ),
    );
    final panel = _panelOf(find.byKey(_body));
    _expectBarAtEdge(tester, panel);
    _expectContentInset(tester, panel, find.byKey(_body), 20);
    expect(tester.getTopLeft(find.text('Dialog')).dx - tester.getTopLeft(panel).dx, 20);
    final dividers = find.descendant(of: panel, matching: find.byType(FrostDivider));
    expect(dividers, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      _expectContentInset(tester, panel, dividers.at(i), 20);
    }
  }, variant: windows);

  testWidgets('a long menu bars the panel edge with its rows inset', (tester) async {
    await _open(
      tester,
      const Size(900, 600),
      (_) => FrostMenuAnchor(
        entries: [for (var i = 0; i < 60; i++) FrostMenuAction('Option $i', onSelected: () {})],
        builder: (_, focus, toggle) => FrostButton(label: _trigger, onPressed: toggle),
      ),
    );
    final panel = _panelOf(find.text('Option 0'));
    _expectBarAtEdge(tester, panel);
    final rows = find.descendant(of: panel, matching: find.byType(IntrinsicWidth));
    _expectContentInset(tester, panel, rows.first, FrostMenuMetrics.panelInset);
    expect(tester.getTopLeft(rows.first).dy - tester.getTopLeft(panel).dy, FrostMenuMetrics.panelInset);
  }, variant: windows);

  testWidgets('a long popover bars the panel edge with its content inset', (tester) async {
    await _open(
      tester,
      const Size(900, 600),
      (_) => FrostPopover(
        builder: (_, focus, toggle) => FrostButton(label: _trigger, onPressed: toggle),
        contentBuilder: (_, _) => _tall(),
      ),
    );
    final panel = _panelOf(find.byKey(_body));
    _expectBarAtEdge(tester, panel);
    _expectContentInset(tester, panel, find.byKey(_body), 16);
    expect(tester.getTopLeft(find.byKey(_body)).dy - tester.getTopLeft(panel).dy, 16);
  }, variant: windows);
}
