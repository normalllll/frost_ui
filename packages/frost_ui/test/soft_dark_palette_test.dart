import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/foundation/color_math.dart' show colorContrast;
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  const standard = FrostPalettes.pink;
  final soft = standard.withSoftDark();
  FrostThemeTokens dark(FrostPalettes palettes, {FrostTone tone = FrostTone.neutral, Color? accent}) =>
      palettes.palette(Brightness.dark, tone, accent ?? palettes.darkDefaultAccent);

  double onto(Color ink, Color surface) => colorContrast(Color.alphaBlend(ink, surface), surface);

  test('only the neutral dark differs, and the standard palettes keep theirs', () {
    expect(standard.darkNeutral.canvas, const Color(0xFF151515));
    for (final tone in FrostTone.values) {
      expect(soft.palette(Brightness.light, tone, soft.lightDefaultAccent), standard.palette(Brightness.light, tone, standard.lightDefaultAccent));
      expect(
        dark(soft, tone: tone) == dark(standard, tone: tone),
        tone != FrostTone.neutral,
        reason: '$tone',
      );
    }
    expect(soft.accentPresets, standard.accentPresets);
    expect(soft.categorical, standard.categorical);
  });

  test('it is kept when accents change, before or after it is chosen', () {
    const accent = Color(0xFF4C8DFF);
    for (final palettes in [standard.withSoftDark().copyWith(darkDefaultAccent: accent), standard.copyWith(darkDefaultAccent: accent).withSoftDark()]) {
      expect(dark(palettes), dark(soft, accent: accent));
      expect(palettes.darkNeutral.accent, accent);
    }
  });

  test('every role keeps its place in the order of the standard neutral dark', () {
    List<double> levels(FrostThemeTokens t) => [
      for (final color in [
        t.canvas,
        t.surfaceInset,
        t.surface,
        t.surfaceMuted,
        t.surfaceRaised,
        t.surfaceTint,
        t.line,
        t.threadLine,
        t.textTertiary,
        t.textSecondary,
        t.textPrimary,
      ])
        color.computeLuminance(),
    ];
    for (final tokens in [dark(standard), dark(soft)]) {
      final light = levels(tokens);
      expect([...light]..sort(), light);
      expect(light.toSet(), hasLength(light.length));
      expect(tokens.hoverSurface.computeLuminance(), greaterThan(tokens.surfaceMuted.computeLuminance()));
      expect(tokens.pressedSurface.computeLuminance(), greaterThan(tokens.hoverSurface.computeLuminance()));
    }
  });

  test('text, selection, focus and disabled text can be read or told apart with every accent that can be chosen', () {
    final accents = [
      ...soft.accentPresets,
      for (var red = 0; red <= 255; red += 51)
        for (var green = 0; green <= 255; green += 51)
          for (var blue = 0; blue <= 255; blue += 51) Color.fromARGB(255, red, green, blue),
    ].where((accent) => validateAccent(accent, Brightness.dark, soft).canApply);
    expect(accents.length, greaterThan(150));
    for (final accent in accents) {
      final t = dark(soft, accent: accent);
      for (final surface in [t.canvas, t.surface, t.surfaceRaised, t.surfaceTint]) {
        for (final ink in [t.textPrimary, t.textSecondary, t.textTertiary, t.accentInk]) {
          expect(onto(ink, surface), greaterThanOrEqualTo(4.5), reason: '$ink on $surface');
        }
        final selected = Color.alphaBlend(t.selectionFill, surface);
        expect(colorContrast(t.selectionInk, selected), greaterThanOrEqualTo(4.5), reason: '$accent on $surface');
        expect(onto(t.focus, surface), greaterThanOrEqualTo(3));
        expect(onto(t.disabledText, surface), allOf(greaterThan(1.3), lessThan(onto(t.textTertiary, surface) * .6)));
      }
    }
  });

  testWidgets('a theme built from it carries its colours', (tester) async {
    final theme = FrostTheme.build(
      config: testConfig.copyWith(palettes: soft),
      brightness: Brightness.dark,
      platform: TargetPlatform.windows,
      locale: const Locale('en'),
    );
    expect(theme.extension<FrostThemeTokens>(), dark(soft));
    expect(theme.scaffoldBackgroundColor.a == 0 || theme.scaffoldBackgroundColor == dark(soft).canvas, isTrue);
  });

  testWidgets('the inverse surface of the light theme takes the chosen dark one and can be read', (tester) async {
    final scheme = FrostTheme.build(
      config: testConfig.copyWith(palettes: soft),
      brightness: Brightness.light,
      platform: TargetPlatform.windows,
      locale: const Locale('en'),
    ).colorScheme;
    expect(scheme.inverseSurface, dark(soft).surface);
    expect(onto(scheme.onInverseSurface, scheme.inverseSurface), greaterThanOrEqualTo(4.5));
  });
}
