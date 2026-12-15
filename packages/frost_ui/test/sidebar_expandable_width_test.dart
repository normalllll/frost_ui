import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';
import 'window_caption_test.dart' show FakeWindow;

final _labels = ['Home', 'Browse', 'Tasks', 'Settings'];

Future<void> _pump(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 717);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final window = FakeWindow();
  addTearDown(window.dispose);
  await tester.pumpWidget(
    frostTestApp(
      FrostWindowCaptionScope(
        window: window,
        child: FrostShell(
          destinations: [for (final label in _labels) FrostNavDestination(icon: testIcons.image, label: label)],
          selectedIndex: 0,
          onDestinationSelected: (_) {},
          atDestinationRoot: true,
          showsMobileNavigation: true,
          canGoBack: false,
          onBack: () {},
          initiallyExpanded: true,
          child: const FrostShellDestination(child: SizedBox.expand()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

double _pageStart(WidgetTester tester) => tester.getRect(find.byType(FrostContentViewport)).left;

void main() {
  testWidgets('a 1132-wide layout shows the remembered expanded sidebar with labels beside the page, and the toggle works there', (tester) async {
    await _pump(tester, 1132);
    expect(_pageStart(tester), greaterThanOrEqualTo(176));
    for (final label in _labels) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.getSize(find.byType(FrostContentViewport)).width, greaterThanOrEqualTo(1132 - 240));

    await tester.tap(findFrostTooltip('L.collapseNavigation'));
    await tester.pumpAndSettle();
    expect(_pageStart(tester), 60);

    await tester.tap(findFrostTooltip('L.expandNavigation'));
    await tester.pumpAndSettle();
    expect(_pageStart(tester), greaterThanOrEqualTo(176));
  });

  testWidgets('a layout narrower than 1080 keeps the icon rail whatever the remembered choice', (tester) async {
    await _pump(tester, 1079);
    expect(_pageStart(tester), 60);
    await _pump(tester, 1080);
    expect(_pageStart(tester), greaterThanOrEqualTo(176));
  });
}
