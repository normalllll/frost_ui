import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';

import 'support.dart';

const _note = Key('note');
const _action = Key('action');

Future<void> _pump(WidgetTester tester, {required double width, double scale = 1}) async {
  await tester.pumpWidget(
    frostTestApp(
      MediaQuery.withClampedTextScaling(
        minScaleFactor: scale,
        maxScaleFactor: scale,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: FrostWrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const FrostText('Xiaolin released v18', key: _note, role: FrostTextRole.footnote),
                FrostButton.quiet(key: _action, label: 'Review and apply', onPressed: () {}),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a centred wrap puts a footnote line and a button of one run on one centre line', (tester) async {
    await _pump(tester, width: 600);
    final note = tester.getRect(find.byKey(_note)), action = tester.getRect(find.byKey(_action));
    expect(note.top, isNot(action.top));
    expect(note.center.dy, moreOrLessEquals(action.center.dy, epsilon: 0.5));
  });

  testWidgets('a narrow centred wrap at 2x text moves the button to its own run without overflow', (tester) async {
    await _pump(tester, width: 220, scale: 2);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.byKey(_action)).top, greaterThanOrEqualTo(tester.getRect(find.byKey(_note)).bottom));
  });
}
