import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _tabs = ['New', 'Hot', 'Random'];
final _line = find.byKey(const ValueKey('line'));
final _bar = find.byType(FrostTabBar), _trailing = find.byKey(const ValueKey('trailing'));

void main() {
  Future<void> open(WidgetTester tester, double width, {String? title, int actions = 1, bool rtl = false, bool column = true, bool trailing = false}) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    Widget inColumn(Widget child) => column ? FrostContentColumn(maxWidth: double.infinity, child: child) : child;
    await tester.pumpWidget(
      frostTestApp(
        Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: FrostDefaultTabController(
            length: _tabs.length,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                inColumn(
                  FrostHeaderSections(
                    header: FrostPageHeader(
                      title: title == null ? null : FrostText(title),
                      actions: [
                        for (var i = 0; i < actions; i++)
                          FrostToolbarItem.action(icon: testIcons.filter, label: 'Action $i', showsLabel: true, onPressed: () {}),
                      ],
                    ),
                    trailing: trailing ? const SizedBox(key: ValueKey('trailing'), width: 90, height: 28) : null,
                    tabs: FrostTabBar(scrollable: true, tabs: [for (final tab in _tabs) FrostTab(label: tab)]),
                  ),
                ),
                inColumn(const SizedBox(key: ValueKey('line'), height: 40)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// How far the first label's leading edge lies inside the content line.
  double offLine(WidgetTester tester, bool rtl) {
    final label = tester.getRect(find.text(_tabs.first)), line = tester.getRect(_line);
    return rtl ? line.right - label.right : label.left - line.left;
  }

  bool merged(WidgetTester tester) => (tester.getRect(_bar).center.dy - tester.getRect(find.byType(FrostPageHeader)).center.dy).abs() < 1;

  for (final rtl in [false, true]) {
    for (final actions in [0, 1, 2]) {
      for (final width in [1300.0, 700.0, 320.0]) {
        testWidgets('without a title the first label starts on the content line, rtl=$rtl actions=$actions width=$width', (tester) async {
          await open(tester, width, actions: actions, rtl: rtl);
          expect(offLine(tester, rtl), closeTo(0, 1));
          if (width == 1300 && actions > 0) expect(merged(tester), isTrue);
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final actions in [0, 1]) {
      testWidgets('without a title the trailing control ends the row, rtl=$rtl actions=$actions', (tester) async {
        var joined = 0, split = 0;
        for (var width = 1300.0; width >= 260; width -= width > 520 ? 60 : 4) {
          await open(tester, width, actions: actions, rtl: rtl, trailing: true);
          final end = tester.getRect(_trailing), line = tester.getRect(_line);
          if (merged(tester)) {
            joined++;
          } else {
            split++;
          }
          if (merged(tester) && actions > 0) {
            final action = tester.getRect(find.byWidgetPredicate((w) => w is Text && w.data == 'Action 0').last);
            final gap = rtl ? end.left - action.right : action.left - end.right;
            // The action's icon stands before its words.
            expect(gap, inInclusiveRange(FrostGap.section, FrostGap.section + 40), reason: 'width $width');
          } else {
            expect(rtl ? end.left - line.left : line.right - end.right, closeTo(0, .5), reason: 'width $width');
          }
          expect(offLine(tester, rtl), closeTo(0, 1), reason: 'width $width');
          final last = tester.getRect(find.text(_tabs.last));
          if (merged(tester)) expect(rtl ? last.left - end.right : end.left - last.right, greaterThan(0), reason: 'width $width');
        }
        expect((joined > 0, split > 0), (true, true));
      });
    }

    testWidgets('after a title the trailing control stays with the tabs, rtl=$rtl', (tester) async {
      await open(tester, 1300, title: 'Home', rtl: rtl, trailing: true);
      expect(merged(tester), isTrue);
      final bar = tester.getRect(_bar), end = tester.getRect(_trailing);
      expect(rtl ? bar.left - end.right : end.left - bar.right, closeTo(FrostGap.related, .5));
    });

    testWidgets('after a title the tabs keep the section gap from it, rtl=$rtl', (tester) async {
      await open(tester, 1300, title: 'Home', rtl: rtl);
      expect(merged(tester), isTrue);
      final title = tester.getRect(find.text('Home')), label = tester.getRect(find.text(_tabs.first));
      expect(rtl ? title.left - label.right : label.left - title.right, greaterThanOrEqualTo(FrostGap.section));
    });

    testWidgets('the rows split before the tabs come nearer to an action than the section gap, rtl=$rtl', (tester) async {
      var joined = 0, split = 0;
      for (var width = 420.0; width >= 260; width -= 4) {
        await open(tester, width, rtl: rtl);
        expect(offLine(tester, rtl), closeTo(0, 1), reason: 'width $width');
        if (!merged(tester)) {
          split++;
          continue;
        }
        joined++;
        final last = tester.getRect(find.text(_tabs.last)), action = tester.getRect(find.byWidgetPredicate((w) => w is Text && w.data == 'Action 0').last);
        expect(rtl ? last.left - action.right : action.left - last.right, greaterThanOrEqualTo(FrostGap.section), reason: 'width $width');
      }
      expect((joined > 0, split > 0), (true, true));
    });
  }

  testWidgets('without a content column a header without a title keeps the page inset', (tester) async {
    await open(tester, 1300, column: false);
    final inset = FrostGap.of(tester.element(_bar)).page;
    expect(tester.getRect(find.text(_tabs.first)).left, closeTo(inset, 1));
    await open(tester, 280, column: false);
    expect(tester.getRect(find.text(_tabs.first)).left, closeTo(FrostGap.of(tester.element(_bar)).page, 1));
  });

  for (final rtl in [false, true]) {
    for (final width in [1300.0, 320.0]) {
      for (final title in [null, 'Home']) {
        testWidgets('Tab follows the rows as seen, rtl=$rtl title=$title width=$width', (tester) async {
          tester.view
            ..devicePixelRatio = 1
            ..physicalSize = Size(width, 800);
          addTearDown(tester.view.reset);
          final before = FocusNode(), after = FocusNode();
          addTearDown(before.dispose);
          addTearDown(after.dispose);
          final slots = {
            for (final name in ['back', 'trailing', 'body']) name: FocusNode(),
          };
          addTearDown(() {
            for (final node in slots.values) {
              node.dispose();
            }
          });
          Widget stop(FocusNode node) => Focus(focusNode: node, child: const SizedBox(width: 28, height: 28));
          await tester.pumpWidget(
            frostTestApp(
              Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: FrostDefaultTabController(
                  length: _tabs.length,
                  child: Column(
                    children: [
                      stop(before),
                      Expanded(
                        child: FrostPinnedChrome(
                          chrome: FrostHeaderSections(
                            header: FrostPageHeader(
                              leading: [stop(slots['back']!)],
                              title: title == null ? null : FrostText(title),
                              actions: [
                                for (var i = 0; i < 2; i++)
                                  FrostToolbarItem.action(icon: testIcons.filter, label: 'Action $i', showsLabel: true, onPressed: () {}),
                              ],
                            ),
                            trailing: stop(slots['trailing']!),
                            tabs: FrostTabBar(scrollable: true, tabs: [for (final tab in _tabs) FrostTab(label: tab)]),
                          ),
                          body: ListView(primary: false, children: [const SizedBox(height: 120), stop(slots['body']!)]),
                        ),
                      ),
                      stop(after),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          String focused() {
            final node = FocusManager.instance.primaryFocus!;
            if (node == before) return 'before';
            if (node == after) return 'after';
            for (final MapEntry(:key, :value) in slots.entries) {
              if (value == node) return key;
            }
            final rect = node.rect;
            for (final tab in _tabs) {
              if (rect.contains(tester.getCenter(find.text(tab)))) return tab;
            }
            return rect.center.dy < 90 ? 'action' : '?$rect';
          }

          final joined = merged(tester);
          expect(joined, width == 1300);
          before.requestFocus();
          await tester.pump();
          final seen = <String>[], rects = <Rect>[];
          while (seen.length < 14 && focused() != 'after') {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pumpAndSettle();
            seen.add(focused());
            rects.add(FocusManager.instance.primaryFocus!.rect);
          }
          final actions = [
            for (final name in seen)
              if (name == 'action') name,
          ];
          expect(actions, isNotEmpty);
          final sections = [..._tabs, 'trailing'];
          expect(seen, joined ? ['back', ...sections, ...actions, 'body', 'after'] : ['back', ...actions, ...sections, 'body', 'after']);
          if (joined) {
            for (var i = 1; i < seen.length - 2; i++) {
              final from = rects[i - 1].center.dx, to = rects[i].center.dx;
              expect(rtl ? from - to : to - from, greaterThan(0), reason: '${seen[i - 1]} to ${seen[i]}');
            }
          }
          final back = <String>[];
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          while (back.length < 14 && focused() != 'before') {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pumpAndSettle();
            back.add(focused());
          }
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          expect(back, [...seen.reversed.skip(1), 'before']);
        });
      }
    }
  }

  testWidgets('without a pinned chrome the tabs come before the action beside them', (tester) async {
    for (final width in [1280.0, 700.0]) {
      await open(tester, width);
      expect(merged(tester), isTrue);
      final lefts = <double>[];
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        lefts.add(FocusManager.instance.primaryFocus!.rect.left);
      }
      expect(lefts, [...lefts]..sort());
      expect(lefts.last, greaterThan(tester.getRect(find.text(_tabs.last)).right));
      await tester.pumpWidget(const SizedBox());
    }
  });
}
