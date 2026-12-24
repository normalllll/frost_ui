import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/motion/_material_reveal.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// A row with a text field in its middle and one action that can go away.
class _SearchRow extends StatefulWidget {
  const _SearchRow({required this.header, required this.controller, required this.focusNode, required this.reduced, super.key});
  final bool header, reduced;
  final TextEditingController controller;
  final FocusNode focusNode;
  @override
  State<_SearchRow> createState() => _SearchRowState();
}

class _SearchRowState extends State<_SearchRow> {
  bool selectable = true;
  double width = 700;
  void change({bool? selectable, double? width}) => setState(() {
    this.selectable = selectable ?? this.selectable;
    this.width = width ?? this.width;
  });

  @override
  Widget build(BuildContext context) {
    const title = FrostText('History');
    final field = FrostTextField(controller: widget.controller, focusNode: widget.focusNode);
    final actions = [
      if (selectable) FrostToolbarItem.action(icon: testIcons.check, label: 'Select', showsLabel: true, onPressed: () {}),
      FrostToolbarItem.action(icon: testIcons.delete, label: 'Clear history', showsLabel: true, onPressed: () {}),
    ];
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: widget.reduced),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: widget.header ? FrostPageHeader(title: title, middle: field, actions: actions) : FrostToolbar(title: title, middle: field, trailing: actions),
        ),
      ),
    );
  }
}

typedef _Opened = ({_SearchRowState row, TextEditingController controller, FocusNode focusNode});

