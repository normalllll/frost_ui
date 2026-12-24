import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Library-only: calls [onSize] with the size of [child] each time it is laid
/// out. The call comes during layout, so the receiver must not build then.
class FrostSizeReporter extends SingleChildRenderObjectWidget {
  const FrostSizeReporter({required this.onSize, required super.child, super.key});

  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderFrostSizeReporter(onSize);

  @override
  void updateRenderObject(BuildContext context, RenderFrostSizeReporter renderObject) => renderObject.onSize = onSize;
}

class RenderFrostSizeReporter extends RenderProxyBox {
  RenderFrostSizeReporter(this.onSize);

  ValueChanged<Size> onSize;

  @override
  void performLayout() {
    super.performLayout();
    onSize(size);
  }
}
