import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _options = [
  FrostPickerOption(value: 'blur', label: 'Blur'),
  FrostPickerOption(value: 'mica', label: 'Mica'),
  FrostPickerOption(value: 'off', label: 'Off'),
];

Future<void> _pump(WidgetTester tester, {required Brightness brightness, required bool material}) async {
  Widget controls = Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FrostPicker.segmented(options: _options, value: 'mica', onChanged: (_) {}, label: 'Background'),
        FrostSwitch(value: true, onChanged: (_) {}, semanticLabel: 'Toggle'),
      ],
    ),
  );
  if (material) controls = FrostWindowCaptionScope(systemBackdropActive: true, child: controls);
  await tester.pumpWidget(frostTestApp(controls, brightness: brightness));
  await tester.pumpAndSettle();
}

// The segmented thumb: over the track, the first box about one segment wide.
ShapeDecoration _segmentThumb(WidgetTester tester) {
  final picker = find.byType(FrostPicker<String>);
  final boxes = find.descendant(of: picker, matching: find.byWidgetPredicate((widget) => widget is DecoratedBox && widget.decoration is ShapeDecoration));
  final track = tester.getSize(boxes.first).width;
  final thumb = boxes.evaluate().firstWhere((element) => element.size!.width < track / 2);
  expect(tester.getRect(find.byWidget(thumb.widget)).center.dx, closeTo(tester.getCenter(find.text('Mica')).dx, 1));
  return (thumb.widget as DecoratedBox).decoration as ShapeDecoration;
}

List<BoxShadow>? _switchThumbShadow(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(find.descendant(of: find.byType(FrostSwitch), matching: find.byType(DecoratedBox)))
    .map((box) => box.decoration)
    .whereType<BoxDecoration>()
    .firstWhere((decoration) => decoration.color == const Color(0xFFFFFFFF))
    .boxShadow;

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('over a system material control thumbs are translucent ink without soft shadows, ${brightness.name}', (tester) async {
      await _pump(tester, brightness: brightness, material: true);
      final thumb = _segmentThumb(tester);
      expect(thumb.color!.a, lessThan(1), reason: 'an opaque thumb on a translucent track can turn darker than the track on screen');
      expect(thumb.shadows, isNull);
      expect(_switchThumbShadow(tester), isNull);
    });

    testWidgets('over an opaque window control thumbs keep their fill and shadow, ${brightness.name}', (tester) async {
      await _pump(tester, brightness: brightness, material: false);
      final thumb = _segmentThumb(tester);
      expect(thumb.color!.a, 1);
      expect(thumb.shadows, isNotEmpty);
      expect(_switchThumbShadow(tester), isNotEmpty);
    });
  }
}
