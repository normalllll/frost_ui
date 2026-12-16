import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';

import 'support.dart';

TextStyle _style(WidgetTester tester, String text) => tester.renderObject<RenderParagraph>(find.text(text)).text.style!;

void main() {
  testWidgets('a monospace title1 text uses the monospace family at the title1 size and keeps its tone', (tester) async {
    late FrostTypography typography;
    late FrostThemeTokens tokens;
    await tester.pumpWidget(
      frostTestApp(
        Builder(
          builder: (context) {
            typography = FrostTypography.of(context);
            tokens = FrostThemeTokens.of(context);
            return const Column(
              children: [
                FrostText('U/YNZE-U61D', role: FrostTextRole.title1, tone: FrostTextTone.secondary, monospace: true),
                FrostText('Proportional', role: FrostTextRole.title1, tone: FrostTextTone.secondary),
              ],
            );
          },
        ),
      ),
    );
    final mono = _style(tester, 'U/YNZE-U61D');
    final title1 = typography.style(FrostTextRole.title1);
    final family = typography.style(FrostTextRole.body, monospace: true).fontFamily;
    expect(mono.fontFamily, family);
    expect(mono.fontFamily, isNot(title1.fontFamily));
    expect(mono.fontSize, title1.fontSize);
    expect(mono.fontWeight, title1.fontWeight);
    expect(mono.color, tokens.textSecondary);

    final plain = _style(tester, 'Proportional');
    expect(plain.fontFamily, title1.fontFamily);
    expect(plain.fontSize, title1.fontSize);
  });

  testWidgets('monospace content text keeps the monospace family and takes the content locale', (tester) async {
    late FrostTypography typography;
    await tester.pumpWidget(
      frostTestApp(
        Builder(
          builder: (context) {
            typography = FrostTypography.of(context);
            return const Column(
              children: [
                FrostText('ルーム-U61D', role: FrostTextRole.title1, monospace: true, content: true),
                FrostText('ルーム-0000', role: FrostTextRole.title1, content: true),
              ],
            );
          },
        ),
      ),
    );
    final mono = _style(tester, 'ルーム-U61D');
    final family = typography.style(FrostTextRole.body, monospace: true);
    expect(mono.fontFamily, family.fontFamily);
    expect(mono.fontFamilyFallback, family.fontFamilyFallback);
    expect(mono.fontSize, typography.style(FrostTextRole.title1).fontSize);
    final content = _style(tester, 'ルーム-0000');
    expect(content.fontFamily, isNot(family.fontFamily));
    expect(mono.locale, content.locale);
    expect(mono.locale, isNotNull);
  });

  testWidgets('a selectable monospace text keeps the monospace family', (tester) async {
    late FrostTypography typography;
    await tester.pumpWidget(
      frostTestApp(
        Builder(
          builder: (context) {
            typography = FrostTypography.of(context);
            return const FrostText('U/YNZE-U61D', role: FrostTextRole.title1, monospace: true, selectable: true);
          },
        ),
      ),
    );
    final style = tester.widget<EditableText>(find.byType(EditableText)).style;
    expect(style.fontFamily, typography.style(FrostTextRole.body, monospace: true).fontFamily);
    expect(style.fontSize, typography.style(FrostTextRole.title1).fontSize);
  });
}
