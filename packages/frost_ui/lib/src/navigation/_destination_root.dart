import 'package:flutter/widgets.dart';

/// Marks the root page of a shell destination: the page under
/// [FrostShellDestination], or a secondary destination's root page.
class FrostDestinationRoot extends InheritedWidget {
  const FrostDestinationRoot({required this.route, required super.child, this.secondary = false, super.key});

  /// The route of the marked page.
  final ModalRoute<Object?>? route;

  /// Whether the page is a secondary destination's root.
  final bool secondary;

  /// Whether the shell's visible navigation names the page of [context]: it is
  /// a destination root (the marked route, or the first route of a Navigator
  /// inside it, such as a router's retained branch) and that navigation lists
  /// its destination. The [sidebar] lists every destination; the bottom bar
  /// only the primary ones, since a secondary destination is pushed over the
  /// opener there. Pages pushed above a root are never named.
  static bool namedByNavigation(BuildContext context, {required bool sidebar}) {
    final root = context.getInheritedWidgetOfExactType<FrostDestinationRoot>();
    if (root == null || !sidebar && root.secondary) return false;
    final route = ModalRoute.of(context);
    return route == root.route || (route?.isFirst ?? false);
  }

  @override
  bool updateShouldNotify(FrostDestinationRoot oldWidget) => route != oldWidget.route || secondary != oldWidget.secondary;
}

/// The route of a page that can host every secondary destination in turn.
abstract interface class FrostSharedDestinationRoute {
  /// Whether this is such a page and lies directly on [destination]'s. One
  /// opened from another page belongs to that page and goes with it.
  bool sharedAbove(Route<Object?> destination);
}
