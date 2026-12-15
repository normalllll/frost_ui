import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('a link button paints its label in the accent ink with the plain button target and semantics ($brightness)', (tester) async {
      final semantics = tester.ensureSemantics();
      var calls = 0;
      await tester.pumpWidget(
        frostTestApp(
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FrostButton.link(key: const Key('link'), label: 'Review and apply', size: FrostControlSize.compact, onPressed: () => calls++),
                FrostButton.plain(key: const Key('plain'), label: 'Review and apply', size: FrostControlSize.compact, onPressed: () {}),
              ],
            ),
          ),
          brightness: brightness,
        ),
      );
      final link = find.byKey(const Key('link'));
      final tokens = FrostThemeTokens.of(tester.element(link));
      final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: link, matching: find.text('Review and apply')));
      expect(paragraph.text.style!.color, tokens.accentInk);
      expect(tester.getSize(link), tester.getSize(find.byKey(const Key('plain'))));
      final data = tester.getSemantics(link).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.label, 'Review and apply');
      await tester.tap(link);
      expect(calls, 1);
      semantics.dispose();
    });
  }
}
