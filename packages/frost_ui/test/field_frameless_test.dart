import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/controls/_field_frame.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

final _paint = find.byType(FrostTextField);

void main() {
  late TextEditingController text;
  late FocusNode focus;
  setUp(() {
    text = TextEditingController();
    focus = FocusNode();
  });
  tearDown(() {
    text.dispose();
    focus.dispose();
  });

  Future<void> open(
    WidgetTester tester, {
    FrostFieldAppearance appearance = FrostFieldAppearance.frameless,
    Brightness brightness = Brightness.light,
    double scale = 1,
    bool enabled = true,
    bool readOnly = false,
    String? error,
    int maxLines = 1,
  }) async {
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await tester.pumpWidget(
      frostTestApp(
        brightness: brightness,
        MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: Center(
            child: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FrostButton(label: 'Before', onPressed: () {}),
                  FrostTextField(
                    controller: text,
                    focusNode: focus,
                    placeholder: 'Say something',
                    appearance: appearance,
                    enabled: enabled,
                    readOnly: readOnly,
                    error: error,
                    maxLines: maxLines,
                  ),
                  FrostButton(label: 'After', onPressed: () {}),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Neither the fill nor the edge of the field's frame reaches the canvas.
  void expectNoFrame(WidgetTester tester, String state) {
    final frames = tester.allRenderObjects.whereType<RenderFrostFieldPaint>();
    expect(frames, isNotEmpty);
    for (final frame in frames) {
      expect(frame.fill.a, 0, reason: state);
      expect(frame.side.style == BorderStyle.none || frame.side.color.a == 0, isTrue, reason: state);
    }
  }

  for (final brightness in Brightness.values) {
    testWidgets('no state draws a fill or an edge, ${brightness.name}', (tester) async {
      await open(tester, brightness: brightness);
      expectNoFrame(tester, 'rest');
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(_paint));
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 20));
        expectNoFrame(tester, 'hover, frame $frame');
      }
      focus.requestFocus();
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 20));
        expectNoFrame(tester, 'focus, frame $frame');
      }
      expect(focus.hasFocus, isTrue);
      await mouse.removePointer();
      await open(tester, brightness: brightness, error: 'Too long');
      expectNoFrame(tester, 'error');
      expect(find.text('Too long'), findsOneWidget);
      expect(tester.getRect(find.text('Too long')).top, greaterThan(tester.getRect(find.byType(EditableText)).bottom));
      await open(tester, brightness: brightness, readOnly: true);
      expectNoFrame(tester, 'read-only');
      await open(tester, brightness: brightness, enabled: false);
      expectNoFrame(tester, 'disabled');
    });
  }

  for (final scale in [1.0, 1.3]) {
    for (final maxLines in [1, 3]) {
      testWidgets('size, insets and placeholder are those of the standard field, scale=$scale lines=$maxLines', (tester) async {
        text.text = maxLines == 3 ? 'one\ntwo\nthree' : '';
        List<Object?> look() => [
          tester.getRect(_paint),
          tester.getRect(find.byType(EditableText)),
          if (maxLines == 1) ...[
            tester.getRect(find.text('Say something')),
            tester.renderObject<RenderParagraph>(find.text('Say something')).text.style?.color,
          ],
        ];
        await open(tester, appearance: FrostFieldAppearance.standard, scale: scale, maxLines: maxLines);
        final standard = look();
        await open(tester, scale: scale, maxLines: maxLines);
        expect(look(), standard);
      });
    }
  }

  testWidgets('typing, composing, selection, the context menu and Tab work as in a standard field', (tester) async {
    await open(tester);
    await tester.tap(_paint);
    await tester.pump();
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(text: 'ni', selection: TextSelection.collapsed(offset: 2), composing: TextRange(start: 0, end: 2)),
    );
    await tester.pump();
    expect(text.value.composing, const TextRange(start: 0, end: 2));
    tester.testTextInput.updateEditingValue(const TextEditingValue(text: 'hello', selection: TextSelection.collapsed(offset: 5)));
    await tester.pump();
    expect(tester.state<EditableTextState>(find.byType(EditableText)).cursorCurrentlyVisible, isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pump();
    expect(text.selection, const TextSelection(baseOffset: 0, extentOffset: 5));
    await tester.tapAt(tester.getRect(find.byType(EditableText)).centerLeft + const Offset(8, 0), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(tester.state<EditableTextState>(find.byType(EditableText)).selectionOverlay!.toolbarIsVisible, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(focus.hasFocus, isFalse);
    expect(Focus.of(tester.element(find.text('After'))).hasFocus, isTrue);
  });

  testWidgets('a field is announced as with the standard appearance', (tester) async {
    final semantics = tester.ensureSemantics();
    String read() => tester.getSemantics(find.byType(EditableText)).toStringDeep().replaceAll(RegExp(r'#\d+'), '');
    await open(tester, appearance: FrostFieldAppearance.standard);
    final standard = read();
    await open(tester);
    expect(read(), standard);
    semantics.dispose();
  });
}
