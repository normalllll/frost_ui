import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme, ThemeData;

import '../foundation/tokens.dart';
import '../surface/_window_background.dart';

/// The page's theme around on-media fields, which put their own palette into the
/// theme below. Media surfaces and cards inside them do not hide it.
class FrostPageTheme extends InheritedWidget {
  const FrostPageTheme({required ThemeData this.theme, required super.child, super.key});

  /// Subtree whose own theme is the page's again.
  const FrostPageTheme.reset({required super.child, super.key}) : theme = null;
  final ThemeData? theme;

  /// Outside on-media fields the theme at [context] is the page's.
  static ThemeData of(BuildContext context) => switch (context.dependOnInheritedWidgetOfExactType<FrostPageTheme>()?.theme) {
    final theme? => theme,
    null => Theme.of(context),
  };

  @override
  bool updateShouldNotify(FrostPageTheme oldWidget) => theme != oldWidget.theme;
}

/// What lies around the outermost `FrostBrightnessScope`, for the overlays
/// opened from inside it. One on another route or overlay entry gets the app's
/// theme through [wrap]; one that keeps the ancestors of its trigger is put
/// back by `frostOverlaySurroundings`.
class FrostSurroundings extends InheritedTheme {
  const FrostSurroundings({required this.theme, required this.isGlass, required this.background, required this.window, required super.child, super.key});
  final ThemeData theme;

  /// The surface around the scope.
  final bool isGlass;
  final Color background;
  final FrostWindowBackgroundScope? window;

  static FrostSurroundings? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostSurroundings>();

  /// The tokens an overlay opened from [context] draws with.
  static FrostThemeTokens tokensOf(BuildContext context) => switch (maybeOf(context)) {
    final around? => around.theme.extension<FrostThemeTokens>()!,
    null => FrostThemeTokens.of(context),
  };

  /// Repeats the surroundings below another theme placed inside the scope. An
  /// overlay that captures both takes the innermost one last.
  static Widget repeat(Widget child) => Builder(
    builder: (context) => switch (maybeOf(context)) {
      null => child,
      final around => FrostSurroundings(theme: around.theme, isGlass: around.isGlass, background: around.background, window: around.window, child: child),
    },
  );

  // Read where the overlay lies, so an open one follows the app.
  @override
  Widget wrap(BuildContext context, Widget child) => Theme(
    data: switch (maybeOf(context)) {
      final outer? => outer.theme,
      null => Theme.of(context),
    },
    child: child,
  );

  @override
  bool updateShouldNotify(FrostSurroundings oldWidget) =>
      theme != oldWidget.theme || isGlass != oldWidget.isGlass || background != oldWidget.background || !identical(window, oldWidget.window);
}
