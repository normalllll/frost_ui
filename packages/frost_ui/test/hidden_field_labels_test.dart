import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/desktop.dart';
import 'package:frost_ui/frost_ui.dart';

import 'support.dart';

const _name = 'Port';
const _box = Key('field');

Future<double> _height(WidgetTester tester, Widget field, {bool hidden = false}) async {
  await tester.pumpWidget(
    frostTestApp(
      Align(
        alignment: Alignment.topCenter,
        child: SizedBox(key: _box, width: 360, child: hidden ? FrostHiddenFieldLabels(child: field) : field),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.getSize(find.byKey(_box)).height;
}

Future<void> _expectHidden(WidgetTester tester, Widget field) async {
  final semantics = tester.ensureSemantics();
  await _height(tester, field, hidden: true);
  expect(find.text(_name), findsNothing);
  expect(find.bySemanticsLabel(RegExp(_name)), findsOneWidget);
  semantics.dispose();
}

void main() {
  final unlabelled = <String, Widget Function(String? label)>{
    'text': (label) => FrostTextField(label: label, placeholder: 'Value'),
    'number': (label) => FrostNumberField(value: 8080, max: 65535, label: label, onChanged: (_) {}),
  };
  for (final MapEntry(key: kind, value: build) in unlabelled.entries) {
    testWidgets('a $kind field under FrostHiddenFieldLabels is named, paints no label and is as tall as an unlabelled one', (tester) async {
      await _expectHidden(tester, build(_name));
      expect(await _height(tester, build(_name), hidden: true), await _height(tester, build(null)));
    });
  }

  // These fields always take a label; without one painted they are as tall
  // as a text field of the same size.
  final labelled = <String, Widget Function()>{
    'menu': () => FrostPicker<String>.menu(
      label: _name,
      value: 'a',
      options: const [FrostPickerOption(value: 'a', label: 'Automatic'), FrostPickerOption(value: 'b', label: 'Manual')],
      onChanged: (_) {},
    ),
    'path': () => FrostPathField(path: r'C:\Tools', label: _name, onChoose: () async {}),
  };
  for (final MapEntry(key: kind, value: build) in labelled.entries) {
    testWidgets('a $kind field under FrostHiddenFieldLabels is named, paints no label and is as tall as a bare field', (tester) async {
      await _expectHidden(tester, build());
      expect(await _height(tester, build(), hidden: true), await _height(tester, const FrostTextField(placeholder: 'Value')));
    });
  }

  testWidgets('a labelled field outside the scope still paints its label', (tester) async {
    await _height(tester, const FrostTextField(label: _name));
    expect(find.text(_name), findsOneWidget);
  });
}
