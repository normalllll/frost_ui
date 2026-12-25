import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _primary = ValueKey('primary'), _secondary = ValueKey('secondary');

class _Pane extends StatefulWidget {
  const _Pane({super.key});
  @override
  State<_Pane> createState() => _PaneState();
}

class _PaneState extends State<_Pane> {
  @override
  Widget build(BuildContext context) => ListView(
    children: [
      const FrostTextField(),
      for (var i = 0; i < 40; i++) SizedBox(height: 40, child: Text('row $i')),
    ],
  );
}

void main() {
  late ValueNotifier<double> width;
  setUp(() => width = ValueNotifier(900));
  tearDown(() => width.dispose());

  Future<void> open(
    WidgetTester tester, {
    double dpr = 1,
    double scale = 1,
    bool showsDivider = false,
    bool detail = true,
    double? minimumSecondaryWidth,
    double initial = 320,
    TextDirection direction = TextDirection.ltr,
    ValueChanged<double>? onWidth,
  }) async {
    tester.view
      ..devicePixelRatio = dpr
      ..physicalSize = Size(1600 * dpr, 800 * dpr);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      frostTestApp(
        MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: Directionality(
            textDirection: direction,
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ValueListenableBuilder(
                valueListenable: width,
                builder: (context, value, _) => SizedBox(
                  width: value,
                  height: 700,
                  child: FrostSplitView(
                    key: const ValueKey('split'),
                    primary: const _Pane(key: _primary),
                    secondary: detail ? const _Pane(key: _secondary) : null,
                    onCloseSecondary: () {},
                    initialPrimaryWidth: initial,
                    onPrimaryWidthChanged: onWidth,
                    showsDivider: showsDivider,
                    minimumSecondaryWidth: minimumSecondaryWidth ?? 240,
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

  Rect primary(WidgetTester tester) => tester.getRect(find.byKey(_primary));
  Rect secondary(WidgetTester tester) => tester.getRect(find.byKey(_secondary));
  Finder handle() => find.byWidgetPredicate((widget) => widget is MouseRegion && widget.cursor == SystemMouseCursors.resizeLeftRight);

  for (final dpr in [1.0, 1.25, 1.5]) {
    for (final direction in TextDirection.values) {
      testWidgets('without the divider the panes meet on a physical pixel at $dpr, ${direction.name}', (tester) async {
        for (final initial in [320.0, 317.3, 301.7]) {
          await tester.pumpWidget(const SizedBox());
          await open(tester, dpr: dpr, direction: direction, initial: initial);
          final first = primary(tester), second = secondary(tester);
          final seam = direction == TextDirection.ltr ? (first.right, second.left) : (second.right, first.left);
          expect(seam.$1, moreOrLessEquals(seam.$2, epsilon: .001));
          expect(first.width * dpr, moreOrLessEquals((first.width * dpr).roundToDouble(), epsilon: .001));
          expect(first.width, moreOrLessEquals(initial, epsilon: 1 / dpr));
          expect(find.descendant(of: find.byType(FrostSplitView), matching: find.byType(FrostDivider)), findsNothing);
          expect(tester.getRect(handle()).center.dx, moreOrLessEquals(seam.$1, epsilon: .001));
        }
      });
    }
  }

  testWidgets('without the divider the seam resizes by pointer, keyboard and semantics', (tester) async {
    final commits = <double>[];
    await open(tester, onWidth: commits.add);
    await tester.drag(handle(), const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(primary(tester).width, 360);
    Focus.of(tester.element(handle())).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(primary(tester).width, 344);
    tester.widget<Semantics>(find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.value == '344')).properties.onIncrease!();
    await tester.pumpAndSettle();
    expect(primary(tester).width, 360);
    expect(commits, [360, 344, 360]);
  });

  for (final showsDivider in [true, false]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('two panes never give the second less than its minimum, divider=$showsDivider scale=$scale', (tester) async {
        await open(tester, minimumSecondaryWidth: 440, showsDivider: showsDivider, scale: scale);
        final line = showsDivider ? 1.0 : 0.0;
        for (var at = 560.0; at <= 1400; at += 20) {
          width.value = at;
          await tester.pumpAndSettle();
          if (at < 680 + line) {
            // One pane: the open secondary covers the primary.
            expect(secondary(tester).width, at, reason: '$at');
            expect(find.byKey(_primary).hitTestable(), findsNothing);
          } else {
            expect(secondary(tester).width, greaterThanOrEqualTo(440), reason: '$at');
            expect(primary(tester).width, inInclusiveRange(240, 320));
            expect(primary(tester).width + line + secondary(tester).width, moreOrLessEquals(at));
          }
        }
        expect(primary(tester).width, 320);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('crossing the threshold keeps State, scroll and focus, and the requested width returns', (tester) async {
    await open(tester, minimumSecondaryWidth: 440, initial: 360);
    final states = [tester.state(find.byKey(_primary)), tester.state(find.byKey(_secondary))];
    final field = find.descendant(of: find.byKey(_secondary), matching: find.byType(EditableText));
    await tester.tap(field);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus;
    ScrollPosition scroll(ValueKey<String> pane) => tester
        .state<ScrollableState>(find.descendant(of: find.byKey(pane, skipOffstage: false), matching: find.byType(Scrollable, skipOffstage: false)).first)
        .position;
    scroll(_primary).jumpTo(200);
    for (final at in [660.0, 700.0, 640.0, 900.0]) {
      width.value = at;
      await tester.pumpAndSettle();
      expect(tester.state(find.byKey(_primary, skipOffstage: false)), same(states[0]));
      expect(tester.state(find.byKey(_secondary)), same(states[1]));
      expect(scroll(_primary).pixels, 200);
      expect(FocusManager.instance.primaryFocus, same(focused), reason: '$at');
    }
    // A focused field scrolls itself into view, so the scroll is read without one.
    focused!.unfocus();
    scroll(_secondary).jumpTo(300);
    for (final at in [660.0, 900.0]) {
      width.value = at;
      await tester.pumpAndSettle();
      expect(scroll(_secondary).pixels, 300);
    }
    expect(primary(tester).width, 360);
  });

  for (final pane in [_primary, _secondary]) {
    testWidgets('by default the ${pane.value} pane keeps the focus where it stays in view', (tester) async {
      await open(tester, showsDivider: true);
      final field = find.descendant(of: find.byKey(pane), matching: find.byType(EditableText));
      await tester.tap(field);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus!;
      width.value = 599;
      await tester.pumpAndSettle();
      // The open detail covers the primary, which must not take keys there.
      expect(focused.hasPrimaryFocus, pane == _secondary);
      if (pane == _primary) return;
      width.value = 900;
      await tester.pumpAndSettle();
      expect(focused.hasPrimaryFocus, isTrue);
    });
  }

  testWidgets('without a detail the primary keeps the focus both ways', (tester) async {
    await open(tester, showsDivider: true, detail: false);
    await tester.tap(find.byType(EditableText));
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus!;
    for (final at in [599.0, 900.0, 599.0]) {
      width.value = at;
      await tester.pumpAndSettle();
      expect(focused.hasPrimaryFocus, isTrue, reason: '$at');
    }
  });

  testWidgets('by default the view has two panes from 600 with a line between them', (tester) async {
    await open(tester, showsDivider: true);
    width.value = 600;
    await tester.pumpAndSettle();
    expect(primary(tester).width, 320);
    expect(secondary(tester).left - primary(tester).right, 1);
    width.value = 599;
    await tester.pumpAndSettle();
    expect(secondary(tester).width, 599);
  });
}
