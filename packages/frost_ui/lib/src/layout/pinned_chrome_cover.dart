part of 'pinned_chrome.dart';

/// How much glass shows: one glass, or one for each body of a group.
typedef _Cover = ({double opacity, List<(RenderBox, double)>? bodies});

/// Where a pinned glass reads its [_Cover]. How far a body has scrolled is
/// known only once the body is laid out, after the bar, so [changed] may be
/// called during layout: the glass is then laid out again in the same frame.
class _GlassCover extends ChangeNotifier {
  _GlassCover(this.read);
  final _Cover Function() read;
  void changed() => notifyListeners();
}

/// Builds the glass from the cover as layout knows it.
class _CoverLayout extends AbstractLayoutBuilder<_Cover> {
  const _CoverLayout({required this.cover, required this.builder});
  final _GlassCover cover;
  @override
  final Widget Function(BuildContext context, _Cover cover) builder;

  @override
  _RenderCoverLayout createRenderObject(BuildContext context) => _RenderCoverLayout(cover);

  @override
  void updateRenderObject(BuildContext context, _RenderCoverLayout renderObject) => renderObject.cover = cover;
}

class _RenderCoverLayout extends RenderProxyBox with RenderObjectWithLayoutCallbackMixin, RenderAbstractLayoutBuilderMixin<_Cover, RenderBox> {
  _RenderCoverLayout(this._cover);

  _GlassCover _cover;
  set cover(_GlassCover value) {
    if (identical(_cover, value)) return;
    if (attached) _cover.removeListener(scheduleLayoutCallback);
    _cover = value;
    if (attached) _cover.addListener(scheduleLayoutCallback);
    scheduleLayoutCallback();
  }

  @override
  _Cover get layoutInfo => _cover.read();

  /// The body that is being laid out decides when this box is, not only its
  /// parent. Its size is its parent's alone, so nothing around it moves.
  @override
  RenderObject? get debugLayoutParent =>
      (owner?.debugDoingLayout ?? false) ? RenderObject.debugActiveLayout ?? super.debugLayoutParent : super.debugLayoutParent;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _cover.addListener(scheduleLayoutCallback);
  }

  @override
  void detach() {
    _cover.removeListener(scheduleLayoutCallback);
    super.detach();
  }

  @override
  void performLayout() {
    assert(constraints.isTight);
    runLayoutCallback();
    super.performLayout();
  }
}

/// Tells the bar above which vertical scroll views its body holds, and when
/// one has been laid out: before the frame is painted, unlike their
/// notifications.
class _BodyScrollBehavior extends FrostPageScrollBehavior {
  const _BodyScrollBehavior(super.parent, this.chrome);
  final _FpPinnedChromeState chrome;

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) => parent.buildScrollbar(context, child, details);

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) {
    final decorated = super.buildOverscrollIndicator(context, child, details);
    return axisDirectionToAxis(details.direction) == Axis.vertical ? _BodyViewport(chrome: chrome, child: decorated) : decorated;
  }
}

class _BodyViewport extends SingleChildRenderObjectWidget {
  const _BodyViewport({required this.chrome, required super.child});
  final _FpPinnedChromeState chrome;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBodyViewport(chrome, context.findAncestorStateOfType<ScrollableState>()!);

  @override
  void updateRenderObject(BuildContext context, _RenderBodyViewport renderObject) => renderObject.chrome = chrome;
}

class _RenderBodyViewport extends RenderProxyBox {
  _RenderBodyViewport(this._chrome, this.scrollable);
  final ScrollableState scrollable;

  _FpPinnedChromeState _chrome;
  set chrome(_FpPinnedChromeState value) {
    if (identical(_chrome, value)) return;
    if (attached) _chrome._viewportLeft(scrollable);
    _chrome = value;
    if (attached) _chrome._viewportCame(scrollable);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _chrome._viewportCame(scrollable);
  }

  @override
  void detach() {
    super.detach();
    _chrome._viewportLeft(scrollable);
  }

  @override
  void performLayout() {
    super.performLayout();
    // Nothing below changes: the callback is what lets the glass be dirtied.
    invokeLayoutCallback((_) => _chrome._coverFromBodies());
  }
}
