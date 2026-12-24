import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/overlays/_menu_item.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _long = 'Chinese, generated from speech';

Future<void> _open(
  WidgetTester tester, {
  String? detail,
  String label = 'Subtitles',
  double scale = 1,
  Size size = const Size(1200, 900),
  TextDirection direction = TextDirection.ltr,
  VoidCallback? onChoice,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    frostTestApp(
      Directionality(
        textDirection: direction,
        child: MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: Center(
            child: FrostMenuAnchor(
              entries: [
                FrostMenuAction('Mini window', detail: 'P', onSelected: () {}),
                FrostMenuSubmenu(
                  label,
                  detail: detail,
                  entries: [
                    FrostMenuAction('Off', onSelected: onChoice ?? () {}),
                    FrostMenuAction('Chinese', onSelected: () {}),
                  ],
                ),
              ],
              builder: (context, focus, toggle) => FrostButton(label: 'Open', onPressed: toggle),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

Finder _row(String label) => find.ancestor(of: find.text(label), matching: find.byType(FrostMenuItem));
Rect _chevron(WidgetTester tester, String label) => tester.getRect(find.descendant(of: _row(label), matching: find.byType(FrostIcon)));
RenderParagraph _paragraph(WidgetTester tester, String text) => tester.renderObject<RenderParagraph>(find.text(text));

void main() {
  for (final direction in TextDirection.values) {
    testWidgets('the value ends before the chevron in the look of a detail, $direction', (tester) async {
      await _open(tester, detail: 'Off', direction: direction);
      final ltr = direction == TextDirection.ltr;
      final value = tester.getRect(find.text('Off')), chevron = _chevron(tester, 'Subtitles'), label = tester.getRect(find.text('Subtitles'));
      expect(ltr ? chevron.left - value.right : value.left - chevron.right, inInclusiveRange(0, FrostGap.group));
      expect(ltr ? value.left > label.right : value.right < label.left, isTrue);
      Color? color(String text) => _paragraph(tester, text).text.style?.color;
      expect(color('Off'), color('P'));
      expect(_paragraph(tester, 'Off').text.style?.fontSize, _paragraph(tester, 'P').text.style?.fontSize);
    });
  }

  for (final size in [const Size(1200, 900), const Size(240, 700)]) {
    testWidgets('a long value shortens, the label keeps its line and the chevron its place, ${size.width} wide', (tester) async {
      await _open(tester, scale: 1.3, size: size);
      final alone = tester.getSize(find.text('Subtitles')), edge = _chevron(tester, 'Subtitles');
      await _open(tester, detail: _long, scale: 1.3, size: size);
      expect(tester.getSize(find.text('Subtitles')), alone);
      expect(find.text(_long), findsOneWidget);
      expect(_paragraph(tester, _long).didExceedMaxLines, isTrue);
      expect(tester.getRect(find.text(_long)).width, greaterThan(0));
      expect(_chevron(tester, 'Subtitles').size, edge.size);
      expect(tester.getRect(find.text(_long)).right, lessThan(_chevron(tester, 'Subtitles').left));
      expect(tester.getRect(_row('Subtitles')).right, greaterThan(_chevron(tester, 'Subtitles').right));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('beside a label that wraps even alone the value still shows', (tester) async {
    await _open(tester, label: 'Subtitles and captions for people who are hard of hearing', detail: 'Off', scale: 1.3, size: const Size(260, 700));
    expect(tester.getRect(find.text('Off')).width, greaterThan(0));
    expect(_paragraph(tester, 'Subtitles and captions for people who are hard of hearing').didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without a value the row lays out as it did', (tester) async {
    await _open(tester);
    final row = tester.getRect(_row('Subtitles')), action = tester.getRect(_row('Mini window'));
    expect(row.size, action.size);
    expect(tester.getRect(find.text('Subtitles')).left, tester.getRect(find.text('Mini window')).left);
  });

  testWidgets('the row is read as its label and then its value', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, detail: 'Off');
    expect(find.bySemanticsLabel(RegExp(r'^Subtitles\s+Off$')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('hover and the arrow keys open the submenu as before', (tester) async {
    var chosen = 0;
    await _open(tester, detail: 'Chinese, spoken', onChoice: () => chosen++);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Off'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('Off'), findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('Subtitles')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    expect(chosen, 1);
    await mouse.removePointer();
  });
}
