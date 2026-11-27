import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  group('page header titles', () {
    Future<void> pump(WidgetTester tester, Widget title, {TargetPlatform platform = TargetPlatform.android, Size size = const Size(390, 844), double textScale = 1}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        frostTestApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: Column(children: [FrostPageHeader(title: title)]),
            ),
          ),
          platform: platform,
        ),
      );
    }

    // The desktop header keeps its fixed row up to text scale 1.3.
    for (final (platform, size, scales) in [(TargetPlatform.android, const Size(390, 844), [1.0]), (TargetPlatform.windows, const Size(900, 640), [1.0, 1.3])]) {
      for (final textScale in scales) {
        testWidgets('a composed two-line title keeps its roles and fits the fixed header $platform at text scale $textScale', (tester) async {
          await pump(
            tester,
            const Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FrostText('Title', role: FrostTextRole.rowTitle),
                FrostText('Source', role: FrostTextRole.footnote, tone: FrostTextTone.tertiary),
              ],
            ),
            platform: platform,
            size: size,
            textScale: textScale,
          );
          expect(tester.takeException(), isNull, reason: 'no RenderFlex overflow in the fixed header');
          final title = tester.renderObject<RenderParagraph>(find.text('Title')).text.style!;
          final rowTitle = FrostTypography.of(tester.element(find.byType(FrostPageHeader))).style(FrostTextRole.rowTitle);
          expect(title.fontSize, rowTitle.fontSize, reason: 'the role the app asked for is not replaced by the page-title role');
          expect(tester.getSize(find.byType(FrostPageHeader)).height, lessThanOrEqualTo(52));
        });
      }
    }

    testWidgets('a bare FrostText title still takes the page-title role', (tester) async {
      await pump(tester, const FrostText('Title', role: FrostTextRole.headline));
      final style = tester.renderObject<RenderParagraph>(find.text('Title')).text.style!;
      final title1 = FrostTypography.of(tester.element(find.byType(FrostPageHeader))).style(FrostTextRole.title1);
      expect(style.fontSize, title1.fontSize);
    });
  });

  testWidgets('bottom navigation keeps a six-character label on one line at 1.3x text in 390 logical pixels', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const labels = ['ブラウズ', '検索', 'ダウンロード', '設定'];
    await tester.pumpWidget(
      frostTestApp(
        MediaQuery(
          data: MediaQueryData(size: const Size(390, 844), textScaler: const TextScaler.linear(1.3)),
          child: FrostShell(
            navigationPlacement: FrostNavigationPlacement.bottom,
            destinations: [for (final label in labels) FrostNavDestination(icon: testIcons.image, label: label)],
            selectedIndex: 0,
            atDestinationRoot: true,
            onDestinationSelected: (_) {},
            canGoBack: false,
            onBack: () {},
            showsMobileNavigation: true,
            child: const FrostShellDestination(child: SizedBox.expand()),
          ),
        ),
        platform: TargetPlatform.android,
      ),
    );
    await tester.pumpAndSettle();
    final text = tester.renderObject<RenderParagraph>(find.text('ダウンロード'));
    final line = text.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 6));
    expect(line.map((box) => box.top).toSet(), hasLength(1), reason: 'one line: every glyph box shares a top');
    expect(tester.takeException(), isNull);
  });
}
