import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/navigation/_navigation_tile.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _labels = ['Appearance', 'Accounts', 'About'];
const _field = Key('search');
const _results = Key('results');

Finder _tile(String label) => find.byWidgetPredicate((w) => w is FrostNavigationTile && w.label == label);

Future<void> _pump(WidgetTester tester, {required Size size, bool search = true, bool results = false, int selected = 1}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    frostTestApp(
      FrostSettingsSections(
        labels: _labels,
        selectedIndex: selected,
        onSelected: (_) {},
        search: search ? const SizedBox(key: _field, height: 36) : null,
        searchResults: results ? const ColoredBox(key: _results, color: Color(0x00000000), child: SizedBox.expand()) : null,
        sectionBuilder: (context, index) => ListView(children: [FrostContentColumn(child: Text('Section ${_labels[index]}'))]),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<String> _selectedTiles(WidgetTester tester) => [
  for (final label in _labels)
    if (tester.getSemantics(_tile(label)).getSemanticsData().flagsCollection.isSelected == Tristate.isTrue) label,
];

void main() {
  const wide = Size(1147, 717), narrow = Size(560, 900);

  testWidgets('a wide layout puts the search field above the first category on the row insets', (tester) async {
    await _pump(tester, size: wide, search: false);
    final firstWithout = tester.getRect(_tile('Appearance'));
    final sectionWithout = tester.getRect(find.text('Section Accounts'));

    await _pump(tester, size: wide);
    final field = tester.getRect(find.byKey(_field));
    final first = tester.getRect(_tile('Appearance'));
    expect(field.left, first.left);
    expect(field.right, first.right);
    expect(field.top, firstWithout.top);
    expect(first.top, field.bottom + FrostGap.related);
    // The section's first row keeps its place, level with the field.
    expect(tester.getRect(find.text('Section Accounts')).top, sectionWithout.top);
  });

  testWidgets('results take the section pane, no category is selected, and the category returns without them', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, size: wide, results: true);
    expect(find.byKey(_results), findsOneWidget);
    expect(find.text('Section Accounts'), findsNothing);
    expect(_selectedTiles(tester), isEmpty);

    await _pump(tester, size: wide);
    expect(find.byKey(_results), findsNothing);
    expect(find.text('Section Accounts'), findsOneWidget);
    expect(_selectedTiles(tester), ['Accounts']);
    semantics.dispose();
  });

  testWidgets('a narrow layout shows the field at the top of the category list page, and results in place of the list', (tester) async {
    await _pump(tester, size: narrow);
    final field = tester.getRect(find.byKey(_field));
    expect(field.bottom, lessThan(tester.getRect(_tile('Appearance')).top));
    expect(field.left, tester.getRect(_tile('Appearance')).left);

    await _pump(tester, size: narrow, results: true);
    expect(find.byKey(_field), findsOneWidget);
    expect(find.byKey(_results), findsOneWidget);
    expect(_tile('Appearance'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
