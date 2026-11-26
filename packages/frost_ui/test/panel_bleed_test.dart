import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _trigger = 'Open panel';
const _heading = ValueKey('heading');
const _wide = Size(900, 600);
const _narrow = Size(420, 700);

Finder _panelOf(Finder inside) => find.ancestor(of: inside, matching: find.byType(FrostSurface)).first;

Finder _barsIn(Finder panel) => find.descendant(of: panel, matching: find.byWidgetPredicate((widget) => widget is RawScrollbar));

Widget _rows(ScrollController controller, EdgeInsets padding, [String name = 'Row']) => ListView.builder(
  controller: controller,
  padding: padding,
  itemExtent: 40,
  itemCount: 60,
  itemBuilder: (_, index) => SizedBox.expand(key: ValueKey('$name $index'), child: Text('$name $index')),
);

Widget _body(ScrollController controller) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    const SizedBox(key: _heading, height: 40),
    Expanded(child: FrostPanelBleed(builder: (_, padding) => _rows(controller, padding))),
  ],
);

Future<void> _open(WidgetTester tester, Size size, Future<void> Function(BuildContext context) show) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    frostTestApp(
      Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: Builder(
            builder: (context) => FrostButton(label: _trigger, onPressed: () => show(context)),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text(_trigger));
  await tester.pumpAndSettle();
}

ScrollController _controller() {
  final controller = ScrollController();
  addTearDown(controller.dispose);
  return controller;
}

void _expectInset(WidgetTester tester, Finder panel, Finder content) {
  final outer = tester.getRect(panel), inner = tester.getRect(content);
  expect(inner.left - outer.left, 20);
  expect(outer.right - inner.right, 20);
}

Future<void> _wheel(WidgetTester tester, Offset position) async {
  tester.binding.handlePointerEvent(PointerScrollEvent(position: position, scrollDelta: const Offset(0, 80)));
  await tester.pump();
}

