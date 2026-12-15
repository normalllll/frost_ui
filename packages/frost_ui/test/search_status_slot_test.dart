import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';

import 'support.dart';

final _previous = find.byWidgetPredicate((w) => w is FrostButton && w.label == 'Previous');
final _query = find.byType(EditableText);

Widget _field(TextEditingController controller, FocusNode focus, String? status, {double width = 400}) => frostTestApp(
  Center(
    child: SizedBox(
      width: width,
      child: FrostSearchInput(
        controller: controller,
        focusNode: focus,
        placeholder: 'Find',
        status: status,
        onSubmitted: (_) {},
        actions: [
          FrostButton.icon(icon: testIcons.collapse, label: 'Previous', onPressed: () {}),
          FrostButton.icon(icon: testIcons.add, label: 'Next', onPressed: () {}),
        ],
      ),
    ),
  ),
);

void main() {
  testWidgets('a focused find field paints its status between the query and the first action and announces a new one', (tester) async {
    final semantics = tester.ensureSemantics();
    final controller = TextEditingController(), focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(_field(controller, focus, '3/7'));
    focus.requestFocus();
    await tester.enterText(_query, 'error');
    await tester.pumpAndSettle();

    final status = find.text('3/7');
    expect(status, findsOneWidget);
    final rect = tester.getRect(status);
    expect(rect.left, greaterThanOrEqualTo(tester.getRect(_query).left));
    expect(rect.right, lessThanOrEqualTo(tester.getRect(_previous).left));
    final tokens = FrostThemeTokens.of(tester.element(status));
    expect(tester.widget<Text>(status).style!.color, tokens.textSecondary);
    expect(tester.widget<Text>(status).style!.fontFeatures, contains(const FontFeature.tabularFigures()));

    var node = tester.getSemantics(find.ancestor(of: status, matching: find.byType(Semantics)).first);
    expect(node.label, '3/7');
    expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);

    await tester.pumpWidget(_field(controller, focus, '4/7'));
    await tester.pumpAndSettle();
    node = tester.getSemantics(find.ancestor(of: find.text('4/7'), matching: find.byType(Semantics)).first);
    expect(node.label, '4/7');
    expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
    semantics.dispose();
  });

  testWidgets('a narrow find field drops the status before its actions', (tester) async {
    final controller = TextEditingController(text: 'error'), focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(_field(controller, focus, '12/345', width: 150));
    focus.requestFocus();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final status = tester.getRect(find.text('12/345'));
    expect(tester.getRect(_previous).width, greaterThan(0));
    expect(status.width == 0 || status.right <= tester.getRect(_previous).left, isTrue);
  });
}
