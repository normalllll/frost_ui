import 'package:flutter/widgets.dart';

/// Fields below paint no label of their own, because the surrounding layout
/// already shows their title, such as a form's own header row. Each field
/// still gives its `label` to assistive technology, and takes the height of
/// a field without a label.
class FrostHiddenFieldLabels extends InheritedWidget {
  const FrostHiddenFieldLabels({required super.child, super.key});

  @override
  bool updateShouldNotify(FrostHiddenFieldLabels oldWidget) => false;
}

/// Library-only: whether a [FrostHiddenFieldLabels] encloses [context].
bool frostHidesFieldLabels(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostHiddenFieldLabels>() != null;
