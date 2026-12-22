import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets('assistive technology can choose a bottom bar destination', (tester) async {
    tester.view.physicalSize = const Size(395, 793);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final chosen = <int>[];
    await tester.pumpWidget(
      frostTestApp(
        FrostShell(
          destinations: [
            FrostNavDestination(icon: testIcons.image, label: 'Home'),
            FrostNavDestination(icon: testIcons.search, label: 'Other'),
          ],
          selectedIndex: 0,
          atDestinationRoot: true,
          onDestinationSelected: chosen.add,
          canGoBack: false,
          onBack: () {},
          showsMobileNavigation: true,
          child: const FrostShellDestination(child: SizedBox.expand()),
        ),
        platform: TargetPlatform.android,
      ),
    );
    final item = find.semantics.byLabel('Other');
    expect(item, isSemantics(label: 'Other', isButton: true, hasTapAction: true));
    tester.semantics.tap(item);
    await tester.pumpAndSettle();
    expect(chosen, [1]);
    semantics.dispose();
  });
}
