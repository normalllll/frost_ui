import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _options = [
  FrostPickerOption(value: '', label: 'Vanilla', subtitle: 'No loader'),
  FrostPickerOption(value: 'fabric', label: 'Fabric', subtitle: 'Recommended 0.16.9'),
  FrostPickerOption(value: 'forge', label: 'Forge', subtitle: 'Recommended 54.1.0'),
  FrostPickerOption(value: 'neoforge', label: 'NeoForge', subtitle: 'Recommended 21.4.10'),
  FrostPickerOption(value: 'quilt', label: 'Quilt', subtitle: 'From 1.14'),
  FrostPickerOption(value: 'optifine', label: 'OptiFine', subtitle: 'HD U J3'),
  FrostPickerOption(value: 'legacyfabric', label: 'LegacyFabric', subtitle: 'Only for 1.3–1.13.2', enabled: false),
  FrostPickerOption(value: 'liteloader', label: 'LiteLoader', subtitle: 'Only for 1.5.2–1.12.2', enabled: false),
  FrostPickerOption(value: 'cleanroom', label: 'Cleanroom', subtitle: 'Only for 1.12.2'),
];

Future<ValueNotifier<String>> _pump(WidgetTester tester, {required double width, double scale = 1}) async {
  final value = ValueNotifier('forge');
  addTearDown(value.dispose);
  await tester.pumpWidget(
    frostTestApp(
      MediaQuery.withClampedTextScaling(
        minScaleFactor: scale,
        maxScaleFactor: scale,
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            child: SingleChildScrollView(
              child: ValueListenableBuilder(
                valueListenable: value,
                builder: (context, current, _) =>
                    FrostPicker<String>.cards(label: 'Loader', value: current, options: _options, onChanged: (next) => value.value = next),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return value;
}

Rect _card(WidgetTester tester, String label) => tester.getRect(find.ancestor(of: find.text(label), matching: find.byType(FrostClickSurface)).first);

void main() {
  testWidgets('nine cards lay out three to a row in a 520-wide column', (tester) async {
    await _pump(tester, width: 520);
    final tops = {for (final option in _options) _card(tester, option.label).top};
    expect(tops, hasLength(3));
    expect(_card(tester, 'Fabric').top, _card(tester, 'Vanilla').top);
    expect(_card(tester, 'Forge').top, _card(tester, 'Vanilla').top);
    expect(_card(tester, 'NeoForge').top, greaterThan(_card(tester, 'Vanilla').bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a 300-wide column at 2x text lays the cards out one to a row without overflow', (tester) async {
    await _pump(tester, width: 300, scale: 2);
    expect(tester.takeException(), isNull);
    final lefts = {for (final option in _options) _card(tester, option.label).left};
    expect(lefts, hasLength(1));
  });

  testWidgets('arrows move the selection over the enabled cards only', (tester) async {
    final value = await _pump(tester, width: 520);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(value.value, 'neoforge');
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    }
    await tester.pumpAndSettle();
    expect(value.value, 'optifine');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(value.value, 'cleanroom', reason: 'the disabled cards are skipped');
  });

  testWidgets('disabled cards keep their note in the semantics, and the selected card is checked', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, width: 520);
    final legacy = tester.getSemantics(find.ancestor(of: find.text('LegacyFabric'), matching: find.byType(Semantics)).first).getSemanticsData();
    expect(legacy.label, 'LegacyFabric');
    expect(legacy.value, 'Only for 1.3–1.13.2');
    expect(legacy.flagsCollection.isEnabled, Tristate.isFalse);
    final forge = tester.getSemantics(find.ancestor(of: find.text('Forge'), matching: find.byType(Semantics)).first).getSemanticsData();
    expect(forge.flagsCollection.isChecked, CheckedState.isTrue);
    expect(forge.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
    semantics.dispose();
  });
}