void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  final forms = <String, (Size, Future<void> Function(BuildContext, Widget))>{
    'sheet as a dialog': (_wide, (context, body) => showFrostSheet<void>(context: context, title: 'Sheet', scrollable: false, builder: (_) => body)),
    'bottom sheet': (_narrow, (context, body) => showFrostSheet<void>(context: context, title: 'Sheet', scrollable: false, builder: (_) => body)),
    'dialog': (
      _wide,
      (context, body) => showFrostDialog<void>(
        context: context,
        builder: (_) => FrostDialog(title: 'Dialog', scrollable: false, content: body),
      ),
    ),
    'adaptive dialog sheet': (
      _narrow,
      (context, body) => showFrostAdaptiveDialog<void>(
        context: context,
        sheetDetents: const [FrostSheetDetent.large],
        builder: (_) => FrostDialog(title: 'Dialog', scrollable: false, content: body),
      ),
    ),
  };

  for (final MapEntry(key: form, value: (size, show)) in forms.entries) {
    testWidgets('a spread list reaches the panel edges with its rows inset in a $form', (tester) async {
      final controller = _controller();
      await _open(tester, size, (context) => show(context, _body(controller)));
      final panel = _panelOf(find.byKey(_heading));
      final bounds = tester.getRect(panel);
      final list = tester.getRect(find.byType(ListView));
      expect((list.left, list.right), (bounds.left, bounds.right));
      _expectInset(tester, panel, find.byKey(_heading));
      _expectInset(tester, panel, find.byKey(const ValueKey('Row 0')));
      expect(_barsIn(panel), findsOneWidget);
      expect(tester.getRect(_barsIn(panel)).right, bounds.right);

      // Beside the body, on either side: wheel, touch drag and the thumb.
      final y = list.top + 100;
      await _wheel(tester, Offset(bounds.left + 5, y));
      expect(controller.offset, 80);
      await _wheel(tester, Offset(bounds.right - 5, y));
      expect(controller.offset, 160);
      await tester.dragFrom(Offset(bounds.left + 5, y + 60), const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(160));
      controller.jumpTo(0);
      await tester.pumpAndSettle();
      final thumb = await tester.startGesture(Offset(bounds.right - 3, list.top + 8), kind: ui.PointerDeviceKind.mouse);
      await tester.pump();
      await thumb.moveBy(const Offset(0, 40));
      await thumb.up();
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(40));
      expect(tester.takeException(), isNull);
    }, variant: windows);
  }

  testWidgets('a body that does not spread its list keeps it inside the inset', (tester) async {
    final controller = _controller();
    await _open(tester, _wide, (context) => showFrostSheet<void>(context: context, scrollable: false, builder: (_) => _rows(controller, EdgeInsets.zero)));
    _expectInset(tester, _panelOf(find.byType(ListView)), find.byType(ListView));
  }, variant: windows);

  testWidgets('a scrolling dialog in a sheet bars the sheet edge with its parts inset', (tester) async {
    await _open(
      tester,
      _narrow,
      (context) => showFrostAdaptiveDialog<void>(
        context: context,
        builder: (_) => FrostDialog(
          title: 'Dialog',
          content: const SizedBox(key: _heading, width: double.infinity, height: 2000),
        ),
      ),
    );
    final panel = _panelOf(find.byKey(_heading));
    _expectInset(tester, panel, find.byKey(_heading));
    expect(tester.getTopLeft(find.text('Dialog')).dx - tester.getTopLeft(panel).dx, 20);
    expect(_barsIn(panel), findsOneWidget);
    expect(tester.getRect(_barsIn(panel)).right, tester.getRect(panel).right);
    final scrollable = tester.state<ScrollableState>(find.descendant(of: panel, matching: find.byType(Scrollable)));
    await _wheel(tester, Offset(tester.getRect(panel).right - 5, tester.getCenter(panel).dy));
    expect(scrollable.position.pixels, 80);
  }, variant: windows);

  testWidgets('the room beside a body never reaches a list that is not shown', (tester) async {
    final first = _controller(), second = _controller();
    final shown = ValueNotifier(0);
    addTearDown(shown.dispose);
    await _open(
      tester,
      _wide,
      (context) => showFrostSheet<void>(
        context: context,
        scrollable: false,
        builder: (_) => ValueListenableBuilder(
          valueListenable: shown,
          builder: (_, index, _) => IndexedStack(
            key: _heading,
            index: index,
            children: [
              FrostPanelBleed(builder: (_, padding) => _rows(first, padding, 'First')),
              FrostPanelBleed(builder: (_, padding) => _rows(second, padding, 'Second')),
            ],
          ),
        ),
      ),
    );
    final bounds = tester.getRect(_panelOf(find.byKey(_heading)));
    final beside = Offset(bounds.right - 5, tester.getCenter(find.byKey(_heading)).dy);
    await _wheel(tester, beside);
    expect((first.offset, second.offset), (80, 0));
    shown.value = 1;
    await tester.pumpAndSettle();
    await _wheel(tester, beside);
    expect((first.offset, second.offset), (80, 80));
  }, variant: windows);

  testWidgets('outside such a body, and inside another spread, nothing moves', (tester) async {
    final paddings = <EdgeInsets>[];
    Widget probe(BuildContext context, EdgeInsets padding) {
      paddings.add(padding);
      return const SizedBox(key: _heading, width: 50, height: 10);
    }

    await tester.pumpWidget(frostTestApp(Center(child: FrostPanelBleed(builder: probe))));
    expect(paddings, [EdgeInsets.zero]);
    expect(tester.getSize(find.byType(FrostPanelBleed)), const Size(50, 10));

    paddings.clear();
    await _open(
      tester,
      _wide,
      (context) => showFrostSheet<void>(
        context: context,
        scrollable: false,
        builder: (_) => FrostPanelBleed(builder: (_, _) => FrostPanelBleed(builder: probe)),
      ),
    );
    expect(paddings.last, EdgeInsets.zero);
  });

  testWidgets('a popover opened from such a body offers no room', (tester) async {
    final paddings = <EdgeInsets>[];
    await _open(
      tester,
      _wide,
      (context) => showFrostSheet<void>(
        context: context,
        scrollable: false,
        builder: (_) => Align(
          alignment: Alignment.topLeft,
          child: FrostPopover(
            builder: (_, focus, toggle) => FrostButton(label: 'More', onPressed: toggle),
            contentBuilder: (_, _) => FrostPanelBleed(
              builder: (_, padding) {
                paddings.add(padding);
                return const SizedBox(height: 40);
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(paddings.last, EdgeInsets.zero);
  }, variant: windows);

  testWidgets('the value sheet bars the panel edge with its rows inset', (tester) async {
    await _open(
      tester,
      _narrow,
      (context) => showFrostSheet<void>(
        context: context,
        builder: (_) => FrostPicker<int>.menu(
          label: 'Choose',
          value: 0,
          options: [for (var i = 0; i < 60; i++) FrostPickerOption(value: i, label: 'Option $i')],
          onChanged: (_) {},
        ),
      ),
    );
    await tester.tap(find.text('Option 0'));
    await tester.pumpAndSettle();
    final row = find.ancestor(of: find.text('Option 1'), matching: find.byType(FrostListRow));
    final panel = _panelOf(row);
    _expectInset(tester, panel, row);
    expect(_barsIn(panel), findsOneWidget);
    expect(tester.getRect(_barsIn(panel)).right, tester.getRect(panel).right);
  }, variant: windows);
}
