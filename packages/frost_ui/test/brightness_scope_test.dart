import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/primitives/_on_media_chrome_scope.dart' show FrostChromeOverMedia;
import 'package:frost_ui/src/surface/_backdrop_veil.dart' show FrostBackdropVeilScope;
import 'package:frost_ui/src/surface/_window_background.dart' show FrostWindowBackgroundScope, frostHasTranslucentWindowBase;
import 'package:material_ui/material_ui.dart';

import 'app_router_test.dart' show TestRouter;
import 'support.dart';

const _boundary = ValueKey('content');
final _presets = FrostPalettes.pink.accentPresets;

/// A page whose app settings and part change under test without a new route.
class _Host {
  _Host(this.brightness, Widget Function(_Host host) page) {
    _router = TestRouter(
      ListenableBuilder(
        listenable: _page,
        builder: (context, _) => Material(type: MaterialType.transparency, child: page(this)),
      ),
    );
    addTearDown(_router.dispose);
  }

  late final TestRouter _router;
  late final _config = RouterConfig<Object>(routerDelegate: _router);
  final _page = ValueNotifier(0);
  Brightness brightness;
  Brightness? part;
  var tone = FrostTone.neutral;
  late var accent = _presets[0];
  var density = FrostDensity.comfortable;
  var locale = const Locale('en');
  var reducedMotion = false;
  var config = testConfig;

  /// The page alone builds again.
  void rebuildPage() => _page.value++;

  Widget app({Size size = const Size(390, 844)}) => MediaQuery(
    data: MediaQueryData(size: size, disableAnimations: reducedMotion),
    child: FrostApp.router(
      config: config,
      title: 'Test',
      routerConfig: _config,
      density: density,
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('ja')],
      appearance: FrostAppearance(
        mode: brightness == Brightness.dark ? FrostThemeMode.dark : FrostThemeMode.light,
        lightAccent: accent,
        darkAccent: accent,
        lightTone: tone,
        darkTone: tone,
      ),
    ),
  );
}

void _phone(WidgetTester tester) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
}

Brightness _opposite(Brightness value) => value == Brightness.dark ? Brightness.light : Brightness.dark;

typedef _Look = ({FrostThemeTokens tokens, Color? ground, bool glass, bool translucent, Object? veil, ThemeData theme});

/// Records what a component at this place would draw with.
class _Probe extends StatelessWidget {
  const _Probe(this.onBuild);
  final void Function(_Look look) onBuild;

  @override
  Widget build(BuildContext context) {
    final surface = FrostSurfaceScope.maybeOf(context);
    onBuild((
      tokens: FrostThemeTokens.of(context),
      ground: surface?.background,
      glass: surface?.isGlass ?? false,
      translucent: frostHasTranslucentWindowBase(context),
      veil: context.dependOnInheritedWidgetOfExactType<FrostBackdropVeilScope>()?.veil,
      theme: Theme.of(context),
    ));
    return const SizedBox(width: 20, height: 20);
  }
}

/// The components of the reader's end page.
class _Content extends StatelessWidget {
  const _Content();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const FrostText('Headline', role: FrostTextRole.headline),
      const FrostText('Secondary', tone: FrostTextTone.secondary),
      FrostButton.outlined(label: 'Outlined', onPressed: () {}),
      const FrostButton.outlined(label: 'Disabled', onPressed: null),
      FrostButton.plain(label: 'Plain', onPressed: () {}),
      FrostButton.icon(icon: testIcons.share, label: 'Share', onPressed: () {}),
      FrostListRow(title: 'Series', accessory: FrostRowAccessory.chevron, onPressed: () {}),
      const FrostSurface(
        role: FrostSurfaceRole.module,
        child: Padding(
          padding: EdgeInsets.all(FrostGap.group),
          child: FrostText('Card', tone: FrostTextTone.tertiary),
        ),
      ),
    ],
  );
}

Future<Uint8List> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_boundary));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!.buffer.asUint8List();
  }))!;
}

