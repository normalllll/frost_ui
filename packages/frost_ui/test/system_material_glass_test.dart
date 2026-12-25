import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

final _root = GlobalKey();

class _Lines extends CustomPainter {
  const _Lines(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    for (var x = 0.0; x < size.width; x += 4) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 2, size.height), Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_Lines oldDelegate) => color != oldDelegate.color;
}

/// The steps between neighbouring pixels in the middle of a glass surface over
/// fine lines, as seen on [canvas]; 255 is black beside white.
Future<int> _sharpness(WidgetTester tester, FrostSurfaceRole role, Brightness brightness, {required bool material}) async {
  final dark = brightness == Brightness.dark;
  Widget app = frostTestApp(
    Stack(
      children: [
        if (!material) Positioned.fill(child: ColoredBox(color: dark ? const Color(0xFF202020) : const Color(0xFFF3F3F3))),
        Positioned.fill(child: CustomPaint(painter: _Lines(dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000)))),
        Center(
          child: SizedBox(
            width: 300,
            height: 200,
            child: FrostSurface(role: role, child: const SizedBox.expand()),
          ),
        ),
      ],
    ),
    brightness: brightness,
  );
  if (material) app = FrostWindowCaptionScope(systemBackdropActive: true, child: app);
  await tester.pumpWidget(RepaintBoundary(key: _root, child: app));
  await tester.pumpAndSettle();
  final bytes = (await tester.runAsync(() async {
    final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(_root)).toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final row = Uint8List.sublistView(data, 300 * image.width * 4, 301 * image.width * 4);
    image.dispose();
    return row;
  }))!;
  final canvas = dark ? 32 : 243;
  int seen(int x) => bytes[x * 4] + canvas * (255 - bytes[x * 4 + 3]) ~/ 255;
  var step = 0;
  for (var x = 380; x < 420; x++) {
    step = math.max(step, (seen(x) - seen(x + 1)).abs());
  }
  return step;
}

void main() {
  for (final brightness in Brightness.values) {
    for (final role in [FrostSurfaceRole.overlay, FrostSurfaceRole.glassPanel, FrostSurfaceRole.chrome]) {
      testWidgets('${role.name} glass leaves nothing sharp over a system material, ${brightness.name}', (tester) async {
        final opaque = await _sharpness(tester, role, brightness, material: false);
        final mica = await _sharpness(tester, role, brightness, material: true);
        expect(opaque, lessThanOrEqualTo(1));
        expect(mica, lessThanOrEqualTo(1));
      });
    }
  }
}
