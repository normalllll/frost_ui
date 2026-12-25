import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  late TextEditingController text;
  setUp(() => text = TextEditingController());
  tearDown(() => text.dispose());

  Future<void> open(WidgetTester tester, {FrostTextRole role = FrostTextRole.reading, double scale = 1, double dpr = 1}) async {
    tester.view
      ..devicePixelRatio = dpr
      ..physicalSize = Size(800 * dpr, 800 * dpr);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      frostTestApp(
        MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 300,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(key: ValueKey('above'), height: 40),
                  FrostTextField(
                    controller: text,
                    textRole: role,
                    placeholder: 'Write a reply',
                    appearance: FrostFieldAppearance.frameless,
                    minLines: 1,
                    maxLines: 6,
                  ),
                  const SizedBox(key: ValueKey('below'), height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  final editor = find.byType(EditableText);

  for (final scale in [1.0, 1.3]) {
    testWidgets('words, placeholder and caret take the reading size, scale=$scale', (tester) async {
      await open(tester, scale: scale);
      final style = tester.widget<EditableText>(editor).style;
      expect((style.fontSize, style.height, style.fontWeight), (15, 1.6, FontWeight.w400));
      final hint = tester.widget<Text>(find.text('Write a reply')).style!;
      expect((hint.fontSize, hint.height), (15, 1.6));
      expect(tester.getSize(editor).height, closeTo(24 * scale, .6));
      expect(tester.state<EditableTextState>(editor).renderEditable.preferredLineHeight, closeTo(24 * scale, .6));
    });

    testWidgets('it grows by whole lines, and past the last one the caret stays in sight, scale=$scale', (tester) async {
      await open(tester, scale: scale);
      final above = tester.getRect(find.byKey(const ValueKey('above'))), one = tester.getSize(editor).height;
      await tester.showKeyboard(editor);
      await tester.enterText(editor, List.filled(6, 'line').join('\n'));
      await tester.pumpAndSettle();
      expect(tester.getSize(editor).height, closeTo(one * 6, 1));
      expect(tester.getRect(find.byKey(const ValueKey('above'))), above);
      final below = tester.getRect(find.byKey(const ValueKey('below')));
      await tester.enterText(editor, List.filled(10, 'line').join('\n'));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(const ValueKey('below'))), below);
      final state = tester.state<EditableTextState>(editor);
      final caret = state.renderEditable.getLocalRectForCaret(const TextPosition(offset: 49));
      expect(caret.bottom, lessThanOrEqualTo(state.renderEditable.size.height + 1));
      expect(caret.top, greaterThan(0));
    });
  }

  testWidgets('the first letter stands on the field inset at 125 and 150 %', (tester) async {
    for (final dpr in [1.25, 1.5]) {
      await open(tester, dpr: dpr);
      expect(tester.getTopLeft(editor).dx, closeTo(12, .5));
    }
  });

  testWidgets('a field without the option keeps the body size', (tester) async {
    await open(tester, role: FrostTextRole.body);
    expect(tester.widget<EditableText>(editor).style.fontSize, 13);
  });

  test('only a field of several lines is written at reading size', () {
    expect(() => FrostTextField(textRole: FrostTextRole.reading), throwsAssertionError);
    expect(() => FrostTextField(textRole: FrostTextRole.hero, maxLines: 4), throwsAssertionError);
  });
}
