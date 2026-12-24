import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show AnimatedTheme, Theme;

import '../foundation/_app_themes.dart';
import '../foundation/field_appearance.dart';
import '../foundation/metrics.dart';
import '../foundation/tokens.dart';
import '../surface/_backdrop_veil.dart';
import '../surface/_window_background.dart';
import '_on_media_chrome_scope.dart';
import '_surroundings.dart';
import 'surface.dart';

/// Gives the Frost components in [child] the app's light or dark look, for
/// content on a part of the page whose ground does not follow the app, such as
/// a sheet of paper with a colour of its own.
///
/// The part uses the theme the app has for [brightness], with the tone and
/// accent the user chose for it, and follows the app when those, the density or
/// the locale change. Changing [brightness] keeps the state and focus inside.
/// Where the app's page around it already has that brightness it changes nothing.
/// Over media it ends the media look of the controls around it.
///
/// It paints nothing: the app paints an opaque ground of that brightness
/// behind it. Menus, popovers, sheets, dialogs, toasts and tooltips opened from
/// inside keep the look of the app around the part. Requires `FrostApp`.
class FrostBrightnessScope extends StatelessWidget {
  const FrostBrightnessScope({required this.brightness, required this.child, super.key});
  final Brightness brightness;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = FrostAppThemes.of(context, brightness);
    final around = FrostPageTheme.of(context);
    final media = FrostOnMediaChromeScope.inkOf(context) != null || FrostChromeOverMedia.declaredOf(context);
    final fields = context.dependOnInheritedWidgetOfExactType<FrostFieldAppearanceData>()?.appearance;
    final follows = !media && around.brightness == brightness;
    final window = FrostWindowBackgroundScope.maybeOf(context);
    final veil = context.dependOnInheritedWidgetOfExactType<FrostBackdropVeilScope>()?.veil;
    final (:isGlass, :background) = switch (FrostSurfaceScope.maybeOf(context)) {
      final surface? => (isGlass: surface.isGlass, background: surface.background),
      null => (isGlass: false, background: _windowGround(context)),
    };
    final outer = FrostSurroundings.maybeOf(context);
    return AnimatedTheme(
      data: theme,
      // As the app's own theme changes.
      duration: FrostMotion.duration(context, FrostMotion.layoutFade),
      curve: Curves.easeInOutCubic,
      // Below the theme, so that an overlay capturing both takes this one last.
      child: FrostSurroundings(
        theme: outer == null ? around : outer.theme,
        isGlass: outer == null ? isGlass : outer.isGlass,
        background: outer == null ? background : outer.background,
        window: outer == null ? window : outer.window,
        child: FrostAmbientThemeScope(
          tokens: theme.extension<FrostThemeTokens>()!,
          child: FrostWindowBackgroundScope.copy(
            follows ? window : const FrostWindowBackgroundScope(hasAmbient: false, forceSolidBase: true, child: SizedBox.shrink()),
            child: FrostBackdropVeilScope(
              veil: follows ? veil : null,
              child: Builder(
                builder: (context) {
                  final tokens = FrostThemeTokens.of(context);
                  return FrostSurfaceScope(
                    isGlass: follows && isGlass,
                    // Cards stand apart from the app's ground as from a content
                    // page of this brightness.
                    background: follows
                        ? background
                        : tokens.isDark
                        ? tokens.canvas
                        : tokens.surface,
                    child: DefaultTextStyle.merge(
                      style: follows ? null : TextStyle(color: tokens.textPrimary, shadows: const []),
                      child: FrostChromeOverMedia.none(
                        child: FrostOnMediaChromeScope.none(
                          child: FrostPageTheme.reset(
                            child: FrostFieldAppearanceData(appearance: fields == FrostFieldAppearance.onMedia ? null : fields, child: child),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Color _windowGround(BuildContext context) {
  final tokens = FrostThemeTokens.of(context);
  return frostWindowBackgroundOf(context, tokens) ?? tokens.canvas;
}

/// Puts [child], an overlay that inherits from the widget that opened it, back
/// in the look around any [FrostBrightnessScope] it was opened from.
Widget frostOverlaySurroundings(Widget child) => Builder(
  builder: (context) => switch (FrostSurroundings.maybeOf(context)) {
    null => child,
    final around => FrostOnMediaChromeScope.none(
      child: FrostWindowBackgroundScope.copy(
        around.window,
        child: FrostSurfaceScope(
          isGlass: around.isGlass,
          background: around.background,
          child: Theme(data: around.theme, child: child),
        ),
      ),
    ),
  },
);
