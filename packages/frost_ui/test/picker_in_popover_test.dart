import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';

import 'support.dart';

const _filter = ValueKey('filter trigger');

/// A popover holding two pickers, a date field and plain content, around drafts
/// that keep every chosen value.
class _Form extends StatefulWidget {
  const _Form({required this.chosen});
  final List<int> chosen;
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  int size = 1, colour = 1;
  DateTime? date;

  @override
  Widget build(BuildContext context) => Center(
    child: FrostPopover(
      title: 'Options',
      maxWidth: 560,
      builder: (_, focus, toggle) => Focus(
        focusNode: focus,
        child: FrostButton(key: _filter, label: 'Filter', onPressed: toggle),
      ),
      contentBuilder: (_, close) => StatefulBuilder(
        builder: (context, update) => SizedBox(
          width: 250,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const FrostText('Panel note', role: FrostTextRole.body),
              FrostPicker<int>.menu(
                label: 'Size',
                value: size,
                options: const [
                  FrostPickerOption(value: 1, label: 'Small'),
                  FrostPickerOption(value: 2, label: 'Large'),
                ],
                onChanged: (value) {
                  widget.chosen.add(value);
                  update(() => size = value);
                },
              ),
              FrostPicker<int>.menu(
                label: 'Colour',
                value: colour,
                options: const [
                  FrostPickerOption(value: 1, label: 'Red'),
                  FrostPickerOption(value: 2, label: 'Blue'),
                ],
                onChanged: (value) => update(() => colour = value),
              ),
              FrostDatePicker(label: 'Since', value: date, onChanged: (value) => update(() => date = value)),
            ],
          ),
        ),
      ),
    ),
  );
}

Finder _text(String text) => find.text(text, findRichText: true);

bool _focusIn(Finder finder) {
  final target = find.descendant(of: finder, matching: find.byType(Focus)).evaluate().map((element) => Focus.maybeOf(element));
  return FocusManager.instance.primaryFocus!.ancestors.followedBy([FocusManager.instance.primaryFocus!]).any(target.contains);
}

Future<List<int>> _open(WidgetTester tester, {Size size = const Size(1147, 717), TargetPlatform platform = TargetPlatform.windows}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final chosen = <int>[];
  await tester.pumpWidget(frostTestApp(_Form(chosen: chosen), platform: platform));
  await tester.tap(find.byKey(_filter));
  await tester.pumpAndSettle();
  expect(_text('Panel note'), findsOneWidget);
  return chosen;
}

void main() {
  for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
    testWidgets('a picker in a popover opens over the panel and choosing closes only the choices, $kind', (tester) async {
      final chosen = await _open(tester);
      await tester.tap(_text('Small'), kind: kind);
      await tester.pumpAndSettle();
      expect(_text('Large').hitTestable(), findsOneWidget);
      await tester.tap(_text('Large'), kind: kind);
      await tester.pumpAndSettle();
      expect(chosen, [2]);
      // The trigger shows the new draft and the choices are gone.
      expect(_text('Large'), findsOneWidget);
      expect(_text('Small'), findsNothing);
      expect(_text('Panel note').hitTestable(), findsOneWidget);
      // It opens and closes again.
      await tester.tap(_text('Large'), kind: kind);
      await tester.pumpAndSettle();
      expect(_text('Small').hitTestable(), findsOneWidget);
      await tester.tap(find.byType(FrostPicker<int>).first, kind: kind);
      await tester.pumpAndSettle();
      expect(_text('Small'), findsNothing);
      expect(_text('Panel note').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Escape closes the choices, then the panel, and focus follows each step', (tester) async {
    final chosen = await _open(tester);
    await tester.tap(_text('Small'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_text('Large'), findsNothing);
    expect(_text('Panel note'), findsOneWidget);
    expect(_focusIn(find.byType(FrostPicker<int>).first), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_text('Panel note'), findsNothing);
    expect(chosen, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a second Escape while the choices are still closing closes the panel', (tester) async {
    await _open(tester);
    await tester.tap(_text('Small'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_text('Panel note'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the keyboard opens the choices and chooses one', (tester) async {
    final chosen = await _open(tester);
    await tester.tap(_text('Small'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(chosen, [2]);
    expect(_text('Panel note'), findsOneWidget);
    expect(_focusIn(find.byType(FrostPicker<int>).first), isTrue);
  });

  testWidgets('a press elsewhere in the panel closes only the choices, a press outside both closes both', (tester) async {
    await _open(tester);
    await tester.tap(_text('Small'));
    await tester.pumpAndSettle();
    await tester.tap(_text('Panel note'));
    await tester.pumpAndSettle();
    expect(_text('Large'), findsNothing);
    expect(_text('Panel note'), findsOneWidget);
    await tester.tap(_text('Small'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(_text('Large'), findsNothing);
    expect(_text('Panel note'), findsNothing);
    expect(Focus.of(tester.element(find.byKey(_filter))).hasFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('another field in the panel takes over from open choices', (tester) async {
    await _open(tester);
    await tester.tap(find.byType(FrostPicker<int>).last);
    await tester.pumpAndSettle();
    expect(_text('Blue').hitTestable(), findsOneWidget);
    await tester.tap(_text('Small'));
    await tester.pumpAndSettle();
    expect(_text('Blue'), findsNothing);
    expect(_text('Large').hitTestable(), findsOneWidget);
    expect(_focusIn(find.byType(FrostPicker<int>).first), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_text('Panel note'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a date field in the panel opens its calendar over the panel', (tester) async {
    await _open(tester);
    await tester.tap(find.byType(FrostDatePicker));
    await tester.pumpAndSettle();
    expect(_text('15').hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_text('15'), findsNothing);
    expect(_text('Panel note'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('system Back closes the choices, then the panel', (tester) async {
    await _open(tester);
    await tester.tap(_text('Small'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_text('Large'), findsNothing);
    expect(_text('Panel note'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_text('Panel note'), findsNothing);
    expect(find.byKey(_filter), findsOneWidget);
  });

  testWidgets('unmounting the page with both layers open leaves nothing behind', (tester) async {
    await _open(tester);
    await tester.tap(_text('Small'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('in a compact window the same picker chooses through a sheet over the form sheet', (tester) async {
    final chosen = await _open(tester, size: const Size(395, 793), platform: TargetPlatform.android);
    await tester.tap(_text('Small'));
    await tester.pumpAndSettle();
    await tester.tap(_text('Large'));
    await tester.pumpAndSettle();
    expect(chosen, [2]);
    expect(_text('Panel note').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
