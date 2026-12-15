import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';

import 'task_row_test.dart' show view;

const _detail = 'Missing 2 files: 2 CurseForge files cannot be downloaded by other apps and must be downloaded by hand · Sky Factory';

void main() {
  for (final lines in [1, 2]) {
    testWidgets('a task row capped at $lines detail lines ends the detail in an ellipsis and keeps it whole in semantics', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        view(FrostTaskRow(title: 'Importing a pack', status: FrostTaskStatus.failed, detail: _detail, detailMaxLines: lines), width: 320),
      );
      await tester.pumpAndSettle();
      final paragraph = tester.renderObject<RenderParagraph>(find.text(_detail));
      final lineHeight = paragraph.getFullHeightForCaret(const TextPosition(offset: 0));
      expect(paragraph.didExceedMaxLines, isTrue);
      expect(paragraph.size.height, moreOrLessEquals(lineHeight * lines, epsilon: 1));
      expect(tester.getSemantics(find.byType(FrostTaskRow)).getSemanticsData().value, contains(_detail));
      semantics.dispose();
    });
  }

  testWidgets('a task row without a cap wraps its whole detail', (tester) async {
    await tester.pumpWidget(view(const FrostTaskRow(title: 'Importing a pack', status: FrostTaskStatus.failed, detail: _detail), width: 320));
    await tester.pumpAndSettle();
    expect(tester.renderObject<RenderParagraph>(find.text(_detail)).didExceedMaxLines, isFalse);
  });
}