/// The content at rest and in each interaction state.
Future<Map<String, Uint8List>> _states(WidgetTester tester) async {
  final result = {'rest': await _pixels(tester)};
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  for (final label in ['Outlined', 'Plain', 'Series']) {
    await mouse.moveTo(tester.getCenter(find.text(label)));
    await tester.pumpAndSettle();
    result['$label hovered'] = await _pixels(tester);
    await mouse.down(tester.getCenter(find.text(label)));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    result['$label pressed'] = await _pixels(tester);
    await mouse.cancel();
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
  }
  await mouse.removePointer();
  for (var stop = 0; stop < 4; stop++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    result['focus $stop'] = await _pixels(tester);
  }
  return result;
}

void main() {
  for (final app in Brightness.values) {
    final part = _opposite(app);

    testWidgets('a ${part.name} part of a ${app.name} app paints as in a ${part.name} app in every state', (tester) async {
      _phone(tester);
      Widget ground(Widget child) => Align(
        alignment: Alignment.topCenter,
        child: RepaintBoundary(
          key: _boundary,
          child: ColoredBox(color: part == Brightness.dark ? const Color(0xFF000000) : const Color(0xFFF5ECD8), child: child),
        ),
      );
      final inside = _Host(app, (_) => ground(FrostBrightnessScope(brightness: part, child: const _Content())));
      await tester.pumpWidget(inside.app());
      await tester.pumpAndSettle();
      final actual = await _states(tester);

      await tester.pumpWidget(const SizedBox());
      final native = _Host(
        part,
        (_) => ground(
          Builder(
            builder: (context) {
              final tokens = FrostThemeTokens.of(context);
              return FrostSurfaceScope(isGlass: false, background: tokens.isDark ? tokens.canvas : tokens.surface, child: const _Content());
            },
          ),
        ),
      );
      await tester.pumpWidget(native.app());
      await tester.pumpAndSettle();
      final expected = await _states(tester);

      for (final state in expected.keys) {
        expect(listEquals(actual[state], expected[state]), isTrue, reason: state);
      }
      expect(listEquals(actual['rest'], actual['Outlined hovered']), isFalse);
      expect(listEquals(actual['Outlined hovered'], actual['Outlined pressed']), isFalse);
      expect(listEquals(actual['rest'], actual['focus 0']), isFalse);
    });

    testWidgets('a ${part.name} part follows the settings of a ${app.name} app; an unrelated rebuild leaves it alone', (tester) async {
      _phone(tester);
      var builds = 0;
      late _Look look;
      final probe = _Probe((value) {
        builds++;
        look = value;
      });
      final host = _Host(app, (_) => FrostBrightnessScope(brightness: part, child: probe));
      await tester.pumpWidget(host.app());
      await tester.pumpAndSettle();
      FrostThemeTokens expected() => FrostPalettes.pink.palette(part, host.tone, host.accent);
      expect(look.tokens, expected());
      expect(look.theme.brightness, part);

      final settled = builds;
      host.rebuildPage();
      await tester.pumpAndSettle();
      await tester.pumpWidget(host.app());
      await tester.pumpAndSettle();
      expect(builds, settled);

      host.accent = _presets[1];
      await tester.pumpWidget(host.app());
      await tester.pumpAndSettle();
      expect(look.tokens, expected());

      host.tone = FrostTone.warm;
      await tester.pumpWidget(host.app());
      await tester.pumpAndSettle();
      expect(look.tokens, expected());

      host.density = FrostDensity.compact;
      await tester.pumpWidget(host.app());
      await tester.pumpAndSettle();
      expect(look.theme.extension<FrostDensity>()!.name, FrostDensity.compact.name);

      final english = look.theme.textTheme.bodyMedium!.fontFamilyFallback;
      final before = look.theme;
      host.locale = const Locale('ja');
      await tester.pumpWidget(host.app());
      await tester.pumpAndSettle();
      expect(identical(look.theme, before), isFalse);
      expect(look.theme.textTheme.bodyMedium!.fontFamilyFallback, testFonts.resolve(platform: TargetPlatform.android, locale: const Locale('ja')).fallbacks);
      expect(english, testFonts.resolve(platform: TargetPlatform.android, locale: const Locale('en')).fallbacks);

      host.brightness = part;
      await tester.pumpWidget(host.app());
      await tester.pumpAndSettle();
      expect(look.tokens, expected());
    });

    testWidgets('overlays opened from a ${part.name} part keep the ${app.name} app', (tester) async {
      _phone(tester);
      final looks = <String, _Look>{};
      Widget probe(String name) => _Probe((look) => looks[name] = look);
      late BuildContext inside;
      final search = TextEditingController(), note = TextEditingController(text: 'word'), searchFocus = FocusNode();
      addTearDown(search.dispose);
      addTearDown(note.dispose);
      addTearDown(searchFocus.dispose);
      final host = _Host(
        app,
        (_) => Column(
          children: [
            probe('page'),
            // The same popover beside the part, for what its content reads.
            FrostPopover(
              contentBuilder: (context, close) => probe('page popover'),
              builder: (context, focus, toggle) => FrostButton.plain(label: 'Page popover', onPressed: toggle),
            ),
            FrostBrightnessScope(
              brightness: part,
              child: Builder(
                builder: (context) {
                  inside = context;
                  return Column(
                    children: [
                      probe('part'),
                      FrostMenuAnchor(
                        entries: [FrostMenuAction('Menu item', onSelected: () {})],
                        builder: (context, focus, toggle) => FrostButton.plain(label: 'Menu', onPressed: toggle),
                      ),
                      FrostPopover(
                        contentBuilder: (context, close) => probe('popover'),
                        builder: (context, focus, toggle) => FrostButton.plain(label: 'Popover', onPressed: toggle),
                      ),
                      const FrostTooltip(
                        message: 'Tip',
                        child: SizedBox(width: 40, height: 40, child: FrostText('Hold')),
                      ),
                      FrostSearchInput.suggesting(
                        controller: search,
                        focusNode: searchFocus,
                        placeholder: 'Find',
                        onSubmitted: (_) {},
                        placement: FrostSuggestionPlacement.overlay,
                        content: probe('suggestions'),
                      ),
                      FrostTextField(label: 'Note', controller: note),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      );
      // Wide enough for anchored panels instead of sheets.
      const size = Size(1200, 900);
      tester.view.physicalSize = size;
      await tester.pumpWidget(host.app(size: size));
      await tester.pumpAndSettle();
      final page = looks['page']!.tokens;
      expect(looks['part']!.tokens.brightness, part);
      Color? ink(Finder text) => tester.widget<RichText>(find.descendant(of: text, matching: find.byType(RichText))).text.style?.color;

      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      expect(FrostThemeTokens.of(tester.element(find.text('Menu item'))), page);
      expect(ink(find.text('Menu item')), page.textPrimary);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      for (final label in ['Page popover', 'Popover']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
      expect(looks['popover'], looks['page popover']);

      final press = await tester.startGesture(tester.getCenter(find.text('Hold')));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(FrostThemeTokens.of(tester.element(find.text('Tip'))), page);
      await press.up();
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FrostSearchInput));
      await tester.pumpAndSettle();
      expect(looks['suggestions']!.tokens, page);

      searchFocus.unfocus();
      await tester.pumpAndSettle();
      await tester.longPressAt(tester.getTopLeft(find.text('word')) + const Offset(12, 8));
      await tester.pumpAndSettle();
      expect(FrostThemeTokens.of(tester.element(find.text('Copy'))), page);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      showFrostContextMenu(
        context: inside,
        globalPosition: const Offset(200, 200),
        entries: [FrostMenuAction('Context item', onSelected: () {})],
      );
      await tester.pumpAndSettle();
      expect(FrostThemeTokens.of(tester.element(find.text('Context item'))), page);
      await tester.tap(find.text('Context item'));
      await tester.pumpAndSettle();

      showFrostSheet<void>(context: inside, builder: (context) => probe('sheet'));
      await tester.pumpAndSettle();
      expect(looks['sheet']!.tokens, page);
      Navigator.of(inside, rootNavigator: true).pop();
      await tester.pumpAndSettle();

      FrostToast.info('Notice');
      await tester.pump(const Duration(milliseconds: 400));
      expect(FrostThemeTokens.of(tester.element(find.text('Notice'))), page);
      FrostToast.dismissAll();
      await tester.pumpAndSettle();

      showFrostDialog<void>(
        context: inside,
        builder: (context) => FrostDialog(title: 'Dialog', content: probe('dialog')),
      );
      await tester.pumpAndSettle();
      expect(looks['dialog']!.tokens, page);
      expect(ink(find.text('Dialog')), page.textPrimary);

      // An open dialog follows the app, as one opened from the page does.
      host.brightness = part;
      await tester.pumpWidget(host.app(size: size));
      await tester.pumpAndSettle();
      expect(looks['dialog']!.tokens.brightness, part);
    });
  }

  testWidgets('changing the brightness keeps state, text and keyboard focus', (tester) async {
    _phone(tester);
    late _Look look;
    final host = _Host(
      Brightness.light,
      (host) => FrostBrightnessScope(
        brightness: host.part!,
        child: Column(
          children: [
            _Probe((value) => look = value),
            const FrostTextField(label: 'Note'),
            FrostButton.plain(label: 'Next', onPressed: () {}),
          ],
        ),
      ),
    )..part = Brightness.light;
    await tester.pumpWidget(host.app());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'kept');
    final editor = tester.state<EditableTextState>(find.byType(EditableText));
    final focus = FocusManager.instance.primaryFocus;
    expect(editor.widget.focusNode.hasFocus, isTrue);

    for (final value in [Brightness.dark, Brightness.light, Brightness.dark]) {
      host.part = value;
      host.rebuildPage();
      await tester.pumpAndSettle();
      expect(look.tokens.brightness, value);
      expect(tester.state<EditableTextState>(find.byType(EditableText)), same(editor));
      expect(editor.textEditingValue.text, 'kept');
      expect(FocusManager.instance.primaryFocus, same(focus));
    }
    // The app changing under the part keeps them as well.
    host.brightness = Brightness.dark;
    await tester.pumpWidget(host.app());
    await tester.pumpAndSettle();
    expect(tester.state<EditableTextState>(find.byType(EditableText)), same(editor));
    expect(FocusManager.instance.primaryFocus, same(focus));
  });

  testWidgets('with reduced motion the look changes in one frame', (tester) async {
    _phone(tester);
    late _Look look;
    final host = _Host(Brightness.light, (host) => FrostBrightnessScope(brightness: host.part!, child: _Probe((value) => look = value)))
      ..part = Brightness.light
      ..reducedMotion = true;
    await tester.pumpWidget(host.app());
    await tester.pumpAndSettle();
    host.part = Brightness.dark;
    host.rebuildPage();
    await tester.pump();
    expect(look.tokens, FrostPalettes.pink.palette(Brightness.dark, FrostTone.neutral, host.accent));
  });

  for (final app in Brightness.values) {
    testWidgets('a part of the ${app.name} app own brightness leaves what lies around it in place, a nested one restores it', (tester) async {
      _phone(tester);
      late _Look page, same, other, nested, dialog;
      late BuildContext inner;
      final host = _Host(
        app,
        // Over ambient art, on glass.
        (_) => FrostWindowBackgroundScope(
          hasAmbient: true,
          background: const Color(0xFF445566),
          child: FrostSurface(
            role: FrostSurfaceRole.glassPanel,
            child: Column(
              children: [
                _Probe((look) => page = look),
                FrostBrightnessScope(brightness: app, child: _Probe((look) => same = look)),
                FrostBrightnessScope(
                  brightness: _opposite(app),
                  child: Column(
                    children: [
                      _Probe((look) => other = look),
                      FrostBrightnessScope(
                        brightness: app,
                        child: Builder(
                          builder: (context) {
                            inner = context;
                            return _Probe((look) => nested = look);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpWidget(host.app());
      await tester.pumpAndSettle();
      expect(page.glass && page.translucent, isTrue);
      expect(same, page);

      // The app paints an opaque ground of its own there.
      expect(other.tokens.brightness, _opposite(app));
      expect((other.glass, other.translucent, other.veil), (false, false, null));
      expect(other.ground, other.tokens.isDark ? other.tokens.canvas : other.tokens.surface);

      expect(nested.tokens, page.tokens);
      expect(nested.ground, nested.tokens.isDark ? nested.tokens.canvas : nested.tokens.surface);

      showFrostDialog<void>(
        context: inner,
        builder: (context) => FrostDialog(title: 'Dialog', content: _Probe((look) => dialog = look)),
      );
      await tester.pumpAndSettle();
      expect(dialog.tokens, page.tokens);
    });
  }

  for (final app in Brightness.values) {
    final part = _opposite(app);

    testWidgets('a modal from a ${part.name} part dims the page as the ${app.name} app does', (tester) async {
      _phone(tester);
      const scrims = {Brightness.light: Color(0x66112233), Brightness.dark: Color(0x99332211)};
      const pink = FrostPalettes.pink;
      late BuildContext inside, nested, field, card;
      Widget origin(void Function(BuildContext context) save) => Builder(
        builder: (context) {
          save(context);
          return const SizedBox(width: 10, height: 10);
        },
      );
      final host =
          _Host(
              app,
              (_) => FrostBrightnessScope(
                brightness: part,
                child: Column(
                  children: [
                    origin((context) => inside = context),
                    FrostBrightnessScope(brightness: app, child: origin((context) => nested = context)),
                    FrostFieldScope(
                      appearance: FrostFieldAppearance.onMedia,
                      child: Column(
                        children: [
                          origin((context) => field = context),
                          FrostSurface(role: FrostSurfaceRole.module, child: origin((context) => card = context)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
            ..config = testConfig.copyWith(
              palettes: FrostPalettes(
                lightDefaultAccent: pink.lightDefaultAccent,
                darkDefaultAccent: pink.darkDefaultAccent,
                accentPresets: pink.accentPresets,
                lightNeutral: pink.lightNeutral.copyWith(onMediaScrim: scrims[Brightness.light]),
                lightCool: pink.lightCool,
                lightWarm: pink.lightWarm,
                darkNeutral: pink.darkNeutral.copyWith(onMediaScrim: scrims[Brightness.dark]),
                darkCool: pink.darkCool,
                darkWarm: pink.darkWarm,
              ),
            );
      await tester.pumpWidget(host.app());
      await tester.pumpAndSettle();
      expect(FrostThemeTokens.of(inside).onMediaScrim, scrims[part]);

      Future<void> check(Future<void> Function(BuildContext context, WidgetBuilder builder) open, BuildContext context, Color barrier) async {
        late _Look look;
        open(context, (_) => _Probe((value) => look = value));
        await tester.pumpAndSettle();
        final route = ModalRoute.of(tester.element(find.byType(_Probe)))!;
        expect(route.barrierColor, barrier);
        expect(look.tokens, FrostThemeTokens.of(route.navigator!.context));
        expect(look.tokens.brightness, app);
        route.navigator!.pop();
        await tester.pumpAndSettle();
      }

      Future<void> dialog(BuildContext context, WidgetBuilder builder) => showFrostDialog<void>(context: context, builder: builder);
      Future<void> sheet(BuildContext context, WidgetBuilder builder) => showFrostSheet<void>(context: context, builder: builder);
      for (final context in [inside, nested, field, card]) {
        await check(dialog, context, scrims[app]!);
        await check(sheet, context, scrims[app]!);
      }
      const chosen = Color(0x22AABBCC);
      await check((context, builder) => showFrostDialog<void>(context: context, builder: builder, barrierColor: chosen), inside, chosen);
    });

    for (final brightness in Brightness.values) {
      testWidgets('a ${brightness.name} part inside media controls of a ${app.name} app draws without the media look', (tester) async {
        _phone(tester);
        late FrostFieldAppearance fields;
        late TextStyle plain;
        late BuildContext inside;
        final content = Builder(
          builder: (context) {
            inside = context;
            fields = FrostFieldScope.of(context);
            plain = DefaultTextStyle.of(context).style;
            return Column(
              children: [
                const FrostText('Primary', tone: FrostTextTone.primary),
                const FrostText('Secondary', tone: FrostTextTone.secondary),
                const FrostText('Inherited'),
                FrostMenuAnchor(
                  entries: [FrostMenuAction('Menu item', onSelected: () {})],
                  builder: (context, focus, toggle) => FrostButton.plain(label: 'Open menu', onPressed: toggle),
                ),
                const FrostTooltip(message: 'Tip', child: FrostText('Hold')),
                const FrostSurface(
                  role: FrostSurfaceRole.module,
                  child: FrostText('Card', tone: FrostTextTone.primary),
                ),
                FrostBrightnessScope(
                  brightness: _opposite(brightness),
                  child: const FrostText('Nested', tone: FrostTextTone.primary),
                ),
                const FrostSurface(
                  role: FrostSurfaceRole.onMediaChrome,
                  child: FrostText('Media', tone: FrostTextTone.primary),
                ),
              ],
            );
          },
        );
        final part = FrostBrightnessScope(brightness: brightness, child: content);
        final around = <String, Widget Function(Widget child)>{
          'media surface': (child) => FrostSurface(role: FrostSurfaceRole.onMediaChrome, child: child),
          'media fields': (child) => FrostFieldScope(appearance: FrostFieldAppearance.onMedia, child: child),
          'both': (child) => FrostFieldScope(
            appearance: FrostFieldAppearance.onMedia,
            child: FrostSurface(role: FrostSurfaceRole.onMediaChrome, child: child),
          ),
          'card on both': (child) => FrostFieldScope(
            appearance: FrostFieldAppearance.onMedia,
            child: FrostSurface(
              role: FrostSurfaceRole.onMediaChrome,
              child: FrostSurface(role: FrostSurfaceRole.module, child: child),
            ),
          ),
          'fields on both': (child) => FrostFieldScope(
            appearance: FrostFieldAppearance.onMedia,
            child: FrostSurface(
              role: FrostSurfaceRole.onMediaChrome,
              child: FrostFieldScope(appearance: FrostFieldAppearance.onMedia, child: child),
            ),
          ),
          'header over media': (child) => FrostChromeOverMedia(declared: true, active: true, child: child),
        };
        final tokens = FrostPalettes.pink.palette(brightness, FrostTone.neutral, _presets[0]);
        final other = FrostPalettes.pink.palette(_opposite(brightness), FrostTone.neutral, _presets[0]);
        final page = FrostPalettes.pink.palette(app, FrostTone.neutral, _presets[0]);
        for (final MapEntry(key: name, value: wrap) in around.entries) {
          await tester.pumpWidget(const SizedBox());
          final host = _Host(app, (_) => wrap(part));
          await tester.pumpWidget(host.app());
          await tester.pumpAndSettle();
          Color? ink(String text) => tester.renderObject<RenderParagraph>(find.text(text)).text.style!.color;
          expect(ink('Primary'), tokens.textPrimary, reason: name);
          expect(ink('Secondary'), tokens.textSecondary, reason: name);
          expect(ink('Inherited'), tokens.textPrimary, reason: name);
          expect(ink('Card'), tokens.textPrimary, reason: name);
          expect(ink('Nested'), other.textPrimary, reason: name);
          expect(ink('Media'), tokens.onMediaInk, reason: name);
          expect(fields, isNot(FrostFieldAppearance.onMedia), reason: name);
          expect(plain.shadows ?? const [], isEmpty, reason: name);
          expect(FrostChromeOverMedia.activeOf(inside), isFalse, reason: name);

          // Portals keep the ancestors of their trigger, media scopes included.
          await tester.tap(find.text('Open menu'));
          await tester.pumpAndSettle();
          expect(FrostThemeTokens.of(tester.element(find.text('Menu item'))), page, reason: name);
          expect(ink('Menu item'), page.textPrimary, reason: name);
          await tester.tap(find.text('Menu item'));
          await tester.pumpAndSettle();
          final press = await tester.startGesture(tester.getCenter(find.text('Hold')));
          await tester.pump(const Duration(seconds: 2));
          await tester.pumpAndSettle();
          expect(FrostThemeTokens.of(tester.element(find.text('Tip'))), page, reason: name);
          expect(ink('Tip'), page.textPrimary, reason: name);
          await press.up();
          await tester.pumpAndSettle();

          late _Look dialog;
          showFrostDialog<void>(context: inside, builder: (_) => _Probe((look) => dialog = look));
          await tester.pumpAndSettle();
          expect(dialog.tokens, page, reason: name);
        }
      });
    }
  }

  testWidgets('without FrostApp it says what is missing', (tester) async {
    await tester.pumpWidget(frostTestApp(const FrostBrightnessScope(brightness: Brightness.dark, child: SizedBox())));
    expect(tester.takeException(), isFlutterError.having((error) => error.toString(), 'message', contains('FrostApp.router')));
  });
}
