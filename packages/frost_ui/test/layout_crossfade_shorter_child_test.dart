import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/motion/_layout_identity.dart';

import 'support.dart';

Widget _page(bool tall) => frostTestApp(
  Align(
    alignment: Alignment.topLeft,
    child: SizedBox(
      width: 800,
      height: 717,
      child: CustomScrollView(
        slivers: [
          const FrostChromeSpacer(),
          FrostSliverContentColumn(
            maxWidth: double.infinity,
            sliver: SliverToBoxAdapter(
              child: FrostLayoutCrossfade(
                layoutIdentity: tall,
                child: tall
                    ? const SizedBox(height: 600, child: ColoredBox(color: Color(0xFF00FF00)))
                    : const SizedBox(height: 200, child: ColoredBox(color: Color(0xFFFF0000))),
              ),
            ),
          ),
        ],
      ),
    ),
  ),
);

/// The destination rect and alpha of the outgoing snapshot, or null when none is painted.
(Rect, double)? _outgoing(WidgetTester tester) {
  final paint = tester.renderObject<RenderCustomPaint>(
    find.descendant(of: find.byType(FrostLayoutCrossfade), matching: find.byType(CustomPaint)).first,
  );
  (Rect, double)? found;
  expect(
    paint,
    paints..everything((method, arguments) {
      if (method == #drawImageRect) found = (arguments[2] as Rect, (arguments[3] as Paint).color.a);
      return true;
    }),
  );
  return found;
}

void main() {
  testWidgets('a taller outgoing child fades out at its own height over a shorter one', (tester) async {
    await tester.pumpWidget(_page(true));
    await tester.pumpAndSettle();
    final crossfade = tester.getRect(find.byType(FrostLayoutCrossfade));
    expect(crossfade.height, 600);

    await tester.pumpWidget(_page(false));
    expect(tester.getRect(find.byType(FrostLayoutCrossfade)).height, 200);
    for (final step in [Duration.zero, const Duration(milliseconds: 50), const Duration(milliseconds: 100), const Duration(milliseconds: 150)]) {
      await tester.pump(step);
      final (rect, alpha) = _outgoing(tester)!;
      expect(rect.height, 600, reason: 'after $step');
      expect(rect.width, crossfade.width);
      expect(alpha, greaterThan(0), reason: 'after $step');
    }
    await tester.pumpAndSettle();
    expect(_outgoing(tester), isNull);
  });

  testWidgets('a shorter outgoing child keeps its own height under a taller one', (tester) async {
    await tester.pumpWidget(_page(false));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_page(true));
    await tester.pump();
    final (rect, _) = _outgoing(tester)!;
    expect(rect.height, 200);
    await tester.pumpAndSettle();
  });

  testWidgets('a narrower crossfade still crops the outgoing frame at its new width', (tester) async {
    final identity = FrostLayoutIdentity()..update(0, viewport: 400);
    addTearDown(identity.dispose);
    late StateSetter update;
    var width = 400.0;
    await tester.pumpWidget(
      frostTestApp(
        Align(
          alignment: Alignment.topLeft,
          child: StatefulBuilder(
            builder: (context, set) {
              update = set;
              return SizedBox(
                width: width,
                height: 100,
                child: FrostLayoutCrossfade(layoutIdentity: identity, child: const ColoredBox(color: Color(0xFF3060C0))),
              );
            },
          ),
        ),
      ),
    );
    identity.update(Object(), viewport: 300);
    update(() => width = 300);
    await tester.pump();
    final paint = tester.renderObject<RenderCustomPaint>(
      find.descendant(of: find.byType(FrostLayoutCrossfade), matching: find.byType(CustomPaint)).first,
    );
    expect(paint, paints..drawImageRect(destination: const Rect.fromLTWH(0, 0, 300, 100)));
    await tester.pumpAndSettle();
  });
}
