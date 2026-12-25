import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/media.dart';
import 'package:frost_ui/src/controls/_button_control.dart';
import 'package:frost_ui/src/overlays/_menu_panel.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _icon = FrostIconData.glyph(IconData(0xe001));

void main() {
  late List<String> heard;
  late ScrollController scroll;
  setUp(() {
    heard = [];
    scroll = ScrollController();
  });
  tearDown(() => scroll.dispose());

  /// [child] in a scrolled card of a page that binds keys, itself in a nested
  /// navigator below more bindings.
  Future<void> open(WidgetTester tester, Widget child, {bool nested = false}) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1000, 800);
    addTearDown(tester.view.reset);
    void Function() hear(String name) =>
        () => heard.add(name);
    Widget page = SingleChildScrollView(
      controller: scroll,
      child: Actions(
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => heard.add('card'))},
        child: SizedBox(
          height: 3000,
          child: Align(alignment: const Alignment(0, -.8), child: child),
        ),
      ),
    );
    if (nested) {
      final inner = page;
      page = Navigator(onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => inner));
    }
    await tester.pumpWidget(
      frostTestApp(
        Material(
          child: FrostShortcuts(
            bindings: {
              const FrostShortcut(LogicalKeyboardKey.comma, primary: true): hear('settings'),
              const FrostShortcut(LogicalKeyboardKey.keyF): hear('F'),
              const FrostShortcut(LogicalKeyboardKey.space): hear('space'),
              const FrostShortcut(LogicalKeyboardKey.arrowLeft): hear('left'),
              const FrostShortcut(LogicalKeyboardKey.keyA, primary: true): hear('all'),
              const FrostShortcut(LogicalKeyboardKey.escape): hear('escape'),
            },
            child: page,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key, {bool control = false}) async {
    if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(key);
    if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  /// Keys that neither a menu nor a plain panel uses.
  Future<void> strayKeys(WidgetTester tester) async {
    await press(tester, LogicalKeyboardKey.keyF);
    await press(tester, LogicalKeyboardKey.comma, control: true);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.pageDown);
    await press(tester, LogicalKeyboardKey.arrowDown, control: true);
  }

  Future<void> expectPageAnswers(WidgetTester tester) async {
    heard.clear();
    await press(tester, LogicalKeyboardKey.keyF);
    await press(tester, LogicalKeyboardKey.comma, control: true);
    expect(heard, ['F', 'settings']);
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(scroll.offset, greaterThan(0));
  }

  FrostMenuAnchor menu({List<FrostMenuEntry>? entries, String label = 'Open'}) => FrostMenuAnchor(
    entries: entries ?? [FrostMenuAction('Choice', onSelected: () => heard.add('choice'))],
    builder: (context, focus, toggle) => FrostButtonControl(label: label, focusNode: focus, onPressed: toggle),
  );
  FrostPopover popover(Widget content) => FrostPopover(
    builder: (context, focus, toggle) => FrostButtonControl(label: 'Open', focusNode: focus, onPressed: toggle),
    contentBuilder: (context, close) => content,
  );

  for (final nested in [false, true]) {
    testWidgets('a popover keeps the keys it does not use from the page, nested=$nested', (tester) async {
      await open(tester, popover(const FrostText('Panel')), nested: nested);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await strayKeys(tester);
      await press(tester, LogicalKeyboardKey.space);
      await press(tester, LogicalKeyboardKey.enter);
      expect(heard, isEmpty);
      expect(scroll.offset, 0);
      expect(find.text('Panel'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      // Also while the panel is still leaving.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      expect(heard, ['F']);
      await tester.pumpAndSettle();
      expect(find.text('Panel'), findsNothing);
      await expectPageAnswers(tester);
    });

    testWidgets('so does a menu, from its trigger and from its entries, nested=$nested', (tester) async {
      await open(tester, menu(), nested: nested);
      for (final inside in [false, true]) {
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        if (inside) await press(tester, LogicalKeyboardKey.arrowDown);
        await strayKeys(tester);
        expect(find.byType(FrostMenuPanel), findsOneWidget);
        expect(heard, isEmpty);
        expect(scroll.offset, 0);
        await press(tester, LogicalKeyboardKey.escape);
        expect(find.byType(FrostMenuPanel), findsNothing);
      }
      await expectPageAnswers(tester);
    });
  }

  testWidgets('triggers that take no focus node behave alike', (tester) async {
    for (final panel in [
      FrostPopover(
        builder: (context, focus, toggle) => FrostButton(label: 'Open', onPressed: toggle),
        contentBuilder: (context, close) => const FrostText('Panel'),
      ),
      FrostMenuAnchor(
        entries: [FrostMenuAction('Choice', onSelected: () {})],
        builder: (context, focus, toggle) => FrostButton(label: 'Open', onPressed: toggle),
      ),
    ]) {
      heard.clear();
      await open(tester, panel);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await strayKeys(tester);
      expect(heard, isEmpty, reason: '$panel');
      await press(tester, LogicalKeyboardKey.escape);
      await press(tester, LogicalKeyboardKey.keyF);
      await press(tester, LogicalKeyboardKey.space);
      await press(tester, LogicalKeyboardKey.comma, control: true);
      await press(tester, LogicalKeyboardKey.enter);
      expect(heard, ['F', 'space', 'settings'], reason: '$panel');
      expect(find.byType(FrostMenuPanel), findsNothing);
      // Tab goes on from the trigger.
      await press(tester, LogicalKeyboardKey.tab);
      expect(FocusManager.instance.primaryFocus!.rect.overlaps(tester.getRect(find.text('Open'))), isTrue);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a trigger that takes no focus node gives the focus back to what had it', (tester) async {
    final field = FocusNode();
    addTearDown(field.dispose);
    await open(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FrostTextField(focusNode: field),
          FrostPopover(
            builder: (context, focus, toggle) => FrostButton(label: 'Open', onPressed: toggle),
            contentBuilder: (context, close) => const FrostText('Panel'),
          ),
        ],
      ),
    );
    field.requestFocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'), kind: PointerDeviceKind.touch);
    await tester.pumpAndSettle();
    expect(field.hasFocus, isFalse);
    await press(tester, LogicalKeyboardKey.escape);
    expect(field.hasPrimaryFocus, isTrue);
  });

  testWidgets('a submenu keeps them too, and Escape closes one layer', (tester) async {
    await open(
      tester,
      menu(
        entries: [
          FrostMenuSubmenu('More', entries: [FrostMenuAction('Deep', onSelected: () {})]),
        ],
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Deep'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.keyF);
    await press(tester, LogicalKeyboardKey.comma, control: true);
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(find.text('Deep'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Deep'), findsNothing);
    expect(find.text('More'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text('More'), findsNothing);
    expect(heard, isEmpty);
    await expectPageAnswers(tester);
  });

  testWidgets('a menu in a popover keeps keys from the panel as well', (tester) async {
    await open(
      tester,
      popover(
        FrostShortcuts(
          bindings: {const FrostShortcut(LogicalKeyboardKey.keyF): () => heard.add('panel F')},
          child: menu(label: 'Inner'),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inner'));
    await tester.pumpAndSettle();
    await strayKeys(tester);
    expect(heard, isEmpty);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Choice'), findsNothing);
    expect(find.text('Inner'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.keyF);
    await press(tester, LogicalKeyboardKey.comma, control: true);
    expect(heard, ['panel F']);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Inner'), findsNothing);
    expect(heard, ['panel F']);
    await expectPageAnswers(tester);
  });

  testWidgets('a context menu keeps them and gives the focus back', (tester) async {
    await open(
      tester,
      FrostContextMenuRegion(
        entries: [FrostMenuAction('Choice', onSelected: () {})],
        child: FrostButton(label: 'Target', onPressed: () {}),
      ),
    );
    await press(tester, LogicalKeyboardKey.tab);
    final focus = FocusManager.instance.primaryFocus;
    await tester.tap(find.text('Target'), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    await strayKeys(tester);
    expect(heard, isEmpty);
    expect(scroll.offset, 0);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Choice'), findsNothing);
    expect(FocusManager.instance.primaryFocus, focus);
    await expectPageAnswers(tester);
  });

  testWidgets('shortcuts, a field, buttons, Tab and scrolling inside a popover work', (tester) async {
    final text = TextEditingController(text: 'one two');
    addTearDown(text.dispose);
    final field = FocusNode(), button = FocusNode();
    addTearDown(field.dispose);
    addTearDown(button.dispose);
    await open(
      tester,
      popover(
        FrostShortcuts(
          bindings: {const FrostShortcut(LogicalKeyboardKey.enter, primary: true): () => heard.add('send')},
          child: Column(
            children: [
              FrostTextField(controller: text, focusNode: field, autofocus: true),
              FrostButtonControl(label: 'Press', focusNode: button, onPressed: () => heard.add('pressed')),
              const SizedBox(height: 1500),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(field.hasPrimaryFocus, isTrue);
    text.selection = const TextSelection.collapsed(offset: 7);
    // A letter or a space the framework does not take goes on to the text input.
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.keyF), isFalse);
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.space), isFalse);
    await press(tester, LogicalKeyboardKey.arrowLeft, control: true);
    expect(text.selection, const TextSelection.collapsed(offset: 4));
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(text.selection, const TextSelection.collapsed(offset: 3));
    await press(tester, LogicalKeyboardKey.backspace);
    expect(text.text, 'on two');
    await press(tester, LogicalKeyboardKey.keyA, control: true);
    expect(text.selection, const TextSelection(baseOffset: 0, extentOffset: 6));
    await press(tester, LogicalKeyboardKey.enter, control: true);
    expect(heard, ['send']);
    for (var i = 0; i < 4 && !button.hasPrimaryFocus; i++) {
      await press(tester, LogicalKeyboardKey.tab);
    }
    expect(button.hasPrimaryFocus, isTrue);
    await press(tester, LogicalKeyboardKey.space);
    await press(tester, LogicalKeyboardKey.enter);
    expect(heard, ['send', 'pressed', 'pressed']);
    await press(tester, LogicalKeyboardKey.pageDown);
    expect(scroll.offset, 0);
    expect(Scrollable.of(button.context!).position.pixels, greaterThan(0));
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Press'), findsNothing);
    expect(heard, ['send', 'pressed', 'pressed']);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a popover in the bar of a video keeps its keys from the player', (tester) async {
    Widget player() => SizedBox(
      width: 800,
      height: 400,
      child: FrostVideoFrame(
        video: const SizedBox.expand(),
        state: const FrostVideoState(playing: true, position: Duration(seconds: 65), duration: Duration(seconds: 3605)),
        onPlayPause: () => heard.add('play'),
        onSeek: (_) => heard.add('seek'),
        onFullscreenToggle: () => heard.add('fullscreen'),
        controls: [
          FrostPopover(
            builder: (context, focus, toggle) => FrostMediaButton.icon(icon: _icon, label: 'Quality', onPressed: toggle),
            contentBuilder: (context, close) => const FrostText('Panel'),
          ),
        ],
      ),
    );
    await open(tester, player());
    Future<void> keys() async {
      for (final key in [LogicalKeyboardKey.space, LogicalKeyboardKey.keyF, LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight]) {
        await press(tester, key);
      }
    }

    await tester.tap(find.bySemanticsLabel('Quality').first);
    await tester.pumpAndSettle();
    expect(find.text('Panel'), findsOneWidget);
    await keys();
    expect(heard, isEmpty);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Panel'), findsNothing);
    await press(tester, LogicalKeyboardKey.keyF);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.space);
    expect(heard, ['fullscreen', 'seek', 'play']);
    await tester.pumpWidget(const SizedBox());
  });
}
