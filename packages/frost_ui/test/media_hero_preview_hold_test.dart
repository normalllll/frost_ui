import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

// A distinct provider per call: MemoryImage keys by the bytes object.
MemoryImage _png() => MemoryImage(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg=='));

/// Whether [image] is in the image cache: a cached or live entry delivers its
/// frame while the listener is being added.
bool _held(ImageProvider image) {
  var delivered = false;
  final stream = image.resolve(ImageConfiguration.empty);
  final listener = ImageStreamListener((info, synchronous) {
    delivered = synchronous;
    info.dispose();
  });
  stream.addListener(listener);
  stream.removeListener(listener);
  return delivered;
}

Widget _detail(FrostMediaHeroTag tag) => Scaffold(
  body: Center(
    child: SizedBox(
      width: 300,
      height: 400,
      child: FrostMediaStage(
        aspectRatio: .75,
        child: FrostMediaFrame(
          radius: 0,
          child: FrostMediaHero(tag: tag, fit: BoxFit.contain, child: const ColoredBox(color: Colors.blue)),
        ),
      ),
    ),
  ),
);

/// A grid of cards; each opens a detail page with its own tag. Without
/// [cardImages] a card shows no image of its own, so only the hero can hold
/// its preview.
Widget _cards(List<MemoryImage> previews, {bool cardImages = true}) => frostTestApp(
  Scaffold(
    body: Wrap(
      children: [
        for (final (index, preview) in previews.indexed)
          FrostMediaHeroSource(
            image: preview,
            aspectRatio: .75,
            builder: (context, tag) => GestureDetector(
              key: ValueKey('card $index'),
              onTap: () => Navigator.of(context).push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => _detail(tag))),
              child: SizedBox(
                width: 30,
                height: 40,
                child: FrostMediaHero(
                  tag: tag,
                  child: cardImages ? Image(image: preview, fit: BoxFit.cover) : const ColoredBox(color: Colors.red),
                ),
              ),
            ),
          ),
      ],
    ),
  ),
);

Future<void> _decode(WidgetTester tester, List<ImageProvider> previews) => tester.runAsync(() async {
  for (final preview in previews) {
    await precacheImage(preview, tester.element(find.byType(Scaffold).first));
  }
});

Future<void> _open(WidgetTester tester, int index) async {
  await tester.tap(find.byKey(ValueKey('card $index')));
  await tester.pumpAndSettle();
}

Finder _shuttle(ImageProvider preview) => find.byWidgetPredicate((w) => w is Image && w.image == preview && w.fit == BoxFit.fill);

void main() {
  tearDown(() {
    imageCache.clear();
    imageCache.clearLiveImages();
  });

  testWidgets('a return flight paints the preview on its first frame after the cache dropped it', (tester) async {
    final preview = _png();
    await tester.pumpWidget(_cards([preview]));
    await _decode(tester, [preview]);
    await _open(tester, 0);
    imageCache.clear();
    expect(_held(preview), isTrue, reason: 'the open destination keeps the preview findable');

    Navigator.of(tester.element(find.byType(FrostMediaStage))).pop();
    // Hero starts the flight after the frame in which the route pops.
    await tester.pump();
    await tester.pump();
    expect(_shuttle(preview), findsOneWidget, reason: 'the flight is running');
    expect(tester.widget<RawImage>(find.descendant(of: _shuttle(preview), matching: find.byType(RawImage))).image, isNotNull);
    await tester.pumpAndSettle();
  });

  testWidgets('once the destination is gone nothing holds the preview for it', (tester) async {
    final preview = _png();
    await tester.pumpWidget(_cards([preview], cardImages: false));
    await _decode(tester, [preview]);
    await _open(tester, 0);
    imageCache.clear();
    expect(_held(preview), isTrue);

    Navigator.of(tester.element(find.byType(FrostMediaStage))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(FrostMediaStage), findsNothing);
    imageCache.clear();
    expect(_held(preview), isFalse);
  });

  testWidgets('with many cards mounted only the open destination holds its preview', (tester) async {
    final previews = [for (var i = 0; i < 50; i++) _png()];
    await tester.pumpWidget(_cards(previews));
    await _decode(tester, previews);
    await _open(tester, 7);
    imageCache.clear();
    expect([for (final (index, preview) in previews.indexed) if (_held(preview)) index], [7]);
  });

  testWidgets('with reduced motion there is no flight and the destination holds nothing', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final preview = _png();
    await tester.pumpWidget(_cards([preview], cardImages: false));
    await _decode(tester, [preview]);
    await _open(tester, 0);
    imageCache.clear();
    expect(_held(preview), isFalse);
    Navigator.of(tester.element(find.byType(FrostMediaStage))).pop();
    await tester.pump();
    await tester.pump();
    expect(_shuttle(preview), findsNothing);
    await tester.pumpAndSettle();
  });
}
