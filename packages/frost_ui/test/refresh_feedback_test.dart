import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/feedback/_pull_refresh.dart';
import 'package:frost_ui/src/feedback/refresh_indicator.dart' show FrostRefreshSliverHeader;
import 'package:material_ui/material_ui.dart';

import 'support.dart';

// What a person sees and can still do through a pull, a refresh and its result,
// driven by real pointers on a real refresh view.
void main() {
  group('the line', () {
    testWidgets('is never painted cut: it shows only once it fits', (tester) async {
      await _Page.mount(tester);
      final gesture = await _press(tester);
      var shown = false;
      for (var i = 0; i < 60; i++) {
        await gesture.moveBy(const Offset(0, 2));
        await tester.pump(const Duration(milliseconds: 16));
        if (_value(tester).extent == 0) continue;
        if (_value(tester).phase == FrostPullRefreshPhase.armed) break;
        final opacity = _opacity(tester), top = tester.getTopLeft(find.byType(CustomScrollView)).dy;
        final icon = tester.getRect(_arrow), text = tester.getRect(find.text('L.pullToRefresh').first);
        if (opacity > 0) {
          shown = true;
          expect(icon.top, greaterThanOrEqualTo(top));
          expect(text.top, greaterThanOrEqualTo(top));
          expect(icon.bottom, lessThanOrEqualTo(top + _value(tester).extent + .01));
          expect(text.bottom, lessThanOrEqualTo(top + _value(tester).extent + .01));
        }
      }
      expect(shown, isTrue);
      expect(_opacity(tester), 1);
      await gesture.up();
      await _finish(tester);
    });

    testWidgets('keeps its glyph and label start at one place through every state', (tester) async {
      final page = await _Page.mount(tester);
      final gesture = await _press(tester);
      await _drag(tester, gesture, 70);
      final start = tester.getCenter(_arrow).dx, text = tester.getTopLeft(find.text('L.pullToRefresh')).dx;
      await _drag(tester, gesture, 90);
      await tester.pump(FrostMotion.hover);
      expect(tester.getCenter(_arrow).dx, start);
      expect(tester.getTopLeft(find.text('L.releaseToRefresh')).dx, text);
      await gesture.up();
      await _second(tester);
      await tester.pump();
      expect(tester.getCenter(find.byType(FrostRefreshDots)).dx, start);
      expect(tester.getTopLeft(find.text('L.refreshing')).dx, text);
      page.refreshes.last.complete(false);
      await tester.pump();
      await tester.pump(FrostMotion.hover);
      await tester.pump();
      expect(tester.getCenter(_icon(testIcons.error)).dx, start);
      expect(tester.getTopLeft(find.text('L.refreshFailed')).dx, text);
      expect(find.text('L.retry'), findsOneWidget);
      await _finish(tester);
    });
  });

  group('success', () {
    testWidgets('of a refresh that ends at once goes from the arrow to the check, without the dots showing', (tester) async {
      final page = await _Page.mount(tester, immediate: true);
      final gesture = await _press(tester);
      await _drag(tester, gesture, 200);
      await gesture.up();
      var dots = 0.0, readable = Duration.zero;
      const frame = Duration(milliseconds: 10);
      for (var i = 0; i < 120; i++) {
        await tester.pump(frame);
        dots = [dots, _fade(tester, find.byType(FrostRefreshDots))].reduce((a, b) => a > b ? a : b);
        final still = _value(tester).extent == FrostPullRefresh.holdExtent;
        if (still && _fade(tester, find.text('L.refreshComplete')) == 1) readable += frame;
      }
      expect(page.calls, 1);
      expect(dots, 0);
      expect(readable, greaterThanOrEqualTo(const Duration(milliseconds: 200)));
      expect(_value(tester).phase, FrostPullRefreshPhase.idle);
      await _finish(tester);
    });

    testWidgets('ends the caller\'s future with the refresh, not with the feedback', (tester) async {
      final page = await _Page.mount(tester);
      var ended = false;
      unawaited(_state(tester).refresh().then((_) => ended = true));
      await _second(tester);
      expect(ended, isFalse);
      page.refreshes.last.complete(true);
      await tester.pump();
      expect(ended, isTrue);
      expect(_value(tester), const FrostPullRefreshValue(phase: FrostPullRefreshPhase.done, extent: FrostPullRefresh.holdExtent));
      await _finish(tester);
    });

    testWidgets('gives way to a scroll at once and keeps the content under the finger', (tester) async {
      final page = await _Page.mount(tester);
      unawaited(_state(tester).refresh());
      await _second(tester);
      page.refreshes.last.complete(true);
      await tester.pump(const Duration(milliseconds: 50));
      final before = tester.getTopLeft(find.text('Row 5')).dy;
      final gesture = await tester.startGesture(const Offset(400, 400));
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump();
      final moved = tester.getTopLeft(find.text('Row 5')).dy;
      await gesture.moveBy(const Offset(0, -100));
      await tester.pump();
      expect(tester.getTopLeft(find.text('Row 5')).dy, closeTo(moved - 100, .01));
      expect(moved, lessThanOrEqualTo(before));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        expect(tester.getTopLeft(find.text('Row 5')).dy, closeTo(moved - 100, .01));
      }
      expect(_value(tester), const FrostPullRefreshValue(phase: FrostPullRefreshPhase.idle, extent: 0));
      await gesture.up();
      await _finish(tester);
    });

    testWidgets('can be pulled again before it has gone', (tester) async {
      final page = await _Page.mount(tester);
      unawaited(_state(tester).refresh());
      await _second(tester);
      page.refreshes.last.complete(true);
      await tester.pump(const Duration(milliseconds: 50));
      final gesture = await _press(tester);
      await _drag(tester, gesture, 60);
      expect(_value(tester).phase, FrostPullRefreshPhase.armed);
      await gesture.up();
      await tester.pump();
      expect(page.calls, 2);
      await tester.pump(const Duration(seconds: 2));
      expect(_value(tester).phase, FrostPullRefreshPhase.refreshing);
      page.refreshes.last.complete(true);
      await _finish(tester);
    });

    testWidgets('under reduced motion stays as long and leaves without moving through', (tester) async {
      final page = await _Page.mount(tester, media: (data) => data.copyWith(disableAnimations: true));
      unawaited(_state(tester).refresh());
      await tester.pump();
      page.refreshes.last.complete(true);
      final extents = <double>{};
      var stayed = 0;
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        extents.add(_value(tester).extent);
        if (_value(tester).phase == FrostPullRefreshPhase.done) stayed += 10;
      }
      expect(extents, {FrostPullRefresh.holdExtent, 0});
      expect(stayed, greaterThanOrEqualTo(400));
      await _finish(tester);
    });

    testWidgets('on a page that is hidden meanwhile leaves no header behind', (tester) async {
      final hidden = ValueNotifier(false);
      addTearDown(hidden.dispose);
      final page = await _Page.mount(tester, hidden: hidden);
      unawaited(_state(tester).refresh());
      await _second(tester);
      hidden.value = true;
      await tester.pump();
      page.refreshes.last.complete(true);
      await _second(tester);
      expect(_value(tester), const FrostPullRefreshValue(phase: FrostPullRefreshPhase.idle, extent: 0));
      hidden.value = false;
      await _finish(tester);
    });
  });

  group('scrolled content', () {
    testWidgets('stays where it is read when the header above it goes', (tester) async {
      final page = await _Page.mount(tester);
      unawaited(_state(tester).refresh());
      await _second(tester);
      page.controller.jumpTo(300);
      await tester.pump();
      final row = tester.getTopLeft(find.text('Row 8')).dy;
      page.refreshes.last.complete(true);
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        expect(tester.getTopLeft(find.text('Row 8')).dy, closeTo(row, .01));
      }
      expect(_value(tester).phase, FrostPullRefreshPhase.idle);
      expect(page.controller.offset, closeTo(300 - FrostPullRefresh.holdExtent, .01));
      await _finish(tester);
    });

    testWidgets('keeps coasting while the header above it goes', (tester) async {
      final page = await _Page.mount(tester);
      unawaited(_state(tester).refresh());
      await _second(tester);
      await tester.fling(find.byType(CustomScrollView), const Offset(0, -200), 2000);
      await tester.pump(const Duration(milliseconds: 100));
      page.refreshes.last.complete(true);
      var last = page.controller.offset - _value(tester).extent;
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        final now = page.controller.offset - _value(tester).extent;
        expect(now, greaterThanOrEqualTo(last - .01));
        last = now;
      }
      expect(_value(tester).phase, FrostPullRefreshPhase.idle);
      await _finish(tester);
    });
  });

  testWidgets('pushing an armed pull back up follows the finger and cancels it', (tester) async {
    final page = await _Page.mount(tester);
    final gesture = await _press(tester);
    await _drag(tester, gesture, 160);
    expect(_value(tester).phase, FrostPullRefreshPhase.armed);
    final row = tester.getTopLeft(find.text('Row 5')).dy;
    await _drag(tester, gesture, -30);
    expect(tester.getTopLeft(find.text('Row 5')).dy, closeTo(row - 30, .01));
    expect(page.controller.offset, 0);
    await _drag(tester, gesture, -80);
    expect(tester.getTopLeft(find.text('Row 5')).dy, closeTo(row - 110, .01));
    await gesture.up();
    await _second(tester);
    expect(page.calls, 0);
    expect(_value(tester), const FrostPullRefreshValue(phase: FrostPullRefreshPhase.idle, extent: 0));
    await _finish(tester);
  });

  testWidgets('a pull below a nested header can be pushed back without refreshing', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      frostTestApp(
        Scaffold(
          body: NestedScrollView(
            headerSliverBuilder: (_, _) => [const SliverToBoxAdapter(child: SizedBox(height: 120))],
            body: FrostNestedRefreshView(
              onRefresh: () {
                calls++;
                return true;
              },
              builder: (context, refresh) => FrostLoadingScrollView(primary: true, physics: refresh.physics, slivers: [?refresh.locators.sliverHeader, _rows]),
            ),
          ),
        ),
        platform: TargetPlatform.android,
      ),
    );
    final gesture = await _press(tester);
    await _drag(tester, gesture, 200);
    expect(_value(tester).phase, FrostPullRefreshPhase.armed);
    for (var i = 0; i < 40; i++) {
      await _drag(tester, gesture, -10);
    }
    await gesture.up();
    await _second(tester);
    expect(calls, 0);
    expect(_value(tester), const FrostPullRefreshValue(phase: FrostPullRefreshPhase.idle, extent: 0));
    expect(tester.takeException(), isNull);
    await _finish(tester);
  });

  group('a screen reader', () {
    testWidgets('hears one live status and can retry a failure', (tester) async {
      final handle = tester.ensureSemantics();
      final page = await _Page.mount(tester);
      final header = find.descendant(of: find.byType(FrostRefreshSliverHeader), matching: find.byType(Semantics)).first;
      final gesture = await _press(tester);
      await _drag(tester, gesture, 200);
      expect(tester.getSemantics(header), isSemantics(label: 'L.releaseToRefresh', isLiveRegion: false));
      await gesture.up();
      await _second(tester);
      expect(tester.getSemantics(header), isSemantics(label: 'L.refreshing', isLiveRegion: true));
      page.refreshes.last.complete(false);
      await tester.pump(const Duration(milliseconds: 200));
      final failed = tester.getSemantics(header);
      expect(failed, isSemantics(label: 'L.refreshFailed', hint: 'L.retry', isLiveRegion: true, isButton: true, hasTapAction: true));
      tester.binding.performSemanticsAction(SemanticsActionEvent(type: SemanticsAction.tap, viewId: tester.view.viewId, nodeId: failed.id));
      await tester.pump();
      expect(page.calls, 2);
      page.refreshes.last.complete(true);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getSemantics(header), isSemantics(label: 'L.refreshComplete', isLiveRegion: true, hasTapAction: false));
      handle.dispose();
      await _finish(tester);
    });

    testWidgets('has the failure until it scrolls or retries', (tester) async {
      final page = await _Page.mount(tester, media: (data) => data.copyWith(accessibleNavigation: true));
      unawaited(_state(tester).refresh());
      await _second(tester);
      page.refreshes.last.complete(false);
      await tester.pump(const Duration(seconds: 30));
      expect(_value(tester).phase, FrostPullRefreshPhase.failed);
      final gesture = await tester.startGesture(const Offset(400, 400));
      await gesture.moveBy(const Offset(0, -20));
      await gesture.moveBy(const Offset(0, -20));
      await gesture.up();
      await tester.pump();
      await _second(tester);
      expect(_value(tester).phase, FrostPullRefreshPhase.idle);
      await _finish(tester);
    });
  });

  testWidgets('leaving the page during the success hold is silent', (tester) async {
    final page = await _Page.mount(tester);
    unawaited(_state(tester).refresh());
    await _second(tester);
    page.refreshes.last.complete(true);
    await tester.pump(const Duration(milliseconds: 100));
    await _finish(tester);
    expect(tester.takeException(), isNull);
  });
}

