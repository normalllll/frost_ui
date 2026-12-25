import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/media.dart';
import 'package:frost_ui/src/media/_video_bar.dart';
import 'package:frost_ui/src/primitives/_click_feedback.dart';

import 'support.dart';

const _playing = FrostVideoState(playing: true, position: Duration(seconds: 65), duration: Duration(seconds: 3605));
const _live = FrostVideoState(playing: true, position: Duration.zero, duration: Duration.zero, live: true);
const _idle = Duration(seconds: 3);

typedef _Report = ({bool shown, double height});

/// A frame with a field of the owner's above it, both driven by the test.
class _Page extends StatefulWidget {
  const _Page({this.words = false, super.key});
  final bool words;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  FrostVideoControls mode = FrostVideoControls.automatic;
  FrostVideoState state = _playing;
  double scale = 1, width = 800, bottom = 0;
  int plays = 0, fullscreens = 0, commands = 0;
  final seeks = <Duration>[], reports = <_Report>[];
  final field = FocusNode();
  void set(VoidCallback change) => setState(change);

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(scale),
      padding: EdgeInsets.only(bottom: bottom),
    ),
    child: Center(
      child: SizedBox(
        width: width,
        height: 400,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FrostVideoFrame(
              video: const ColoredBox(color: Color(0xFFFFFFFF)),
              state: state,
              onPlayPause: () => plays++,
              onSeek: seeks.add,
              onFullscreenToggle: () => fullscreens++,
              topLeading: FrostMediaButton.icon(icon: const FrostIconData.glyph(IconData(0x41)), label: 'Leave', onPressed: () {}),
              controls: [FrostMediaButton(label: '1080P', onPressed: () => commands++)],
              controlsMode: mode,
              emphasizesWords: widget.words,
              // Builds in answer, as an owner placing its own strip does.
              onControlsChanged: (report) => setState(() => reports.add(report)),
            ),
            Positioned(
              left: 200,
              width: 200,
              top: 60,
              child: FrostTextField(focusNode: field, placeholder: 'Words'),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<_PageState> _open(WidgetTester tester, {bool words = false}) async {
  tester.view
    ..physicalSize = const Size(1200, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey<_PageState>();
  await tester.pumpWidget(frostTestApp(_Page(key: key, words: words)));
  addTearDown(() => tester.pumpWidget(const SizedBox()));
  await tester.pump();
  return key.currentState!;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

final _bar = find.byType(FrostVideoBar);
Finder _command(String label) => find.byWidgetPredicate((w) => w is FrostMediaButton && w.label == label);

void main() {
  testWidgets('held shown, the controls outlast the idle delay and a press on the picture', (tester) async {
    final page = await _open(tester);
    page.set(() => page.mode = FrostVideoControls.shown);
    await tester.pump();
    await tester.pump(_idle);
    await _settle(tester);
    expect(_bar, findsOneWidget);
    await tester.tapAt(tester.getTopLeft(find.byType(FrostVideoFrame)) + const Offset(40, 200));
    await tester.pump(_idle);
    await _settle(tester);
    expect(_bar, findsOneWidget);
    expect(page.plays, 0);
  });

  testWidgets('held hidden, nothing is hit, focused or read, the shortcuts work and input brings nothing back', (tester) async {
    final semantics = tester.ensureSemantics();
    final page = await _open(tester);
    final place = tester.getCenter(_command('1080P'));
    final button = Focus.of(tester.element(find.text('1080P')));
    button.requestFocus();
    await tester.pump();
    expect(button.hasFocus, isTrue);
    page.set(() => page.mode = FrostVideoControls.hidden);
    await tester.pump();
    await tester.tapAt(place);
    expect(page.commands, 0, reason: 'the controls take no press while they fade');
    await _settle(tester);
    expect(_bar, findsNothing);
    expect(find.bySemanticsLabel('1080P'), findsNothing);
    expect(find.bySemanticsLabel('Leave'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    expect((page.plays, page.fullscreens), (1, 1));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: place);
    await mouse.moveBy(const Offset(-30, -40));
    await tester.pump();
    await tester.tapAt(place);
    page.set(() => page.state = const FrostVideoState(playing: false, position: Duration(seconds: 65), duration: Duration(seconds: 3605)));
    await _settle(tester);
    expect(_bar, findsNothing);
    await mouse.removePointer();
    semantics.dispose();
  });

  testWidgets('a seek drag under way when the controls are hidden ends without a seek', (tester) async {
    final page = await _open(tester);
    final drag = await tester.startGesture(tester.getCenter(find.byType(FrostSlider)), kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(60, 0));
    await tester.pump();
    page.set(() => page.mode = FrostVideoControls.hidden);
    await tester.pump();
    await drag.moveBy(const Offset(60, 0));
    await drag.up();
    await drag.removePointer();
    await _settle(tester);
    expect(page.seeks, isEmpty);
    page.set(() => page.mode = FrostVideoControls.automatic);
    await _settle(tester);
    expect(_bar, findsOneWidget);
    await tester.pump(_idle);
    await _settle(tester);
    expect(_bar, findsNothing, reason: 'neither the drag nor its pointer holds the controls afterwards');
  });

  for (final held in [FrostVideoControls.shown, FrostVideoControls.hidden]) {
    testWidgets('released from ${held.name}, the controls follow the idle rule again and the field above keeps its focus', (tester) async {
      final page = await _open(tester);
      final frame = tester.state(find.byType(FrostVideoFrame));
      page.field.requestFocus();
      page.set(() => page.mode = held);
      await tester.pump(_idle);
      await _settle(tester);
      expect(_bar, held == FrostVideoControls.shown ? findsOneWidget : findsNothing);
      expect(page.field.hasFocus, isTrue);
      page.set(() => page.mode = FrostVideoControls.automatic);
      await _settle(tester);
      expect(_bar, findsOneWidget);
      expect(page.field.hasFocus, isTrue);
      await tester.pump(_idle);
      await _settle(tester);
      expect(_bar, findsNothing);
      expect(page.field.hasFocus, isTrue);
      expect((page.plays, page.seeks.length), (0, 0));
      expect(tester.state(find.byType(FrostVideoFrame)), same(frame));
    });
  }

  testWidgets('the height reported is the one laid out, once for each change', (tester) async {
    final page = await _open(tester);
    page.set(() => page.mode = FrostVideoControls.shown);
    await _settle(tester);
    double height() => tester.getSize(_bar).height;
    expect(page.reports, [(shown: true, height: height())]);

    Future<void> change(String what, VoidCallback change) async {
      final before = page.reports.length, old = height();
      page.set(change);
      await _settle(tester);
      expect(page.reports.skip(before), [if (height() != old) (shown: true, height: height())], reason: what);
      expect(page.reports.last.height, height(), reason: what);
    }

    await change('text scale 1.3', () => page.scale = 1.3);
    await change('text scale 3', () => page.scale = 3);
    expect(page.reports, hasLength(2), reason: 'text this large makes the controls taller');
    await change('a bottom safe area', () => page.bottom = 34);
    await change('live', () => page.state = _live);
    await change('text scale 1.0', () => page.scale = 1);

    final count = page.reports.length, last = page.reports.last.height;
    page.set(() => page.width = 780);
    await _settle(tester);
    expect(page.reports, hasLength(count), reason: 'the same height is not reported again');
    page.set(() => page.mode = FrostVideoControls.hidden);
    await _settle(tester);
    expect(page.reports.skip(count), [(shown: false, height: last)]);
    page.set(() => page.bottom = 0);
    await _settle(tester);
    page.set(() => page.mode = FrostVideoControls.shown);
    await _settle(tester);
    expect(page.reports.skip(count + 1), [(shown: true, height: last - 34)], reason: 'a change while they were away');
    expect(height(), last - 34);
  });

  testWidgets('the idle rule reports going and coming back', (tester) async {
    final page = await _open(tester);
    await tester.pump(_idle);
    await _settle(tester);
    expect(page.reports.map((r) => r.shown), [true, false]);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.tapAt(tester.getTopLeft(find.byType(FrostVideoFrame)) + const Offset(40, 200));
    await _settle(tester);
    expect(page.reports.map((r) => r.shown), [true, false, true]);
  });

  testWidgets('emphasized words are a step larger only on a wide frame and drop the outline, not the feedback', (tester) async {
    final page = await _open(tester, words: true);
    page.set(() => page.mode = FrostVideoControls.shown);
    await _settle(tester);
    double size() => tester.renderObject<RenderParagraph>(find.text('1080P')).text.style!.fontSize!;
    Iterable<BoxDecoration> outlines() => tester
        .widgetList<Container>(find.descendant(of: _command('1080P'), matching: find.byType(Container)))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>();
    final type = FrostTypography.of(tester.element(_bar));
    final large = type.style(FrostTextRole.subheadline).fontSize, small = type.style(FrostTextRole.caption).fontSize;
    expect(size(), large);
    expect(outlines(), isEmpty);

    Color wash() =>
        (tester.widget<FrostInteractionDecoration>(find.descendant(of: _command('1080P'), matching: find.byType(FrostInteractionDecoration))).decoration
                as ShapeDecoration)
            .color!;
    expect(wash().a, 0);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(_command('1080P')));
    await tester.pump();
    final hovered = wash().a;
    expect(hovered, greaterThan(0));
    await mouse.down(tester.getCenter(_command('1080P')));
    await tester.pump(const Duration(milliseconds: 150));
    expect(wash().a, greaterThan(hovered));
    await mouse.up();
    await mouse.removePointer();

    page.set(() => page.scale = 1.3);
    await _settle(tester);
    expect(size(), small, reason: 'the wide form follows the text scale');
    page.set(() {
      page.scale = 1;
      page.width = 700;
    });
    await _settle(tester);
    expect(size(), small);
    expect(outlines(), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without the option words keep their size and outline', (tester) async {
    await _open(tester);
    final type = FrostTypography.of(tester.element(_bar));
    expect(tester.renderObject<RenderParagraph>(find.text('1080P')).text.style!.fontSize, type.style(FrostTextRole.caption).fontSize);
    expect(
      tester
          .widgetList<Container>(find.descendant(of: _command('1080P'), matching: find.byType(Container)))
          .where((c) => (c.decoration as BoxDecoration?)?.border != null),
      hasLength(1),
    );
  });

  // The double tap of a media layer in the video holds the tap back. When it
  // goes within that time the tap is decided at once, amid a build.
  group('a tap still waiting for a second one', () {
    var doubles = 0, shown = true;
    setUp(() => doubles = 0);
    Widget player({bool present = true, bool layer = true, Key? key, VoidCallback? onDoubleTap}) => frostTestApp(
      Center(
        child: SizedBox(
          width: 800,
          height: 400,
          child: present
              ? FrostVideoFrame(
                  key: key,
                  video: layer
                      ? GestureDetector(behavior: HitTestBehavior.opaque, onDoubleTap: onDoubleTap, child: const SizedBox.expand())
                      : const SizedBox.expand(),
                  state: _playing,
                  onPlayPause: () {},
                  onSeek: (_) {},
                  onControlsChanged: (report) => shown = report.shown,
                )
              : null,
        ),
      ),
    );
    void twice() => doubles++;
    Future<void> press(WidgetTester tester) async {
      await tester.tapAt(tester.getCenter(find.byType(FrostVideoFrame)), kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('is dropped with a frame that is removed or replaced', (tester) async {
      for (final next in [player(present: false), player(key: const ValueKey('next'), onDoubleTap: twice)]) {
        await tester.pumpWidget(player(onDoubleTap: twice));
        await press(tester);
        await tester.pumpWidget(next);
        expect(tester.takeException(), isNull);
        await tester.pump(kDoubleTapTimeout);
        expect(tester.takeException(), isNull);
        if (find.byType(FrostVideoFrame).evaluate().isNotEmpty) expect(shown, isTrue);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('still toggles the controls when only the layer goes', (tester) async {
      for (final next in [player(layer: false), player()]) {
        await tester.pumpWidget(player(onDoubleTap: twice));
        await press(tester);
        expect(shown, isTrue);
        await tester.pumpWidget(next);
        expect(tester.takeException(), isNull);
        await tester.pump();
        expect(shown, isFalse);
        await tester.pump(kDoubleTapTimeout);
        expect(shown, isFalse);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('toggles once its time is over, and a second one is a double tap', (tester) async {
      await tester.pumpWidget(player(onDoubleTap: twice));
      await press(tester);
      expect(shown, isTrue);
      await tester.pump(kDoubleTapTimeout);
      expect(shown, isFalse);
      await press(tester);
      await press(tester);
      await tester.pump(kDoubleTapTimeout);
      expect(shown, isFalse);
      expect(doubles, 1);
      await tester.pumpWidget(const SizedBox());
    });
  });

  for (final actions in [false, true]) {
    for (final direction in TextDirection.values) {
      testWidgets('a lone Back leaves the rest of the top strip to the picture, a bar with actions does not, actions=$actions, $direction', (tester) async {
        var pictures = 0, backs = 0, edits = 0;
        bool? shown;
        await tester.pumpWidget(
          frostTestApp(
            Directionality(
              textDirection: direction,
              child: Center(
                child: SizedBox(
                  width: 800,
                  height: 400,
                  child: FrostVideoFrame(
                    video: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => pictures++, child: const SizedBox.expand()),
                    state: _playing,
                    onPlayPause: () {},
                    onSeek: (_) {},
                    onControlsChanged: (report) => shown = report.shown,
                    topLeading: FrostMediaButton.icon(icon: testIcons.back, label: 'Leave', onPressed: () => backs++),
                    actions: [if (actions) FrostToolbarItem.action(icon: testIcons.filter, label: 'Edit', onPressed: () => edits++)],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final frame = tester.getRect(find.byType(FrostVideoFrame)), back = tester.getRect(find.byType(FrostMediaButton).first);
        final ltr = direction == TextDirection.ltr;
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: frame.center);
        Future<void> press(Offset at) async {
          await mouse.moveTo(at);
          await mouse.down(at);
          await mouse.up();
          await tester.pump();
        }

        expect(ltr ? back.left : back.right, closeTo(ltr ? frame.left : frame.right, 10));
        for (final x in [ltr ? back.right + 12 : back.left - 12, frame.center.dx]) {
          for (final y in [frame.top + 2, back.center.dy, back.bottom - 1]) {
            pictures = 0;
            await press(Offset(x, y));
            expect(pictures, actions ? 0 : 1, reason: '$x, $y');
          }
        }
        pictures = 0;
        await press(back.center);
        expect(backs, 1);
        if (actions) {
          await press(tester.getCenter(find.bySemanticsLabel('Edit').first));
          expect(edits, 1);
        }
        // The corner beside Back is not the picture's.
        await press(ltr ? frame.topLeft + const Offset(1, 1) : frame.topRight + const Offset(-1, 1));
        expect(pictures, 0);

        await mouse.moveTo(back.center);
        await tester.pump();
        await tester.pump(_idle);
        await tester.pump(_idle);
        expect(shown, isTrue, reason: 'held by the pointer on Back');
        await mouse.moveTo(actions ? frame.center : Offset(frame.center.dx, back.center.dy));
        await tester.pump();
        await tester.pump(_idle);
        await tester.pump(_idle);
        expect(shown, isFalse);
        await mouse.removePointer();
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
