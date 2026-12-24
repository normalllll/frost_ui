import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/overlays/_menu_panel.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// Rebuilds from both ends of a menu, as a list that holds its place does.
class _Holder extends StatefulWidget {
  const _Holder({required this.log, this.enabled = true, this.entries, this.shown = true});
  final List<String> log;
  final bool enabled;
  final List<FrostMenuEntry>? entries;
  final bool shown;
  @override
  State<_Holder> createState() => _HolderState();
}

class _HolderState extends State<_Holder> {
  var _open = 0;

  Widget _row(String name) => FrostContextMenuRegion(
    key: ValueKey(name),
    enabled: widget.enabled,
    entries: widget.entries ?? [FrostMenuAction('Act $name', onSelected: () => widget.log.add('selected $name'))],
    onMenuOpened: (closed) {
      widget.log.add('opened $name');
      setState(() => _open++);
      closed.whenComplete(() {
        widget.log.add('closed $name');
        if (mounted) setState(() => _open--);
      });
    },
    child: SizedBox(width: 200, height: 60, child: Text(name)),
  );

  @override
  Widget build(BuildContext context) => Listener(
    onPointerUp: (_) => widget.log.add('up'),
    onPointerCancel: (_) => widget.log.add('cancel'),
    child: Column(mainAxisSize: MainAxisSize.min, children: [Text('open $_open'), if (widget.shown) _row('A'), _row('B')]),
  );
}

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(frostTestApp(Align(alignment: Alignment.topLeft, child: child)));

