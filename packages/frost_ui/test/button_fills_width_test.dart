import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';

import 'support.dart';

Finder get _frame => find.byType(FrostClickSurface);

Future<void> _pump(WidgetTester tester, Widget button) => tester.pumpWidget(
  frostTestApp(
    Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: 400, child: button),
    ),
  ),
);

void main() {
  for (final density in FrostDensity.values) {
    testWidgets('a filling prominent large button paints its frame across the width it is given ($density)', (tester) async {
      var presses = 0;
      await tester.pumpWidget(
        frostTestApp(
          density: density,
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 400,
              child: FrostButton.prominent(label: 'Play', icon: testIcons.add, size: FrostControlSize.large, fillsWidth: true, onPressed: () => presses++),
            ),
          ),
        ),
      );
      final frame = tester.getRect(_frame);
      expect(frame.width, 400);
      expect(frame.left, 0);
      final label = tester.getRect(find.text('Play'));
      final icon = tester.getRect(find.byType(FrostIcon));
      final content = label.expandToInclude(icon);
      expect(content.center.dx, moreOrLessEquals(frame.center.dx, epsilon: 0.5));

      await tester.tapAt(Offset(frame.right - 2, frame.center.dy));
      await tester.pump(const Duration(milliseconds: 500));
      expect(presses, 1);
    });
  }

  testWidgets('without fillsWidth a button keeps its natural width in a wide parent', (tester) async {
    await _pump(tester, FrostButton.prominent(label: 'Play', size: FrostControlSize.large, onPressed: () {}));
    final natural = tester.getRect(_frame);
    expect(natural.width, lessThan(200));
    expect(natural.left, 0);

    await _pump(tester, FrostButton.prominent(label: 'Play', size: FrostControlSize.large, fillsWidth: true, onPressed: () {}));
    expect(tester.getRect(_frame).height, natural.height);
  });

  testWidgets('a filling button under an unbounded width keeps its natural width', (tester) async {
    await tester.pumpWidget(
      frostTestApp(
        Align(
          alignment: Alignment.topLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [FrostButton(label: 'Play', fillsWidth: true, onPressed: () {})],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getRect(_frame).width, lessThan(200));
  });

  testWidgets('every plated text kind fills', (tester) async {
    for (final button in [
      FrostButton(label: 'Play', fillsWidth: true, onPressed: () {}),
      FrostButton.tinted(label: 'Play', fillsWidth: true, onPressed: () {}),
      FrostButton.outlined(label: 'Play', fillsWidth: true, onPressed: () {}),
    ]) {
      await _pump(tester, button);
      expect(tester.getRect(_frame).width, 400);
    }
  });
}
