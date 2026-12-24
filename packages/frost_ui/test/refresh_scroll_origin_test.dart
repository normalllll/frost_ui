import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/feedback/_pull_refresh.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

// Which scrolls are a pull: only a drag that starts at the top begins one, and
// only lifting it refreshes. Everything runs through real scroll positions.
void main() {
  for (final nested in [false, true]) {
    group(nested ? 'in a nested scroll view' : 'in a plain scroll view', () {
      testWidgets('jumpTo the top is not a pull', (tester) async {
        final page = await _Page.mount(tester, nested: nested);
        page.position.jumpTo(900);
        await tester.pump();
        page.position.jumpTo(0);
        await _frames(tester);
        page.expectAtRest(tester);
      });

      testWidgets('animateTo the top is not a pull', (tester) async {
        final page = await _Page.mount(tester, nested: nested);
        page.position.jumpTo(900);
        await tester.pump();
        unawaited(page.position.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut));
        await _frames(tester);
        expect(page.position.pixels, 0);
        page.expectAtRest(tester);
      });

      testWidgets('a wheel to the top and past it is not a pull', (tester) async {
        final page = await _Page.mount(tester, nested: nested);
        page.position.jumpTo(300);
        await tester.pump();
        for (final notch in [-300.0, -300.0, -300.0]) {
          await tester.sendEventToBinding(PointerScrollEvent(position: _middle, scrollDelta: Offset(0, notch)));
          await tester.pump();
        }
        await _frames(tester);
        expect(page.position.pixels, 0);
        page.expectAtRest(tester);
      });

      testWidgets('coasting into the top is not a pull', (tester) async {
        final page = await _Page.mount(tester, nested: nested);
        page.position.jumpTo(500);
        await tester.pump();
        await tester.flingFrom(_middle, const Offset(0, 200), 4000);
        await _frames(tester, 200);
        expect(page.position.pixels, 0);
        page.expectAtRest(tester);
      });

      testWidgets('a drag after the way back to the top pulls and refreshes once', (tester) async {
        final page = await _Page.mount(tester, nested: nested);
        page.position.jumpTo(900);
        await tester.pump();
        page.position.jumpTo(0);
        await tester.pump();
        final gesture = await _press(tester);
        await _drag(tester, gesture, 240);
        expect(page.value(tester).phase, FrostPullRefreshPhase.armed);
        await gesture.up();
        await _frames(tester);
        expect(page.calls, 1);
        expect(page.value(tester).phase, FrostPullRefreshPhase.refreshing);
      });

      testWidgets('a trackpad pulls, and lifting refreshes', (tester) async {
        final page = await _Page.mount(tester, nested: nested);
        final gesture = await tester.createGesture(kind: PointerDeviceKind.trackpad);
        await gesture.panZoomStart(_middle);
        for (final pan in [30.0, 120.0, 260.0]) {
          await gesture.panZoomUpdate(_middle, pan: Offset(0, pan));
          await tester.pump();
        }
        expect(page.value(tester).phase, FrostPullRefreshPhase.armed);
        await gesture.panZoomEnd();
        await _frames(tester);
        expect(page.calls, 1);
      });
    });
  }

  testWidgets('jumping between places near the top never pulls', (tester) async {
    final page = await _Page.mount(tester);
    for (final place in [10.0, 0.0, 200.0, 0.0, 900.0, 0.0]) {
      page.position.jumpTo(place);
      await tester.pump();
      expect(page.value(tester).phase, FrostPullRefreshPhase.idle);
    }
    await _frames(tester);
    page.expectAtRest(tester);
  });

  testWidgets('a drag that takes over animateTo below the top scrolls, and the next one pulls', (tester) async {
    final page = await _Page.mount(tester);
    page.position.jumpTo(900);
    await tester.pump();
    unawaited(page.position.animateTo(0, duration: const Duration(seconds: 1), curve: Curves.linear));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    var gesture = await _press(tester);
    final taken = page.position.pixels;
    expect(taken, inInclusiveRange(300, 600));
    await _drag(tester, gesture, 40);
    expect(page.position.pixels, closeTo(taken - 40, .01));
    await _drag(tester, gesture, 1200);
    await gesture.up();
    await _frames(tester);
    page.expectAtRest(tester);

    gesture = await _press(tester);
    await _drag(tester, gesture, 240);
    await gesture.up();
    await _frames(tester);
    expect(page.calls, 1);
  });

  group('while the finger holds an armed pull,', () {
    for (final (name, scroll) in <(String, void Function(ScrollPosition))>[
      ('jumpTo', (position) => position.jumpTo(400)),
      ('animateTo', (position) => unawaited(position.animateTo(400, duration: const Duration(milliseconds: 200), curve: Curves.linear))),
      ('jumpTo the top it is at', (position) => position.jumpTo(0)),
    ]) {
      testWidgets('$name ends it without a refresh', (tester) async {
        final page = await _Page.mount(tester);
        final gesture = await _press(tester);
        await _drag(tester, gesture, 240);
        expect(page.value(tester).phase, FrostPullRefreshPhase.armed);
        scroll(page.position);
        await _frames(tester);
        page.expectAtRest(tester);
        await gesture.up();
        await _frames(tester);
        page.expectAtRest(tester);
      });
    }

    testWidgets('a cancelled pointer ends it without a refresh', (tester) async {
      final page = await _Page.mount(tester);
      final gesture = await _press(tester);
      await _drag(tester, gesture, 240);
      await gesture.cancel();
      await _frames(tester);
      page.expectAtRest(tester);
    });

    testWidgets('lifting with the finger moving up still refreshes', (tester) async {
      final page = await _Page.mount(tester);
      final gesture = await _press(tester);
      await _drag(tester, gesture, 240);
      for (var i = 1; i <= 5; i++) {
        await gesture.moveBy(const Offset(0, -5), timeStamp: Duration(seconds: 1, milliseconds: 10 * i));
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(page.value(tester).phase, FrostPullRefreshPhase.armed);
      await gesture.up(timeStamp: const Duration(seconds: 1, milliseconds: 55));
      await _frames(tester);
      expect(page.calls, 1);
    });

    testWidgets('lifting refreshes though another finger still rests on the page', (tester) async {
      final page = await _Page.mount(tester, tapTarget: true);
      final resting = await tester.startGesture(tester.getCenter(find.byType(_Eager)), pointer: 31);
      final gesture = await _press(tester);
      await _drag(tester, gesture, 240);
      expect(page.value(tester).phase, FrostPullRefreshPhase.armed);
      await gesture.up();
      await _frames(tester);
      expect(page.calls, 1);
      await resting.up();
    });
  });

  group('the result', () {
    for (final ok in [true, false]) {
      final name = ok ? 'success' : 'failure';
      testWidgets('of a $name stays when the page returns to the top by itself', (tester) async {
        final page = await _Page.mount(tester);
        await page.finish(tester, ok, scrolledTo: 300);
        page.position.jumpTo(0);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));
        expect(page.value(tester).phase, ok ? FrostPullRefreshPhase.done : FrostPullRefreshPhase.failed);
        expect(page.value(tester).extent, FrostPullRefresh.holdExtent);
        await _frames(tester, 450);
        page.expectAtRest(tester, calls: 1);
      });

      for (final (kind, scroll) in <(String, Future<void> Function(WidgetTester, ScrollPosition))>[
        ('a wheel', (tester, _) => tester.sendEventToBinding(const PointerScrollEvent(position: _middle, scrollDelta: Offset(0, 40)))),
        ('animateTo', (_, position) async => unawaited(position.animateTo(300, duration: const Duration(milliseconds: 300), curve: Curves.linear))),
      ]) {
        testWidgets('of a $name goes when $kind leaves the top', (tester) async {
          final page = await _Page.mount(tester);
          await page.finish(tester, ok);
          await scroll(tester, page.position);
          await _frames(tester, 32);
          page.expectAtRest(tester, calls: 1);
        });
      }
    }
  });

  testWidgets('refresh() during the way back to the top runs once', (tester) async {
    final page = await _Page.mount(tester);
    page.position.jumpTo(900);
    await tester.pump();
    unawaited(page.state(tester).refresh());
    page.position.jumpTo(0);
    await _frames(tester);
    expect(page.calls, 1);
    expect(page.value(tester), const FrostPullRefreshValue(phase: FrostPullRefreshPhase.refreshing, extent: FrostPullRefresh.holdExtent));
  });
}

