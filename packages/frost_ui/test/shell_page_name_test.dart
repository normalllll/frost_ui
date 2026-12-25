import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/navigation/window_caption.dart' show FrostCaptionButtons;
import 'package:material_ui/material_ui.dart';

import 'support.dart';
import 'window_caption_test.dart' show FakeWindow;

final _navigator = GlobalKey<NavigatorState>();
const _body = ValueKey('body');

Widget _plain(String name) => FrostShellPageName(
  name: name,
  child: ListView(key: _body, children: const [SizedBox(height: 40)]),
);

/// An article whose header has a title only once [titled] is true.
Widget _article(ValueNotifier<bool> titled) => FrostShellPageName(
  name: 'Post',
  child: ValueListenableBuilder(
    valueListenable: titled,
    builder: (context, value, _) => Column(
      children: [
        FrostPageHeader(title: value ? const FrostText('Article title') : null),
        const Expanded(child: SizedBox.expand()),
      ],
    ),
  ),
);

Widget _shell(Widget root, {String? backLabel}) => frostTestApp(
  FrostWindowCaptionScope(
    window: FakeWindow(),
    child: FrostShell(
      destinations: const [FrostNavDestination(icon: FrostIconData.glyph(Icons.home), label: 'Start')],
      selectedIndex: 0,
      atDestinationRoot: true,
      canGoBack: false,
      onBack: () {},
      backLabel: backLabel,
      onDestinationSelected: (_) {},
      showsMobileNavigation: true,
      brand: const FrostShellBrand(expanded: FrostText('App')),
      child: FrostShellDestination(
        child: Navigator(
          key: _navigator,
          onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => root),
        ),
      ),
    ),
  ),
);

void main() {
  void size(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// The one of [names] in the title row.
  String? inRow(WidgetTester tester, List<String> names) {
    final row = tester.getRect(find.byType(FrostCaptionButtons));
    final shown = [
      for (final name in names)
        for (final element in find.text(name).evaluate())
          if (tester.getRect(find.byWidget(element.widget)).overlaps(Rect.fromLTRB(0, row.top, row.right, row.bottom))) name,
    ];
    expect(shown.length, lessThanOrEqualTo(1), reason: '$shown');
    return shown.firstOrNull;
  }

  testWidgets('a page that states its name is named in the title row, and Back restores the name below', (tester) async {
    size(tester, const Size(1280, 800));
    await tester.pumpWidget(_shell(_plain('Home')));
    await tester.pumpAndSettle();
    const names = ['Home', 'Video', 'Listed'];
    expect(inRow(tester, names), 'Home');
    unawaited(_navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => _plain('Video'))));
    await tester.pumpAndSettle();
    expect(inRow(tester, names), 'Video');
    unawaited(_navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const FrostPageHeader(title: FrostText('Listed')))));
    await tester.pumpAndSettle();
    expect(inRow(tester, names), 'Listed');
    _navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(inRow(tester, names), 'Video');
    _navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(inRow(tester, names), 'Home');
  });

  testWidgets('a header title inside the page replaces the stated name while there is one', (tester) async {
    size(tester, const Size(1280, 800));
    final titled = ValueNotifier(false);
    addTearDown(titled.dispose);
    await tester.pumpWidget(_shell(_article(titled)));
    await tester.pumpAndSettle();
    const names = ['Post', 'Article title', 'Video'];
    expect(inRow(tester, names), 'Post');
    titled.value = true;
    await tester.pumpAndSettle();
    expect(inRow(tester, names), 'Article title');
    // The header's title comes back over the stated name with the page too.
    unawaited(_navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => _plain('Video'))));
    await tester.pumpAndSettle();
    expect(inRow(tester, names), 'Video');
    _navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(inRow(tester, names), 'Article title');
    titled.value = false;
    await tester.pumpAndSettle();
    expect(inRow(tester, names), 'Post');
  });

  for (final settles in [true, false]) {
    testWidgets('a header in a nested Navigator keeps its title after an outer page came and went, settled=$settles', (tester) async {
      size(tester, const Size(1280, 800));
      final inner = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _shell(
          FrostShellPageName(
            name: 'Section',
            child: Navigator(
              key: inner,
              onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const FrostPageHeader(title: FrostText('Listed'))),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      const names = ['Section', 'Listed', 'Video', 'Inner'];
      expect(inRow(tester, names), 'Listed');
      Future<void> comeAndGo(NavigatorState navigator, Widget page) async {
        unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => page)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        if (settles) {
          await tester.pumpAndSettle();
          expect(inRow(tester, names), 'Video');
        }
        navigator.pop();
        await tester.pumpAndSettle();
        expect(inRow(tester, names), 'Listed');
      }

      await comeAndGo(_navigator.currentState!, _plain('Video'));
      await comeAndGo(_navigator.currentState!, _plain('Video'));
      // Over the nested page, and then over both again.
      await comeAndGo(inner.currentState!, _plain('Video'));
      await comeAndGo(_navigator.currentState!, _plain('Video'));
      unawaited(inner.currentState!.push(MaterialPageRoute<void>(builder: (_) => _plain('Inner'))));
      await tester.pumpAndSettle();
      expect(inRow(tester, names), 'Inner');
    });
  }

  testWidgets('a changed name is shown, by itself and under a header title', (tester) async {
    size(tester, const Size(1280, 800));
    final name = ValueNotifier('Loading'), titled = ValueNotifier(false);
    addTearDown(name.dispose);
    addTearDown(titled.dispose);
    await tester.pumpWidget(
      _shell(
        ListenableBuilder(
          listenable: Listenable.merge([name, titled]),
          builder: (context, _) => FrostShellPageName(
            name: name.value,
            child: titled.value ? const FrostPageHeader(title: FrostText('Title')) : const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    const names = ['Loading', 'Video', 'Live', 'Title'];
    expect(inRow(tester, names), 'Loading');
    name.value = 'Video';
    await tester.pumpAndSettle();
    expect(inRow(tester, names), 'Video');
    titled.value = true;
    await tester.pumpAndSettle();
    name.value = 'Live';
    await tester.pumpAndSettle();
    expect(inRow(tester, names), 'Title');
    titled.value = false;
    await tester.pumpAndSettle();
    expect(inRow(tester, names), 'Live');
  });

  testWidgets('the stated name takes no room or focus and is read out once', (tester) async {
    size(tester, const Size(1280, 800));
    final semantics = tester.ensureSemantics();
    final titled = ValueNotifier(false);
    addTearDown(titled.dispose);
    await tester.pumpWidget(_shell(ListView(key: _body, children: const [SizedBox(height: 40)])));
    await tester.pumpAndSettle();
    final body = tester.getRect(find.byKey(_body));
    int stops() => FocusManager.instance.rootScope.traversalDescendants.length;
    final focusable = stops();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_shell(_plain('Home')));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(_body)), body);
    expect(stops(), focusable);
    expect(find.bySemanticsLabel('Home'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_shell(_article(titled)));
    titled.value = true;
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Article title'), findsOneWidget);
    expect(find.bySemanticsLabel('Post'), findsNothing);
    semantics.dispose();
  });

  testWidgets('it draws nothing where no title row names pages', (tester) async {
    size(tester, const Size(1280, 800));
    await tester.pumpWidget(_shell(_plain('Home'), backLabel: 'Back'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsNothing);
    size(tester, const Size(420, 800));
    await tester.pumpWidget(_shell(_plain('Home')));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsNothing);
    await tester.pumpWidget(frostTestApp(_plain('Home')));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsNothing);
    expect(find.byKey(_body), findsOneWidget);
  });
}
