import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/media.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _idle = Duration(seconds: 10);

class _Page {
  final before = FocusNode(debugLabel: 'before'), after = FocusNode(debugLabel: 'after');
  final beside = [for (var i = 0; i < 6; i++) FocusNode(debugLabel: 'beside $i')];
  late StateSetter set;
  bool live = false, playing = false, expandable = true;
  FrostVideoControls mode = FrostVideoControls.automatic;
  int plays = 0;

  Widget stop(FocusNode node) => Focus(focusNode: node, child: const SizedBox(width: 60, height: 40));

  Widget build({bool top = false, bool list = false, bool scoped = false}) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        stop(before),
        SizedBox(
          height: 300,
          child: Row(
            children: [
              Expanded(
                child: FrostVideoFrame(
                  video: const ColoredBox(color: Color(0xFF000000)),
                  state: FrostVideoState(
                    playing: playing,
                    live: live,
                    position: const Duration(seconds: 60),
                    duration: const Duration(seconds: 600),
                    buffered: Duration.zero,
                  ),
                  controlsMode: mode,
                  onPlayPause: () => plays++,
                  onSeek: (_) {},
                  onLoopToggle: () {},
                  onMuteToggle: () {},
                  onFullscreenToggle: expandable ? () {} : null,
                  topLeading: top ? FrostMediaButton.icon(label: 'Back', icon: testIcons.filter, onPressed: () {}) : null,
                  actions: [
                    if (top)
                      for (final name in ['Act 1', 'Act 2']) FrostToolbarItem.action(icon: testIcons.filter, label: name, showsLabel: false, onPressed: () {}),
                  ],
                ),
              ),
              if (list)
                Column(
                  children: [for (final node in beside) Focus(focusNode: node, child: const SizedBox(width: 120, height: 50))],
                ),
            ],
          ),
        ),
        stop(after),
      ],
    );
    if (!scoped) return column;
    return Column(
      children: [
        Expanded(child: FocusScope(child: column)),
        stop(_outside),
      ],
    );
  }

  final _outside = FocusNode(debugLabel: 'outside');
}

Future<_Page> _open(
  WidgetTester tester, {
  bool top = false,
  bool list = false,
  bool scoped = false,
  bool rtl = false,
  bool live = false,
  bool playing = false,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(1100, 700);
  addTearDown(tester.view.reset);
  final page = _Page()
    ..live = live
    ..playing = playing;
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    for (final node in [page.before, page.after, page._outside, ...page.beside]) {
      node.dispose();
    }
  });
  await tester.pumpWidget(
    frostTestApp(
      Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: StatefulBuilder(
          builder: (context, set) {
            page.set = set;
            return page.build(top: top, list: list, scoped: scoped);
          },
        ),
      ),
    ),
  );
  await _settle(tester);
  return page;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

FocusNode get _primary => FocusManager.instance.primaryFocus!;

/// What has the focus: a stop of the page, a control by its label, or the frame.
String _focused(_Page page) {
  if (_primary case FocusNode(:final debugLabel?) when [page.before, page.after, page._outside, ...page.beside].contains(_primary)) return debugLabel;
  String? name;
  var frame = false;
  _primary.context!.visitAncestorElements((element) {
    switch (element.widget) {
      case FrostSlider():
        name = 'Seek';
      case FrostMediaButton(:final label):
        name = label;
      case FrostButton(:final label):
        name ??= label;
      case FrostTooltip(:final message):
        name ??= message;
      case FrostVideoFrame():
        frame = true;
    }
    return !frame;
  });
  return name ?? (frame ? 'frame' : 'elsewhere: $_primary');
}

Future<String> _tab(WidgetTester tester, _Page page, {bool back = false}) async {
  if (back) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  if (back) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.pump(const Duration(milliseconds: 300));
  return _focused(page);
}

