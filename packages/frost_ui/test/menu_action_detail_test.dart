import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _names = ['IndexTTS 2.5', 'Irodori-TTS', 'Qwen3-TTS'];
const _states = ['Stopped', 'Starting', 'Running'];

Future<void> _open(WidgetTester tester, List<FrostMenuEntry> entries, {double scale = 1, TextDirection direction = TextDirection.ltr}) async {
  await tester.pumpWidget(
    frostTestApp(
      Directionality(
        textDirection: direction,
        child: MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: Center(
            child: FrostMenuAnchor(
              entries: entries,
              builder: (context, focus, toggle) => TextButton(focusNode: focus, onPressed: toggle, child: const Text('Open')),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

List<FrostMenuEntry> _engines() => [
  for (var i = 0; i < _names.length; i++) FrostMenuAction(_names[i], detail: _states[i], checked: i == 2, onSelected: () {}),
];

void main() {
  for (final direction in TextDirection.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('details of actions with labels of different widths share one leading edge, $direction, scale $scale', (tester) async {
        tester.view.physicalSize = const Size(1200, 900);
        addTearDown(tester.view.reset);
        await _open(tester, _engines(), scale: scale, direction: direction);
        final edges = [
          for (final state in _states)
            direction == TextDirection.ltr ? tester.getRect(find.text(state)).left : tester.getRect(find.text(state)).right,
        ];
        for (final edge in edges) {
          expect(edge, closeTo(edges.first, 0.5));
        }
        for (var i = 0; i < _names.length; i++) {
          final label = tester.getRect(find.text(_names[i])), detail = tester.getRect(find.text(_states[i]));
          expect(direction == TextDirection.ltr ? detail.left > label.right : detail.right < label.left, isTrue, reason: 'detail follows its label');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a detail takes the secondary tone and leaves the label style alone', (tester) async {
    await _open(tester, [FrostMenuAction('Irodori-TTS', onSelected: () {})]);
    final plainStyle = DefaultTextStyle.of(tester.element(find.text('Irodori-TTS'))).style;
    await tester.pumpWidget(const SizedBox());
    await _open(tester, _engines());
    final tokens = FrostThemeTokens.of(tester.element(find.text('Stopped')));
    expect(DefaultTextStyle.of(tester.element(find.text('Stopped'))).style.color, tokens.textSecondary);
    expect(DefaultTextStyle.of(tester.element(find.text('Irodori-TTS'))).style, plainStyle);
  });

  testWidgets('an action is read with its label and then its detail', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, _engines());
    expect(find.bySemanticsLabel(RegExp(r'^IndexTTS 2\.5\s+Stopped$')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Starting')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a menu without details lays out as before', (tester) async {
    await _open(tester, [for (final name in _names) FrostMenuAction(name, onSelected: () {})]);
    for (final state in _states) {
      expect(find.text(state), findsNothing);
    }
    expect(find.byType(IndexedStack), findsNothing);
  });
}