void main() {
  final crossfade = find.descendant(of: find.byType(FrostToolbar), matching: find.byType(FrostLayoutCrossfade)).first;

  bool outgoingShown(WidgetTester tester) {
    var found = false;
    expect(
      tester.renderObject<RenderCustomPaint>(find.descendant(of: crossfade, matching: find.byType(CustomPaint)).first),
      paints..everything((method, _) {
        found = found || method == #drawImageRect;
        return true;
      }),
    );
    return found;
  }

  double incoming(WidgetTester tester) =>
      tester.widget<FrostMaterialRevealTransition>(find.descendant(of: crossfade, matching: find.byType(FrostMaterialRevealTransition)).first).opacity.value;

  Future<_Opened> open(WidgetTester tester, {bool header = true, bool focused = true, bool reduced = false}) async {
    final controller = TextEditingController(text: 'nothing matches'), focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);
    final key = GlobalKey<_SearchRowState>();
    await tester.pumpWidget(frostTestApp(_SearchRow(key: key, header: header, controller: controller, focusNode: focusNode, reduced: reduced)));
    if (focused) {
      await tester.tap(find.byType(EditableText));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.hasAnyClients, isTrue);
    }
    return (row: key.currentState!, controller: controller, focusNode: focusNode);
  }

  for (final header in [true, false]) {
    for (final (name, change) in [
      ('an action leaves', (_SearchRowState row) => row.change(selectable: false)),
      ('the row narrows into another layout', (_SearchRowState row) => row.change(width: 380)),
    ]) {
      testWidgets('a field being edited in a ${header ? 'page header' : 'toolbar'} keeps editing while $name', (tester) async {
        final (:row, :controller, :focusNode) = await open(tester, header: header);
        const editing = TextEditingValue(
          text: 'nothing matches',
          selection: TextSelection(baseOffset: 8, extentOffset: 12),
          composing: TextRange(start: 8, end: 15),
        );
        tester.testTextInput.updateEditingValue(editing);
        await tester.pump();
        final state = tester.state<EditableTextState>(find.byType(EditableText)), before = tester.getRect(find.byType(EditableText));

        tester.testTextInput.log.clear();
        change(row);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.byType(EditableText)), isNot(before));
        expect(outgoingShown(tester), isTrue);
        expect(incoming(tester), 0);

        // The input method stays connected and hears of the new place once,
        // from the presented frame and not from the capture.
        final calls = tester.testTextInput.log;
        expect(calls.map((call) => call.method), isNot(contains('TextInput.clearClient')));
        final sent = calls.where((call) => call.method == 'TextInput.setEditableSizeAndTransform').single.arguments as Map<Object?, Object?>;
        expect(Size(sent['width']! as double, sent['height']! as double), state.renderEditable.size);
        expect(
          MatrixUtils.transformPoint(Matrix4.fromList((sent['transform']! as List).cast<double>()), Offset.zero),
          state.renderEditable.localToGlobal(Offset.zero),
        );

        expect(tester.state(find.byType(EditableText)), same(state));
        expect(focusNode.hasPrimaryFocus, isTrue);
        expect(controller.value, editing);
        tester.testTextInput.updateEditingValue(const TextEditingValue(text: 'typed', selection: TextSelection.collapsed(offset: 5)));
        await tester.pumpAndSettle();
        expect(controller.text, 'typed');
        expect(outgoingShown(tester), isFalse);
        expect(incoming(tester), 1);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final header in [true, false]) {
    testWidgets('submitting a search that takes an icon action away keeps the ${header ? 'page header' : 'toolbar'} field editing', (tester) async {
      tester.view.physicalSize = const Size(1147, 717);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = TextEditingController(text: 'nothing matches'), focusNode = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focusNode.dispose);
      var empty = false;
      await tester.pumpWidget(
        frostTestApp(
          density: FrostDensity.compact,
          StatefulBuilder(
            builder: (_, setState) {
              const title = FrostText('History');
              final field = FrostSearchInput(
                controller: controller,
                focusNode: focusNode,
                placeholder: 'Search',
                onSubmitted: (_) => setState(() => empty = true),
              );
              final actions = [
                if (!empty) FrostToolbarItem.action(icon: testIcons.check, label: 'Select', onPressed: () {}),
                FrostToolbarItem.menu(
                  label: 'Options',
                  icon: testIcons.more,
                  showsLabel: false,
                  entries: [FrostMenuAction('Pause', onSelected: () {})],
                ),
              ];
              return Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 900,
                  child: header ? FrostPageHeader(title: title, middle: field, actions: actions) : FrostToolbar(title: title, middle: field, trailing: actions),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(find.byType(EditableText));
      await tester.pumpAndSettle();
      final state = tester.state(find.byType(EditableText)), before = controller.value;

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(empty, isTrue);
      expect(outgoingShown(tester), isTrue);
      expect(tester.state(find.byType(EditableText)), same(state));
      expect(focusNode.hasPrimaryFocus, isTrue);
      expect(tester.testTextInput.hasAnyClients, isTrue);
      expect(controller.value, before);
      tester.testTextInput.updateEditingValue(const TextEditingValue(text: 'typed', selection: TextSelection.collapsed(offset: 5)));
      await tester.pumpAndSettle();
      expect(controller.text, 'typed');
      expect(outgoingShown(tester), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a field being edited survives layouts that change during the fade', (tester) async {
    final (:row, :controller, :focusNode) = await open(tester);
    for (final (selectable, width) in [(false, 700.0), (true, 700.0), (true, 380.0), (true, 700.0)]) {
      row.change(selectable: selectable, width: width);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(outgoingShown(tester), isTrue);
      await tester.pump(const Duration(milliseconds: 160));
    }
    expect(focusNode.hasPrimaryFocus, isTrue);
    expect(controller.text, 'nothing matches');
    await tester.pumpAndSettle();
    expect(outgoingShown(tester), isFalse);

    // Leaving in the middle of a fade.
    row.change(selectable: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('a field being edited follows a layout change at once with reduced motion', (tester) async {
    final (:row, controller: _, :focusNode) = await open(tester, reduced: true);
    row.change(selectable: false);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(outgoingShown(tester), isFalse);
    expect(incoming(tester), 1);
    expect(focusNode.hasPrimaryFocus, isTrue);
  });

  testWidgets('a field that is not being edited fades the same way', (tester) async {
    final (:row, controller: _, :focusNode) = await open(tester, focused: false);
    row.change(selectable: false);
    await tester.pump();
    expect(outgoingShown(tester), isTrue);
    expect(incoming(tester), 0);
    await tester.pumpAndSettle();
    expect(outgoingShown(tester), isFalse);
    expect(focusNode.hasFocus, isFalse);
    expect(tester.takeException(), isNull);
  });
}
