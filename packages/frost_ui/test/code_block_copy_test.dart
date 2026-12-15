import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';

import 'support.dart';

const _block = Key('block');
const _inset = 12.0;

Future<void> _pump(WidgetTester tester, String text, {double scale = 1}) async {
  await tester.pumpWidget(
    frostTestApp(
      MediaQuery.withClampedTextScaling(
        minScaleFactor: scale,
        maxScaleFactor: scale,
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: 420,
            child: FrostCodeBlock(key: _block, text: text, wrap: FrostCodeWrap.anywhere),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Rect _firstLine(WidgetTester tester) {
  final editable = tester.allRenderObjects.whereType<RenderEditable>().first;
  final box = Offset.zero & Size(editable.size.width, editable.preferredLineHeight);
  return MatrixUtils.transformRect(editable.getTransformTo(null), box);
}

Finder get _copy => find.bySemanticsLabel('L.copy').first;

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('a one-line copyable block at text scale $scale is its line plus the inset, with the copy button on the line', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, r'cmd /C scripts\backup.bat', scale: scale);
      final block = tester.getRect(find.byKey(_block));
      final source = tester.getRect(find.byType(EditableText));
      expect(block.height, moreOrLessEquals(source.height + 2 * _inset, epsilon: 1));
      final button = tester.getRect(_copy);
      expect(button.center.dy, moreOrLessEquals(_firstLine(tester).center.dy, epsilon: 1));
      expect(block.top <= button.top && button.bottom <= block.bottom, isTrue);
      semantics.dispose();
    });
  }

  testWidgets('a multi-line block keeps the copy button beside the first line and stays pressable', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, 'first line\nsecond line\nthird line');
    expect(tester.getRect(_copy).center.dy, moreOrLessEquals(_firstLine(tester).center.dy, epsilon: 1));
    await tester.tap(_copy);
    await tester.pump();
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