final _arrow = _icon(testIcons.arrowDown);
final _rows = SliverList.builder(itemCount: 60, itemBuilder: (_, index) => SizedBox(height: 60, child: Text('Row $index')));

Finder _icon(FrostIconData icon) => find.byWidgetPredicate((widget) => widget is FrostIcon && widget.icon == icon);

FrostPullRefreshState _state(WidgetTester tester) => tester.state(find.byType(FrostPullRefresh));
FrostPullRefreshValue _value(WidgetTester tester) => _state(tester).value.value;

double _opacity(WidgetTester tester) =>
    tester.widget<Opacity>(find.descendant(of: find.byType(FrostRefreshSliverHeader), matching: find.byType(Opacity))).opacity;

/// How visible [finder] is through its fade; 0 when absent.
double _fade(WidgetTester tester, Finder finder) {
  if (finder.evaluate().isEmpty) return 0;
  return tester.widget<FadeTransition>(find.ancestor(of: finder, matching: find.byType(FadeTransition)).first).opacity.value;
}

/// Presses near the top and moves past the drag slop.
Future<TestGesture> _press(WidgetTester tester) async {
  final gesture = await tester.startGesture(const Offset(400, 300));
  await gesture.moveBy(const Offset(0, 20));
  await tester.pump();
  return gesture;
}

