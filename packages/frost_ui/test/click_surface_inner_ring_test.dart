import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/foundation/color_math.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _size = Size(200, 60);

void main() {
  const shot = ValueKey('shot');

  Future<List<Color>> pixelsOf(WidgetTester tester) async => (await tester.runAsync(() async {
    final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(shot)).toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    image.dispose();
    return [for (var i = 0; i < data.lengthInBytes; i += 4) Color.fromARGB(data.getUint8(i + 3), data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2))];
  }))!;

  /// A surface as large as what clips it, focused by the keyboard; which
  /// pixels its ring changes.
  Future<(List<bool>, List<Color>)> ring(
    WidgetTester tester, {
    required bool inside,
    FrostClickShape? shape,
    Color? ground,
    Brightness brightness = Brightness.light,
    bool continuous = false,
  }) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      frostTestApp(
        brightness: brightness,
        Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: shot,
              child: ColoredBox(
                color: ground ?? const Color(0xFFFFFFFF),
                child: SizedBox.fromSize(
                  size: _size,
                  child: ClipRect(
                    child: FrostClickSurface(focusNode: node, focusRingInside: inside, shape: shape, onPressed: () {}, child: const SizedBox.expand()),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final rest = await pixelsOf(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    node.requestFocus();
    await tester.pumpAndSettle();
    final focused = await pixelsOf(tester);
    return ([for (var i = 0; i < rest.length; i++) rest[i] != focused[i]], focused);
  }

  bool at(List<bool> changed, int x, int y) => changed[y * _size.width.toInt() + x];
  final w = _size.width.toInt(), h = _size.height.toInt();

  testWidgets('all four sides show where the surface meets the clip', (tester) async {
    final (changed, _) = await ring(tester, inside: true, shape: const FrostClickShape.rounded(BorderRadius.zero));
    for (final (x, y) in [(2, h ~/ 2), (w - 3, h ~/ 2), (w ~/ 2, 2), (w ~/ 2, h - 3), (2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3)]) {
      expect(at(changed, x, y), isTrue, reason: '$x $y');
    }
    // Inside the bounds with room to spare, and only a line.
    for (var x = 0; x < w; x++) {
      expect(at(changed, x, 0) || at(changed, x, h - 1), isFalse);
    }
    expect(at(changed, w ~/ 2, h ~/ 2), isFalse);
  });

  testWidgets('it stays around the surface by default', (tester) async {
    final (changed, _) = await ring(tester, inside: false, shape: const FrostClickShape.rounded(BorderRadius.zero));
    expect(changed, everyElement(isFalse), reason: 'the clip takes all of it');
  });

  testWidgets('it follows each corner', (tester) async {
    final (changed, _) = await ring(
      tester,
      inside: true,
      shape: const FrostClickShape.rounded(BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(1))),
    );
    expect(at(changed, 3, 3), isFalse, reason: 'a round corner');
    expect(at(changed, w - 3, 2), isTrue, reason: 'one rounder than nothing but less than the inset stays square');
    expect(at(changed, 2, h - 3), isTrue, reason: 'a square corner');
    final (circle, _) = await ring(tester, inside: true, shape: const FrostClickShape.circle());
    expect(at(circle, w ~/ 2, 2), isTrue);
    expect(at(circle, 2, h ~/ 2), isFalse);
  });

  for (final brightness in Brightness.values) {
    testWidgets('it reads on a selected row, ${brightness.name}', (tester) async {
      late FrostThemeTokens tokens;
      await tester.pumpWidget(
        frostTestApp(
          brightness: brightness,
          Builder(
            builder: (context) {
              tokens = FrostThemeTokens.of(context);
              return const SizedBox();
            },
          ),
        ),
      );
      for (final under in [
        tokens.canvas,
        tokens.surface,
        Color.alphaBlend(tokens.selectionFill, tokens.canvas),
        Color.alphaBlend(tokens.selectionFill, tokens.surface),
      ]) {
        final (_, focused) = await ring(tester, inside: true, ground: under, brightness: brightness, shape: const FrostClickShape.rounded(BorderRadius.zero));
        final line = [for (var y = 0; y < 6; y++) colorContrast(focused[y * w + w ~/ 2], under)].reduce((a, b) => a > b ? a : b);
        expect(line, greaterThanOrEqualTo(3), reason: '$under');
      }
    });
  }

  testWidgets('hover and press fills and the pointer area are those of the outside ring', (tester) async {
    Future<(List<Color>, List<Color>, List<bool>)> behaviour({required bool inside}) async {
      var taps = 0;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        frostTestApp(
          Material(
            child: Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                key: shot,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: FrostClickSurface(
                    focusRingInside: inside,
                    onPressed: () => taps++,
                    child: SizedBox.fromSize(size: _size),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
      final rest = await pixelsOf(tester);
      await mouse.addPointer(location: const Offset(110, 40));
      await mouse.moveTo(const Offset(111, 40));
      await tester.pumpAndSettle();
      final hovered = await pixelsOf(tester);
      await mouse.down(const Offset(111, 40));
      await tester.pumpAndSettle();
      final pressed = await pixelsOf(tester);
      await mouse.up();
      expect(hovered, isNot(rest));
      expect(pressed, isNot(hovered));
      // Just within and just outside each side.
      final hits = <bool>[];
      for (final at in const [
        Offset(11, 40),
        Offset(209, 40),
        Offset(110, 11),
        Offset(110, 69),
        Offset(8, 40),
        Offset(212, 40),
        Offset(110, 8),
        Offset(110, 72),
      ]) {
        taps = 0;
        await mouse.moveTo(at);
        await mouse.down(at);
        await mouse.up();
        await tester.pump();
        hits.add(taps == 1);
      }
      await mouse.removePointer();
      return (hovered, pressed, hits);
    }

    final outside = await behaviour(inside: false), inner = await behaviour(inside: true);
    expect(inner.$1, outside.$1, reason: 'hover');
    expect(inner.$2, outside.$2, reason: 'press');
    expect(inner.$3, outside.$3, reason: 'pointer area');
    expect(inner.$3.take(4), everyElement(isTrue));
  });
}
