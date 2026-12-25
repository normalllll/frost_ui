import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/_key_bindings.dart';
import '../foundation/metrics.dart';
import '../foundation/spacing.dart';
import '../foundation/tokens.dart';
import '../foundation/typography.dart';
import '../layout/_focus_reveal.dart';
import '../primitives/divider.dart';
import '../primitives/text.dart';
import '_navigation_tile.dart';

/// Neighbouring names of a [FrostSectionList], set apart from the other groups
/// by a hairline.
@immutable
class FrostSectionListGroup {
  const FrostSectionListGroup({required this.labels, this.caption});
  final List<String> labels;

  /// A quiet heading over the names; it is no choice of its own.
  final String? caption;
}

/// The names of a page's sections in a column beside it, as wide as its parent
/// gives. The page is one scroll view: the App scrolls it to the section that
/// is chosen, and says which one is selected as it scrolls. Where the column
/// has no room, show the same selection in a scrollable [FrostTabBar].
///
/// The column is one Tab stop, on the selected name. Up, Down, Home and End
/// move to a name and choose it. A column higher than its room scrolls by
/// itself and keeps the selected name in view, or the one the keys moved to.
class FrostSectionList extends StatefulWidget {
  const FrostSectionList({required this.groups, required this.selectedIndex, required this.onSelected, super.key});
  final List<FrostSectionListGroup> groups;

  /// Counts the names of all [groups] in order. Null selects none, such as
  /// while search results stand in for the page.
  final int? selectedIndex;

  /// Hears every choice, that of the selected name too, which scrolls back to
  /// its section. A [selectedIndex] changed by the App is not reported.
  final ValueChanged<int> onSelected;

  @override
  State<FrostSectionList> createState() => _SectionListState();
}

class _SectionListState extends State<FrostSectionList> {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _nodes = <FocusNode>[];

  /// The focused name while the keys that moved to it hold it in view, until a
  /// name is chosen another way, the column is scrolled or the focus leaves.
  int? _reached;

  int get _count => widget.groups.fold(0, (count, group) => count + group.labels.length);

  @override
  void initState() {
    super.initState();
    _syncNodes();
    _reveal(animate: false);
  }

  @override
  void didUpdateWidget(FrostSectionList oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncNodes();
    if (oldWidget.selectedIndex != widget.selectedIndex) _reveal();
  }

  @override
  void dispose() {
    for (final node in _nodes) {
      node.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _syncNodes() {
    assert(widget.selectedIndex == null || widget.selectedIndex! >= 0 && widget.selectedIndex! < _count, 'selectedIndex must be one of the names.');
    while (_nodes.length < _count) {
      _nodes.add(FocusNode()..addListener(_focusChanged));
    }
    while (_nodes.length > _count) {
      _nodes.removeLast().dispose();
    }
    _syncStop();
  }

  void _focusChanged() {
    if (!_nodes.any((node) => node.hasFocus)) _reached = null;
    // The focus manager is going through its changed nodes.
    scheduleMicrotask(() {
      if (mounted) _syncStop();
    });
  }

  /// Tab stops at one name: the focused one, so that it also leaves from there.
  void _syncStop() {
    final focused = _nodes.indexWhere((node) => node.hasFocus);
    final stop = focused >= 0 ? focused : widget.selectedIndex ?? 0;
    for (final (index, node) in _nodes.indexed) {
      node.skipTraversal = index != stop;
    }
  }

  void _reveal({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final index = _reached ?? widget.selectedIndex;
      if (!mounted || index == null || index >= _nodes.length || !_scroll.hasClients) return;
      final name = _nodes[index].context?.findRenderObject();
      if (name is! RenderBox || !name.attached) return;
      // Only this column moves: Scrollable.ensureVisible would also scroll the
      // page around it.
      final position = _scroll.position, viewport = RenderAbstractViewport.of(name), padding = MediaQuery.paddingOf(context);
      final shown = Rect.fromLTRB(0, -padding.top - FrostGap.section, name.size.width, name.size.height + padding.bottom + FrostGap.section);
      final first = viewport.getOffsetToReveal(name, 1, rect: shown).offset, last = viewport.getOffsetToReveal(name, 0, rect: shown).offset;
      final target = math.min(math.max(position.pixels, first), last).clamp(position.minScrollExtent, position.maxScrollExtent);
      if (target == position.pixels) return;
      final duration = animate ? FrostMotion.duration(context, FrostMotion.layoutFade) : Duration.zero;
      duration == Duration.zero ? position.jumpTo(target) : position.animateTo(target, duration: duration, curve: FrostMotion.hoverCurve);
    });
  }

  bool _move(int Function(int from) to) {
    final from = _nodes.indexWhere((node) => node.hasFocus);
    if (from < 0) return false;
    final target = to(from).clamp(0, _nodes.length - 1);
    _nodes[target].requestFocus();
    _reached = target;
    _reveal();
    if (target != from) widget.onSelected(target);
    return true;
  }

  Widget _name(int index, String label) => FrostNavigationTile(
    label: label,
    selected: index == widget.selectedIndex,
    focusNode: _nodes[index],
    labelOverflow: TextOverflow.ellipsis,
    tooltipWhenCut: true,
    onTap: () {
      // The keys go on from the chosen name when they were in the column.
      if (_nodes.any((node) => node.hasFocus)) _nodes[index].requestFocus();
      _reached = null;
      widget.onSelected(index);
    },
  );

  List<Widget> _names(BuildContext context) {
    const inset = FrostNavigationTile.labelStart;
    final names = <Widget>[];
    var index = 0;
    for (final (at, group) in widget.groups.indexed) {
      if (at > 0) names.add(const Padding(padding: EdgeInsets.fromLTRB(inset, FrostGap.related, inset, FrostGap.related), child: FrostDivider()));
      if (group.caption case final caption?) {
        names.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(inset, FrostGap.inline, inset, FrostGap.related),
            child: Semantics(
              header: true,
              child: DefaultTextStyle(
                style: TextStyle(color: FrostThemeTokens.of(context).textSecondary),
                child: FrostText(caption, role: FrostTextRole.caption),
              ),
            ),
          ),
        );
      }
      for (final (at, label) in group.labels.indexed) {
        if (at > 0) names.add(const SizedBox(height: FrostGap.inline));
        names.add(_name(index++, label));
      }
    }
    return names;
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return FrostKeyBindings(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move((from) => from + 1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move((from) => from - 1),
        const SingleActivator(LogicalKeyboardKey.home): () => _move((_) => 0),
        const SingleActivator(LogicalKeyboardKey.end): () => _move((_) => _nodes.length - 1),
        // Nothing lies beside a name, and the arrow keys do not leave the column.
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => true,
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => true,
      },
      child: FrostFocusRevealOwner(
        child: FocusTraversalGroup(
          child: NotificationListener<UserScrollNotification>(
            onNotification: (_) {
              _reached = null;
              return false;
            },
            child: SingleChildScrollView(
              primary: false,
              controller: _scroll,
              padding: EdgeInsets.only(top: padding.top, bottom: padding.bottom),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _names(context)),
            ),
          ),
        ),
      ),
    );
  }
}
