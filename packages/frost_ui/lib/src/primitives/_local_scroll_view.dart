import 'package:flutter/widgets.dart';

/// Inline content keeps its offset only while mounted. PageStorage belongs to
/// the enclosing page, whose vertical offset is invalid for an inline scroller.
class FrostLocalScrollView extends StatefulWidget {
  const FrostLocalScrollView({required this.child, this.scrollDirection = Axis.horizontal, this.reverse = false, this.padding, this.physics, super.key});
  final Widget child;
  final Axis scrollDirection;
  final bool reverse;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics? physics;
  @override
  State<FrostLocalScrollView> createState() => _LocalScrollViewState();
}

class _LocalScrollViewState extends State<FrostLocalScrollView> {
  final _scroll = ScrollController(keepScrollOffset: false);
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: _scroll,
    scrollDirection: widget.scrollDirection,
    reverse: widget.reverse,
    padding: widget.padding,
    physics: widget.physics,
    child: widget.child,
  );
}

/// Selectable text keeps its words in a scroll view that no caller can
/// configure. Under the page's storage it would open at the page's offset and
/// write its own over it, so it gets a storage of its own, which nothing reads.
class FrostLocalTextStorage extends StatefulWidget {
  const FrostLocalTextStorage({required this.child, super.key});
  final Widget child;
  @override
  State<FrostLocalTextStorage> createState() => _LocalTextStorageState();
}

class _LocalTextStorageState extends State<FrostLocalTextStorage> {
  final _bucket = PageStorageBucket();
  @override
  Widget build(BuildContext context) => PageStorage(bucket: _bucket, child: widget.child);
}
