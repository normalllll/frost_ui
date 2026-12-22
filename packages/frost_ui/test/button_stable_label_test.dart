import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _labels = ['Follow', 'Following'];

typedef _Build = FrostButton Function({required String label, required VoidCallback? onPressed, Widget? labelWidget, Key? key});

final _variants = <String, _Build>{
  'standard': ({required label, required onPressed, labelWidget, key}) => FrostButton(key: key, label: label, onPressed: onPressed, labelWidget: labelWidget),
  'outlined': ({required label, required onPressed, labelWidget, key}) =>
      FrostButton.outlined(key: key, label: label, onPressed: onPressed, labelWidget: labelWidget),
  'tinted': ({required label, required onPressed, labelWidget, key}) =>
      FrostButton.tinted(key: key, label: label, onPressed: onPressed, labelWidget: labelWidget),
  'prominent': ({required label, required onPressed, labelWidget, key}) =>
      FrostButton.prominent(key: key, label: label, onPressed: onPressed, labelWidget: labelWidget),
};

/// The composition documented on [FrostButton.labelWidget].
Widget _stable(String label) => Stack(
  alignment: Alignment.center,
  children: [
    for (final text in _labels)
      Visibility(visible: text == label, maintainState: true, maintainAnimation: true, maintainSize: true, child: Text(text, maxLines: 1)),
  ],
);

TextStyle _drawn(WidgetTester tester, Finder button, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(
      of: find.descendant(of: button, matching: find.text(text)),
      matching: find.byType(RichText),
    ),
  );
  TextStyle? style;
  paragraph.text.visitChildren((span) {
    style = (style ?? const TextStyle()).merge(span.style);
    return true;
  });
  return style!;
}

void main() {
  const changing = ValueKey('changing'), ordinary = ValueKey('ordinary'), neighbour = ValueKey('neighbour');
  for (final MapEntry(key: name, value: build) in _variants.entries) {
    for (final scale in [1.0, 2.0]) {
      for (final brightness in Brightness.values) {
        testWidgets('a label that reserves its texts keeps the $name button still, ${scale}x ${brightness.name}', (tester) async {
          final semantics = tester.ensureSemantics();
          var label = _labels.first;
          late StateSetter update;
          await tester.pumpWidget(
            frostTestApp(
              brightness: brightness,
              Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                  child: Scaffold(
                    body: StatefulBuilder(
                      builder: (context, set) {
                        update = set;
                        return Column(
                          children: [
                            Row(
                              children: [
                                build(
                                  key: changing,
                                  label: label,
                                  onPressed: () => update(() => label = _labels[1 - _labels.indexOf(label)]),
                                  labelWidget: _stable(label),
                                ),
                                const SizedBox(key: neighbour, width: 20, height: 20),
                              ],
                            ),
                            Row(
                              children: [build(key: ordinary, label: label, onPressed: () {})],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final button = find.byKey(changing);
          final rect = tester.getRect(button), beside = tester.getRect(find.byKey(neighbour));
          for (final current in [..._labels, _labels.first]) {
            expect(label, current);
            expect(tester.getRect(button), rect);
            expect(tester.getRect(find.byKey(neighbour)), beside);
            // Exactly the current text is announced and drawn, in the style of an
            // ordinary button.
            expect(tester.getSemantics(button), isSemantics(label: current, isButton: true, hasTapAction: true));
            expect(find.semantics.byLabel(current), findsNWidgets(2));
            expect(find.semantics.byLabel(_labels[1 - _labels.indexOf(current)]), findsNothing);
            final style = _drawn(tester, button, current), expected = _drawn(tester, find.byKey(ordinary), current);
            expect(style.color, expected.color);
            expect(style.fontSize, expected.fontSize);
            expect(style.fontWeight, expected.fontWeight);
            expect(style.fontFamily, expected.fontFamily);
            expect(style.height, expected.height);
            expect(style.letterSpacing, expected.letterSpacing);
            // The longest text is as wide as an ordinary button makes it.
            if (current == _labels.last) expect(tester.getSize(button), tester.getSize(find.byKey(ordinary)));
            await tester.tap(button);
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
          semantics.dispose();
        });
      }
    }
  }
}
