import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _page = Key('page');
const _long = 'a long line of words that is far wider than the page and so cannot be shown without scrolling it sideways';

final _controller = TextEditingController(text: 'one\ntwo\nthree\nfour\nfive\nsix');

/// Everything that holds a scroll view of its own inside a page's content.
final _inline = <String, Widget Function(int index)>{
  'selectable text': (i) => FrostText('row $i words', selectable: true),
  'selectable spans': (i) => FrostText.rich(
    TextSpan(
      text: 'row $i',
      children: const [TextSpan(text: ' words')],
    ),
    selectable: true,
  ),
  'rich text': (i) => FrostRichText(text: 'row $i words https://example.com'),
  'copyable text': (i) => FrostCopyable(text: 'row $i words'),
  'copyable value': (i) => FrostKeyValueList(
    entries: [FrostKeyValue.copyable(label: 'Id', value: 'row $i')],
  ),
  'code': (i) => FrostCodeBlock(text: 'row $i $_long $_long'),
  'wrapped code': (i) => FrostCodeBlock(text: 'row $i $_long', wrap: FrostCodeWrap.anywhere),
  'error details': (i) => FrostErrorDetails(details: List.filled(60, 'row $i').join('\n'), initiallyExpanded: true),
  'a field': (i) => FrostTextField(controller: _controller),
  'a field of several lines': (i) => FrostTextField(controller: _controller, minLines: 2, maxLines: 2),
  'a date line': (i) => FrostMetaLine(items: ['row $i', 'words', _long]),
  'a stat': (i) => FrostStat(value: '$i', caption: 'words'),
  'filters': (i) => FrostFilterBar(chips: [for (var chip = 0; chip < 12; chip++) FrostFilterChip(label: 'filter $chip')]),
  'tabs': (i) => FrostDefaultTabController(
    length: 12,
    child: FrostTabBar(scrollable: true, tabs: [for (var tab = 0; tab < 12; tab++) FrostTab(label: 'section $tab')]),
  ),
  'a toolbar': (i) => FrostToolbar(
    trailing: [FrostToolbarItem.action(icon: testIcons.filter, label: 'Act', onPressed: () {})],
  ),
  'an inline table': (i) => FrostTable<int>(
    shrinkWrap: true,
    columns: [for (var column = 0; column < 8; column++) FrostTableColumn(label: 'column $column', width: 200, cell: (_, row) => Text('$row'))],
    rows: const [0, 1],
  ),
  'video controls': (i) => SizedBox(
    height: 200,
    child: FrostVideoFrame(
      video: const SizedBox.expand(),
      state: const FrostVideoState(playing: false, position: Duration.zero, duration: Duration(minutes: 1), buffered: Duration.zero),
      onPlayPause: () {},
      onSeek: (_) {},
    ),
  ),
  'an empty state': (i) => const SizedBox(
    height: 120,
    child: FrostEmptyState(title: 'Nothing here', message: _long),
  ),
};

Widget _app(Widget Function(int index) row, {bool shown = true}) => frostTestApp(
  platform: TargetPlatform.windows,
  Align(
    alignment: Alignment.topLeft,
    child: SizedBox(
      width: 400,
      height: 600,
      child: !shown
          ? null
          : CustomScrollView(
              key: const PageStorageKey('area'),
              slivers: [
                SliverList.builder(
                  key: _page,
                  itemCount: 200,
                  itemBuilder: (_, i) => KeyedSubtree(key: ValueKey(i), child: row(i)),
                ),
              ],
            ),
    ),
  ),
);

ScrollPosition _pagePosition(WidgetTester tester) => Scrollable.of(tester.element(find.byKey(_page))).position;

/// The offsets of the scroll views inside the rows, those kept above the
/// viewport included.
Iterable<double> _innerOffsets(WidgetTester tester) => tester
    .stateList<ScrollableState>(
      find.descendant(of: find.byKey(_page, skipOffstage: false), matching: find.byType(Scrollable, skipOffstage: false), skipOffstage: false),
    )
    .map((scrollable) => scrollable.position.pixels);

void main() {
  for (final MapEntry(key: name, value: row) in _inline.entries) {
    testWidgets('$name opens at its own start wherever the page is, and leaves the page its offset', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(400, 600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(row));
      await tester.pumpAndSettle();
      for (var turn = 0; turn < 2; turn++) {
        _pagePosition(tester).pointerScroll(1500);
        for (var frame = 0; frame < 10; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(_innerOffsets(tester), everyElement(0), reason: 'frame $frame');
        }
      }
      final offset = _pagePosition(tester).pixels;
      expect(offset, 3000);
      await tester.pumpWidget(_app(row, shown: false));
      await tester.pumpWidget(_app(row));
      expect(_pagePosition(tester).pixels, offset);
      for (var frame = 0; frame < 10; frame++) {
        expect(_innerOffsets(tester), everyElement(0), reason: 'restored, frame $frame');
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_pagePosition(tester).pixels, offset);
    });
  }

  testWidgets('a field still scrolls to its caret, and what it scrolled is not the page', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(400, 600);
    addTearDown(tester.view.reset);
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    Widget row(int i) => i == 10 ? FrostTextField(controller: controller, minLines: 2, maxLines: 2) : const SizedBox(height: 100);
    await tester.pumpWidget(_app(row));
    _pagePosition(tester).jumpTo(800);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), List.filled(12, 'line').join('\n'));
    await tester.pumpAndSettle();
    final inner = tester.state<ScrollableState>(find.descendant(of: find.byType(EditableText), matching: find.byType(Scrollable))).position;
    expect(inner.pixels, greaterThan(0));
    await tester.pumpWidget(_app(row, shown: false));
    await tester.pumpWidget(_app(row));
    expect(_pagePosition(tester).pixels, 800);
  });

  testWidgets('words can still be selected and copied', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(400, 600);
    addTearDown(tester.view.reset);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(_app(_inline['selectable text']!));
    _pagePosition(tester).jumpTo(1000);
    await tester.pumpAndSettle();
    final text = tester.firstWidget<SelectableText>(find.byType(SelectableText).hitTestable());
    await tester.tap(find.byType(SelectableText).hitTestable().first);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(copied, text.data);
  });
}
