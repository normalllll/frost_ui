import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _floatingRoles = [
  FrostSurfaceRole.chrome,
  FrostSurfaceRole.onMediaChrome,
  FrostSurfaceRole.glassPanel,
  FrostSurfaceRole.overlay,
  FrostSurfaceRole.sheet,
];

// The caption scope sits above the app, as FrostWindowHost places it, so
// overlays such as tooltips and menus see the system material too.
Widget _app(Widget child, {required Brightness brightness, required bool material}) {
  final app = frostTestApp(child, brightness: brightness);
  return material ? FrostWindowCaptionScope(systemBackdropActive: true, child: app) : app;
}

Iterable<BoxShadow> _softShadows(WidgetTester tester, Finder within) => tester
    .widgetList<DecoratedBox>(find.descendant(of: within, matching: find.byType(DecoratedBox)))
    .expand(
      (box) => switch (box.decoration) {
        ShapeDecoration(:final shadows) => shadows ?? const <BoxShadow>[],
        BoxDecoration(:final boxShadow) => boxShadow ?? const <BoxShadow>[],
        _ => const <BoxShadow>[],
      },
    )
    .where((shadow) => shadow.blurRadius > 0);

Future<void> _showTooltip(WidgetTester tester, {required Brightness brightness, required bool material}) async {
  await tester.pumpWidget(
    _app(
      Center(child: FrostButton.icon(label: 'Play', icon: testIcons.copy, onPressed: () {})),
      brightness: brightness,
      material: material,
    ),
  );
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  await mouse.moveTo(tester.getCenter(find.byType(FrostButton)));
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
  expect(find.text('Play'), findsOneWidget);
}

Future<void> _openMenu(WidgetTester tester, {required Brightness brightness, required bool material}) async {
  await tester.pumpWidget(
    _app(
      Center(
        child: SizedBox(
          width: 240,
          child: FrostPicker<String>.menu(
            label: 'Type',
            value: 'all',
            options: const [
              FrostPickerOption(value: 'all', label: 'All types'),
              FrostPickerOption(value: 'voice', label: 'Voice'),
            ],
            onChanged: (_) {},
          ),
        ),
      ),
      brightness: brightness,
      material: material,
    ),
  );
  await tester.tap(find.text('All types'));
  await tester.pumpAndSettle();
  expect(find.text('Voice'), findsOneWidget);
}

Future<void> _pumpSurfaces(WidgetTester tester, {required Brightness brightness, required bool material}) async {
  await tester.pumpWidget(
    _app(
      Column(
        children: [
          for (final role in _floatingRoles)
            FrostSurface(role: role, child: const SizedBox(width: 120, height: 40)),
        ],
      ),
      brightness: brightness,
      material: material,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final brightness in Brightness.values) {
    group('over a system material, ${brightness.name}', () {
      testWidgets('a tooltip casts no soft shadow', (tester) async {
        await _showTooltip(tester, brightness: brightness, material: true);
        expect(_softShadows(tester, find.byType(Overlay)), isEmpty);
      });

      testWidgets('a menu casts no soft shadow', (tester) async {
        await _openMenu(tester, brightness: brightness, material: true);
        expect(_softShadows(tester, find.byType(Overlay)), isEmpty);
      });

      testWidgets('floating surfaces cast no soft shadow', (tester) async {
        await _pumpSurfaces(tester, brightness: brightness, material: true);
        for (final role in _floatingRoles) {
          final surface = find.byWidgetPredicate((widget) => widget is FrostSurface && widget.role == role);
          expect(_softShadows(tester, surface), isEmpty, reason: role.name);
        }
      });
    });

    group('over an opaque window, ${brightness.name}', () {
      testWidgets('a tooltip keeps its shadow', (tester) async {
        await _showTooltip(tester, brightness: brightness, material: false);
        expect(_softShadows(tester, find.byType(Overlay)), isNotEmpty);
      });

      testWidgets('a menu keeps its shadow', (tester) async {
        await _openMenu(tester, brightness: brightness, material: false);
        expect(_softShadows(tester, find.byType(Overlay)), isNotEmpty);
      });

      testWidgets('floating surfaces keep their shadows', (tester) async {
        await _pumpSurfaces(tester, brightness: brightness, material: false);
        for (final role in _floatingRoles) {
          final surface = find.byWidgetPredicate((widget) => widget is FrostSurface && widget.role == role);
          expect(_softShadows(tester, surface), isNotEmpty, reason: role.name);
        }
      });
    });
  }
}