Future<void> _drag(WidgetTester tester, TestGesture gesture, double distance) async {
  await gesture.moveBy(Offset(0, distance));
  await tester.pump();
}

Future<void> _second(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(FrostPullRefresh.failedHold + const Duration(seconds: 1));
}

class _Page {
  final refreshes = <Completer<bool>>[];
  final controller = ScrollController();
  int calls = 0;

  static Future<_Page> mount(WidgetTester tester, {bool immediate = false, ValueNotifier<bool>? hidden, MediaQueryData Function(MediaQueryData)? media}) async {
    final page = _Page();
    addTearDown(page.controller.dispose);
    final view = FrostRefreshView(
      scrollController: page.controller,
      onRefresh: () {
        page.calls++;
        if (immediate) return true;
        page.refreshes.add(Completer<bool>());
        return page.refreshes.last.future;
      },
      builder: (context, physics, locators) => FrostLoadingScrollView(controller: page.controller, physics: physics, slivers: [?locators.sliverHeader, _rows]),
    );
    await tester.pumpWidget(
      frostTestApp(
        Builder(
          builder: (context) {
            Widget child = Scaffold(body: view);
            if (hidden != null) {
              child = ValueListenableBuilder(
                valueListenable: hidden,
                builder: (_, hidden, child) => TickerMode(enabled: !hidden, child: child!),
                child: child,
              );
            }
            return MediaQuery(data: (media ?? (data) => data)(MediaQuery.of(context)), child: child);
          },
        ),
        platform: TargetPlatform.android,
      ),
    );
    return page;
  }
}
