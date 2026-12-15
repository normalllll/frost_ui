import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'skeleton_appearance_test.dart' show host;

const _boundary = Key('boundary');

Future<Color Function(Offset)> _pixels(WidgetTester tester) async {
  final root = tester.renderObject<RenderRepaintBoundary>(find.byKey(_boundary));
  final image = (await tester.runAsync(() => root.toImage()))!;
  final data = (await tester.runAsync(() => image.toByteData()))!.buffer.asUint8List();
  final width = image.width;
  image.dispose();
  return (point) {
    final p = root.globalToLocal(point);
    final n = (p.dy.floor() * width + p.dx.floor()) * 4;
    return Color.fromARGB(data[n + 3], data[n], data[n + 1], data[n + 2]);
  };
}

void main() {
  for (final value in [true, false]) {
    testWidgets('a switch (value $value) in an active skeleton is one undimmed track bone and paints normally once it is off', (tester) async {
      Widget build(bool loading) => host(
        RepaintBoundary(
          key: _boundary,
          child: FrostGroupedSection(
            children: [
              FrostListRow(
                title: 'xxxxxxxxxxxx',
                trailing: FrostSwitch(value: value, semanticLabel: '', onChanged: null),
              ),
            ],
          ).frostSkeleton(loading),
        ),
        style: FrostSkeletonStyle(effect: FrostSkeletonEffect.solid, color: (tokens) => tokens.infoInk),
        reduced: true,
      );
      await tester.pumpWidget(build(true));
      await tester.pumpAndSettle();
      final tokens = FrostThemeTokens.of(tester.element(find.byType(FrostSwitch)));
      final track = tester.getRect(find.descendant(of: find.byType(FrostSwitch), matching: find.byType(DecoratedBox)).first);
      // The thumb's centre on its resting side, and the track's far side.
      final thumbSide = value ? track.centerRight - const Offset(12, 0) : track.centerLeft + const Offset(12, 0);
      final freeSide = value ? track.centerLeft + const Offset(8, 0) : track.centerRight - const Offset(8, 0);
      var at = await _pixels(tester);
      expect(at(thumbSide), tokens.infoInk);
      expect(at(freeSide), tokens.infoInk);

      await tester.pumpWidget(build(false));
      await tester.pumpAndSettle();
      at = await _pixels(tester);
      expect(at(thumbSide), isNot(at(freeSide)));
      expect(at(thumbSide), isNot(tokens.infoInk));
    });
  }
}
