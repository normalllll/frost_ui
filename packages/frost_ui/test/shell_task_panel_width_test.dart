import 'package:flutter_test/flutter_test.dart';
import 'package:frost_ui/frost_ui.dart';
import 'package:frost_ui/src/overlays/_popover_surface.dart' show frostPopoverContentInset;
import 'package:material_ui/material_ui.dart';

import 'shell_task_entry_sidebar_test.dart' as sidebar;
import 'shell_task_panel_test.dart' show openPanel, panelSurface, phone, pumpPhone, shell;
import 'support.dart';

const _detail = 'Missing 2 files: 2 CurseForge files cannot be downloaded by other apps and must be downloaded by hand · Sky Factory';

FrostShellTaskPanel _panel({double? width, String detail = _detail}) => FrostShellTaskPanel(
  title: 'Downloads',
  width: width,
  builder: (context) => FrostTaskRow(title: 'Importing a pack', status: FrostTaskStatus.failed, detail: detail),
);

Future<double> _sidebarRowWidth(WidgetTester tester, FrostShellTaskPanel panel) async {
  sidebar.viewport(tester, const Size(1147, 717));
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    frostTestApp(
      sidebar.shell(
        taskEntry: FrostShellTaskEntry(
          builder: (context, placement) => FrostShellTaskButton(icon: testIcons.image, label: 'Downloads', badge: 1, onPressed: null),
          panel: panel,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(sidebar.entry);
  await tester.pumpAndSettle();
  return tester.getSize(find.byType(FrostTaskRow)).width;
}

void main() {
  testWidgets('a task panel with a width opens at that width from the sidebar, whatever its content', (tester) async {
    for (final detail in [_detail, 'Done']) {
      expect(await _sidebarRowWidth(tester, _panel(width: 440, detail: detail)), 440 - 2 * frostPopoverContentInset);
    }
  });

  testWidgets('a floating task panel takes its width where the window has room and yields to a narrow one', (tester) async {
    phone(tester, const Size(700, 900));
    await pumpPhone(tester, shell(taskPanel: _panel(width: 400)));
    await openPanel(tester);
    expect(tester.getSize(panelSurface).width, 400);

    await tester.pumpWidget(const SizedBox());
    await pumpPhone(tester, shell(taskPanel: _panel()));
    await openPanel(tester);
    expect(tester.getSize(panelSurface).width, 320);

    await tester.pumpWidget(const SizedBox());
    phone(tester);
    await pumpPhone(tester, shell(taskPanel: _panel(width: 400)));
    await openPanel(tester);
    expect(tester.getSize(panelSurface).width, lessThan(390));
  });
}
