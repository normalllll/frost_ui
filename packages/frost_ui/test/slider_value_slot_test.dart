import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/feedback/progress.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

Finder _track(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is FrostSlider && w.semanticLabel == label),
  matching: find.byWidgetPredicate((w) => w is CustomPaint && w.painter is FrostProgressPainter),
);

String _percent(double v) => '${(v * 100).round()}%';
String _times(double v) => '${v.toStringAsFixed(2)}×';
String _decimal(double v) => v.toStringAsFixed(1);

Future<void> _pump(WidgetTester tester, Widget child, {double scale = 1, TextDirection direction = TextDirection.ltr}) async {
  tester.view.physicalSize = const Size(900, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    frostTestApp(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(
            textDirection: direction,
            child: Material(
              child: Center(child: SizedBox(width: 600, child: child)),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final scale in [1.0, 1.3]) {
    for (final direction in TextDirection.values) {
      testWidgets('sliders in one group end on one line at text scale $scale ${direction.name}', (tester) async {
        await _pump(
          tester,
          FrostGroupedSection(
            children: [
              FrostSlider(value: .9, onChanged: (_) {}, semanticLabel: 'Opacity', valueLabel: _percent),
              FrostSlider(value: 1, min: .5, max: 2.5, onChanged: (_) {}, semanticLabel: 'Size', valueLabel: _times),
              FrostSlider(value: 1, max: 3, onChanged: (_) {}, semanticLabel: 'Outline', valueLabel: _decimal),
            ],
          ),
          scale: scale,
          direction: direction,
        );
        final ends = [
          for (final label in ['Opacity', 'Size', 'Outline'])
            direction == TextDirection.ltr ? tester.getRect(_track(label)).right : tester.getRect(_track(label)).left,
        ];
        expect(ends[1], moreOrLessEquals(ends[0]));
        expect(ends[2], moreOrLessEquals(ends[0]));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final (name, value, min, max, label) in [
    ('Opacity', .05, 0.0, 1.0, _percent),
    ('Size', .5, .5, 2.5, _times),
    ('Outline', 0.0, 0.0, 3.0, _decimal),
  ]) {
    testWidgets('dragging $name across its range never moves its track end', (tester) async {
      var current = value;
      await _pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) => FrostSlider(
            value: current,
            min: min,
            max: max,
            onChanged: (v) => setState(() => current = v),
            semanticLabel: name,
            valueLabel: label,
          ),
        ),
      );
      final track = tester.getRect(_track(name));
      final ends = <double>{track.right};
      final gesture = await tester.startGesture(track.centerLeft + const Offset(2, 0), kind: PointerDeviceKind.mouse);
      for (var step = 1; step <= 40; step++) {
        await gesture.moveTo(track.centerLeft + Offset(track.width * step / 40, 0));
        await tester.pump();
        ends.add(tester.getRect(_track(name)).right);
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(current, moreOrLessEquals(max), reason: 'the drag crossed the whole range');
      expect(ends, hasLength(1), reason: 'the track end stays put while the label changes width');
    });
  }

  testWidgets('a slider without a value label keeps the whole width for its track', (tester) async {
    await _pump(tester, FrostSlider(value: .5, onChanged: (_) {}, semanticLabel: 'Plain'));
    final slider = tester.getRect(find.byType(FrostSlider)), track = tester.getRect(_track('Plain'));
    expect(slider.right - track.right, lessThan(16), reason: 'only the thumb inset sits after the track');
  });
}
