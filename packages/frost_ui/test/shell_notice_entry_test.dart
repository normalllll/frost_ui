import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';
import 'window_caption_test.dart' show FakeWindow;

final _destinations = [FrostNavDestination(icon: testIcons.image, label: 'Home'), FrostNavDestination(icon: testIcons.search, label: 'Library')];

FrostShellTaskEntry _downloads() => FrostShellTaskEntry(
  builder: (context, placement) => FrostShellTaskButton(icon: testIcons.image, label: 'Downloads', onPressed: () {}),
);

Widget _shell({
  FrostShellAction? notice,
  FrostShellTaskEntry? taskEntry,
  bool expanded = false,
  FrostNavigationPlacement placement = FrostNavigationPlacement.automatic,
  FakeWindow? window,
}) {
  final shell = FrostShell(
    destinations: _destinations,
    selectedIndex: 0,
    atDestinationRoot: true,
    onDestinationSelected: (_) {},
    canGoBack: false,
    onBack: () {},
    showsMobileNavigation: true,
    initiallyExpanded: expanded,
    navigationPlacement: placement,
    taskEntry: taskEntry,
    noticeEntry: notice,
    child: const FrostShellDestination(child: SizedBox.expand()),
  );
  return frostTestApp(window == null ? shell : FrostWindowCaptionScope(window: window, child: shell));
}

void _viewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder _item(String label) => find.byWidgetPredicate((w) => w is FrostNavItem && w.label == label);
Finder get _notice => _item('New version 0.2.0');
Finder get _task => _item('Downloads');
Finder _iconOf(Finder item) => find.descendant(of: item, matching: find.byType(FrostIcon)).first;

void main() {
  for (final expanded in [true, false]) {
    testWidgets('the notice sits directly above the task entry and runs its action (expanded: $expanded)', (tester) async {
      _viewport(tester, const Size(1147, 717));
      final semantics = tester.ensureSemantics();
      var presses = 0;
      await tester.pumpWidget(
        _shell(
          notice: FrostShellAction(label: 'New version 0.2.0', icon: testIcons.add, onPressed: () => presses++),
          taskEntry: _downloads(),
          expanded: expanded,
        ),
      );
      await tester.pumpAndSettle();
      expect(_notice, findsOneWidget);
      final notice = tester.getRect(_notice), task = tester.getRect(_task);
      expect(notice.bottom, lessThanOrEqualTo(task.top));
      expect(task.top - notice.bottom, lessThanOrEqualTo(8));
      expect(notice.width, task.width);
      expect(tester.getCenter(_iconOf(_notice)).dx, tester.getCenter(_iconOf(_task)).dx);
      expect(tester.widget<FrostNavItem>(_notice).selected, isFalse);
      if (expanded) {
        expect(find.text('New version 0.2.0'), findsOneWidget);
      } else {
        expect(findFrostTooltip('New version 0.2.0'), findsOneWidget);
      }
      expect(find.semantics.byLabel('New version 0.2.0'), findsOne);
      await tester.tap(_notice);
      expect(presses, 1);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }

  testWidgets('without a notice the sidebar is unchanged', (tester) async {
    _viewport(tester, const Size(1147, 717));
    Future<List<Rect>> rects(FrostShellAction? notice) async {
      await tester.pumpWidget(_shell(notice: notice, taskEntry: _downloads(), expanded: true));
      await tester.pumpAndSettle();
      return [for (final label in ['Home', 'Library', 'Downloads']) tester.getRect(_item(label))];
    }

    final before = await rects(null);
    expect(_notice, findsNothing);
    await rects(FrostShellAction(label: 'New version 0.2.0', icon: testIcons.add, onPressed: () {}));
    expect(_notice, findsOneWidget);
    expect(await rects(null), before);
  });

  testWidgets('a task entry keeps its State when the notice comes and goes', (tester) async {
    _viewport(tester, const Size(1147, 717));
    final notice = FrostShellAction(label: 'New version 0.2.0', icon: testIcons.add, onPressed: () {});
    await tester.pumpWidget(_shell(taskEntry: _downloads(), expanded: true));
    await tester.pumpAndSettle();
    final element = tester.element(_task);
    await tester.pumpWidget(_shell(notice: notice, taskEntry: _downloads(), expanded: true));
    await tester.pumpAndSettle();
    expect(tester.element(_task), same(element));
  });

  testWidgets('the notice stands alone in the sidebar without a task entry', (tester) async {
    _viewport(tester, const Size(1147, 717));
    await tester.pumpWidget(_shell(notice: FrostShellAction(label: 'New version 0.2.0', icon: testIcons.add, onPressed: () {}), expanded: true));
    await tester.pumpAndSettle();
    expect(_notice, findsOneWidget);
    expect(tester.getRect(_notice).top, greaterThan(tester.getRect(_item('Library')).bottom));
  });

  testWidgets('with the bottom bar the notice is the first title-row action', (tester) async {
    _viewport(tester, const Size(720, 717));
    final window = FakeWindow();
    addTearDown(window.dispose);
    var presses = 0;
    await tester.pumpWidget(
      _shell(
        notice: FrostShellAction(label: 'New version 0.2.0', icon: testIcons.add, onPressed: () => presses++),
        taskEntry: _downloads(),
        placement: FrostNavigationPlacement.bottom,
        window: window,
      ),
    );
    await tester.pumpAndSettle();
    expect(_notice, findsNothing);
    final action = find.byWidgetPredicate((w) => w is FrostButton && w.label == 'New version 0.2.0');
    expect(action, findsOneWidget);
    expect(tester.getRect(action).bottom, lessThanOrEqualTo(tester.getTopLeft(find.byType(FrostShellDestination)).dy));
    await tester.tap(action);
    expect(presses, 1);
  });

  testWidgets('beside a sidebar the notice is not a title-row action', (tester) async {
    _viewport(tester, const Size(1147, 717));
    final window = FakeWindow();
    addTearDown(window.dispose);
    await tester.pumpWidget(_shell(notice: FrostShellAction(label: 'New version 0.2.0', icon: testIcons.add, onPressed: () {}), window: window));
    await tester.pumpAndSettle();
    expect(_notice, findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is FrostButton && w.label == 'New version 0.2.0'), findsNothing);
  });
}
