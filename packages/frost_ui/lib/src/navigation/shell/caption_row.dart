part of 'shell.dart';

// A shared title-row height aligns navigation with or without native actions.
const _shellCaptionHeight = 40.0;
const _nativeCaptionHeight = 28.0;

class _CaptionRow extends StatelessWidget {
  const _CaptionRow({
    required this.iconAxis,
    required this.nativeCaption,
    required this.showsBack,
    required this.onBack,
    this.backLabel,
    this.brand,
    this.titleContent,
    this.brandIcon,
    this.brandLabel,
    this.expandsSearch = false,
    this.searchAtEnd = false,
    this.tabs,
    this.pageTitle,
    this.actions = const [],
    this.wholeWindow = false,
    this.pageRow,
  });
  final FrostShellPageTitle? pageTitle;
  final List<FrostShellAction> actions;

  /// The row of a page that has the whole window: only [pageRow] and the
  /// window buttons, the rest of the row dragging.
  final bool wholeWindow;
  final Widget? pageRow;
  final double iconAxis;
  final bool nativeCaption, showsBack, expandsSearch, searchAtEnd;
  final Widget? brand, titleContent, brandIcon;
  final String? brandLabel, backLabel;
  final FrostShellTabs<Object>? tabs;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    Widget drag(Widget child) => nativeCaption ? FrostCaptionRegion(kind: FrostHitKind.caption, child: child) : child;
    final state = FrostWindowCaptionScope.stateOf(context);
    final rightButtons = nativeCaption && ((state?.failed ?? false) || (state?.rightButtons.isNotEmpty ?? true));
    if (state?.mode == FrostCaptionMode.nativeControls && titleContent == null && tabs == null && !showsBack) {
      // AppKit excludes its own buttons from native dragging. The remaining
      // strip is a single drag region, including empty space around the buttons.
      return Row(
        children: [
          Expanded(child: drag(const SizedBox.expand())),
          if (state!.failed) const FrostCaptionButtons(),
        ],
      );
    }
    // Native window buttons keep the sides the platform put them on. Between
    // them the row follows the reading direction, like the sidebar below it.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final leftButtons = nativeCaption && (state?.leftButtons.isNotEmpty ?? false);
    final endButtons = rtl ? leftButtons : rightButtons;
    // Window buttons at the start (macOS, Linux set to the left) keep that
    // side: Back follows their reserved width at a fixed size. Otherwise Back
    // sits on the sidebar's icon axis from the row's leading edge.
    final native = state?.fullscreen == true ? Rect.zero : state?.nativeControls ?? Rect.zero;
    final buttonsLead = nativeCaption && (rtl ? rightButtons : leftButtons || !native.isEmpty);
    final hasTabs = tabs != null && tabs!.hasVisibleTabs;
    // One slot for the brand or Back follows the brand icon, or starts with
    // Back's glyph on the icon axis where the row carries no brand. After window
    // buttons, which lie over that axis, the icon keeps a fixed width.
    final words = showsBack && !hasTabs ? backLabel : null;
    final slot = words == null ? null : _BackOrBrand(brand: brand, backLabel: words, onBack: onBack, nativeCaption: nativeCaption);
    final showsMark = slot != null && brand != null && brandIcon != null;
    final backWidth = !showsBack
        ? 0.0
        : slot != null
        ? showsMark
              ? (buttonsLead ? _shellCaptionHeight : iconAxis * 2)
              : buttonsLead
              ? 0.0
              : math.max(0.0, iconAxis - _shellCaptionHeight / 2)
        : hasTabs
        ? 2 * FrostGap.related + math.max(40, FrostDensity.of(context).targetHeight)
        : buttonsLead
        ? math.max(_shellCaptionHeight, FrostDensity.of(context).targetHeight)
        : iconAxis * 2;
    // Without Back or window buttons before it, the row's content starts on the
    // page's own leading edge, as the page below it does.
    final leadInset = showsBack || buttonsLead ? 0.0 : FrostGap.of(context).page;
    return FrostNativeCaptionPadding(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final flow = wholeWindow
              ? <Widget>[
                  if (leadInset > 0) SizedBox(width: leadInset, child: drag(const SizedBox.expand())),
                  if (pageRow case final row?)
                    ConstrainedBox(
                      // Some of the row always drags the window.
                      constraints: BoxConstraints(maxWidth: math.max(0.0, constraints.maxWidth - leadInset - 2 * FrostGap.section)),
                      child: FrostCaptionRegion(kind: FrostHitKind.client, child: row),
                    ),
                  Expanded(child: drag(const SizedBox.expand())),
                ]
              : <Widget>[
                  if (leadInset > 0) SizedBox(width: leadInset, child: drag(const SizedBox.expand())),
                  if (slot != null)
                    SizedBox(
                      width: backWidth,
                      child: drag(
                        showsMark
                            ? Semantics(
                                // The brand beside it speaks for itself.
                                label: onBack == null ? null : brandLabel,
                                child: ExcludeSemantics(child: Center(child: brandIcon)),
                              )
                            : const SizedBox.expand(),
                      ),
                    )
                  else if (showsBack)
                    hasTabs
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: FrostGap.related),
                            child: _ShellCaptionBack(width: math.max(40, FrostDensity.of(context).targetHeight), onBack: onBack, label: backLabel),
                          )
                        : _ShellCaptionBack(width: backWidth, onBack: onBack),
                  if (tabs != null || expandsSearch)
                    Expanded(
                      child: _TabbedCaptionContent(
                        tabs: tabs,
                        slot: slot,
                        // The window centre, measured from the content's left edge.
                        searchCenter:
                            constraints.maxWidth / 2 -
                            (showsBack && !rtl ? backWidth : 0) -
                            (rtl ? 0 : leadInset) -
                            (nativeCaption ? (state?.leftButtons.length ?? 0) * FrostCaptionMetrics.buttonWidth : 0) -
                            // The padding past the traffic lights is outside these constraints.
                            (native.isEmpty ? 0 : (native.right + FrostGap.related) / 2),
                        brand: brand,
                        brandIcon: brandIcon,
                        brandLabel: brandLabel,
                        titleContent: titleContent,
                        pageTitle: pageTitle,
                        nativeCaption: nativeCaption,
                        searchAtEnd: searchAtEnd,
                        // Match the leading clearance of Back in either caption mode.
                        endInset: endButtons
                            ? FrostGap.related
                            : tabs != null && tabs!.hasVisibleTabs
                            ? FrostGap.related + math.max(0, FrostDensity.of(context).targetHeight - 40) / 2
                            : math.max(FrostGap.related, iconAxis - _shellCaptionHeight / 2),
                      ),
                    )
                  else ...[
                    Expanded(
                      child: slot ?? drag(_CaptionLead(brand: brand, pageTitle: pageTitle)),
                    ),
                    if (titleContent != null) ...[
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: constraints.maxWidth * .45),
                        child: FrostCaptionRegion(
                          kind: FrostHitKind.client,
                          child: Center(child: titleContent),
                        ),
                      ),
                      SizedBox(width: FrostGap.section, child: drag(const SizedBox.expand())),
                    ],
                  ],
                  if (actions.isNotEmpty)
                    FrostCaptionRegion(
                      kind: FrostHitKind.client,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: FrostGap.related),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final action in actions)
                              Center(
                                child: FrostButton.icon(label: action.label, icon: action.icon, onPressed: action.onPressed, size: FrostControlSize.compact),
                              ),
                          ],
                        ),
                      ),
                    ),
                ];
          return Row(
            textDirection: TextDirection.ltr,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (leftButtons) const FrostCaptionButtons(side: FrostCaptionSide.left),
              ...(rtl ? flow.reversed : flow),
              if (rightButtons) const FrostCaptionButtons(),
            ],
          );
        },
      ),
    );
  }
}

