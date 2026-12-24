import 'dart:ui' show Tristate;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/layout/_caption_search_scope.dart' show frostCaptionSearchWidth;
import 'package:frost_ui/src/layout/window_caption_scope.dart';
import 'package:frost_ui/src/navigation/_labelled_navigation_tile.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';
import 'window_caption_test.dart' show FakeWindow;

const _icon = FrostIconData.glyph(IconData(0xe001));
const _mark = ValueKey('mark'), _name = ValueKey('name');
const _long = 'A page whose name is very long';

final _back = find.byKey(const ValueKey('frost-shell-back'));

void main() {
  late FakeWindow window;
  late int backs;
  Future<void> pump(
    WidgetTester tester, {
    bool canGoBack = false,
    String? label = 'Home',
    Size size = const Size(1280, 800),
    double textScale = 1,
    bool search = true,
    bool dark = false,
    TextDirection direction = TextDirection.ltr,
    FrostCaptionState? state,
    TargetPlatform platform = TargetPlatform.windows,
    Widget page = const SizedBox.expand(),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    if (state != null) window.current = state;
    await tester.pumpWidget(
      frostTestApp(
        platform: platform,
        brightness: dark ? Brightness.dark : Brightness.light,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: Directionality(
              textDirection: direction,
              child: FrostWindowCaptionScope(
                window: window,
                child: FrostShell(
                  destinations: const [
                    FrostNavDestination(icon: _icon, label: 'Home'),
                    FrostNavDestination(icon: _icon, label: 'Library'),
                  ],
                  labelledRail: const FrostShellLabelledRail(),
                  selectedIndex: 0,
                  atDestinationRoot: !canGoBack,
                  onDestinationSelected: (_) {},
                  canGoBack: canGoBack,
                  onBack: () => backs++,
                  backLabel: label,
                  showsMobileNavigation: true,
                  brand: const FrostShellBrand(
                    icon: SizedBox.square(key: _mark, dimension: 24),
                    expanded: FrostText('Dango', key: _name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    label: 'Dango',
                  ),
                  titleBarSearch: search ? const _Search() : null,
                  child: FrostShellDestination(child: page),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    window = FakeWindow();
    backs = 0;
  });
  tearDown(() => window.dispose());

  /// The kind of the title row at [at], where a control beats what drags.
  FrostHitKind? kindAt(Offset at) {
    final kinds = window.calls.last.where((region) => region.rect.contains(at)).map((region) => region.kind).toSet();
    return kinds.contains(FrostHitKind.client) ? FrostHitKind.client : kinds.firstOrNull;
  }

  for (final (width, scale, direction) in [
    (1000.0, 1.0, TextDirection.ltr),
    (1000.0, 1.3, TextDirection.ltr),
    (1280.0, 1.0, TextDirection.rtl),
    (1280.0, 1.3, TextDirection.ltr),
    (1920.0, 1.0, TextDirection.ltr),
  ]) {
    testWidgets('one slot after the mark holds the name or Back, and neither moves the search: $width, $scale, $direction', (tester) async {
      await pump(tester, size: Size(width, 800), textScale: scale, direction: direction);
      final mark = tester.getRect(find.byKey(_mark)), search = tester.getRect(find.byType(FrostCaptionSearch));
      expect(search.width, frostCaptionSearchWidth);
      // Window buttons at the start of a right-to-left row lie over the axis.
      if (direction == TextDirection.ltr) expect(mark.center.dx, tester.getCenter(find.byType(FrostLabelledNavigationTile).first).dx);
      expect(find.byKey(_name), findsOneWidget);
      expect(_back, findsNothing);
      for (final label in ['Home', _long]) {
        await pump(tester, size: Size(width, 800), textScale: scale, direction: direction, canGoBack: true, label: label, dark: true);
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.byKey(_mark)), mark);
        expect(tester.getRect(find.byType(FrostCaptionSearch)), search);
        expect(find.byKey(_name), findsNothing);
        final back = tester.getRect(_back);
        expect(find.descendant(of: _back, matching: find.text(label)), findsOneWidget);
        expect(back.overlaps(search), isFalse);
        expect(back.overlaps(mark), isFalse);
      }
      expect(tester.widget<FrostTooltip>(findFrostTooltip(_long)).message, _long);
    });
  }

  testWidgets('where the slot has no room for words the glyph stays alone', (tester) async {
    await pump(tester, size: const Size(640, 600), textScale: 2, canGoBack: true, label: _long);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(_back).width, greaterThanOrEqualTo(40));
    for (var width = 1000.0; width >= 600; width -= 37) {
      for (final canGoBack in [false, true]) {
        await pump(tester, size: Size(width, 600), textScale: 1.3, canGoBack: canGoBack, label: _long);
        expect(tester.takeException(), isNull);
        expect(_back, canGoBack ? findsOneWidget : findsNothing);
      }
    }
  });

  testWidgets('a root page has no Back to focus or hear, and its name drags the window', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    expect(find.bySemanticsLabel(RegExp('L.back')), findsNothing);
    expect(find.bySemanticsLabel('Dango'), findsOneWidget);
    expect(kindAt(tester.getCenter(find.byKey(_name))), FrostHitKind.caption);
    expect(kindAt(tester.getCenter(find.byKey(_mark))), FrostHitKind.caption);
    await tester.tapAt(tester.getCenter(find.byKey(_name)));
    expect(backs, 0);
    semantics.dispose();
  });

  testWidgets('Back says where it leads and works by pointer, Enter and Space; the rest of its slot drags', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, canGoBack: true);
    final node = tester.getSemantics(find.bySemanticsLabel('L.back, Home'));
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.flagsCollection.isEnabled, Tristate.isTrue);
    final back = tester.getRect(_back);
    expect(kindAt(back.center), FrostHitKind.client);
    expect(kindAt(Offset(back.right + 20, back.center.dy)), FrostHitKind.caption);
    await tester.tapAt(back.center);
    expect(backs, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(backs, 3);

    // A general word is not said twice.
    await pump(tester, canGoBack: true, label: 'L.back');
    expect(find.bySemanticsLabel('L.back'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('without a search the slot is the same', (tester) async {
    await pump(tester, search: false);
    final name = tester.getRect(find.byKey(_name));
    await pump(tester, search: false, canGoBack: true);
    expect(tester.getRect(_back).left, moreOrLessEquals(name.left, epsilon: 1));
    expect(find.byKey(_name), findsNothing);
  });

  testWidgets('a page draws its own title, since the row shows none', (tester) async {
    const page = Column(children: [FrostPageHeader(title: Text('Season'))]);
    await pump(tester, canGoBack: true, page: page);
    expect(tester.getRect(find.text('Season')).top, greaterThanOrEqualTo(40));
    await pump(tester, canGoBack: true, page: page, label: null);
    expect(find.text('Season').evaluate().map((e) => tester.getRect(find.byElementPredicate((other) => other == e)).top), anyElement(lessThan(40)));
  });

  testWidgets('beside native window controls Back keeps its words and leaves on a root page', (tester) async {
    final semantics = tester.ensureSemantics();
    const state = FrostCaptionState(
      maximized: false,
      active: true,
      maximizeHovered: false,
      maximizePressed: false,
      failed: false,
      mode: FrostCaptionMode.nativeControls,
      rightButtons: <FrostCaptionAction>[],
      nativeControls: Rect.fromLTWH(8, 8, 60, 20),
    );
    await pump(tester, canGoBack: true, state: state, platform: TargetPlatform.macOS);
    expect(find.bySemanticsLabel('L.back, Home'), findsOneWidget);
    expect(tester.getRect(_back).left, greaterThanOrEqualTo(68));
    await tester.tap(_back);
    expect(backs, 1);
    await pump(tester, state: state, platform: TargetPlatform.macOS);
    expect(find.bySemanticsLabel(RegExp('L.back')), findsNothing);
    semantics.dispose();
  });
}

class _Search extends StatefulWidget {
  const _Search();
  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FrostCaptionSearch(controller: _controller, focusNode: _focus, placeholder: 'Search', onSubmitted: (_) {});
}
