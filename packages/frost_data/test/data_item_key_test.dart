import 'package:flutter_test/flutter_test.dart';
import 'package:frost_data/frost_data.dart';
import 'package:material_ui/material_ui.dart';

import '../../frost_ui/test/support.dart';

/// One page, whatever [next] is when it is asked for.
class _Source extends FrostListSource<int> {
  _Source(this.next);
  List<int> next;
  @override
  bool hasMoreByResult(List<int> result) => false;
  @override
  Future<List<int>> initList() async => next;
  @override
  Future<List<int>> nextList() async => const [];
}

class _Row extends StatefulWidget {
  const _Row(this.item, {required this.height});
  final int item;
  final double height;
  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  /// What the State was made for: it differs from the item once a State has
  /// gone to another one.
  late final made = widget.item;
  @override
  Widget build(BuildContext context) => SizedBox(height: widget.height, child: Text('${widget.item}'));
}

// The footer's dots never settle.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

enum _Form { plain, fixed, grouped, grid, lead }

void main() {
  late ScrollController scroll;
  setUp(() => scroll = ScrollController());
  tearDown(() => scroll.dispose());

  double height(int item) => 40 + item % 3 * 10;

  Future<_Source> open(
    WidgetTester tester,
    _Form form,
    List<int> items, {
    bool keyed = true,
    void Function(int item)? onKey,
    int Function(int item)? id,
  }) async {
    tester.view
      ..physicalSize = const Size(900, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final source = _Source(items);
    addTearDown(source.dispose);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await source.refresh(true);
    Object keyOf(int item) {
      onKey?.call(item);
      return id?.call(item) ?? item;
    }

    final itemKey = keyed ? keyOf : null;
    Widget card(BuildContext context, int item, int index) => _Row(item, height: 60);
    final sliver = switch (form) {
      _Form.plain || _Form.fixed || _Form.grouped => FrostSliverDataList<int>(
        source: source,
        firstLoadSkeleton: const SizedBox(),
        itemKey: itemKey,
        itemExtent: form == _Form.fixed ? 50 : null,
        groups: form == _Form.grouped
            ? FrostListGroups(
                groupOf: (item) => item ~/ 5,
                headingBuilder: (context, first) => SizedBox(height: 30, child: Text('group ${first ~/ 5}')),
              )
            : null,
        itemBuilder: (context, item, index) => _Row(item, height: height(item)),
      ),
      _Form.grid || _Form.lead => FrostSliverDataGrid<int>(
        source: source,
        firstLoadSkeleton: const SizedBox(),
        itemKey: itemKey,
        minTileWidth: 200,
        tileHeight: (context, width) => 60,
        itemBuilder: card,
        leadRow: form == _Form.lead ? FrostGridLeadRow(columns: (columns) => 2, tileHeight: (context, width) => 90, itemBuilder: card) : null,
      ),
    };
    await tester.pumpWidget(
      frostTestApp(
        Material(
          child: CustomScrollView(controller: scroll, slivers: [sliver]),
        ),
      ),
    );
    await _settle(tester);
    return source;
  }

  Map<int, _RowState> states(WidgetTester tester) => {
    for (final element in find.byType(_Row, skipOffstage: false).evaluate()) (element.widget as _Row).item: (element as StatefulElement).state as _RowState,
  };

  Future<void> show(WidgetTester tester, _Source source, List<int> items) async {
    source.next = items;
    await source.refresh();
    await _settle(tester);
    expect(tester.takeException(), isNull);
  }

  /// The items in the order they are seen.
  List<int> seen(WidgetTester tester) {
    final rows = [
      for (final element in find.byType(_Row).evaluate()) ((element.widget as _Row).item, (element.renderObject! as RenderBox).localToGlobal(Offset.zero)),
    ]..sort((a, b) => a.$2.dy != b.$2.dy ? a.$2.dy.compareTo(b.$2.dy) : a.$2.dx.compareTo(b.$2.dx));
    return [for (final (item, _) in rows) item];
  }

  final all = [for (var i = 0; i < 100; i++) i];

  for (final form in _Form.values) {
    testWidgets('${form.name}: rows keep their State when one moves to the top', (tester) async {
      final source = await open(tester, form, all);
      final before = states(tester);
      // One of those in view, then the last of all, which is not built.
      for (final moved in [4, 99]) {
        final next = [moved, ...source.items.where((item) => item != moved)];
        await show(tester, source, next);
        final after = states(tester), shown = seen(tester);
        expect(shown, next.take(shown.length));
        expect(after.keys.where(before.containsKey), hasLength(greaterThan(5)));
        for (final MapEntry(key: item, value: state) in after.entries) {
          expect(state.made, item);
          if (before[item] case final old?) expect(state, same(old), reason: 'item $item');
        }
      }
    });

    testWidgets('${form.name}: a scrolled list keeps them too, and its place', (tester) async {
      final source = await open(tester, form, all);
      scroll.jumpTo(700);
      await _settle(tester);
      final before = states(tester);
      final next = [99, ...all.take(99)];
      await show(tester, source, next);
      for (final MapEntry(key: item, value: state) in states(tester).entries) {
        expect(state.made, item);
        if (before[item] case final old?) expect(state, same(old), reason: 'item $item');
      }
      final shown = seen(tester);
      expect(shown, next.skip(next.indexOf(shown.first)).take(shown.length));
      // Up again: the entries above are laid out without a gap or a repeat.
      scroll.jumpTo(0);
      await _settle(tester);
      expect(seen(tester).first, 99);
      expect(tester.takeException(), isNull);
    });

    testWidgets('${form.name}: without a key State stays with the index', (tester) async {
      final source = await open(tester, form, all, keyed: false);
      final before = states(tester);
      await show(tester, source, [3, 0, 1, 2, ...all.skip(4)]);
      final after = states(tester);
      expect(after[3], same(before[0]));
      expect(after[0], same(before[1]));
    });

    testWidgets('${form.name}: items with equal keys', (tester) async {
      // Every id twice, as from pages that overlap.
      int id(int item) => item % 50;
      final twice = [
        for (var i = 0; i < 50; i++) ...[i, i + 50],
      ];
      final source = await open(tester, form, twice, id: id);
      for (final next in [
        [7, 57, ...twice.where((item) => item % 50 != 7)],
        twice.reversed.toList(),
        [
          for (final item in twice)
            if (item % 3 != 0) item,
        ],
        twice,
      ]) {
        await show(tester, source, next);
        final shown = seen(tester);
        expect(shown, next.take(shown.length));
      }
    });
  }

  testWidgets('keys are asked for only as far as the list is built', (tester) async {
    final asked = <int>[];
    final many = [for (var i = 0; i < 5000; i++) i];
    await open(tester, _Form.fixed, many, onKey: asked.add);
    expect(asked, isNotEmpty);
    expect(asked, hasLength(lessThan(60)));
  });

  testWidgets('a heading goes with its group', (tester) async {
    final source = await open(tester, _Form.grouped, all.take(40).toList());
    Element heading() => tester.element(find.text('group 1').first);
    final before = heading();
    await show(tester, source, [20, ...all.take(20), ...all.skip(21).take(19)]);
    expect(heading(), same(before));
  });
}