// The brand, then the visible page's title in the rest of the slot. The
// title ellipsizes and leaves before the brand gives up any width, and a new
// title fades in as the page it names arrives.
class _CaptionLead extends StatelessWidget {
  const _CaptionLead({required this.brand, required this.pageTitle});
  final Widget? brand;
  final FrostShellPageTitle? pageTitle;

  @override
  Widget build(BuildContext context) {
    final pageTitle = this.pageTitle;
    if (pageTitle == null) return _CaptionBrand(child: brand);
    return ListenableBuilder(
      listenable: pageTitle,
      builder: (context, _) {
        final tokens = FrostThemeTokens.of(context);
        final title = pageTitle.title;
        final shown = AnimatedSwitcher(
          duration: FrostMotion.duration(context, FrostMotion.layoutFade),
          switchInCurve: FrostMotion.hoverCurve,
          switchOutCurve: FrostMotion.hoverCurve,
          layoutBuilder: (current, previous) => Stack(alignment: AlignmentDirectional.centerStart, children: [...previous, ?current]),
          child: title == null
              ? const SizedBox.shrink()
              : KeyedSubtree(
                  key: ObjectKey(pageTitle.owner),
                  // A page header keeps its title for screen readers.
                  child: ExcludeSemantics(
                    excluding: !pageTitle.spoken,
                    child: DefaultTextStyle.merge(
                      style: TextStyle(color: brand == null ? tokens.textPrimary : tokens.textSecondary),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      child: FrostPageTitleScope(role: brand == null ? FrostTextRole.headline : FrostTextRole.callout, child: title),
                    ),
                  ),
                ),
        );
        return _CaptionLeadRow(
          children: [
            if (brand != null) _CaptionBrand(child: brand),
            ClipRect(child: shown),
          ],
        );
      },
    );
  }
}

