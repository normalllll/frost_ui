import 'package:flutter/widgets.dart';

enum FrostFieldAppearance {
  standard,
  composer,
  subtle,
  onMedia,

  /// No fill and no edge in any state, focus and error included, for an input
  /// inside a surface that is the field: that surface shows the focus and marks
  /// an error. Through a FrostFieldScope it also reaches field-shaped buttons,
  /// such as a picker's, which need the same of their surface. Size, insets and
  /// supporting text are those of [standard].
  frameless,
}

/// Shared appearance data stays below fields and overlay rendering.
class FrostFieldAppearanceData extends InheritedWidget {
  const FrostFieldAppearanceData({required this.appearance, required super.child, super.key});
  final FrostFieldAppearance? appearance;
  @override
  bool updateShouldNotify(FrostFieldAppearanceData oldWidget) => appearance != oldWidget.appearance;
}
