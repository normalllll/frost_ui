import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/motion/_material_reveal.dart';
import 'package:frost_ui/src/surface/_window_background.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// What the screen shows after one frame is what it shows once settled: the
/// glass of a pinned bar knows in the first frame of a body how far it is
/// scrolled.
void main() {
  const shot = ValueKey('shot');

  Widget app(Widget child) => frostTestApp(
    Material(
      child: RepaintBoundary(
        key: shot,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 400, height: 400, child: child),
        ),
      ),
    ),
  );

  Future<Uint8List> picture(WidgetTester tester) async => (await tester.runAsync(() async {
    final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(shot)).toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!.buffer.asUint8List();
  }))!;

  Iterable<double> glass(WidgetTester tester) => tester
      .widgetList<FrostMaterialReveal>(find.descendant(of: find.byType(FrostPinnedChromeGlass), matching: find.byType(FrostMaterialReveal)))
      .where((reveal) => reveal.materialOnly)
      .map((reveal) => reveal.opacity);

  /// Compares the frame just pumped with the settled one.
  Future<void> expectSettled(WidgetTester tester, Iterable<double> opacities) async {
    expect(tester.takeException(), isNull);
    expect(glass(tester), opacities, reason: 'the first frame');
    final first = await picture(tester);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(glass(tester), opacities, reason: 'the settled frame');
    final settled = await picture(tester);
    var furthest = 0;
    for (var i = 0; i < first.length; i++) {
      furthest = math.max(furthest, (first[i] - settled[i]).abs());
    }
    // Two fills in place of one may round apart, which nobody sees.
    expect(furthest, lessThanOrEqualTo(2));
  }

  Widget rows({double offset = 0, int count = 100, Key? key}) => CustomScrollView(
    key: key,
    controller: ScrollController(initialScrollOffset: offset),
    slivers: [
      const FrostChromeSpacer(),
      SliverList.builder(itemCount: count, itemBuilder: (context, i) => FrostText('row $i')),
    ],
  );
  const bar = FrostPageHeader(title: FrostText('Title'));

  for (final (offset, opacity) in [(500.0, 1.0), (12.0, .5), (0.0, 0.0)]) {
    testWidgets('a page that opens at $offset', (tester) async {
      await tester.pumpWidget(
        app(
          FrostPinnedChrome(
            chrome: bar,
            body: rows(offset: offset),
          ),
        ),
      );
      await expectSettled(tester, [opacity]);
    });
  }

  testWidgets('a page without room to scroll keeps the bar clear', (tester) async {
    await tester.pumpWidget(app(FrostPinnedChrome(chrome: bar, body: rows(count: 3))));
    await expectSettled(tester, [0]);
  });

  testWidgets('a body takes the glass along when it is replaced', (tester) async {
    final body = ValueNotifier<Widget>(const SizedBox());
    addTearDown(body.dispose);
    // The change happens below the bar, and in a layout of its own.
    await tester.pumpWidget(
      app(
        FrostPinnedChrome(
          chrome: bar,
          body: LayoutBuilder(
            builder: (context, _) => ValueListenableBuilder(valueListenable: body, builder: (context, child, _) => child),
          ),
        ),
      ),
    );
    for (final (next, opacity) in [
      (rows(key: const ValueKey(1), offset: 500), 1.0),
      (rows(key: const ValueKey(2), offset: 6), .25),
      (rows(key: const ValueKey(3), offset: 700), 1.0),
      (rows(key: const ValueKey(4), count: 3), 0.0),
      (rows(key: const ValueKey(5), offset: 300), 1.0),
      (const SizedBox(), 0.0),
    ]) {
      body.value = next;
      await tester.pump();
      await expectSettled(tester, [opacity]);
    }
  });

  testWidgets('a list built inside a lazy one takes part', (tester) async {
    final shown = ValueNotifier(false);
    addTearDown(shown.dispose);
    await tester.pumpWidget(
      app(
        FrostPinnedChrome(
          chrome: bar,
          body: ValueListenableBuilder(
            valueListenable: shown,
            builder: (context, shown, _) => PageView(children: [if (shown) rows(offset: 200) else const SizedBox()]),
          ),
        ),
      ),
    );
    shown.value = true;
    await tester.pump();
    await expectSettled(tester, [1]);
  });

  testWidgets('each body of a group brings its own glass', (tester) async {
    Widget group(double second) => app(
      FrostPinnedChrome(
        chrome: bar,
        body: Row(
          children: [
            for (final (index, offset) in [0.0, second].indexed)
              Expanded(
                child: FrostChromeActiveBody(
                  active: index == 0,
                  child: rows(offset: offset, key: ValueKey(offset)),
                ),
              ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(group(500));
    await expectSettled(tester, [1]);
    await tester.pumpWidget(group(0.5));
    await expectSettled(tester, [0.5 / 24]);
    await tester.pumpWidget(group(600));
    await expectSettled(tester, [1]);
  });

  testWidgets('a body moved to another bar with its state', (tester) async {
    final key = GlobalKey();
    final body = rows(offset: 500, key: key);
    Widget page(bool other) => app(FrostPinnedChrome(key: ValueKey(other), chrome: bar, body: body));
    await tester.pumpWidget(page(false));
    await tester.pumpAndSettle();
    await tester.pumpWidget(page(true));
    await expectSettled(tester, [1]);
  });

  testWidgets('sections that open scrolled share one glass with the bar', (tester) async {
    Widget sections(double offset) => app(
      FrostPinnedChrome(
        key: ValueKey(offset),
        chrome: bar,
        body: NestedScrollView(
          controller: ScrollController(initialScrollOffset: offset),
          headerSliverBuilder: (context, _) => const [
            FrostSliverSectionsHeader(
              lead: SizedBox(height: 200, child: FrostText('Lead')),
              tabs: SizedBox(height: 40, child: FrostText('Tabs')),
            ),
          ],
          body: Builder(
            builder: (context) => CustomScrollView(
              primary: true,
              slivers: [
                SliverOverlapInjector(handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context)),
                SliverList.builder(itemCount: 100, itemBuilder: (context, i) => FrostText('row $i')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(sections(212));
    await expectSettled(tester, [1, 0]);
    await tester.pumpWidget(sections(0));
    await expectSettled(tester, [0, 0]);
  });

  // Media under chrome asks for a denser fill. The page's own repaint
  // boundaries are painted in no set order, before or after the bar.
  for (final deep in [false, true]) {
    testWidgets('pictures that come with the body get the safe fill at once${deep ? ', the bar being deeper' : ''}', (tester) async {
      final rects = ValueNotifier<List<Rect>>(const []);
      late final FrostAmbientCardRegistry media;
      media = FrostAmbientCardRegistry(() => rects.value = media.current);
      final cards = FrostAmbientCardRegistry(() {});
      final body = ValueNotifier<Widget>(const SizedBox());
      addTearDown(() {
        media.dispose();
        cards.dispose();
        rects.dispose();
        body.dispose();
      });
      Widget chrome = bar;
      for (var i = 0; deep && i < 40; i++) {
        chrome = Padding(padding: EdgeInsets.zero, child: chrome);
      }
      await tester.pumpWidget(
        app(
          FrostAmbientCardScope(
            registry: cards,
            media: media,
            mediaRects: rects,
            child: FrostPinnedChrome(
              chrome: chrome,
              body: LayoutBuilder(
                builder: (context, _) => ValueListenableBuilder(
                  valueListenable: body,
                  builder: (context, child, _) => RepaintBoundary(child: child),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      body.value = CustomScrollView(
        controller: ScrollController(initialScrollOffset: 500),
        slivers: [
          SliverList.builder(
            itemCount: 60,
            itemBuilder: (context, i) => SizedBox(
              height: 40,
              child: Row(
                children: [
                  const SizedBox.square(
                    dimension: 36,
                    child: FrostMediaFrame(child: ColoredBox(color: Color(0xFF3366CC))),
                  ),
                  FrostText('row $i'),
                ],
              ),
            ),
          ),
        ],
      );
      await tester.pump();
      final guard = tester.renderObject<FrostRenderChromeMediaGuard>(
        find.descendant(of: find.byType(FrostPinnedChromeGlass), matching: find.byType(FrostChromeMediaGuard)),
      );
      final first = guard.debugEffectiveAlpha;
      expect(guard.fillAlpha, lessThan(first), reason: 'the surface itself has not heard of the pictures yet');
      await expectSettled(tester, [1]);
      expect(first, closeTo(guard.debugEffectiveAlpha, 1e-6));
      expect(guard.fillAlpha, closeTo(first, 1e-6));
    });
  }

  testWidgets('controls over media settle on the glass', (tester) async {
    await tester.pumpWidget(app(FrostPinnedChrome(overMedia: true, chrome: bar, body: rows(offset: 500))));
    expect(glass(tester), [1]);
    await tester.pumpAndSettle();
    expect(glass(tester), [1]);
  });
}
