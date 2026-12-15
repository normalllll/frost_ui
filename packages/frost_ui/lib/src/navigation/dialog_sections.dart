import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../controls/picker.dart';
import '../controls/picker_option.dart';
import '../foundation/icon_data.dart';
import '../foundation/spacing.dart';
import '../primitives/divider.dart';
import '../primitives/glyph.dart';
import '_navigation_tile.dart';

// The column fits an icon and a short label; the section keeps room for a
// field and its label beside it.
const _columnMinWidth = 168.0, _columnMaxWidth = 220.0, _columnShare = .3;
const _sectionMinWidth = 300.0;
// Room the content takes when the dialog leaves its height open.
const _fallbackHeight = 420.0;

/// The content of a wide [FrostDialog] whose body is a short list of sibling
/// sections: a column of rows (icon and label, one selected) on the start
/// side, a divider, and the selected section beside it. Choosing a row
/// switches the section without closing or resizing the dialog; a section the
/// user visited stays built, so what was entered there stays. Up and Down
/// move between the rows.
///
/// Where the dialog is too narrow for both (a narrow window, large text, the
/// bottom-sheet form), the rows fold into a [FrostPicker] above the section,
/// named by [label].
///
/// Pass it with `scrollable: false` on the dialog, whose scroll controller the
/// shown section takes. Each section builds its own
/// scroll view and receives the full height the dialog gives its content.
class FrostDialogSections extends StatefulWidget {
  const FrostDialogSections({
    required this.label,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    required this.sectionBuilder,
    this.icons,
    super.key,
  }) : assert(labels.length > 0),
       assert(icons == null || icons.length == labels.length),
       assert(selectedIndex >= 0 && selectedIndex < labels.length);

  /// Names the choice of section where the rows fold into a picker.
  final String label;
  final List<String> labels;
  final List<FrostIconData>? icons;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final IndexedWidgetBuilder sectionBuilder;

  @override
  State<FrostDialogSections> createState() => _FrostDialogSectionsState();
}

class _FrostDialogSectionsState extends State<FrostDialogSections> {
  final _rows = <FocusNode>[];
  final _visited = <int>{};
  final _scrolls = <int, ScrollController>{};

  ScrollController _ownScroll(int index) => _scrolls.putIfAbsent(index, ScrollController.new);

  @override
  void initState() {
    super.initState();
    _syncRows();
  }

  @override
  void didUpdateWidget(FrostDialogSections oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRows();
    _visited.removeWhere((index) => index >= widget.labels.length);
    for (final index in _scrolls.keys.where((index) => index >= widget.labels.length).toList()) {
      _scrolls.remove(index)!.dispose();
    }
  }

  void _syncRows() {
    while (_rows.length < widget.labels.length) {
      _rows.add(FocusNode());
    }
    while (_rows.length > widget.labels.length) {
      _rows.removeLast().dispose();
    }
  }

  @override
  void dispose() {
    for (final node in _rows) {
      node.dispose();
    }
    for (final scroll in _scrolls.values) {
      scroll.dispose();
    }
    super.dispose();
  }

  /// Up and Down step through the rows and stop at the ends.
  Object? _moveFocus(DirectionalFocusIntent intent) {
    final delta = switch (intent.direction) {
      TraversalDirection.down => 1,
      TraversalDirection.up => -1,
      _ => 0,
    };
    final index = _rows.indexWhere((node) => node.hasFocus);
    if (delta == 0 || index < 0) {
      primaryFocus?.focusInDirection(intent.direction);
      return null;
    }
    _rows[(index + delta).clamp(0, _rows.length - 1)].requestFocus();
    return null;
  }

  /// Every visited section, the selected one shown and the others kept.
  Widget _sections(BuildContext context) {
    _visited.add(widget.selectedIndex);
    // Sections take a controller on the same platforms as the dialog's content.
    final inherit = context.findAncestorWidgetOfExactType<PrimaryScrollController>()!.automaticallyInheritForPlatforms;
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final index in _visited.toList()..sort())
          KeyedSubtree(
            key: ValueKey(index),
            child: Offstage(
              offstage: index != widget.selectedIndex,
              child: TickerMode(
                enabled: index == widget.selectedIndex,
                child: ExcludeFocus(
                  excluding: index != widget.selectedIndex,
                  // The shown section scrolls with the dialog's controller, which
                  // drives the dividers under the title and over the actions; a
                  // kept one with its own. Every section has a controller, so its
                  // scroll view keeps its shape and its State when it is shown.
                  child: PrimaryScrollController(
                    controller: index == widget.selectedIndex ? PrimaryScrollController.of(context) : _ownScroll(index),
                    automaticallyInheritForPlatforms: inherit,
                    child: widget.sectionBuilder(context, index),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _column() => Actions(
    actions: {DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(onInvoke: _moveFocus)},
    child: FocusTraversalGroup(
      child: ListView.builder(
        primary: false,
        padding: EdgeInsets.zero,
        itemCount: widget.labels.length,
        itemBuilder: (context, index) => Padding(
          padding: const EdgeInsets.only(bottom: FrostGap.inline),
          child: FrostNavigationTile(
            label: widget.labels[index],
            icon: widget.icons?[index],
            selected: index == widget.selectedIndex,
            focusNode: _rows[index],
            labelOverflow: TextOverflow.ellipsis,
            onTap: () {
              if (index != widget.selectedIndex) widget.onSelected(index);
            },
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final height = constraints.hasBoundedHeight ? constraints.maxHeight : _fallbackHeight;
      final width = constraints.maxWidth;
      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columnWidth = (width * _columnShare).clamp(_columnMinWidth, _columnMaxWidth);
      final wide = width - columnWidth - FrostGap.section >= _sectionMinWidth * math.max(1.0, textScale);
      final Widget body;
      if (wide) {
        body = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: columnWidth, child: _column()),
            const SizedBox(width: FrostGap.related),
            const FrostDivider(axis: Axis.vertical),
            const SizedBox(width: FrostGap.related),
            Expanded(child: _sections(context)),
          ],
        );
      } else {
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FrostPicker<int>(
              label: widget.label,
              value: widget.selectedIndex,
              onChanged: (index) {
                if (index != widget.selectedIndex) widget.onSelected(index);
              },
              options: [
                for (final (index, label) in widget.labels.indexed)
                  FrostPickerOption(value: index, label: label, leading: widget.icons == null ? null : FrostGlyph.icon(widget.icons![index])),
              ],
            ),
            const SizedBox(height: FrostGap.related),
            Expanded(child: _sections(context)),
          ],
        );
      }
      return SizedBox(height: height, child: body);
    },
  );
}
