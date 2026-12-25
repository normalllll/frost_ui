import 'package:flutter/widgets.dart';

/// Library-only: how a cropping media area shows the picture below it, at rest
/// and where a shared media flight starts or ends. The centre, with nothing
/// over it, unless an area says otherwise.
class FrostMediaCrop extends InheritedWidget {
  const FrostMediaCrop({required this.alignment, required super.child, this.overlay, super.key});

  /// The part of the picture that stays.
  final Alignment alignment;

  /// Lies over the visible area. A shared media hero below draws it, as its own
  /// child is as large as the whole picture; so it leaves with the picture when
  /// a flight takes off.
  final Widget? overlay;

  /// [listen] false reads it without a rebuild dependency, for a flight
  /// snapshot taken outside build.
  static ({Alignment alignment, Widget? overlay}) of(BuildContext context, {bool listen = true}) {
    final area = listen ? context.dependOnInheritedWidgetOfExactType<FrostMediaCrop>() : context.getInheritedWidgetOfExactType<FrostMediaCrop>();
    return (alignment: area?.alignment ?? Alignment.center, overlay: area?.overlay);
  }

  @override
  bool updateShouldNotify(FrostMediaCrop oldWidget) => alignment != oldWidget.alignment || overlay != oldWidget.overlay;
}