class _CaptionLeadRow extends MultiChildRenderObjectWidget {
  const _CaptionLeadRow({required super.children});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCaptionLead(Directionality.of(context));
  @override
  void updateRenderObject(BuildContext context, _RenderCaptionLead renderObject) => renderObject.direction = Directionality.of(context);
}

class _CaptionLeadData extends ContainerBoxParentData<RenderBox> {}

class _RenderCaptionLead extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _CaptionLeadData>, RenderBoxContainerDefaultsMixin<RenderBox, _CaptionLeadData> {
  _RenderCaptionLead(this._direction);
  // A title narrower than this is not worth showing.
  static const _minimumTitle = 24.0;
  TextDirection _direction;
  set direction(TextDirection value) {
    if (_direction == value) return;
    _direction = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CaptionLeadData) child.parentData = _CaptionLeadData();
  }

  @override
  void performLayout() {
    final height = constraints.maxHeight;
    size = constraints.constrain(Size(constraints.hasBoundedWidth ? constraints.maxWidth : 0, height.isFinite ? height : 0));
    void place(RenderBox child, double at) {
      final dx = _direction == TextDirection.ltr ? at : size.width - at - child.size.width;
      (child.parentData! as _CaptionLeadData).offset = Offset(dx, (size.height - child.size.height) / 2);
    }

    final title = lastChild!;
    final brand = childCount > 1 ? firstChild : null;
    var x = 0.0;
    if (brand != null) {
      final natural = math.min(brand.getMaxIntrinsicWidth(size.height), size.width);
      brand.layout(BoxConstraints.tightFor(width: natural, height: size.height), parentUsesSize: true);
      place(brand, 0);
      x = brand.size.width + FrostGap.section;
    }
    final room = size.width - x;
    title.layout(BoxConstraints(maxWidth: room >= _minimumTitle ? room : 0, maxHeight: size.height), parentUsesSize: true);
    place(title, x);
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}

