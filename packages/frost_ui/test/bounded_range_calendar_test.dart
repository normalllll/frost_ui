import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/controls/_button_control.dart';
import 'package:frost_ui/src/controls/_calendar.dart';
import 'package:material_ui/material_ui.dart';

import 'calendar_date_test.dart' show day;
import 'support.dart';

final _today = DateTime(2026, 12, 22);

/// The range field in a 528-wide popover form, as an app's filter places it.
Widget _form({FrostDateRange? value, DateTime? first, DateTime? last, ValueChanged<FrostDateRange?>? onChanged, double top = 150}) => FrostDateClock(
  today: _today,
  child: Align(
    alignment: Alignment.topCenter,
    child: Padding(
      padding: EdgeInsets.only(top: top),
      child: FrostPopover(
        title: 'Filter',
        maxWidth: 560,
        builder: (_, focus, toggle) => Focus(
          focusNode: focus,
          child: FrostButton(label: 'Open form', onPressed: toggle),
        ),
        contentBuilder: (_, _) => SizedBox(
          width: 528,
          child: FrostDateRangePicker(
            label: 'Custom',
            value: value,
            showsYear: true,
            firstDate: first ?? DateTime(2006, 12, 22),
            lastDate: last ?? _today,
            onChanged: onChanged ?? (_) {},
          ),
        ),
      ),
    ),
  ),
);

Future<void> _open(WidgetTester tester, Widget form, {Size size = const Size(1147, 717), PointerDeviceKind kind = PointerDeviceKind.mouse}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(frostTestApp(form, density: FrostDensity.compact));
  await tester.tap(find.text('Open form'), kind: kind);
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(of: find.byType(FrostDateRangePicker), matching: find.byType(FrostFieldButton)),
    kind: kind,
  );
  await tester.pumpAndSettle();
}

Finder _action(String label) => find.byWidgetPredicate((widget) => widget is FrostButtonControl && widget.label == 'L.$label');
FrostButton _step(WidgetTester tester, String label) => tester.widget(find.byWidgetPredicate((widget) => widget is FrostButton && widget.label == 'L.$label'));

/// The month titles on screen, in order.
List<String> _months(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(
      of: find.byType(FrostCalendar),
      matching: find.byWidgetPredicate((widget) => widget is Text && RegExp(r'^[A-Z][a-z]+ \d{4,}$').hasMatch(widget.data ?? '')),
    ),
  ))
    text.data!,
];

bool _focused(WidgetTester tester, DateTime date) => FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<SizedBox>() != null
    ? find
          .descendant(of: day(date), matching: find.byElementPredicate((element) => element == FocusManager.instance.primaryFocus!.context))
          .evaluate()
          .isNotEmpty
    : false;

