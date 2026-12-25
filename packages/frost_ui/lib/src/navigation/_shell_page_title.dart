import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

typedef _Claim = ({Object owner, Widget title, Object? within, bool spoken});

/// Library-only: the page title a shell's title row or top bar shows. The
/// visible page's header claims it with its declared title and stops drawing
/// that title itself; the last claim among the visible headers wins, so a page
/// pushed over another, or a split view's detail, names the window.
///
/// A page that only states its name claims it too, and gives way to the claims
/// made inside it whatever their order: a header in a Navigator of its own does
/// not claim again when the page around it does.
class FrostShellPageTitle extends ChangeNotifier {
  final _claims = <_Claim>[];
  bool _queued = false, _disposed = false;

  _Claim? get _shown {
    var shown = _claims.lastOrNull;
    while (shown != null) {
      final inside = _claims.where((claim) => identical(claim.within, shown!.owner)).lastOrNull;
      if (inside == null) break;
      shown = inside;
    }
    return shown;
  }

  Object? get owner => _shown?.owner;
  Widget? get title => _shown?.title;

  /// Whether the row reads the title out: only where no page header does.
  bool get spoken => _shown?.spoken ?? false;

  /// Called while the header builds: the header can decide in the same frame,
  /// and the title row hears after it. [within] owns the name of the page the
  /// claim is made in, if that page states one.
  void claim(Object owner, Widget title, {Object? within, bool spoken = false}) => _change(() {
    final claim = (owner: owner, title: title, within: within, spoken: spoken);
    final index = _claims.indexWhere((claim) => identical(claim.owner, owner));
    if (index < 0) {
      _claims.add(claim);
    } else {
      _claims[index] = claim;
    }
  });

  void release(Object owner) => _change(() => _claims.removeWhere((claim) => identical(claim.owner, owner)));

  void _change(VoidCallback change) {
    final before = _shown;
    change();
    if (_shown != before) _notifyLater();
  }

  /// Whether the page of [context] and every page holding its navigator inside
  /// this row's shell are current and on stage. A route over the whole shell,
  /// such as a dialog, covers the title row too, so it does not count.
  bool pageVisible(BuildContext context) {
    if (!TickerMode.valuesOf(context).enabled) return false;
    var route = ModalRoute.of(context);
    while (route != null) {
      final owner = route.navigator;
      if (owner == null || !identical(owner.context.getInheritedWidgetOfExactType<FrostShellPageTitleScope>()?.title, this)) break;
      if (!route.isCurrent && _coveredByPage(route)) return false;
      route = ModalRoute.of(owner.context);
    }
    return true;
  }

  /// Whether a route above [route] covers it as a page. A page route moves
  /// with the next route only when that route is a page too, so a dialog,
  /// sheet or menu above leaves its secondary animation dismissed and the page
  /// stays the visible one.
  static bool _coveredByPage(ModalRoute<Object?> route) => route is! PageRoute || !(route.secondaryAnimation?.isDismissed ?? true);

  /// Whether the page of [context], or a page holding its navigator, is being
  /// removed.
  static bool pageLeaving(BuildContext context) {
    var route = ModalRoute.of(context);
    while (route != null) {
      if (!route.isActive) return true;
      final owner = route.navigator;
      route = owner == null ? null : ModalRoute.of(owner.context);
    }
    return false;
  }

  void _notifyLater() {
    if (_queued) return;
    _queued = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!_disposed) notifyListeners();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class FrostShellPageTitleScope extends InheritedWidget {
  const FrostShellPageTitleScope({required this.title, required super.child, super.key});

  /// Null where the shell has no row that shows page titles: page headers then
  /// draw their own.
  final FrostShellPageTitle? title;

  static FrostShellPageTitle? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostShellPageTitleScope>()?.title;

  @override
  bool updateShouldNotify(FrostShellPageTitleScope oldWidget) => !identical(title, oldWidget.title);
}

/// The page inside which a claim is made, where that page states its name.
class FrostShellPageNameScope extends InheritedWidget {
  const FrostShellPageNameScope({required this.owner, required super.child, super.key});
  final Object owner;

  static Object? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostShellPageNameScope>()?.owner;

  @override
  bool updateShouldNotify(FrostShellPageNameScope oldWidget) => !identical(owner, oldWidget.owner);
}
