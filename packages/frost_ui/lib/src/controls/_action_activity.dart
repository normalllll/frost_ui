import 'dart:async';

import 'package:flutter/widgets.dart';

import '../foundation/_motion_timing.dart';
import '../foundation/scope.dart';
import '../foundation/sizes.dart';
import '../primitives/status_glyph.dart';
import '_button_parts.dart';
import 'action_state.dart';

// Hold begins after the result stroke is complete, not when its Future ends.
const _resultHold = frostResultHold;
// Longer than the slowest double click a platform allows.
const _cancelArmDelay = Duration(milliseconds: 500);

/// Library-only: turns the [actionState] an App passes into what its control
/// shows and does over time. Each result draws once and holds for a moment,
/// and a run that can be cancelled takes presses only after a short delay.
mixin FrostActionActivityState<T extends StatefulWidget> on State<T> {
  FrostActionState get actionState;

  FrostStatusGlyphKind? _result;
  Object? _shown;
  Timer? _hold, _arming;
  int _operation = 0;
  late FrostActionState _previous;

  // Nothing was pressed to start a run the control mounts with.
  bool _cancelArmed = true;

  @override
  void initState() {
    super.initState();
    _previous = actionState;
    _show(actionState);
  }

  static VoidCallback? _cancelOf(FrostActionState state) => state is FrostActionRunning ? state.onCancel : null;

  /// A run that just started does not take presses yet, so the press that
  /// started it and the rest of a double click do not cancel it.
  void _armCancel(FrostActionState previous) {
    if (_cancelOf(actionState) == null) {
      _arming?.cancel();
      _arming = null;
    } else if (_cancelOf(previous) == null) {
      _cancelArmed = false;
      _arming?.cancel();
      _arming = Timer(_cancelArmDelay, () {
        if (mounted) setState(() => _cancelArmed = true);
      });
    }
  }

  static void _ignorePress() {}

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (actionState == FrostActionState.idle && _result != null) {
      _operation++;
      _hold?.cancel();
      _hold = null;
      _result = null;
    }
    _show(actionState);
    _armCancel(_previous);
    _previous = actionState;
  }

  // Draws each finished operation once.
  void _show(FrostActionState state) {
    if (state is! FrostActionResult || identical(state.operation, _shown)) return;
    _shown = state.operation;
    _operation++;
    _hold?.cancel();
    _hold = null;
    _result = state is FrostActionSucceeded ? FrostStatusGlyphKind.success : FrostStatusGlyphKind.failure;
  }

  void _resultDrawn(int operation) {
    if (!mounted || operation != _operation || _hold != null) return;
    _hold = Timer(_resultHold, () {
      if (!mounted || operation != _operation) return;
      _hold = null;
      setState(() => _result = null);
    });
  }

  @override
  void dispose() {
    _operation++;
    _hold?.cancel();
    _arming?.cancel();
    super.dispose();
  }

  /// The name, press and activity of a control of [size] that starts the
  /// operation with [onPressed].
  ({String label, VoidCallback? onPressed, FrostButtonActivity activity}) resolveAction({
    required String label,
    required VoidCallback? onPressed,
    required FrostControlSize size,
  }) {
    final labels = FrostScope.labelsOf(context);
    final operation = _operation;
    final onCancel = _cancelOf(actionState);
    final cancels = onCancel != null && _cancelArmed;
    return (
      label: cancels ? labels.cancel : label,
      onPressed: onCancel == null ? onPressed : (cancels ? onCancel : _ignorePress),
      activity: FrostButtonActivity(
        loading: actionState is FrostActionRunning,
        cancellable: onCancel != null,
        contentLabel: onCancel == null ? null : label,
        result: _result == null
            ? null
            : FrostProgressResult(
                key: ValueKey(operation),
                result: _result,
                size: size == FrostControlSize.compact ? 16 : 20,
                onResultDrawn: () => _resultDrawn(operation),
              ),
        resultLabel: switch (_result) {
          null => null,
          FrostStatusGlyphKind.success => labels.actionSucceeded,
          _ => labels.actionFailed,
        },
      ),
    );
  }
}
