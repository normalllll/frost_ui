import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';

import 'task_row_test.dart' show view;

const _long = 'Missing 2 files: 2 CurseForge files cannot be downloaded by other apps and must be downloaded by hand · Sky Factory';

/// Vertical centre of the status dot and of the detail's first line.
(double, double, int) _centres(WidgetTester tester, String detail) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(detail));
  final lineHeight = paragraph.getFullHeightForCaret(const TextPosition(offset: 0));
  final top = tester.getTopLeft(find.text(detail)).dy;
  final dot = tester.getCenter(find.byType(FrostStatusDot)).dy;
  return (dot, top + lineHeight / 2, (paragraph.size.height / lineHeight).round());
}

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('the status dot is centred on the first line of a two-line detail (text ×$scale)', (tester) async {
      await tester.pumpWidget(
        view(
          const FrostTaskRow(title: 'Importing a pack', status: FrostTaskStatus.failed, detail: _long, detailMaxLines: 2),
          width: 360,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      final (dot, firstLine, lines) = _centres(tester, _long);
      expect(lines, 2);
      expect(dot, moreOrLessEquals(firstLine, epsilon: 1));
    });

    testWidgets('a one-line detail keeps the dot centred on the detail (text ×$scale)', (tester) async {
      await tester.pumpWidget(
        view(
          const FrostTaskRow(title: 'Importing a pack', status: FrostTaskStatus.running, detail: '3 of 12'),
          width: 360,
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      final (dot, firstLine, lines) = _centres(tester, '3 of 12');
      expect(lines, 1);
      expect(dot, moreOrLessEquals(firstLine, epsilon: .5));
      expect(dot, moreOrLessEquals(tester.getCenter(find.text('3 of 12')).dy, epsilon: .5));
    });
  }

  testWidgets('an uncapped wrapped detail keeps the dot on its first line', (tester) async {
    await tester.pumpWidget(view(const FrostTaskRow(title: 'Importing a pack', status: FrostTaskStatus.failed, detail: _long), width: 240, scale: 2));
    await tester.pumpAndSettle();
    final (dot, firstLine, lines) = _centres(tester, _long);
    expect(lines, greaterThan(2));
    expect(dot, moreOrLessEquals(firstLine, epsilon: 1));
  });
}
