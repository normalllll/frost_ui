import 'package:flutter/widgets.dart';
import 'package:frost_ui/frost_ui.dart';

import 'baseline.dart';

Widget _builder(BuildContext context, FrostSizeLayout layout, Orientation orientation, bool useHorizontalLayout) =>
    FrostText('${layout.sizeClass.name} ${orientation.name} horizontal=$useHorizontalLayout', tone: FrostTextTone.primary);

Widget _required(BuildContext context) => const FrostAutoScaffold(builder: _builder);

void main() {
  baselineGroup('FrostAutoScaffold', [
    const BaselineCase('FrostAutoScaffold/required', _required, envs: BaselineEnv.themes),
    for (final placement in FrostNavigationPlacement.values)
      BaselineCase('FrostAutoScaffold/navigationPlacement=${placement.name}', (_) => FrostAutoScaffold(navigationPlacement: placement, builder: _builder)),
  ]);
}