// The App's brand in whatever slot the shell gives it, start-aligned and
// vertically centred. It gets the slot's width but never less than its own
// minimum width, so text still ellipsizes in a short slot while an ordinary
// icon-and-text Row never overflows: a slot narrower than that minimum clips
// the brand at its end edge, and its last few points fade it out, while a
// caption or sidebar animates the room away.
class _CaptionBrand extends SingleChildRenderObjectWidget {
  const _CaptionBrand({super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCaptionBrand(Directionality.of(context));
  @override
  void updateRenderObject(BuildContext context, _RenderCaptionBrand renderObject) => renderObject.direction = Directionality.of(context);
}

class _RenderCaptionBrand extends RenderShiftedBox {
  _RenderCaptionBrand(this._direction) : super(null);
  static const _fade = 24.0;
  TextDirection _direction;
  set direction(TextDirection value) {
    if (_direction == value) return;
    _direction = value;
    markNeedsLayout();
  }

  final _clip = LayerHandle<ClipRectLayer>();
  final _opacity = LayerHandle<OpacityLayer>();

  @override
  void performLayout() {
    final brand = child;
    if (brand == null) {
      size = constraints.smallest;
      return;
    }
    final height = constraints.maxHeight;
    final minimum = _floor(brand, height.isFinite ? height : double.infinity);
    brand.layout(BoxConstraints(maxWidth: math.max(constraints.maxWidth, minimum), maxHeight: height), parentUsesSize: true);
    size = constraints.constrain(Size(constraints.hasBoundedWidth ? constraints.maxWidth : brand.size.width, height.isFinite ? height : brand.size.height));
    final x = _direction == TextDirection.ltr ? 0.0 : size.width - brand.size.width;
    (brand.parentData! as BoxParentData).offset = Offset(x, (size.height - brand.size.height) / 2);
  }

  // The narrowest width the brand lays out in without overflowing. A
  // horizontal Row shrinks its flexible children (an ellipsized name) to
  // nothing but keeps every rigid one, such as an icon or an unwrapped name;
  // other brands keep their minimum intrinsic width.
  static double _floor(RenderBox box, double height) {
    if (box is RenderProxyBox && box.child != null) return _floor(box.child!, height);
    if (box is RenderFlex && box.direction == Axis.horizontal) {
      var width = 0.0, count = 0;
      for (var child = box.firstChild; child != null; child = box.childAfter(child)) {
        final flex = (child.parentData! as FlexParentData).flex ?? 0;
        if (flex == 0) width += child.getMaxIntrinsicWidth(height);
        count++;
      }
      return width + box.spacing * math.max(0, count - 1);
    }
    return box.getMinIntrinsicWidth(height);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final brand = child;
    if (brand == null) return;
    final alpha = (size.width / _fade).clamp(0.0, 1.0);
    if (alpha == 0) {
      _opacity.layer = null;
      _clip.layer = null;
      return;
    }
    void paintClipped(PaintingContext context, Offset offset) {
      final overflows = brand.size.width > size.width;
      _clip.layer = context.pushClipRect(
        needsCompositing,
        offset,
        Offset.zero & size,
        (context, offset) => context.paintChild(brand, offset + (brand.parentData! as BoxParentData).offset),
        clipBehavior: overflows ? Clip.hardEdge : Clip.none,
        oldLayer: _clip.layer,
      );
    }

    if (alpha == 1) {
      _opacity.layer = null;
      paintClipped(context, offset);
    } else {
      _opacity.layer = context.pushOpacity(offset, (alpha * 255).round(), paintClipped, oldLayer: _opacity.layer);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      size.width > 0 && (Offset.zero & size).contains(position) && super.hitTestChildren(result, position: position);

  @override
  void dispose() {
    _clip.layer = null;
    _opacity.layer = null;
    super.dispose();
  }
}

// Kept outside the destinations' scroll view and the page subtree. A fixed
// expanded brand layout is clipped/revealed by the existing sidebar animation;
// neither the Back target nor text reflows during expansion.
class _SidebarHeader extends StatelessWidget {
  const _SidebarHeader({required this.railWidth, required this.expandedWidth, required this.progress, required this.onBack, this.backLabel, this.brand});
  final double railWidth, expandedWidth;
  final double progress;
  final VoidCallback? onBack;
  final String? backLabel;
  final Widget? brand;

  @override
  Widget build(BuildContext context) {
    final amount = progress.clamp(0.0, 1.0);
    final height = frostControlTextGeometry(
      baseHeight: math.max(_shellCaptionHeight, FrostDensity.of(context).controlHeight),
      style: FrostTypography.of(context).style(FrostTextRole.callout),
      textScaler: MediaQuery.textScalerOf(context),
    ).height;
    return SizedBox(
      height: height,
      child: ClipRect(
        child: OverflowBox(
          alignment: AlignmentDirectional.centerStart,
          minWidth: expandedWidth,
          maxWidth: expandedWidth,
          child: Row(
            children: [
              SizedBox(
                width: railWidth,
                child: backLabel != null && onBack == null
                    ? null
                    : Center(
                        child: FrostButton.icon(
                          key: const ValueKey('frost-shell-back'),
                          label: _spokenBack(context, backLabel),
                          icon: frostBackIcon(context),
                          onPressed: onBack,
                        ),
                      ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: FrostGap.related),
                  child: ExcludeSemantics(
                    excluding: amount < .5,
                    child: ExcludeFocus(
                      excluding: amount < 1,
                      child: IgnorePointer(
                        ignoring: amount < 1,
                        child: Opacity(
                          opacity: amount,
                          child: _CaptionBrand(child: brand),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Kept outside the destinations' scroll view and the page subtree.
class _SidebarToggle extends StatelessWidget {
  const _SidebarToggle({required this.expanded, required this.onToggle});
  final bool expanded;
  final VoidCallback? onToggle;
  @override
  Widget build(BuildContext context) {
    final labels = FrostScope.labelsOf(context);
    final icons = FrostIconSet.of(context);
    final extent = math.max(_shellCaptionHeight, FrostDensity.of(context).targetHeight);
    return SizedBox(
      width: extent,
      height: extent,
      child: FrostButton.icon(
        label: expanded ? labels.collapseNavigation : labels.expandNavigation,
        icon: expanded ? icons.sidebarCollapse : icons.sidebarExpand,
        onPressed: onToggle,
      ),
    );
  }
}

/// Back's name for assistive technology and tooltips, with what it leads to.
String _spokenBack(BuildContext context, String? label) {
  final back = FrostScope.labelsOf(context).back;
  return label == null || label == back ? back : '$back, $label';
}

// The app's name where there is nothing to go back to, otherwise Back with its
// words: never both, in the same slot. What the slot leaves empty drags.
class _BackOrBrand extends StatelessWidget {
  const _BackOrBrand({required this.brand, required this.backLabel, required this.onBack, required this.nativeCaption});
  final Widget? brand;
  final String backLabel;
  final VoidCallback? onBack;
  final bool nativeCaption;

  @override
  Widget build(BuildContext context) {
    Widget drag(Widget child) => nativeCaption ? FrostCaptionRegion(kind: FrostHitKind.caption, child: child) : child;
    if (onBack == null) return drag(_CaptionBrand(child: brand));
    return Stack(
      fit: StackFit.expand,
      children: [
        drag(const SizedBox.expand()),
        LayoutBuilder(
          builder: (context, constraints) => Align(
            alignment: AlignmentDirectional.centerStart,
            child: FrostCaptionRegion(
              kind: FrostHitKind.client,
              child: _ShellCaptionBack(width: constraints.maxWidth, onBack: onBack, label: backLabel, showsLabel: true),
            ),
          ),
        ),
      ],
    );
  }
}

// Geometry-only override: feedback, colours and 140 ms transitions stay shared.
class _ShellCaptionBack extends StatelessWidget {
  const _ShellCaptionBack({required this.width, required this.onBack, this.label, this.showsLabel = false});

  /// The control's width, or with [showsLabel] the most it may take.
  final double width;
  final VoidCallback? onBack;

  /// What Back leads to.
  final String? label;

  /// Puts [label] after the glyph where there is room for some of it.
  final bool showsLabel;

  static const _iconSize = 20.0;
  // Words narrower than this are not worth showing.
  static const _minimumWords = 24.0;
  @override
  Widget build(BuildContext context) {
    final look = FrostBackLook.of(context, kde: FrostWindowCaptionScope.stateOf(context)?.style == FrostCaptionStyle.breeze);
    final words = showsLabel ? label : null;
    if (words != null) {
      final room = width - 2 * FrostGap.related - _iconSize - FrostGap.inline;
      final painter = TextPainter(
        text: TextSpan(text: words, style: FrostTypography.of(context).style(FrostTextRole.callout)),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
        maxLines: 1,
      )..layout();
      final cut = painter.width > room;
      painter.dispose();
      if (!cut || room >= _minimumWords) {
        final spoken = _spokenBack(context, label);
        return FrostTooltipVisibility(
          visible: cut,
          child: FrostTooltip(
            message: words,
            excludeFromSemantics: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: _control(context, look, spoken: spoken, words: words),
            ),
          ),
        );
      }
    }
    return SizedBox(
      width: showsLabel ? math.min(width, _shellCaptionHeight) : width,
      child: _control(context, look, spoken: _spokenBack(context, label)),
    );
  }

  Widget _control(BuildContext context, FrostBackLook look, {required String spoken, String? words}) {
    return FrostTouchTarget(
      // A pointer density gets the same target from the click surface.
      enabled: onBack != null && !FrostDensity.of(context).usesPointer,
      child: SizedBox(
        height: _shellCaptionHeight,
        child: FrostButtonControl(
          key: const ValueKey('frost-shell-back'),
          label: spoken,
          icon: look.chevron ? frostStepChevron(context, previous: true) : frostBackIcon(context),
          iconStyle: words == null ? FrostIconButtonStyle.plain : null,
          variant: FrostButtonVariant.plain,
          labelWidget: words == null ? null : FrostText(words, role: FrostTextRole.callout, maxLines: 1, overflow: TextOverflow.ellipsis),
          onPressed: onBack,
          geometry: FrostButtonGeometry(
            cornerRadius: switch (look) {
              FrostBackLook.apple || FrostBackLook.material => _shellCaptionHeight / 2,
              FrostBackLook.gnome => FrostRadius.lg,
              FrostBackLook.windows => null,
            },
            // Navigation keeps ordinary rounded feedback; only native caption actions are square.
            horizontalInset: words == null ? 0 : FrostGap.related,
            iconGap: FrostGap.inline,
            verticalInset: 0,
            minimumWidth: _shellCaptionHeight,
            alignment: MainAxisAlignment.center,
            visualHeight: _shellCaptionHeight,
            maximumHitHeight: _shellCaptionHeight,
            iconSize: _iconSize,
            edgeBleed: 0,
          ),
        ),
      ),
    );
  }
}

// Collapse navigation chrome before taking room from the content or native
// actions. The search subtree is retained; a FrostSearchEntry collapses itself
// at the supplied icon width. App-owned tab/controller state never moves here.
class _TabbedCaptionContent extends StatefulWidget {
  const _TabbedCaptionContent({
    required this.tabs,
    required this.brand,
    required this.brandIcon,
    required this.titleContent,
    required this.nativeCaption,
    required this.searchAtEnd,
    required this.endInset,
    required this.searchCenter,
    this.brandLabel,
    this.pageTitle,
    this.slot,
  });

  /// Stands in the brand's place and folds itself. It always keeps room for
  /// Back's glyph, and what it shows never enters the row's layout.
  final Widget? slot;
  final FrostShellPageTitle? pageTitle;
  final FrostShellTabs<Object>? tabs;
  final Widget? brand, brandIcon, titleContent;
  final String? brandLabel;
  final bool nativeCaption, searchAtEnd;
  final double endInset, searchCenter;
  @override
  State<_TabbedCaptionContent> createState() => _TabbedCaptionContentState();
}

class _TabbedCaptionContentState extends State<_TabbedCaptionContent> {
  // Room for Back's glyph and a few words, before the search folds.
  static const _slotWidth = 104.0;
  bool _searchExpanded = false;
  void _expandSearch(bool expanded) {
    if (mounted && expanded != _searchExpanded) setState(() => _searchExpanded = expanded);
  }

  @override
  Widget build(BuildContext context) {
    final tabs = widget.tabs, brand = widget.brand, brandIcon = widget.brandIcon, titleContent = widget.titleContent;
    final nativeCaption = widget.nativeCaption, endInset = widget.endInset;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        final scale = scaler.scale(14) / 14;
        final tabCount = tabs?.controller.length ?? 0;
        final hasTabs = tabs?.hasVisibleTabs ?? false;
        final baseWidth = tabs?.controller.baseTab == null ? 0.0 : constraints.maxHeight;
        final contentCount = tabCount - (baseWidth > 0 ? 1 : 0);
        final count = tabs?.countLabel(contentCount) ?? '';
        final painter = TextPainter(
          text: TextSpan(text: count, style: FrostTypography.of(context).style(FrostTextRole.callout)),
          textScaler: scaler,
          textDirection: Directionality.of(context),
        )..layout();
        final countWidth = painter.width + 48;
        painter.dispose();
        final slot = widget.slot;
        final slotMinimum = slot == null ? 0.0 : _shellCaptionHeight;
        var brandWidth = slot != null
            ? _slotWidth * scale
            : baseWidth > 0
            ? 0.0
            : hasTabs
            ? (brandIcon == null ? 0.0 : 24.0)
            : (brand == null && widget.pageTitle == null ? 0.0 : 160.0 * scale);
        final tabActionWidth = tabs?.canCreateTab == true ? math.max(40.0, FrostDensity.of(context).targetHeight) : 0.0;
        var tabWidth = !hasTabs ? 0.0 : contentCount * frostShellTabMinWidth * scale + baseWidth + tabActionWidth;
        var searchWidth = titleContent == null ? 0.0 : (widget.searchAtEnd ? frostCaptionSearchEndWidth : frostCaptionSearchWidth);
        var fullTabs = hasTabs, fullBrand = !hasTabs;
        double anchorEnd() {
          if (widget.searchAtEnd) return endInset;
          // The row flows with the text, so its end is the left edge in RTL; the
          // centre is always measured from the left.
          final toEnd = Directionality.of(context) == TextDirection.ltr ? constraints.maxWidth - widget.searchCenter : widget.searchCenter;
          final candidate = math.max(endInset, toEnd - searchWidth / 2);
          return constraints.maxWidth - searchWidth - candidate >= baseWidth + 44 ? candidate : endInset;
        }

        double gaps() => (brandWidth > 0 ? FrostGap.related : 0.0) + anchorEnd();
        double needed() => brandWidth + tabWidth + searchWidth + gaps();
        if (needed() > constraints.maxWidth && hasTabs) {
          fullTabs = false;
          tabWidth = baseWidth + countWidth;
        }
        if (needed() > constraints.maxWidth && searchWidth > 0) searchWidth = math.max(44, FrostDensity.of(context).targetHeight);
        if (needed() > constraints.maxWidth && brandWidth > 0) {
          fullBrand = false;
          brandWidth = slot != null
              ? slotMinimum
              : brandIcon == null
              ? 0
              : 28;
        }
        // Below the usable caption minimum, native actions and Back still win.
        // The sidebar overview and keyboard shortcuts keep tabs reachable.
        if (needed() > constraints.maxWidth) brandWidth = slotMinimum;
        if (needed() > constraints.maxWidth && hasTabs) tabWidth = math.min(tabWidth, math.max(0, constraints.maxWidth - searchWidth - gaps()));
        if (baseWidth > 0 && tabWidth < baseWidth + 44) {
          fullTabs = false;
          tabWidth = baseWidth;
        } else if (tabWidth < 44) {
          tabWidth = 0;
        }
        if (needed() > constraints.maxWidth) searchWidth = math.max(0, constraints.maxWidth - brandWidth - tabWidth - gaps());
        if (fullTabs) {
          // Folding tests the minimum, but visible tabs consume spare room before
          // leaving a drag spacer. The strip itself caps each tab at its maximum.
          tabWidth = math.min(
            contentCount * frostShellTabMaxWidth + baseWidth + tabActionWidth,
            math.max(0.0, constraints.maxWidth - brandWidth - searchWidth - gaps()),
          );
        }
        final searchEnd = anchorEnd();
        Widget client(Widget child) => FrostCaptionRegion(kind: FrostHitKind.client, child: child);
        Widget drag(Widget child) => nativeCaption ? FrostCaptionRegion(kind: FrostHitKind.caption, child: child) : child;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              children: [
                if (brandWidth > 0)
                  SizedBox(
                    // A full brand takes all the room beside the search; the drag
                    // region stays continuous.
                    width: (fullBrand || slot != null) && !hasTabs
                        ? math.max(brandWidth, constraints.maxWidth - tabWidth - searchWidth - searchEnd - FrostGap.related)
                        : brandWidth,
                    child:
                        slot ??
                        drag(
                          fullBrand
                              ? _CaptionLead(brand: brand, pageTitle: widget.pageTitle)
                              : ClipRect(
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Semantics(
                                      label: widget.brandLabel,
                                      child: ExcludeSemantics(
                                        child: SizedBox.square(dimension: 24, child: Center(child: brandIcon)),
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                  ),
                if (brandWidth > 0) const SizedBox(width: FrostGap.related),
                if (tabWidth > 0)
                  SizedBox(
                    width: tabWidth,
                    child: client(
                      fullTabs || contentCount == 0 || tabWidth <= baseWidth
                          ? tabs!.strip(context)
                          : Row(
                              children: [
                                if (baseWidth > 0)
                                  // A clipped viewport retains the very same base
                                  // tab paint/input path while content is folded.
                                  SizedBox(width: baseWidth, child: tabs!.strip(context)),
                                Expanded(
                                  child: FrostButton.plain(
                                    key: const ValueKey('frost-shell-tabs-collapsed'),
                                    label: count,
                                    labelWidget: Text(
                                      tabWidth - baseWidth < countWidth ? '$contentCount' : count,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    chevron: FrostButtonChevron.down,
                                    onPressed: () => showFrostContentTabs(context, tabs!),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                Expanded(child: drag(const SizedBox.expand())),
                if (titleContent != null) SizedBox(width: searchWidth),
                drag(SizedBox(width: searchEnd, height: constraints.maxHeight)),
              ],
            ),
            if (titleContent != null)
              PositionedDirectional(
                end: searchEnd,
                top: 0,
                bottom: 0,
                child: AnimatedContainer(
                  duration: FrostMotion.duration(context, FrostMotion.standardDuration),
                  curve: FrostMotion.hoverCurve,
                  width: _searchExpanded ? math.min(frostCaptionSearchExpandedWidth, constraints.maxWidth - searchEnd) : searchWidth,
                  child: client(
                    FrostCaptionSearchScope(
                      expanded: _searchExpanded,
                      onExpanded: _expandSearch,
                      child: Center(child: titleContent),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
