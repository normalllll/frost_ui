import 'dart:ui';
import '_media_contrast.dart';
import 'color_math.dart';
import 'tokens.dart';

// These are floors, not an
// assumption about a palette's contrast; the shared solver checks both float
// and eight-bit framebuffer colors against the worst possible backdrop.
const frostGlassLightFillMinimum = .6;
const frostGlassDarkFillMinimum = .7;
const frostGlassSaturation = 1.25;
const _glassInkCacheLimit = 64;
final _glassInks = <(Color, Color, double, double), Color>{};

double frostGlassFillOpacity(Color surface, Color ink, bool dark) => frostContrastScrimOpacity(
  surface: surface,
  ink: ink,
  worst: dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
  minimum: dark ? frostGlassDarkFillMinimum : frostGlassLightFillMinimum,
);

Color frostGlassInk(Color surface, Color primary, bool dark, double minimumAlpha, double contrast) {
  final background = Color.alphaBlend(
    surface.withValues(alpha: frostGlassFillOpacity(surface, primary, dark)),
    dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
  );
  final key = (background, primary, minimumAlpha, contrast);
  if (_glassInks[key] case final cached?) return cached;
  if (_glassInks.length >= _glassInkCacheLimit) _glassInks.clear();
  bool passes(double a) {
    final ink = primary.withValues(alpha: a);
    return colorContrast(Color.alphaBlend(ink, background), background) >= contrast &&
        colorContrast(Color(Color.alphaBlend(ink, background).toARGB32()), Color(background.toARGB32())) >= contrast;
  }

  var low = minimumAlpha, high = 1.0;
  if (passes(low)) return _glassInks[key] = primary.withValues(alpha: low);
  for (var i = 0; i < 18; i++) {
    final mid = (low + high) / 2;
    if (passes(mid)) {
      high = mid;
    } else {
      low = mid;
    }
  }
  return _glassInks[key] = primary.withValues(alpha: high);
}

/// Filter alpha that makes a fixed static blur fade as a whole with its fill.
/// With fill alpha a*p, the filtered contribution is exactly p*(1-a);
/// the remaining contribution is the unfiltered backdrop, never extra frost.
double frostGlassFilterOpacity(double progress, double fillAlpha) => fillAlpha >= 1 ? 0 : progress * (1 - fillAlpha) / (1 - fillAlpha * progress);

ImageFilter frostGlassFilter({required double sigma, required double opacity}) {
  const s = frostGlassSaturation, r = .2126 * (1 - s), g = .7152 * (1 - s), b = .0722 * (1 - s);
  return ImageFilter.compose(
    // Process color/alpha before sampling. Processing an already blurred hard
    // media edge produced visible quantized bands in desktop chrome.
    outer: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp),
    inner: ColorFilter.matrix([r + s, g, b, 0, 0, r, g + s, b, 0, 0, r, g, b + s, 0, 0, 0, 0, 0, opacity, 0]),
  );
}

// Panel and card layers over an actual translucent base: a faint wash that
// separates the layer from the window material while letting it show through.
Color frostWindowLayerFill(bool dark) => dark ? const Color(0x4C3A3A3A) : const Color(0x80FFFFFF);
Color frostWindowCardFill(bool dark) => dark ? const Color(0x0DFFFFFF) : const Color(0xB3FFFFFF);

// Dark Mica over a dark desktop stays below this; the content layer is solved
// against it where the system backdrop's colour is not known.
const _darkSystemBackdropCeiling = Color(0xFF2C2C2C);

/// The dark content area's layer over a translucent window: black at the
/// least alpha that keeps [behind] (the window's colour, or a dark system
/// backdrop's ceiling when unknown), with [lift] laid over it, no lighter
/// than [canvas]. The content area is then the window's darkest layer while
/// the art or the system backdrop still shows through it.
Color frostDarkContentLayer(Color canvas, Color? behind, {Color lift = const Color(0x00000000)}) {
  final base = Color.alphaBlend(lift, behind ?? _darkSystemBackdropCeiling);
  final target = canvas.computeLuminance();
  if (base.computeLuminance() <= target) return const Color(0x00000000);
  var low = 0.0, high = 1.0;
  for (var step = 0; step < 16; step++) {
    final middle = (low + high) / 2;
    if (Color.alphaBlend(Color.fromRGBO(0, 0, 0, middle), base).computeLuminance() <= target) {
      high = middle;
    } else {
      low = middle;
    }
  }
  return Color.fromRGBO(0, 0, 0, high);
}

