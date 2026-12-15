import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/navigation/_navigation_tile.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _labels = ['Pack file', 'Address', 'Game folder', 'Other launchers'];

Finder _row(String label) => find.byWidgetPredicate((w) => w is FrostNavigationTile && w.label == label);
Finder get _panel => find.ancestor(of: find.byType(FrostDialogSections), matching: find.byType(FrostDialog));

class _Host extends StatefulWidget {
  const _Host();
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  var _selected = 0;
  @override
  Widget build(BuildContext context) => FrostDialog(
    title: 'Import',
    size: FrostDialogSize.wide,
    showsCloseButton: true,
    scrollable: false,
    actions: const [
      FrostDialogAction<void>(label: 'Cancel', role: FrostButtonRole.cancel),
      FrostDialogAction<void>(label: 'Continue', isDefault: true),
    ],
    content: FrostDialogSections(
      label: 'Source',
      labels: _labels,
      icons: [testIcons.add, testIcons.search, testIcons.image, testIcons.more],
      selectedIndex: _selected,
      onSelected: (index) => setState(() => _selected = index),
      sectionBuilder: (context, index) => ListView(
        children: [
          FrostText('Section ${_labels[index]}'),
          FrostTextField(key: ValueKey('field $index'), label: 'Value ${_labels[index]}'),
        ],
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester, Size size, {double scale = 1}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    frostTestApp(
      MediaQuery.withClampedTextScaling(
        minScaleFactor: scale,
        maxScaleFactor: scale,
        child: Builder(
          builder: (context) => Center(
            child: FrostButton(
              label: 'Open',
              onPressed: () => showFrostDialog<void>(context: context, builder: (_) => const _Host()),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a wide dialog puts the sections in a column beside the selected one and switches without resizing', (tester) async {
    await _open(tester, const Size(1147, 717));
    final first = tester.getRect(_row('Pack file'));
    final section = tester.getRect(find.text('Section Pack file'));
    expect(first.right, lessThan(section.left));
    expect(tester.getRect(_row('Address')).top, greaterThan(first.bottom - 1));
    final dialog = tester.getRect(_panel);

    await tester.enterText(find.byKey(const ValueKey('field 0')), 'modpack.zip');
    await tester.tap(_row('Game folder'));
    await tester.pumpAndSettle();
    expect(find.text('Section Game folder'), findsOneWidget);
    expect(find.text('Section Pack file').hitTestable(), findsNothing);
    expect(tester.getRect(_panel), dialog);

    await tester.tap(_row('Pack file'));
    await tester.pumpAndSettle();
    expect(find.text('modpack.zip'), findsOneWidget, reason: 'a visited section keeps what was entered');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Up and Down move focus between the section rows', (tester) async {
    await _open(tester, const Size(1147, 717));
    final nodes = [for (final label in _labels) tester.widget<FrostNavigationTile>(_row(label)).focusNode!];
    nodes[0].requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(nodes[1].hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(nodes[3].hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(nodes[2].hasFocus, isTrue);
  });

  testWidgets('a narrow window at 2x text folds the sections into a picker that reaches every one, without overflow', (tester) async {
    await _open(tester, const Size(720, 717), scale: 2);
    expect(tester.takeException(), isNull);
    expect(_row('Pack file'), findsNothing);
    final picker = find.byType(FrostPicker<int>);
    expect(picker, findsOneWidget);
    for (final label in _labels.skip(1)) {
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(find.text('Section $label'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
