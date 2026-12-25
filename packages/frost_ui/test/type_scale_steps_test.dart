import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';

const _levels = [FrostTextRole.title1, FrostTextRole.title2, FrostTextRole.headline, FrostTextRole.rowTitle, FrostTextRole.body];

double _size(TargetPlatform platform, FrostTextRole role) => FrostTypography(platform: platform).style(role).fontSize!;

void main() {
  for (final platform in [TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux]) {
    test('on ${platform.name} page title, detail title, section heading, row title and body step by size', () {
      for (var i = 0; i < _levels.length - 1; i++) {
        final upper = _size(platform, _levels[i]), lower = _size(platform, _levels[i + 1]);
        expect(upper / lower, greaterThanOrEqualTo(1.15), reason: '${_levels[i].name} over ${_levels[i + 1].name}');
      }
      expect(_size(platform, FrostTextRole.rowTitle), greaterThan(_size(platform, FrostTextRole.callout)), reason: 'a row title reads above control text');
    });
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('on ${platform.name} the touch metrics keep their sizes', () {
      expect({for (final role in FrostTextRole.values) if (role != FrostTextRole.rowTitle) role: _size(platform, role)}, {
        FrostTextRole.hero: 40,
        FrostTextRole.value: 28,
        FrostTextRole.title1: 28,
        FrostTextRole.title2: 18,
        FrostTextRole.headline: 16,
        FrostTextRole.reading: 15,
        FrostTextRole.body: 13,
        FrostTextRole.callout: 14,
        FrostTextRole.subheadline: 13.5,
        FrostTextRole.footnote: 12,
        FrostTextRole.caption: 11.5,
      });
      expect(_size(platform, FrostTextRole.rowTitle), allOf(greaterThan(_size(platform, FrostTextRole.callout)), lessThan(_size(platform, FrostTextRole.headline))));
    });
  }
}
