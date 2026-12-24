import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/navigation/toolbar_menu_button.dart';
import 'package:frost_ui/src/primitives/_focus_outline.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _label = 'Show others';
const _running = FrostActionState.running();

void main() {
  late ValueNotifier<FrostActionState> state;
  late int presses;
  setUp(() {
    state = ValueNotifier(FrostActionState.idle);
    presses = 0;
  });
  tearDown(() => state.dispose());

  Future<void> open(
    WidgetTester tester, {
    double width = 1000,
    double scale = 1,
    bool showsLabel = true,
    bool reduced = false,
    VoidCallback? onPressed,
    FrostToolbarPriority priority = FrostToolbarPriority.normal,
    int others = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      frostTestApp(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: reduced),
            child: FrostDefaultTabController(
              length: 2,
              child: Align(
                alignment: Alignment.topCenter,
                child: FrostContentColumn(
                  maxWidth: double.infinity,
                  child: ValueListenableBuilder(
                    valueListenable: state,
                    builder: (context, value, _) => FrostHeaderSections(
                      header: FrostPageHeader(
                        actions: [
                          FrostToolbarItem.action(
                            icon: testIcons.refresh,
                            label: _label,
                            showsLabel: showsLabel,
                            priority: priority,
                            state: value,
                            onPressed: onPressed ?? () => presses++,
                          ),
                          for (var i = 0; i < others; i++)
                            FrostToolbarItem.action(
                              icon: testIcons.filter,
                              label: 'Filter the list',
                              showsLabel: true,
                              onPressed: () {},
                            ),
                        ],
                      ),
                      tabs: const FrostTabBar(
                        scrollable: true,
                        tabs: [
                          FrostTab(label: 'For you'),
                          FrostTab(label: 'Popular'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder control() => find.byWidgetPredicate((w) => w is FrostToolbarControl && w.label == _label).hitTestable();
  Finder mark() => find.descendant(of: control(), matching: find.byType(FrostActivityIndicator));

  /// Whether the activity mark is what the icon's place shows.
  bool shows(WidgetTester tester) =>
      mark().evaluate().isNotEmpty && tester.widget<AnimatedOpacity>(find.ancestor(of: mark(), matching: find.byType(AnimatedOpacity)).first).opacity == 1;

  Future<void> run(WidgetTester tester, FrostActionState value) async {
    state.value = value;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 300));
  }

  for (final scale in [1.0, 1.3]) {
    for (final showsLabel in [true, false]) {
      for (final width in [1000.0, 420.0]) {
        testWidgets('running changes no rectangle of the row, scale=$scale label=$showsLabel width=$width', (tester) async {
          await open(tester, scale: scale, showsLabel: showsLabel, width: width, priority: FrostToolbarPriority.high);
          List<Rect> rects() => [
            tester.getRect(control()),
            tester.getRect(find.byType(FrostTabBar)),
            tester.getRect(find.byType(FrostPageHeader)),
            for (final element in find.byType(FrostToolbarControl).evaluate()) tester.getRect(find.byElementPredicate((e) => e == element)),
          ];
          final idle = rects();
          expect(shows(tester), isFalse);
          await run(tester, _running);
          expect(shows(tester), isTrue);
          expect(rects(), idle);
          await run(tester, FrostActionState.idle);
          expect(shows(tester), isFalse);
          expect(rects(), idle);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('the label stays while the mark takes the place of the icon', (tester) async {
    await open(tester);
    await run(tester, _running);
    final label = find.descendant(of: control(), matching: find.text(_label));
    final fades = tester.widgetList<AnimatedOpacity>(find.ancestor(of: label, matching: find.byType(AnimatedOpacity)));
    expect(fades.map((w) => w.opacity), everyElement(1));
    expect(tester.getRect(mark()).right, lessThan(tester.getRect(label).left));
  });

  testWidgets('presses do nothing while it runs', (tester) async {
    await open(tester);
    await tester.tap(control());
    expect(presses, 1);
    await run(tester, _running);
    await tester.tap(control());
    await tester.tap(control());
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(presses, 1);
    await run(tester, FrostActionState.idle);
    await tester.tap(control());
    expect(presses, 2);
  });

  for (final ended in [FrostActionState.idle, FrostActionState.succeeded(operation: Object()), FrostActionState.failed(operation: Object())]) {
    testWidgets('started by Enter it keeps the focus and its ring until it ends as ${ended.runtimeType}', (tester) async {
      await open(tester, onPressed: () => state.value = _running);
      final focus = Focus.of(tester.element(find.descendant(of: control(), matching: find.text(_label))));
      focus.requestFocus();
      await tester.pump();
      // The key makes the keyboard the current input, which shows the ring.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(state.value, _running);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(focus.hasPrimaryFocus, isTrue);
      expect(
        tester.widgetList<CustomPaint>(find.descendant(of: control(), matching: find.byType(CustomPaint))).map((w) => w.foregroundPainter),
        contains(isA<FrostFocusOutlinePainter>()),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await run(tester, ended);
      expect(focus.hasPrimaryFocus, isTrue);
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      expect(focus.hasPrimaryFocus, isTrue);
    });
  }

  testWidgets('it is announced as busy and unavailable, once', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    await run(tester, _running);
    final node = tester.getSemantics(control());
    expect(node, matchesSemantics(label: _label, value: 'L.loading', isButton: true, hasEnabledState: true, isEnabled: false, isLiveRegion: true));
    expect(find.bySemanticsLabel(_label), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('with reduced motion the mark still replaces the icon', (tester) async {
    await open(tester, reduced: true);
    await run(tester, _running);
    expect(shows(tester), isTrue);
  });

  testWidgets('a run that can be cancelled is cancelled by a press', (tester) async {
    var cancels = 0;
    await open(tester);
    await run(tester, FrostActionState.running(onCancel: () => cancels++));
    await tester.tap(control());
    expect((presses, cancels), (0, 1));
  });

  testWidgets('without a label the tooltip says Cancel while a press cancels', (tester) async {
    await open(tester, showsLabel: false, others: 0);
    String says() => tester
        .widget<FrostTooltip>(find.descendant(of: find.byType(FrostToolbarControl).hitTestable(), matching: find.byType(FrostTooltip)))
        .message;
    expect(says(), _label);
    await run(tester, FrostActionState.running(onCancel: () {}));
    expect(says(), 'L.cancel');
    await run(tester, FrostActionState.idle);
    expect(says(), _label);
  });

  testWidgets('in the overflow menu the entry is unavailable while it runs', (tester) async {
    await open(tester, width: 320, priority: FrostToolbarPriority.low, others: 8);
    expect(control(), findsNothing);
    Future<void> menu() async {
      await tester.tap(findFrostTooltip('L.more').hitTestable());
      await tester.pumpAndSettle();
    }

    await run(tester, _running);
    await menu();
    await tester.tap(find.text(_label).hitTestable());
    await tester.pumpAndSettle();
    expect(presses, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await run(tester, FrostActionState.idle);
    await menu();
    await tester.tap(find.text(_label).hitTestable());
    await tester.pumpAndSettle();
    expect(presses, 1);
  });
}
