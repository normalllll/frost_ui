part of 'picker.dart';

// A card holds a short title and a one-line note; three fit in a 520-wide
// column, one at double text in a narrow one.
const _cardMinWidth = 150.0;
const _cardInset = 12.0;

class _CardsPicker<T> extends _PickerImpl<T> {
  const _CardsPicker(super.picker);
  @override
  State<_PickerImpl<T>> createState() => _CardsPickerState<T>();
}

class _CardsPickerState<T> extends State<_PickerImpl<T>> with _PickerGroupFocus<T>, _PickerField<T> {
  @override
  FocusNode? get _focusTarget => _groupFocus;
  @override
  Widget build(BuildContext context) => FrostControlScope(
    size: widget.picker.size,
    child: _PickerGroupField<T>(
      owner: this,
      stretch: true,
      child: _PickerCards<T>(owner: this),
    ),
  );
}

class _PickerCards<T> extends StatelessWidget {
  const _PickerCards({required this.owner});
  final _PickerGroupFocus<T> owner;
  @override
  Widget build(BuildContext context) => FrostFillingGrid(
    minItemWidth: _cardMinWidth,
    children: [
      for (final (index, option) in owner.widget.picker.options.indexed)
        ExcludeFocusTraversal(
          excluding: index != owner._tabIndex,
          child: _PickerCard(
            option: option,
            selected: index == owner._selected,
            enabled: owner._enabled && option.enabled,
            focusNode: owner._nodes[index],
            onPressed: () => owner._choose(index),
          ),
        ),
    ],
  );
}

/// One option as a card: the title, a check after it while selected, and the
/// note below. A disabled card keeps its note readable, since it often says
/// why the option is unavailable.
class _PickerCard extends StatelessWidget {
  const _PickerCard({required this.option, required this.selected, required this.enabled, required this.focusNode, required this.onPressed});
  final FrostPickerOption<Object?> option;
  final bool selected, enabled;
  final FocusNode focusNode;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = FrostThemeTokens.of(context);
    final typography = FrostTypography.of(context);
    final titleInk = selected
        ? tokens.selectionInk
        : enabled
        ? tokens.textPrimary
        : tokens.textTertiary;
    final shape = FrostRadius.shape(context, FrostRadius.md) as OutlinedBorder;
    return Semantics(
      label: option.label,
      value: option.subtitle,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      enabled: enabled,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: FrostClickSurface(
        focusNode: focusNode,
        onPressed: enabled ? onPressed : null,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: selected ? tokens.selectionFill : tokens.fillSubtle,
            shape: shape.copyWith(side: BorderSide(color: selected ? tokens.selectionLine : tokens.separator)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(_cardInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        option.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: typography.style(FrostTextRole.headline).copyWith(color: titleInk),
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: FrostGap.inline),
                      FrostIcon(FrostIconSet.of(context).check, size: FrostControlSize.compact.iconSize, color: tokens.selectionInk),
                    ],
                  ],
                ),
                if (option.subtitle case final note?) ...[
                  const SizedBox(height: FrostGap.inline),
                  Text(
                    note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: typography.style(FrostTextRole.footnote).copyWith(color: selected ? tokens.selectionInk : tokens.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