const _middle = Offset(400, 300);

Future<TestGesture> _press(WidgetTester tester) async {
  final gesture = await tester.startGesture(_middle);
  await _drag(tester, gesture, 20);
  return gesture;
}

Future<void> _drag(WidgetTester tester, TestGesture gesture, double distance) async {
  await gesture.moveBy(Offset(0, distance));
  await tester.pump();
}

Future<void> _frames(WidgetTester tester, [int count = 80]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

/// Takes its pointer from the page's scrolling, like a control being held.
class _Eager extends StatelessWidget {
  const _Eager();

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    gestures: {EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
    child: const SizedBox(height: 60),
  );
}

class _Page {
  final _refreshes = <Completer<bool>>[];
  late ScrollPosition position;
  int get calls => _refreshes.length;

  FrostPullRefreshState state(WidgetTester tester) => tester.state(find.byType(FrostPullRefresh));
  FrostPullRefreshValue value(WidgetTester tester) => state(tester).value.value;

  void expectAtRest(WidgetTester tester, {int calls = 0}) {
    expect(this.calls, calls);
    expect(value(tester), const FrostPullRefreshValue(phase: FrostPullRefreshPhase.idle, extent: 0));
  }

  /// Refreshes, scrolls to [scrolledTo] meanwhile and ends with [ok].
  Future<void> finish(WidgetTester tester, bool ok, {double? scrolledTo}) async {
    unawaited(state(tester).refresh());
    await _frames(tester, 40);
    if (scrolledTo != null) position.jumpTo(scrolledTo);
    _refreshes.last.complete(ok);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
  }

  static Future<_Page> mount(WidgetTester tester, {bool nested = false, bool tapTarget = false}) async {
    final page = _Page();
    Future<bool> refresh() {
      page._refreshes.add(Completer<bool>());
      return page._refreshes.last.future;
    }

    Widget scroll(ScrollPhysics? physics, FrostRefreshLocators locators) => FrostLoadingScrollView(
      primary: true,
      physics: physics,
      slivers: [
        ?locators.sliverHeader,
        if (tapTarget) const SliverToBoxAdapter(child: _Eager()),
        const SliverToBoxAdapter(child: SizedBox(height: 4000)),
      ],
    );
    await tester.pumpWidget(
      frostTestApp(
        Scaffold(
          body: nested
              ? FrostNestedRefreshView(
                  onRefresh: refresh,
                  builder: (context, nestedRefresh) => NestedScrollView(
                    physics: nestedRefresh.physics,
                    headerSliverBuilder: (_, _) => const [SliverToBoxAdapter(child: SizedBox(height: 100))],
                    body: nestedRefresh.body(builder: (_, locators) => scroll(nestedRefresh.physics, locators)),
                  ),
                )
              : FrostRefreshView(onRefresh: refresh, builder: (_, physics, locators) => scroll(physics, locators)),
        ),
        platform: TargetPlatform.android,
      ),
    );
    page.position = tester.state<ScrollableState>(find.byType(Scrollable).last).position;
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    return page;
  }
}
