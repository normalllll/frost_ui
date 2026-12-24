import 'dart:async';
import 'dart:ui' show SemanticsHitTestBehavior;

import 'package:flutter/widgets.dart';

import '../foundation/_layout_scope.dart';
import '../foundation/control_scope.dart';
import '../foundation/metrics.dart';
import '../foundation/scope.dart';
import '../foundation/sizes.dart';
import '../motion/_material_reveal.dart';
import '../motion/spring.dart';
import '../primitives/_surroundings.dart';
import 'overlay_region.dart';
import 'panel_action.dart';

// Dialogs grow very slightly; sheets travel from their bottom edge.
const _dialogInitialScale = .96;

class FrostModalRouteScope extends InheritedWidget {
  const FrostModalRouteScope({required this.barrierDismissible, required this.compact, required super.child, super.key});
  final bool barrierDismissible, compact;

  static FrostModalRouteScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostModalRouteScope>();

  @override
  bool updateShouldNotify(FrostModalRouteScope oldWidget) => barrierDismissible != oldWidget.barrierDismissible || compact != oldWidget.compact;
}

/// The one way the user leaves a modal: Escape, drag-to-dismiss and the close
/// button come here, and system Back reaches the same route check through the
/// navigator. A PopScope refuses all of them; barrierDismissible: false refuses
/// all but [closeControl], the visible button the caller chose to show.
Future<void> frostDismissModal(BuildContext context, {bool closeControl = false, Object? result}) async {
  final route = ModalRoute.of(context);
  if (route != null && !route.isCurrent) return;
  final navigator = Navigator.of(context);
  if (route is _FrostModalRoute) route._closeControl = closeControl;
  try {
    await navigator.maybePop(result);
  } finally {
    if (route is _FrostModalRoute) route._closeControl = false;
  }
}

/// Whether [frostDismissModal] would close the route, for an action that has
/// work to run first. It asks and changes nothing.
bool frostModalCanDismiss(BuildContext context) => ModalRoute.of(context)?.popDisposition == RoutePopDisposition.pop;

