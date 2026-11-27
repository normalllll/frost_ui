import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/media.dart';

import 'support.dart';

Widget _bar(double textScale) => frostTestApp(
  MediaQuery(
    data: MediaQueryData(size: const Size(1000, 600), textScaler: TextScaler.linear(textScale)),
    child: Center(
      child: SizedBox(
        width: 1000,
        height: 400,
        child: FrostVideoFrame(
          video: const ColoredBox(color: Color(0xFF000000)),
          state: const FrostVideoState(playing: true, position: Duration.zero, duration: Duration(minutes: 3)),
          onPlayPause: () {},
          onSeek: (_) {},
          controls: [
            FrostMediaButton(icon: testIcons.back, label: 'Send danmaku', onPressed: () {}),
            FrostMediaButton(label: '1080P', onPressed: () {}),
            FrostMediaButton(label: 'Speed', onPressed: () {}),
          ],
        ),
      ),
    ),
  ),
);

TextStyle _drawn(WidgetTester tester, String label) => tester.renderObject<RenderParagraph>(find.text(label)).text.style!;

void main() {
  for (final scale in [1.0, 1.3]) {
    testWidgets('every label in a media bar draws at one size and figure style at text scale $scale', (tester) async {
      await tester.pumpWidget(_bar(scale));
      await tester.pumpAndSettle();
      final labelled = _drawn(tester, 'Send danmaku'), chip = _drawn(tester, '1080P');
      expect(labelled.fontSize, chip.fontSize);
      expect(labelled.fontWeight, chip.fontWeight);
      expect(labelled.height, chip.height);
      expect(labelled.fontFeatures, chip.fontFeatures);
      expect(tester.renderObject<RenderParagraph>(find.text('Send danmaku')).didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
    });
  }
}