void main() {
  testWidgets('a range ending this month opens on last month and this one, with today focused', (tester) async {
    final changes = <FrostDateRange?>[];
    await _open(tester, _form(onChanged: changes.add));
    expect(_months(tester), ['November 2026', 'December 2026']);
    expect(_focused(tester, _today), isTrue);
    expect(_step(tester, 'next').onPressed, isNull);
    // One press goes back one month, and one forward returns.
    await tester.tap(find.byWidgetPredicate((widget) => widget is FrostButton && widget.label == 'L.previous'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(_months(tester), ['October 2026', 'November 2026']);
    await tester.tap(find.byWidgetPredicate((widget) => widget is FrostButton && widget.label == 'L.next'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(_months(tester), ['November 2026', 'December 2026']);
    // A range across both months.
    await tester.tap(day(DateTime(2026, 11, 28)), kind: PointerDeviceKind.mouse);
    await tester.tap(day(DateTime(2026, 12, 3)), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    await tester.tap(_action('apply'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(changes, [(start: DateTime(2026, 11, 28), end: DateTime(2026, 12, 3))]);
    expect(find.byType(FrostDateRangePicker), findsOneWidget, reason: 'The form stays open.');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the keyboard moves between the last two months without moving them, and stops at the last date', (tester) async {
    await _open(tester, _form());
    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await tester.pumpAndSettle();
    expect(_months(tester), ['November 2026', 'December 2026']);
    expect(_focused(tester, DateTime(2026, 11, 22)), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await tester.pumpAndSettle();
    expect(_months(tester), ['October 2026', 'November 2026']);
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();
    }
    expect(_months(tester), ['November 2026', 'December 2026']);
    expect(_focused(tester, _today), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(_focused(tester, _today), isTrue);
  });

  for (final (name, value, first, last, months) in [
    ('the last month crosses the year', null, DateTime(2020), DateTime(2026, 1, 9), ['December 2025', 'January 2026']),
    ('the first date is in the last month but one', null, DateTime(2026, 11, 30), _today, ['November 2026', 'December 2026']),
    ('one month is all there is', null, DateTime(2026, 12, 2), _today, ['December 2026', 'January 2027']),
    ('today is before the last month', null, DateTime(2020), DateTime(2027, 3), ['December 2026', 'January 2027']),
    ('the range is ahead of today', null, DateTime(2027, 2, 3), DateTime(2027, 5), ['February 2027', 'March 2027']),
    ('a value starts earlier', (start: DateTime(2026, 3, 4), end: DateTime(2026, 6)), DateTime(2020), _today, ['March 2026', 'April 2026']),
    ('a value is in the last month', (start: DateTime(2026, 12, 4), end: DateTime(2026, 12, 9)), DateTime(2020), _today, ['November 2026', 'December 2026']),
  ]) {
    testWidgets('the months shown when $name', (tester) async {
      await _open(tester, _form(value: value, first: first, last: last));
      expect(_months(tester), months);
      expect(tester.takeException(), isNull);
    });
  }

  for (final last in [null, DateTime(9999, 12, 31)]) {
    testWidgets('the final month of the calendar, last date ${last == null ? 'left out' : 'set'}', (tester) async {
      final december = DateTime(9999, 12, 31);
      await _open(
        tester,
        FrostDateClock(
          today: _today,
          child: Align(
            alignment: Alignment.topCenter,
            child: Column(
              children: [
                FrostButton(label: 'Open form', onPressed: () {}),
                SizedBox(
                  width: 528,
                  child: FrostDateRangePicker(label: 'Custom', value: (start: december, end: december), lastDate: last, onChanged: (_) {}),
                ),
              ],
            ),
          ),
        ),
      );
      expect(_months(tester), last == null ? ['December 9999', 'January 10000'] : ['November 9999', 'December 9999']);
      expect(_step(tester, 'next').onPressed, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a year picked from the second title keeps that title in place', (tester) async {
    await _open(tester, _form());
    await tester.tap(find.text('December 2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(_months(tester), ['November 2025', 'December 2025']);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(740, 490), const Size(725, 483)]) {
    testWidgets('a short window keeps the month titles in view and every action within reach, $size', (tester) async {
      final changes = <FrostDateRange?>[];
      await _open(tester, _form(onChanged: changes.add), size: size);
      final window = Offset.zero & size;
      void titled() {
        for (final month in ['November 2026', 'December 2026']) {
          expect(find.text(month).hitTestable(), findsOneWidget, reason: month);
          expect(window.contains(tester.getCenter(find.text(month))), isTrue);
        }
      }

      titled();
      expect(_focused(tester, _today), isTrue);
      expect(day(_today).hitTestable(), findsOneWidget);
      // The focused day stays in view under the titles.
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        titled();
      }
      expect(day(DateTime(2026, 12)).hitTestable(), findsOneWidget);
      await tester.tap(day(DateTime(2026, 12)), kind: PointerDeviceKind.mouse);
      await tester.pump();
      await tester.tap(day(DateTime(2026, 12)), kind: PointerDeviceKind.mouse);
      await tester.pump();
      // The wheel over the days passes on to the panel once they reach the end.
      final mouse = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(mouse.hover(tester.getCenter(day(DateTime(2026, 12)))));
      for (var i = 0; i < 12; i++) {
        await tester.sendEventToBinding(mouse.scroll(const Offset(0, 60)));
        await tester.pumpAndSettle();
      }
      expect(_action('cancel').hitTestable(), findsOneWidget);
      expect(_action('apply').hitTestable(), findsOneWidget);
      await tester.tap(_action('apply'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(changes, [(start: DateTime(2026, 12), end: DateTime(2026, 12))]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Tab reaches the actions in a short window', (tester) async {
    await _open(tester, _form(), size: const Size(740, 490));
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(_action('cancel').hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(FrostCalendar), findsNothing);
    expect(find.byType(FrostDateRangePicker), findsOneWidget);
  });

  testWidgets('a tall window shows every week without a scroll view around the days', (tester) async {
    await _open(tester, _form(top: 20));
    expect(find.descendant(of: find.byType(FrostCalendar), matching: find.byType(Scrollable)), findsNothing);
  });

  testWidgets('a compact window shows this month alone in a sheet', (tester) async {
    await _open(tester, _form(), size: const Size(395, 793), kind: PointerDeviceKind.touch);
    expect(_months(tester), ['December 2026']);
    expect(_focused(tester, _today), isTrue);
    expect(_action('apply').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
