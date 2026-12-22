import 'package:flutter/widgets.dart';

import 'sheet.dart';

/// Internal adaptive-panel policy, without another public Popover parameter.
class FrostPopoverDetents extends InheritedWidget {
  const FrostPopoverDetents({required this.detents, required super.child, super.key});
  final List<FrostSheetDetent> detents;
  static List<FrostSheetDetent>? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostPopoverDetents>()?.detents;
  @override
  bool updateShouldNotify(FrostPopoverDetents oldWidget) => detents != oldWidget.detents;
}

/// The height a popover shows its content in, below its title, before the panel
/// scrolls. Null in a sheet, which sizes and scrolls its content itself.
class FrostPopoverExtent extends InheritedWidget {
  const FrostPopoverExtent({required this.height, required super.child, super.key});
  final double height;
  static double? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostPopoverExtent>()?.height;
  @override
  bool updateShouldNotify(FrostPopoverExtent oldWidget) => height != oldWidget.height;
}
