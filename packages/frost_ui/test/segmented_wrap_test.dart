import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _english = ['Follow system', 'Light', 'Dark'];
const _picker = ValueKey('picker');

void main() {
  late int chosen;

  Widget picker(List<String> labels, {FrostControlSize? size, bool icons = false}) => StatefulBuilder(
    builder: (context, set) => FrostPicker<int>.segmented(
      key: _picker,
      label: 'Theme',
      value: chosen,
      size: size,
      onChanged: (value) => set(() => chosen = value),
      options: [
        for (final (index, label) in labels.indexed) FrostPickerOption(value: index, label: label, leading: icons ? FrostGlyph.icon(testIcons.image) : null),
      ],
    ),
  );

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    required double width,
    double textScale = 1,
    TextDirection direction = TextDirection.ltr,
    TargetPlatform platform = TargetPlatform.windows,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 1600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      frostTestApp(
        platform: platform,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: Directionality(
              textDirection: direction,
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: width, child: child),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  /// A card with the padded, stretching column of a settings page.
  Widget card(Widget child) => FrostGroupedSection(
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [child]),
      ),
    ],
  );

  /// The lines of [label] as drawn.
  List<String> lines(WidgetTester tester, String label) {
    final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
    final tops = <double, String>{};
    for (var at = 0; at < label.length; at++) {
      final box = paragraph.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + 1)).firstOrNull;
      if (box != null) tops[box.top] = (tops[box.top] ?? '') + label[at];
    }
    return [for (final line in tops.values) line.trim()];
  }

  Rect rect(WidgetTester tester, String label) => tester.getRect(find.text(label));

  Rect thumb(WidgetTester tester) => tester.getRect(
    find.byWidgetPredicate(
      (widget) => widget is DecoratedBox && widget.decoration is ShapeDecoration && ((widget.decoration as ShapeDecoration).shadows?.isNotEmpty ?? false),
    ),
  );

  setUp(() => chosen = 1);

  testWidgets('with room the segments stand side by side at their natural width', (tester) async {
    double? natural;
    for (final width in [820.0, 700.0]) {
      await pump(tester, card(picker(_english)), width: width);
      for (final label in _english) {
        expect(lines(tester, label), [label]);
        expect(rect(tester, label).center.dy, rect(tester, 'Light').center.dy);
      }
      final at = tester.getRect(find.byKey(_picker));
      final track = tester.getSize(find.descendant(of: find.byKey(_picker), matching: find.byType(AnimatedContainer)).first).width;
      expect(track, lessThan(at.width));
      expect(track, natural ??= track);
    }
  });

  for (final (labels, name) in const [
    (_english, 'English'),
    (['跟随系统', '浅色', '深色'], 'Chinese'),
    (['Automatik', 'Hell', 'Dunkel'], 'German'),
  ]) {
    testWidgets('no $name label breaks inside a word or takes a third line, at any width and text size', (tester) async {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final width in [328.0, 368.0, 440.0, 820.0]) {
          await pump(tester, card(picker(labels)), width: width, textScale: scale);
          final section = tester.getRect(find.byType(FrostGroupedSection));
          for (final label in labels) {
            final drawn = lines(tester, label);
            final reason = '$label at $width, text $scale: $drawn';
            expect(drawn.length, lessThanOrEqualTo(2), reason: reason);
            if (label.contains(RegExp('[A-Za-z]'))) expect(drawn.join(' '), label, reason: reason);
            expect(rect(tester, label).left, greaterThanOrEqualTo(section.left + 16), reason: reason);
            expect(rect(tester, label).right, lessThanOrEqualTo(section.right - 16), reason: reason);
          }
        }
      }
    });
  }

  testWidgets('a label wraps between words before the segments stack', (tester) async {
    await pump(tester, picker(_english), width: 400, textScale: 1.3);
    expect(lines(tester, 'Follow system'), ['Follow', 'system']);
    expect(rect(tester, 'Light').center.dy, rect(tester, 'Dark').center.dy);
  });

  for (final direction in TextDirection.values) {
    testWidgets('stacked segments keep the thumb, one Tab stop, arrows and semantics, in ${direction.name}', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        Column(
          children: [
            card(picker(_english)),
            FrostButton(label: 'After', onPressed: () {}),
          ],
        ),
        width: 328,
        textScale: 2,
        direction: direction,
      );
      expect(rect(tester, 'Follow system').bottom, lessThan(rect(tester, 'Light').top));
      expect(rect(tester, 'Light').bottom, lessThan(rect(tester, 'Dark').top));
      void selected(String label) {
        for (final name in _english) {
          final flags = tester.getSemantics(find.text(name)).flagsCollection;
          expect(flags.isSelected, name == label ? Tristate.isTrue : Tristate.isFalse, reason: name);
          expect(flags.isInMutuallyExclusiveGroup, isTrue);
        }
        expect(thumb(tester).center.dy, closeTo(rect(tester, label).center.dy, 1));
        expect(thumb(tester).intersect(rect(tester, label)), rect(tester, label));
      }

      selected('Light');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      selected('Dark');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      selected('Follow system');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      selected('Dark');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<FrostButton>()?.label, 'After');
      // Anywhere in the segment, also far from its words.
      final track = tester.getRect(find.byKey(_picker));
      await tester.tapAt(Offset(track.left + 12, rect(tester, 'Light').center.dy));
      await tester.pumpAndSettle();
      selected('Light');
      semantics.dispose();
    });
  }

  testWidgets('side by side the thumb lies on the selected segment in both directions', (tester) async {
    for (final direction in TextDirection.values) {
      chosen = 0;
      await pump(tester, picker(_english), width: 400, direction: direction);
      for (final label in _english) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(thumb(tester).inflate(.5).contains(rect(tester, label).topLeft), isTrue, reason: '$label $direction');
        expect(thumb(tester).inflate(.5).contains(rect(tester, label).bottomRight), isTrue, reason: '$label $direction');
      }
      expect(rect(tester, 'Light').left > rect(tester, 'Follow system').left, direction == TextDirection.ltr);
    }
  });

  testWidgets('stacked touch segments are each a whole target', (tester) async {
    await pump(tester, picker(_english, size: FrostControlSize.small, icons: true), width: 200, textScale: 2, platform: TargetPlatform.android);
    expect(rect(tester, 'Dark').top - rect(tester, 'Light').top, greaterThanOrEqualTo(48));
  });

  testWidgets('focus and the picker stay when a width change stacks the segments', (tester) async {
    await pump(tester, picker(_english), width: 600, textScale: 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus;
    final flat = rect(tester, 'Light').center.dy;
    expect(rect(tester, 'Dark').center.dy, flat);
    await pump(tester, picker(_english), width: 240, textScale: 2);
    expect(rect(tester, 'Dark').center.dy, greaterThan(rect(tester, 'Light').center.dy));
    expect(FocusManager.instance.primaryFocus, same(focused));
  });

  testWidgets('in the trailing slot of a row the segments keep their words, wide and narrow', (tester) async {
    for (final (width, scale) in const [(820.0, 1.0), (368.0, 1.0), (328.0, 2.0)]) {
      await pump(
        tester,
        FrostGroupedSection(
          children: [FrostListRow(title: 'Theme', trailing: picker(_english))],
        ),
        width: width,
        textScale: scale,
      );
      final row = tester.getRect(find.byType(FrostListRow));
      for (final label in _english) {
        expect(lines(tester, label).join(' '), label, reason: '$width $scale');
        expect(row.contains(rect(tester, label).topLeft) && row.contains(rect(tester, label).bottomRight), isTrue, reason: '$label $width $scale');
      }
      if (scale == 1) expect(rect(tester, 'Light').center.dy, rect(tester, 'Dark').center.dy);
    }
  });
}