/// [onPushed] runs before this returns, once the route is in its navigator. A
/// failure before that reaches the caller only through the returned future.
Future<T?> pushFrostModal<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required bool barrierDismissible,
  Color? barrierColor,
  bool useRootNavigator = true,
  bool bottomSheet = false,
  VoidCallback? onPushed,
}) async {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final config = FrostScope.configOf(context);
  final solid = FrostScope.maybeOf(context)?.reduceTransparency ?? false;
  final sourceMedia = MediaQuery.of(context);
  final region = FrostOverlayRegionData.maybeOf(context);
  final compact = FrostSizeClass.of(context) == FrostSizeClass.compact;
  final origin = FocusManager.instance.primaryFocus;
  final originContext = context;
  try {
    late final _FrostModalRoute<T> route;
    route = _FrostModalRoute<T>(
      region: region,
      overlay: () => navigator.overlay!.context.findRenderObject()! as RenderBox,
      bottomSheet: bottomSheet,
      reducedMotion: sourceMedia.disableAnimations,
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor ?? FrostSurroundings.tokensOf(context).onMediaScrim,
      barrierLabel: FrostScope.labelsOf(context).dismiss,
      pageBuilder: (routeContext, _, _) => themes.wrap(
        FrostScope(
          config: config,
          reduceTransparency: solid,
          child: Builder(
            builder: (context) => MediaQuery(
              // Keyboard and window metrics remain live while local reading
              // and accessibility preferences cross the route boundary.
              data: MediaQuery.of(context).copyWith(
                textScaler: sourceMedia.textScaler,
                highContrast: sourceMedia.highContrast,
                // Preserve a caller's local reduction without masking a system
                // preference enabled while this retained route is open.
                disableAnimations: sourceMedia.disableAnimations || MediaQuery.disableAnimationsOf(context),
              ),
              child: FrostModalRouteScope(
                compact: compact,
                barrierDismissible: barrierDismissible,
                child: FrostControlScope(
                  size: FrostControlSize.regular,
                  toolbar: false,
                  enabled: true,
                  child: FocusTraversalGroup(
                    policy: ReadingOrderTraversalPolicy(),
                    // Dismissing (Escape by default) always stops at the modal,
                    // even when the route refuses to close, so it never reaches
                    // the page underneath.
                    child: Actions(
                      actions: {
                        DismissIntent: CallbackAction<DismissIntent>(
                          onInvoke: (_) {
                            unawaited(frostDismissModal(context));
                            return null;
                          },
                        ),
                      },
                      child: Focus(
                        child: Semantics(
                          scopesRoute: true,
                          explicitChildNodes: true,
                          hitTestBehavior: SemanticsHitTestBehavior.opaque,
                          child: FrostPanelActionScope(
                            origin: originContext,
                            close: () async {
                              if (!route.isCurrent) return false;
                              navigator.pop<T>();
                              await route.completed;
                              return true;
                            },
                            child: bottomSheet ? Builder(builder: builder) : SafeArea(child: Builder(builder: builder)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final popped = navigator.push<T>(route);
    onPushed?.call();
    return await popped;
  } finally {
    if (origin != null && origin.context != null && origin.canRequestFocus) origin.requestFocus();
  }
}

class _FrostModalRoute<T> extends RawDialogRoute<T> {
  _FrostModalRoute({
    required this.bottomSheet,
    required this.reducedMotion,
    required this.region,
    required this.overlay,
    required super.pageBuilder,
    required super.barrierDismissible,
    required super.barrierColor,
    required super.barrierLabel,
  }) : super(
         transitionDuration: reducedMotion
             ? FrostMotion.reducedFade
             : bottomSheet
             ? FrostMotion.page
             : FrostMotion.reveal,
         traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
       );

  final bool bottomSheet;
  final bool reducedMotion;
  bool _closeControl = false;

  // An inner local-history entry (an open menu) still takes the pop first.
  @override
  RoutePopDisposition get popDisposition =>
      !barrierDismissible && !_closeControl && !willHandlePopInternally ? RoutePopDisposition.doNotPop : super.popDisposition;

  final FrostOverlayBounds? region;
  final RenderBox Function() overlay;

  Widget _within(Widget child) => region == null ? child : FrostOverlayRegionViewport(bounds: region!, overlay: overlay, child: child);

  @override
  Widget buildModalBarrier() => _within(super.buildModalBarrier());
  final _glass = FrostRevealHandle();
  late final _fade = CurvedAnimation(parent: animation!, curve: FrostMotion.hoverCurve, reverseCurve: FrostMotion.exitCurve);
  late final _movement = CurvedAnimation(
    parent: animation!,
    curve: FrostSpringCurve(bottomSheet ? FrostMotion.standard : FrostMotion.snappy, transitionDuration),
    reverseCurve: FrostMotion.exitCurve,
  );

  @override
  Duration get reverseTransitionDuration => reducedMotion
      ? FrostMotion.reducedFade
      : (bottomSheet ? FrostMotion.exit : FrostMotion.dismiss) +
            (_glass.hasNestedGlass && _glass.nestedProgress > 0 ? frostNestedGlassDuration : Duration.zero);

  @override
  Simulation? createSimulation({required bool forward}) =>
      forward || reducedMotion ? null : frostGlassExitSimulation(_glass, controller!.value, bottomSheet ? FrostMotion.exit : FrostMotion.dismiss);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final fade = FrostMaterialRevealTransition(opacity: _fade, handle: _glass, contentOnly: true, child: child);
    if (MediaQuery.disableAnimationsOf(context)) return _within(fade);
    return _within(
      bottomSheet
          ? fade
          : ScaleTransition(
              scale: _movement.drive(Tween(begin: _dialogInitialScale, end: 1.0)),
              child: fade,
            ),
    );
  }

  @override
  void dispose() {
    _fade.dispose();
    _movement.dispose();
    super.dispose();
  }
}
