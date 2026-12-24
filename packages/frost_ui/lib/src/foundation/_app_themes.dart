import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show ThemeData;

/// The app's resolved light and dark themes, whichever of them it shows. Each
/// keeps its identity until one of its inputs changes.
class FrostAppThemes extends InheritedWidget {
  const FrostAppThemes({required this.light, required this.dark, required super.child, super.key});
  final ThemeData light, dark;

  static ThemeData of(BuildContext context, Brightness brightness) {
    final themes = context.dependOnInheritedWidgetOfExactType<FrostAppThemes>();
    if (themes == null) {
      throw FlutterError.fromParts([
        ErrorSummary('No FrostApp found: FrostBrightnessScope takes its theme from the app.'),
        ErrorHint('Build the app with FrostApp.router.'),
      ]);
    }
    return brightness == Brightness.dark ? themes.dark : themes.light;
  }

  @override
  bool updateShouldNotify(FrostAppThemes oldWidget) => !identical(light, oldWidget.light) || !identical(dark, oldWidget.dark);
}
