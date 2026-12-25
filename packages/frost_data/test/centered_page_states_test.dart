import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_data/frost_data.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../frost_ui/test/support.dart';

class _Source extends FrostListSource<int> {
  _Source({this.fails = false});
  final bool fails;
  int calls = 0;
  @override
  Future<List<int>> initList() {
    calls++;
    return fails ? Future.error(StateError('offline')) : Future.value(const []);
  }

  @override
  Future<List<int>> nextList() => Future.value(const []);
}

const _icon = FrostIconData.glyph(IconData(0xe001));
const _box = ValueKey('box');

enum _State { empty, search, error }

enum _Host { box, list, grid }

/// The app's choice, made once above everything.
Widget _app(Widget child, {bool centered = true}) => frostTestApp(
  FrostScope(
    config: testConfig.copyWith(centersPageStates: centered),
    child: Align(alignment: Alignment.topLeft, child: child),
  ),
);

void main() {
  Widget content(_State state) => switch (state) {
    _State.empty => const FrostEmptyState(icon: _icon, title: 'Nothing to watch later', message: 'Add videos from their pages.'),
    _State.search => FrostEmptyState.search(query: 'cats', onClear: () {}),
    _State.error => FrostErrorContent.fromError(error: StateError('offline'), onRetry: () {}),
  };

  /// [state] in [host], [height] high, with [before] above it in the scroll view.
  Future<_Source> pump(
    WidgetTester tester,
    _State state,
    _Host host, {
    required double height,
    bool centered = true,
    double before = 0,
    double bottomBar = 0,
    double textScale = 1,
    Widget? child,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1449, 896);
    addTearDown(tester.view.reset);
    final source = _Source(fails: state == _State.error);
    addTearDown(source.dispose);
    await source.refresh(true);
    Widget row(BuildContext context, int value, int index) => const SizedBox(height: 40);
    final supplied = state == _State.error ? null : content(state);
    Widget scroll(Widget sliver) => CustomScrollView(
      slivers: [
        if (before > 0) SliverToBoxAdapter(child: SizedBox(height: before)),
        sliver,
      ],
    );
    await tester.pumpWidget(
      _app(
        centered: centered,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: EdgeInsets.only(bottom: bottomBar),
              textScaler: TextScaler.linear(textScale),
            ),
            child: SizedBox(
              key: _box,
              width: 1360,
              height: height,
              child:
                  child ??
                  switch (host) {
                    _Host.box => content(state),
                    _Host.list => scroll(FrostSliverDataList<int>(source: source, itemBuilder: row, firstLoadSkeleton: const SizedBox(), empty: supplied)),
                    _Host.grid => scroll(
                      FrostSliverDataGrid<int>(
                        source: source,
                        itemBuilder: row,
                        minTileWidth: 120,
                        tileHeight: (_, _) => 60,
                        firstLoadSkeleton: const SizedBox(),
                        empty: supplied,
                      ),
                    ),
                  },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return source;
  }

  /// Icon to message or action: the summary's own column.
  Rect summary(WidgetTester tester) => tester.getRect(find.ancestor(of: find.byType(FrostIcon).first, matching: find.byType(Column)).first);

  for (final host in _Host.values) {
    for (final state in _State.values) {
      testWidgets('the ${state.name} summary stands in the middle of a ${host.name}', (tester) async {
        for (final height in [853.0, 480.0, 300.0]) {
          await pump(tester, state, host, height: height);
          final box = tester.getRect(find.byKey(_box));
          expect(summary(tester).center.dy, closeTo(box.center.dy, 1), reason: '$height');
          expect(summary(tester).center.dx, closeTo(box.center.dx, 1));
        }
        await pump(tester, state, host, height: 853, bottomBar: 60);
        expect(summary(tester).center.dy, closeTo((853 - 60) / 2, 1));
      });
    }
  }

  testWidgets('content above the state moves the middle down', (tester) async {
    for (final state in _State.values) {
      await pump(tester, state, _Host.list, height: 853, before: 100);
      expect(summary(tester).center.dy, closeTo(100 + 753 / 2, 1));
    }
  });

  testWidgets('without the choice the summary starts a quarter down', (tester) async {
    for (final host in _Host.values) {
      for (final state in _State.values) {
        await pump(tester, state, host, height: 853, centered: false);
        expect(summary(tester).top, closeTo(853 / 4, .01));
      }
    }
  });

  testWidgets('opened error details grow below a summary that stays', (tester) async {
    for (final host in _Host.values) {
      for (final height in [853.0, 300.0]) {
        await pump(tester, _State.error, host, height: height);
        final before = summary(tester);
        await tester.tap(find.text('L.errorDetails'), warnIfMissed: false);
        await tester.pumpAndSettle();
        final scrolled = find.descendant(of: find.byType(FrostErrorContent), matching: find.byType(Scrollable)).first;
        tester.state<ScrollableState>(scrolled).position.jumpTo(0);
        await tester.pump();
        expect(summary(tester), before, reason: '${host.name} $height');
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a summary taller than its space starts at the top, and its action is reached by scroll and by Tab', (tester) async {
    for (final (host, tab) in [
      for (final host in _Host.values)
        for (final tab in [false, true]) (host, tab),
    ]) {
      await pump(tester, _State.error, host, height: 200, textScale: 2);
      final box = tester.getRect(find.byKey(_box));
      final title = find.text('L.loadFailed');
      expect(summary(tester).top, box.top);
      expect(tester.getRect(title).top, lessThan(box.bottom));
      final action = find.byType(FrostButton).first;
      if (tab) {
        for (var step = 0; step < 4 && !tester.getRect(action).overlaps(box); step++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
        }
      } else {
        final pointer = TestPointer(1, PointerDeviceKind.mouse)..hover(box.center);
        for (var step = 0; step < 6; step++) {
          await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
          await tester.pumpAndSettle();
        }
      }
      final at = tester.getRect(action);
      expect(at.top, greaterThanOrEqualTo(box.top), reason: '${host.name} tab=$tab');
      expect(at.bottom, lessThanOrEqualTo(box.bottom + .01), reason: '${host.name} tab=$tab');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a pull anywhere on the page refreshes a centred state', (tester) async {
    for (final y in [40.0, 440.0]) {
      final source = _Source();
      addTearDown(source.dispose);
      await source.refresh(true);
      var refreshes = 0;
      await pump(
        tester,
        _State.empty,
        _Host.box,
        height: 853,
        child: FrostRefreshView(
          onRefresh: () async {
            refreshes++;
            return true;
          },
          builder: (context, physics, locators) => CustomScrollView(
            physics: physics,
            slivers: [
              ?locators.sliverHeader,
              FrostSliverDataList<int>(
                source: source,
                itemBuilder: (_, _, _) => const SizedBox(),
                firstLoadSkeleton: const SizedBox(),
                empty: content(_State.empty),
              ),
            ],
          ),
        ),
      );
      final middle = summary(tester).center.dy;
      await tester.flingFrom(Offset(680, y), const Offset(0, 350), 1200);
      await tester.pumpAndSettle();
      expect(refreshes, 1, reason: 'from $y');
      expect(summary(tester).center.dy, closeTo(middle, .01));
      await tester.pumpWidget(const SizedBox());
    }
  });
}