Future<List<String>> _walk(WidgetTester tester, _Page page, String end, {bool back = false}) async {
  final seen = [_focused(page)];
  while (seen.last != end && seen.length < 24) {
    seen.add(await _tab(tester, page, back: back));
  }
  return seen;
}

void main() {
  for (final rtl in [false, true]) {
    for (final live in [false, true]) {
      for (final top in [false, true]) {
        testWidgets('Tab goes through the controls and on, rtl=$rtl live=$live top=$top', (tester) async {
          final page = await _open(tester, rtl: rtl, live: live, top: top, list: true);
          page.before.requestFocus();
          await tester.pump();
          final there = await _walk(tester, page, 'after');
          final controls = there.sublist(1, there.indexWhere((name) => name.startsWith('beside') || name == 'after'));
          final bar = ['L.play', if (!live) 'Seek', 'L.loop', 'L.mute', 'L.fullscreen'];
          final inFrame = there.where((name) => !name.startsWith('beside')).toList();
          expect(inFrame, [
            'before',
            if (top) ...['Back', 'Act 1', 'Act 2'],
            ...bar,
            'after',
          ]);
          expect(there.where((name) => name.startsWith('beside')), hasLength(6));
          expect(controls.length, anyOf(0, inFrame.length - 2), reason: 'the list does not come between the controls');
          expect(await _walk(tester, page, 'before', back: true), there.reversed);
        });
      }
    }
  }

  testWidgets('a scope around the page keeps the focus in it', (tester) async {
    final page = await _open(tester, scoped: true);
    page.before.requestFocus();
    await tester.pump();
    final seen = await _walk(tester, page, 'after');
    expect(await _tab(tester, page), 'before');
    expect(await _tab(tester, page, back: true), 'after');
    expect(seen, isNot(contains('outside')));
  });

  testWidgets('a scope around the frame alone keeps the focus on its controls', (tester) async {
    await tester.pumpWidget(
      frostTestApp(
        Column(
          children: [
            Expanded(
              child: FocusScope(
                child: FrostVideoFrame(
                  video: const SizedBox.expand(),
                  state: const FrostVideoState(playing: false, position: Duration.zero, duration: Duration(minutes: 1), buffered: Duration.zero),
                  onPlayPause: () {},
                  onSeek: (_) {},
                ),
              ),
            ),
            const Focus(child: SizedBox(height: 40)),
          ],
        ),
      ),
    );
    final page = _Page();
    await tester.tapAt(tester.getCenter(find.byType(FrostVideoFrame)));
    await _settle(tester);
    expect([for (var i = 0; i < 4; i++) await _tab(tester, page)], ['L.play', 'Seek', 'L.play', 'Seek']);
  });

  testWidgets('after a press on the picture Tab starts at the first control', (tester) async {
    final page = await _open(tester, top: true);
    await tester.tapAt(tester.getCenter(find.byType(FrostVideoFrame)));
    await tester.pump();
    expect(_focused(page), 'frame');
    expect(await _tab(tester, page), 'Back');
    await tester.tapAt(tester.getCenter(find.byType(FrostVideoFrame)));
    await tester.pump();
    expect(await _tab(tester, page, back: true), 'before');
  });

  testWidgets('a control that goes away leaves its focus to the frame', (tester) async {
    final page = await _open(tester);
    page.after.requestFocus();
    await tester.pump();
    expect(await _tab(tester, page, back: true), 'L.fullscreen');
    page.set(() => page.expandable = false);
    await _settle(tester);
    expect(_focused(page), 'frame');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(page.plays, 1);
  });

  testWidgets('hiding the controls gives the frame their focus and showing them again puts them back in order', (tester) async {
    final page = await _open(tester);
    page.before.requestFocus();
    await tester.pump();
    expect(await _tab(tester, page), 'L.play');
    page.set(() => page.mode = FrostVideoControls.hidden);
    await _settle(tester);
    expect(_focused(page), 'frame');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(page.plays, 1);
    expect(await _tab(tester, page), 'after');
    expect(await _tab(tester, page, back: true), 'frame');
    page.set(() => page.mode = FrostVideoControls.automatic);
    await _settle(tester);
    expect(await _tab(tester, page), 'L.play');
  });

  testWidgets('Tab brings back controls that left by themselves', (tester) async {
    final page = await _open(tester, playing: true);
    page.before.requestFocus();
    await tester.pump(_idle);
    await _settle(tester);
    expect(find.byType(FrostSlider), findsNothing);
    expect(await _tab(tester, page), 'frame');
    await _settle(tester);
    expect(find.byType(FrostSlider), findsOneWidget);
    expect(await _tab(tester, page), 'L.pause');
    await tester.pump(_idle);
    await _settle(tester);
    expect(find.byType(FrostSlider), findsOneWidget, reason: 'a focused control holds them');
  });

  for (final tapped in [false, true]) {
    for (final live in [false, true]) {
      for (final top in [false, true]) {
        testWidgets('Tab from the picture enters controls that are away, tapped=$tapped live=$live top=$top', (tester) async {
          final page = await _open(tester, playing: true, live: live, top: top, list: true);
          final picture = tester.getCenter(find.byType(FrostVideoFrame));
          final first = top ? 'Back' : 'L.pause';
          Future<void> leave() async {
            await tester.tapAt(picture);
            await tester.pump();
            // The press hid the controls that showed; another brings them back
            // for the idle rule to take away.
            if (!tapped) {
              await tester.tapAt(picture);
              await tester.pump(_idle);
            }
            await _settle(tester);
            expect(find.byType(FrostSlider), findsNothing);
            expect(find.byType(FrostMediaButton), findsNothing);
            expect(_focused(page), 'frame');
          }

          await leave();
          expect(await _tab(tester, page), first);
          expect(await _tab(tester, page, back: true), 'before');
          await _settle(tester);
          await tester.pump(_idle);
          await tester.tapAt(picture);
          await _settle(tester);
          await tester.pump(_idle);
          await _settle(tester);
          expect(_focused(page), 'frame');
          expect(find.byType(FrostMediaButton), findsNothing);
          expect(await _tab(tester, page, back: true), 'before');
        });
      }
    }
  }

  testWidgets('Tab enters the controls amid their leaving, and two at once take two steps', (tester) async {
    final page = await _open(tester, playing: true);
    final picture = tester.getCenter(find.byType(FrostVideoFrame));
    await tester.tapAt(picture);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_focused(page), 'frame');
    expect(await _tab(tester, page), 'L.pause');
    await tester.tapAt(picture);
    await tester.pump();
    await tester.tapAt(picture);
    await _settle(tester);
    expect(find.byType(FrostMediaButton), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await _settle(tester);
    expect(_focused(page), 'Seek');
  });

  testWidgets('with the controls held hidden Tab from the picture goes on', (tester) async {
    final page = await _open(tester, playing: true);
    page.set(() => page.mode = FrostVideoControls.hidden);
    await _settle(tester);
    await tester.tapAt(tester.getCenter(find.byType(FrostVideoFrame)));
    await _settle(tester);
    expect(_focused(page), 'frame');
    expect(await _tab(tester, page), 'after');
  });

  testWidgets('in a scope of its own the picture gives Tab to its controls', (tester) async {
    final page = await _open(tester, playing: true, scoped: true);
    await tester.tapAt(tester.getCenter(find.byType(FrostVideoFrame)));
    await _settle(tester);
    expect(find.byType(FrostMediaButton), findsNothing);
    expect(await _tab(tester, page), 'L.pause');
  });

  testWidgets('a press on the picture still hides the controls', (tester) async {
    await _open(tester, playing: true);
    await tester.tapAt(tester.getCenter(find.byType(FrostVideoFrame)));
    await _settle(tester);
    expect(find.byType(FrostSlider), findsNothing);
  });
}
