import 'package:flutter/widgets.dart';
import 'package:frost_ui/frost_ui.dart';

import 'baseline.dart';

Widget _list(BuildContext context, EdgeInsets padding) => ListView(padding: padding, children: const [FrostText('First row'), FrostText('Second row')]);

Widget _bleed(BuildContext context) => FrostPanelBleed(builder: _list);

Widget _inDialog(BuildContext context) => FrostDialog(
  title: 'Title',
  scrollable: false,
  content: SizedBox(height: 120, child: FrostPanelBleed(builder: _list)),
);

void main() {
  baselineGroup('FrostPanelBleed', [
    const BaselineCase('FrostPanelBleed/required', _bleed, envs: BaselineEnv.all, height: 200),
    const BaselineCase('FrostPanelBleed/required+dialog', _inDialog, envs: BaselineEnv.all, height: 400),
  ]);
}
