import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/controls/_field_frame.dart';

import 'support.dart';

const _ratio = 2.75;

void main() {
  late TextEditingController controller;
  setUp(() => controller = TextEditingController());
  tearDown(() => controller.dispose());

  // A kept-alive tab holding a field at a fractional position, as a chat
  // composer under a tab bar sits on a phone.
  Widget tabs() => frostTestApp(
    platform: TargetPlatform.android,
    FrostDefaultTabController(
      length: 2,
      child: Column(
        children: [
          const FrostTabBar(tabs: [FrostTab(label: 'Chat'), FrostTab(label: 'About')]),
          Expanded(
            child: FrostTabView(
              children: [
                FrostKeepAlive(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16.3, 0, 16.3, 7.3),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FrostTextField(controller: controller, placeholder: 'Say something'),
                    ),
                  ),
                ),
                const Center(child: Text('About the room')),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  RenderFrostFieldPaint fieldPaint(WidgetTester tester) => tester.renderObject<RenderFrostFieldPaint>(
    find.descendant(of: find.byType(FrostTextField, skipOffstage: false), matching: find.byType(FrostFieldPaint, skipOffstage: false), skipOffstage: false),
  );

  Future<void> phone(WidgetTester tester, {Size size = const Size(390, 844)}) async {
    tester.view.devicePixelRatio = _ratio;
    tester.view.physicalSize = size * _ratio;
    addTearDown(tester.view.reset);
  }

  // Switches tabs while something keeps the field repainting, so its page
  // repaints on the frame the tab view moves it off screen.
  Future<void> switchTo(WidgetTester tester, String tab) async {
    await tester.tap(find.text(tab).last);
    for (var frame = 0; frame < 60; frame++) {
      fieldPaint(tester).markNeedsPaint();
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull, reason: 'frame $frame to $tab');
    }
    await tester.pumpAndSettle();
  }

  // The painted fill's edges in physical pixels, against the window origin.
  List<double> paintedEdges(WidgetTester tester) {
    final box = fieldPaint(tester), canvas = TestRecordingCanvas();
    box.paint(TestRecordingPaintingContext(canvas), Offset.zero);
    final fill = canvas.invocations.firstWhere((call) => call.invocation.memberName == #drawRSuperellipse).invocation.positionalArguments.first as RSuperellipse;
    final origin = box.localToGlobal(Offset.zero);
    return [origin.dx + fill.left, origin.dy + fill.top, origin.dx + fill.right, origin.dy + fill.bottom].map((edge) => edge * _ratio).toList();
  }

  void expectSnapped(WidgetTester tester) {
    final origin = fieldPaint(tester).localToGlobal(Offset.zero);
    // The field itself sits between device pixels, so the snapping is real.
    expect((origin.dy * _ratio - (origin.dy * _ratio).round()).abs(), greaterThan(.01));
    for (final edge in paintedEdges(tester)) {
      expect(edge, closeTo(edge.roundToDouble(), 1e-6));
    }
  }

  testWidgets('an empty field on a tab moved off screen while repainting paints without a non-finite frame', (tester) async {
    await phone(tester);
    await tester.pumpWidget(tabs());
    await tester.pumpAndSettle();
    expectSnapped(tester);
    await switchTo(tester, 'About');
    expect(find.text('About the room'), findsOneWidget);
    expect(fieldPaint(tester).localToGlobal(Offset.zero).isFinite, isFalse, reason: 'the kept-alive page has a zero paint transform');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a field with a draft keeps its text, focus and pixel snapping across the trip and a window change', (tester) async {
    await phone(tester);
    await tester.pumpWidget(tabs());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), '还没写完');
    await tester.pump();
    await switchTo(tester, 'About');
    await switchTo(tester, 'Chat');
    expect(controller.text, '还没写完');
    expect(find.text('还没写完'), findsOneWidget);
    expectSnapped(tester);
    await tester.tap(find.byType(FrostTextField));
    await tester.pump();
    await tester.enterText(find.byType(EditableText), '还没写完，再加一句');
    await tester.pump();
    expect(controller.text, '还没写完，再加一句');
    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
    await phone(tester, size: const Size(844, 390));
    await tester.pumpAndSettle();
    expectSnapped(tester);
    await switchTo(tester, 'About');
    await phone(tester);
    await tester.pumpAndSettle();
    await switchTo(tester, 'Chat');
    expect(controller.text, '还没写完，再加一句');
    expectSnapped(tester);
    expect(tester.takeException(), isNull);
  });
}
