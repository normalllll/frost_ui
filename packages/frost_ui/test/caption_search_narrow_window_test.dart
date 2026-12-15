import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';
import 'window_caption_test.dart' show FakeWindow;

void main() {
  late TextEditingController editing;
  late FocusNode focus;
  setUp(() {
    editing = TextEditingController();
    focus = FocusNode();
  });
  tearDown(() {
    editing.dispose();
    focus.dispose();
  });

  Future<void> pump(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final window = FakeWindow();
    addTearDown(window.dispose);
    await tester.pumpWidget(
      frostTestApp(
        CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.keyK, control: true): focus.requestFocus},
          child: Focus(
            autofocus: true,
            child: FrostWindowCaptionScope(
              window: window,
              child: FrostShell(
                destinations: [
                  for (final label in ['Home', 'Browse', 'Tasks', 'Settings']) FrostNavDestination(icon: testIcons.image, label: label),
                ],
                selectedIndex: 0,
                atDestinationRoot: true,
                onDestinationSelected: (_) {},
                canGoBack: false,
                onBack: () {},
                showsMobileNavigation: true,
                brand: const FrostShellBrand(expanded: Text('Application')),
                titleBarSearchPlacement: FrostCaptionSearchPlacement.end,
                titleBarSearch: FrostCaptionSearch(
                  controller: editing,
                  focusNode: focus,
                  placeholder: 'Search',
                  onSubmitted: (_) {},
                  content: const SizedBox(key: ValueKey('results'), height: 120),
                ),
                child: const FrostShellDestination(child: SizedBox.expand()),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final icon = find.byWidgetPredicate((w) => w is FrostButton && w.label == 'Search');
  final results = find.byKey(const ValueKey('results'));

  Future<void> expectOpen(WidgetTester tester) async {
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
    expect(find.byType(FrostSearchInput).hitTestable(), findsOneWidget);
    expect(results, findsOneWidget);
    expect(tester.takeException(), isNull);
  }

  testWidgets('a narrow sidebar window keeps the title-row search in the row, where pressing it opens it in place', (tester) async {
    await pump(tester, const Size(720, 717));
    final field = find.byType(FrostSearchInput).hitTestable();
    expect(field.evaluate().length + icon.hitTestable().evaluate().length, 1);
    final target = field.evaluate().isEmpty ? icon : field;
    expect(tester.getRect(target).bottom, lessThanOrEqualTo(tester.getRect(find.byType(FrostContentViewport)).top + 1));
    await tester.tap(target);
    await expectOpen(tester);
  });

  testWidgets('Ctrl+K opens the title-row search in a narrow sidebar window', (tester) async {
    await pump(tester, const Size(720, 717));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await expectOpen(tester);
  });

  testWidgets('a wide sidebar window keeps the resting field', (tester) async {
    await pump(tester, const Size(1147, 717));
    expect(icon, findsNothing);
    expect(find.byType(FrostSearchInput).hitTestable(), findsOneWidget);
  });
}