Future<void> _open(WidgetTester tester, String name, {required bool touch}) async {
  if (touch) {
    await tester.longPress(find.text(name));
  } else {
    await tester.tap(find.text(name), kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
  }
  await tester.pumpAndSettle();
  expect(find.text('Act $name'), findsOneWidget);
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  for (final touch in [false, true]) {
    group(touch ? 'touch sheet' : 'anchored menu', () {
      late List<String> log;
      Iterable<String> session() => log.where((e) => e != 'up' && e != 'cancel');

      Future<void> start(WidgetTester tester) async {
        log = [];
        if (touch) _phone(tester);
        await _pump(tester, _Holder(log: log));
        await _open(tester, 'A', touch: touch);
        expect(find.byType(FrostMenuPanel), touch ? findsNothing : findsOneWidget);
        expect(session(), ['opened A']);
        expect(find.text('open 1'), findsOneWidget);
      }

      testWidgets('reports the menu before the pointer up that follows or opens it', (tester) async {
        await start(tester);
        expect(log.first, 'opened A');
      });

      testWidgets('ends once when an action is chosen', (tester) async {
        await start(tester);
        await tester.tap(find.text('Act A'));
        await tester.pumpAndSettle();
        expect(session(), unorderedEquals(['opened A', 'selected A', 'closed A']));
        expect(find.text('open 0'), findsOneWidget);
      });

      testWidgets('ends once when dismissed by a press outside, and opens again', (tester) async {
        await start(tester);
        await tester.tapAt(const Offset(380, 20));
        await tester.pumpAndSettle();
        expect(session(), ['opened A', 'closed A']);
        await _open(tester, 'A', touch: touch);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(session(), ['opened A', 'closed A', 'opened A', 'closed A']);
        expect(find.text('open 0'), findsOneWidget);
      });

      testWidgets('ends after the frame that disables the region or empties its entries', (tester) async {
        for (final (enabled, entries) in [(false, null), (true, const <FrostMenuEntry>[])]) {
          await start(tester);
          await _pump(tester, _Holder(log: log, enabled: enabled, entries: entries));
          await tester.pumpAndSettle();
          expect(session(), ['opened A', 'closed A']);
          expect(find.text('Act A'), findsNothing);
          expect(find.text('open 0'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      });

      testWidgets('ends after the frame that removes the region', (tester) async {
        await start(tester);
        await _pump(tester, _Holder(log: log, shown: false));
        await tester.pumpAndSettle();
        expect(session(), ['opened A', 'closed A']);
        expect(find.text('Act A'), findsNothing);
        expect(find.text('open 0'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('ends when the listener is removed with the region', (tester) async {
        await start(tester);
        await _pump(tester, const SizedBox());
        await tester.pumpAndSettle();
        expect(session(), ['opened A', 'closed A']);
        expect(find.text('Act A'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('ends when the whole app is removed', (tester) async {
        await start(tester);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(session(), ['opened A', 'closed A']);
        expect(tester.takeException(), isNull);
      });

      for (final wholeApp in [false, true]) {
        testWidgets('ends when ${wholeApp ? 'the app' : 'the region'} is removed before the menu has been built', (tester) async {
          await start(tester);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          log.clear();
          final center = tester.getCenter(find.text('A'));
          final press = touch
              ? await tester.startGesture(center)
              : await tester.startGesture(center, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
          // Let the long press fire without drawing a frame.
          if (touch) await tester.binding.delayed(kLongPressTimeout + kPressTimeout);
          if (!touch) await press.up();
          expect(log.first, 'opened A');
          expect(find.text('Act A'), findsNothing);
          await (wholeApp ? tester.pumpWidget(const SizedBox()) : _pump(tester, _Holder(log: log, shown: false)));
          await tester.pumpAndSettle();
          if (touch) await press.up();
          expect(session(), ['opened A', 'closed A']);
          expect(find.text('Act A'), findsNothing);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('ends when the region is removed beneath a page opened over the menu', (tester) async {
        await start(tester);
        final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
        navigator.push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => const Text('Over')));
        await tester.pumpAndSettle();
        await _pump(tester, _Holder(log: log, shown: false));
        await tester.pumpAndSettle();
        expect(session(), ['opened A', 'closed A']);
        expect(find.text('Over'), findsOneWidget);
        navigator.pop();
        await tester.pumpAndSettle();
        expect(find.text('Act A'), findsNothing);
        expect(find.text('open 0'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('system Back returns focus and ends the menu', (tester) async {
        log = [];
        if (touch) _phone(tester);
        final focus = FocusNode();
        addTearDown(focus.dispose);
        await _pump(
          tester,
          Column(
            children: [
              Focus(focusNode: focus, child: const SizedBox(width: 100, height: 40)),
              _Holder(log: log),
            ],
          ),
        );
        focus.requestFocus();
        await tester.pump();
        await _open(tester, 'A', touch: touch);
        expect(focus.hasPrimaryFocus, isFalse);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(session(), ['opened A', 'closed A']);
        expect(focus.hasPrimaryFocus, isTrue);
      });

      testWidgets('an error thrown by the callback is reported and leaves the menu usable', (tester) async {
        if (touch) _phone(tester);
        await _pump(
          tester,
          FrostContextMenuRegion(
            entries: [FrostMenuAction('Act A', onSelected: () {})],
            onMenuOpened: (_) => throw StateError('caller'),
            child: const SizedBox(width: 200, height: 60, child: Text('A')),
          ),
        );
        for (var i = 0; i < 2; i++) {
          await _open(tester, 'A', touch: touch);
          expect(tester.takeException(), isStateError);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.text('Act A'), findsNothing);
        }
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('a touch sheet that cannot be pushed reports its error once and no menu', (tester) async {
    _phone(tester);
    final log = <String>[];
    final errors = <Object>[];
    // Above the app's navigator there is nothing to push the sheet on.
    await tester.pumpWidget(
      FrostScope(
        config: testConfig,
        child: MaterialApp(
          theme: FrostTheme.build(config: testConfig, brightness: Brightness.light, platform: TargetPlatform.android, locale: const Locale('en')),
          builder: (_, _) => Align(
            alignment: Alignment.topLeft,
            child: _Holder(log: log),
          ),
        ),
      ),
    );
    for (var attempt = 1; attempt <= 2; attempt++) {
      await runZonedGuarded(() => tester.longPress(find.text('A')), (error, _) => errors.add(error));
      await tester.pumpAndSettle();
      expect(errors, hasLength(attempt));
      expect(errors.last, isFlutterError);
      expect('${errors.last}', contains('does not include a Navigator'));
      expect(log, List.filled(attempt, 'up'));
      expect(find.text('open 0'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a press that opens no menu is not reported', (tester) async {
    final log = <String>[];
    await _pump(tester, _Holder(log: log));
    final center = tester.getCenter(find.text('A'));

    await tester.tap(find.text('A'));
    final cancelled = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 100));
    await cancelled.cancel();
    final moved = await tester.startGesture(center);
    await moved.moveBy(const Offset(0, 40));
    await tester.pump(const Duration(seconds: 1));
    await moved.up();
    await tester.tap(find.text('A'), kind: PointerDeviceKind.mouse);
    final slid = await tester.startGesture(center, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await slid.moveBy(const Offset(0, 40));
    await slid.up();
    await tester.pumpAndSettle();
    expect(log, ['up', 'cancel', 'up', 'up', 'up']);

    log.clear();
    await _pump(tester, _Holder(log: log, enabled: false));
    await tester.longPress(find.text('A'));
    await tester.tap(find.text('A'), kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(log, ['up', 'up']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a menu opened over another ends each session on its own', (tester) async {
    final log = <String>[];
    await _pump(tester, _Holder(log: log));
    await _open(tester, 'A', touch: false);
    // B lies beneath A's panel, so press its far edge.
    final row = tester.getRect(find.byKey(const ValueKey('B')));
    await tester.tapAt(row.bottomLeft + const Offset(4, -4), kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(log.where((e) => e != 'up'), ['opened A', 'opened B', 'closed A']);
    expect(find.text('open 1'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(log.last, 'closed B');
    expect(find.text('open 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the keyboard reports a menu once, and only the innermost region reports', (tester) async {
    final log = <String>[];
    final focus = FocusNode();
    addTearDown(focus.dispose);
    FrostContextMenuRegion region(String name, Widget child) => FrostContextMenuRegion(
      entries: [FrostMenuAction('Act $name', onSelected: () {})],
      onMenuOpened: (closed) {
        log.add('opened $name');
        closed.whenComplete(() => log.add('closed $name'));
      },
      child: child,
    );
    await _pump(
      tester,
      region(
        'outer',
        region(
          'inner',
          Focus(
            focusNode: focus,
            child: const SizedBox(width: 200, height: 60, child: Text('Row')),
          ),
        ),
      ),
    );
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(log, ['opened inner']);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(log, ['opened inner', 'closed inner']);
    expect(focus.hasPrimaryFocus, isTrue);
    await tester.tap(find.text('Row'), kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(log.last, 'opened inner');
    expect(log, hasLength(3));
  });

  for (final touch in [false, true]) {
    testWidgets('a list following its newest message holds still for the press and its ${touch ? 'sheet' : 'menu'}, then follows again', (tester) async {
      if (touch) _phone(tester);
      final feed = GlobalKey<_FeedState>();
      await _pump(tester, _Feed(key: feed));
      void arrive() => feed.currentState!.add();
      final row = find.text('message 17');
      final top = tester.getTopLeft(row).dy;

      final press = await tester.startGesture(
        tester.getCenter(row),
        kind: touch ? PointerDeviceKind.touch : PointerDeviceKind.mouse,
        buttons: touch ? kPrimaryButton : kSecondaryMouseButton,
      );
      arrive();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getTopLeft(row).dy, top);
      if (touch) await tester.pump(kLongPressTimeout);
      await press.up();
      for (var i = 0; i < 10; i++) {
        arrive();
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.getTopLeft(row).dy, top);
      }
      expect(find.text('Copy'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Copy'), findsNothing);
      expect(find.text('message 30'), findsOneWidget);

      // A press that opens nothing lets go by itself.
      final short = await tester.startGesture(tester.getCenter(find.text('message 28')));
      arrive();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('message 31'), findsNothing);
      await short.up();
      await tester.pumpAndSettle();
      expect(find.text('message 31'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

/// A list at its newest message that keeps still while a row is pressed or its
/// menu is open: the press is the caller's, the menu is the region's.
class _Feed extends StatefulWidget {
  const _Feed({super.key});
  @override
  State<_Feed> createState() => _FeedState();
}

class _FeedState extends State<_Feed> {
  final _all = [for (var i = 0; i < 20; i++) i];
  List<int>? _held;
  var _pressed = false;
  var _menus = 0;

  void add() => setState(() => _all.add(_all.length));

  void _hold() => setState(() => _held ??= List.of(_all));

  void _release() {
    if (mounted && !_pressed && _menus == 0) setState(() => _held = null);
  }

  void _pointerEnd(PointerEvent _) {
    _pressed = false;
    _release();
  }

  @override
  Widget build(BuildContext context) {
    final items = _held ?? _all;
    return Listener(
      onPointerDown: (_) {
        _pressed = true;
        _hold();
      },
      onPointerUp: _pointerEnd,
      onPointerCancel: _pointerEnd,
      child: SizedBox(
        width: 300,
        height: 400,
        child: ListView(
          reverse: true,
          children: [
            for (final item in items.reversed)
              FrostContextMenuRegion(
                key: ValueKey(item),
                entries: [FrostMenuAction('Copy', onSelected: () {})],
                onMenuOpened: (closed) {
                  _menus++;
                  _hold();
                  closed.whenComplete(() {
                    _menus--;
                    _release();
                  });
                },
                child: SizedBox(height: 40, child: Text('message $item')),
              ),
          ],
        ),
      ),
    );
  }
}
