import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/navigation/_navigation_tile.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _groups = [
  FrostSectionListGroup(caption: 'Watching', labels: ['Playback', 'Danmaku', 'Subtitles', 'SponsorBlock']),
  FrostSectionListGroup(labels: ['Content and filters', 'Appearance and navigation', 'Downloads', 'アカウントとプライバシー']),
  FrostSectionListGroup(labels: ['Backup', 'Help']),
];
final _labels = [for (final group in _groups) ...group.labels];

void main() {
  late ValueNotifier<int?> selected;
  late List<int> chosen;
  late ScrollController page;
  setUp(() {
    selected = ValueNotifier(0);
    chosen = [];
    page = ScrollController();
  });
  tearDown(() {
    selected.dispose();
    page.dispose();
  });

  /// The App follows a choice unless [follows] is false.
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1100, 860),
    double scale = 1,
    Brightness brightness = Brightness.light,
    bool follows = true,
    double width = 176,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await tester.pumpWidget(
      frostTestApp(
        brightness: brightness,
        Material(
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: SingleChildScrollView(
              controller: page,
              child: SizedBox(
                height: size.height + 400,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    height: size.height,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FrostButton(label: 'Before', onPressed: () {}),
                        SizedBox(
                          width: width,
                          child: ValueListenableBuilder(
                            valueListenable: selected,
                            builder: (context, value, _) => FrostSectionList(
                              groups: _groups,
                              selectedIndex: value,
                              onSelected: (index) {
                                chosen.add(index);
                                if (follows) selected.value = index;
                              },
                            ),
                          ),
                        ),
                        FrostButton(label: 'After', onPressed: () {}),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder name(int index) => find.byWidgetPredicate((widget) => widget is FrostNavigationTile && widget.label == _labels[index]);
  int? focused(WidgetTester tester) {
    final index = [for (var i = 0; i < _labels.length; i++) i].where((i) => tester.widget<FrostNavigationTile>(name(i)).focusNode!.hasFocus);
    return index.isEmpty ? null : index.single;
  }

  bool on(WidgetTester tester, String button) => Focus.of(tester.element(find.text(button))).hasFocus;
  Future<void> press(WidgetTester tester, LogicalKeyboardKey key, {bool shift = false}) async {
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pumpAndSettle();
  }

  for (final initial in [null, 0, 5]) {
    testWidgets('Tab enters on the selected name, or the first, and leaves at once; selected=$initial', (tester) async {
      selected.value = initial;
      await open(tester);
      await press(tester, LogicalKeyboardKey.tab);
      expect(on(tester, 'Before'), isTrue);
      await press(tester, LogicalKeyboardKey.tab);
      expect(focused(tester), initial ?? 0);
      await press(tester, LogicalKeyboardKey.tab);
      expect(on(tester, 'After'), isTrue);
      await press(tester, LogicalKeyboardKey.tab, shift: true);
      expect(focused(tester), initial ?? 0);
      await press(tester, LogicalKeyboardKey.tab, shift: true);
      expect(on(tester, 'Before'), isTrue);
      expect(chosen, isEmpty);
    });
  }

  testWidgets('Up, Down, Home and End move to a name and choose it, stopping at the ends', (tester) async {
    await open(tester);
    tester.widget<FrostNavigationTile>(name(0)).focusNode!.requestFocus();
    await tester.pump();
    for (final (key, index) in [
      (LogicalKeyboardKey.arrowUp, 0),
      (LogicalKeyboardKey.arrowDown, 1),
      (LogicalKeyboardKey.arrowDown, 2),
      (LogicalKeyboardKey.arrowUp, 1),
      (LogicalKeyboardKey.end, 9),
      (LogicalKeyboardKey.arrowDown, 9),
      (LogicalKeyboardKey.arrowLeft, 9),
      (LogicalKeyboardKey.arrowRight, 9),
      (LogicalKeyboardKey.home, 0),
    ]) {
      await press(tester, key);
      expect(focused(tester), index, reason: key.keyLabel);
      expect(selected.value, index);
    }
    expect(chosen, [1, 2, 1, 9, 0]);
    await press(tester, LogicalKeyboardKey.enter);
    expect(chosen.last, 0);
    expect(chosen, hasLength(6));
  });

  testWidgets('choosing the selected name again is heard', (tester) async {
    await open(tester);
    await tester.tap(name(3));
    await tester.tap(name(3));
    expect(chosen, [3, 3]);
  });

  testWidgets('a selection from outside moves the mark, not the focus, and is not reported', (tester) async {
    await open(tester);
    tester.widget<FrostNavigationTile>(name(0)).focusNode!.requestFocus();
    await tester.pump();
    selected.value = 4;
    await tester.pumpAndSettle();
    expect(tester.widget<FrostNavigationTile>(name(4)).selected, isTrue);
    expect(tester.widget<FrostNavigationTile>(name(0)).selected, isFalse);
    expect(focused(tester), 0);
    expect(chosen, isEmpty);
    // The keys go on from the focused name.
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(chosen, [1]);
    selected.value = null;
    await tester.pumpAndSettle();
    expect(tester.widgetList<FrostNavigationTile>(find.byType(FrostNavigationTile)).any((tile) => tile.selected), isFalse);
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final height in [860.0, 480.0]) {
        testWidgets('every name can be reached and is kept in view, ${brightness.name} scale=$scale height=$height', (tester) async {
          await open(tester, size: Size(1100, height), scale: scale, brightness: brightness);
          final view = tester.getRect(find.byType(FrostSectionList));
          expect(view.height, lessThanOrEqualTo(height));
          void expectShown(int index) {
            final rect = tester.getRect(name(index));
            expect(rect.top >= view.top && rect.bottom <= view.bottom, isTrue, reason: '$index at $rect in $view');
          }

          for (final index in [9, 4, 0, 7]) {
            selected.value = index;
            await tester.pumpAndSettle();
            expectShown(index);
          }
          tester.widget<FrostNavigationTile>(name(7)).focusNode!.requestFocus();
          await tester.pump();
          await press(tester, LogicalKeyboardKey.end);
          expectShown(9);
          await press(tester, LogicalKeyboardKey.home);
          expectShown(0);
          expect(page.offset, 0);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('the name the keys moved to stays in view while the selection follows behind', (tester) async {
    await open(tester, size: const Size(1100, 480), scale: 2, follows: false);
    tester.widget<FrostNavigationTile>(name(0)).focusNode!.requestFocus();
    await tester.pump();
    await press(tester, LogicalKeyboardKey.end);
    for (var index = 1; index < 9; index++) {
      selected.value = index;
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getRect(name(9)).bottom, lessThanOrEqualTo(480));
    }
    // A pointer elsewhere ends the keyboard's hold with the focus.
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    selected.value = 0;
    await tester.pumpAndSettle();
    expect(tester.getRect(name(0)).top, greaterThanOrEqualTo(0));
  });

  testWidgets('a wheel or a click takes the column over from the keys, with the focus still in it', (tester) async {
    await open(tester, size: const Size(1100, 480), scale: 2);
    tester.widget<FrostNavigationTile>(name(0)).focusNode!.requestFocus();
    await tester.pump();
    final view = tester.getRect(find.byType(FrostSectionList));
    void expectShown(int index) {
      final rect = tester.getRect(name(index));
      expect(rect.top >= view.top && rect.bottom <= view.bottom, isTrue, reason: '$index at $rect in $view');
    }

    Future<void> wheel(double by) async {
      final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(view.center);
      await tester.sendEventToBinding(mouse.scroll(Offset(0, by)));
      await tester.pumpAndSettle();
    }

    await press(tester, LogicalKeyboardKey.end);
    await wheel(-2000);
    expectShown(0);
    await tester.tap(name(0));
    await tester.pumpAndSettle();
    expect(selected.value, 0);
    expect(focused(tester), 0);
    expectShown(0);
    // The page goes on scrolling and moves the mark.
    for (final index in [1, 5, 8, 3, 0]) {
      selected.value = index;
      await tester.pumpAndSettle();
      expectShown(index);
    }
    // Without a click: the wheel alone ends the hold.
    await press(tester, LogicalKeyboardKey.end);
    expectShown(9);
    await wheel(-2000);
    selected.value = 1;
    await tester.pumpAndSettle();
    expectShown(1);
  });

  testWidgets('a name cut short shows whole in a tooltip, one that fits has none', (tester) async {
    await open(tester, scale: 1.3);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: tester.getCenter(name(0)));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Playback'), findsOneWidget);
    await mouse.moveTo(tester.getCenter(name(5)));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Appearance and navigation'), findsNWidgets(2));
  });

  testWidgets('each name is read once with its state; a caption is a heading', (tester) async {
    final semantics = tester.ensureSemantics();
    selected.value = 1;
    await open(tester);
    for (final (index, label) in _labels.indexed) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(label)),
        isSemantics(label: label, isSelected: index == 1, hasSelectedState: true, isButton: true, hasTapAction: true),
      );
    }
    expect(tester.getSemantics(find.bySemanticsLabel('Watching')), isSemantics(label: 'Watching', isHeader: true, hasTapAction: false, isButton: false));
    semantics.dispose();
  });
}
