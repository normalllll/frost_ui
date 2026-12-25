import 'package:flutter/widgets.dart';
import 'package:frost_ui/frost_ui.dart';

import 'baseline.dart';

void _select(int index) {}

const _groups = [
  FrostSectionListGroup(caption: 'Watching', labels: ['Playback', 'Danmaku', 'Subtitles']),
  FrostSectionListGroup(labels: ['Appearance and navigation', 'Downloads']),
];

Widget _list({int? selected}) => Align(
  alignment: AlignmentDirectional.topStart,
  child: SizedBox(
    width: 176,
    child: FrostSectionList(groups: _groups, selectedIndex: selected, onSelected: _select),
  ),
);

void main() => baselineGroup('FrostSectionList', [
  BaselineCase('FrostSectionList/required', (_) => _list(selected: 1), height: 320, envs: BaselineEnv.all),
  BaselineCase('FrostSectionList/selectedIndex=null', (_) => _list(), height: 320),
  BaselineCase('FrostSectionList/required#short', (_) => _list(selected: 4), height: 120),
]);