// Navigation stays legible over moving text even when a platform sampler is
// weak or temporarily deferred. Bound the residual black/white contrast, not
// just the foreground ink contrast. This is a conservative cross-platform floor.
const frostNavigationBackdropContrastMaximum = 1.3;
final _navigationFills = <(Color, double), double>{};
double frostNavigationGlassFillOpacity(Color surface, double minimum) {
  final key = (surface, minimum);
  if (_navigationFills[key] case final cached?) return cached;
  if (_navigationFills.length >= _glassInkCacheLimit) _navigationFills.clear();
  bool obscures(double alpha) {
    final fill = surface.withValues(alpha: alpha);
    final black = Color.alphaBlend(fill, const Color(0xFF000000));
    final white = Color.alphaBlend(fill, const Color(0xFFFFFFFF));
    return colorContrast(black, white) <= frostNavigationBackdropContrastMaximum &&
        colorContrast(Color(black.toARGB32()), Color(white.toARGB32())) <= frostNavigationBackdropContrastMaximum;
  }

  if (obscures(minimum)) return _navigationFills[key] = minimum;
  var low = minimum, high = 1.0;
  for (var i = 0; i < 18; i++) {
    final mid = (low + high) / 2;
    if (obscures(mid)) {
      high = mid;
    } else {
      low = mid;
    }
  }
  return _navigationFills[key] = high;
}

/// Black/white-safe chrome fill alpha. The navigation backdrop floor only
/// stands in for a missing blur ([sigma] 0: solid surfaces, reduced
/// transparency, a zero blur factor or a deferred sampler). With blur active
/// chrome takes the ink-contrast glass alpha, solved for both inks, since
/// secondary text sits on headers too; this is also its value over media.
double frostChromeFillOpacity(Color surface, double base, double sigma, {Color? secondary, bool dark = false}) {
  if (sigma == 0) return frostNavigationGlassFillOpacity(surface, base);
  if (secondary == null) return base;
  final readable = frostGlassFillOpacity(surface, secondary, dark);
  return base > readable ? base : readable;
}

/// Frost content model: what blurred chrome over app content can
/// show. Canvas, surface, surfaceRaised, the ambient extremes ([ambient]:
/// the window's worst background, which bounds the bake's brightest dark /
/// darkest light pixel; canvas is the other end), the panel layer fill over
/// both, and both inks blurred into canvas and surface at 25% coverage.
/// Media is not in the model: chrome over registered media uses
/// [frostChromeFillOpacity].
List<Color> frostChromeContentBackdrops(FrostThemeTokens tokens, Color? ambient) {
  final extremes = [tokens.canvas, ?ambient];
  final layer = frostWindowLayerFill(tokens.isDark);
  return [
    tokens.surface,
    tokens.surfaceRaised,
    ...extremes,
    for (final extreme in extremes) Color.alphaBlend(layer, extreme),
    for (final ink in [tokens.textPrimary, tokens.textSecondary])
      for (final base in [tokens.canvas, tokens.surface]) Color.lerp(base, Color.alphaBlend(ink, base), .25)!,
  ];
}

/// Chrome alpha with blur active: the least alpha, at or above the
/// glass minimum, at which both inks keep 4.5:1 over every [backdrops]
/// colour, float and eight-bit.
double frostChromeModelFillOpacity(Color surface, List<Color> backdrops, {required Color primary, required Color secondary, required bool dark}) {
  final key = (surface, primary, secondary, dark, Object.hashAll(backdrops));
  if (_modelFills[key] case final cached?) return cached;
  if (_modelFills.length >= _glassInkCacheLimit) _modelFills.clear();
  var alpha = dark ? frostGlassDarkFillMinimum : frostGlassLightFillMinimum;
  for (final backdrop in backdrops) {
    for (final ink in [primary, secondary]) {
      final needed = frostContrastScrimOpacity(surface: surface, ink: ink, worst: backdrop, minimum: 0);
      if (needed > alpha) alpha = needed;
    }
  }
  return _modelFills[key] = alpha;
}

final _modelFills = <Object, double>{};
