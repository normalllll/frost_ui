import 'package:flutter/widgets.dart';

import '../primitives/text.dart';
import '_shell_page_title.dart';

/// Names a page whose header has no title, because the content names it: a
/// video, a post, a root page with tabs. Wrap the whole page in it.
///
/// The title row of the enclosing [FrostShell] shows [name] while the page is
/// the visible one and no [FrostPageHeader] inside [child] gives a title; a
/// header's title takes its place for as long as the header has one. It draws
/// nothing in the page, and does nothing where the row shows no page titles.
class FrostShellPageName extends StatefulWidget {
  const FrostShellPageName({required this.name, required this.child, super.key});

  final String name;
  final Widget child;

  @override
  State<FrostShellPageName> createState() => _FrostShellPageNameState();
}

class _FrostShellPageNameState extends State<FrostShellPageName> {
  FrostShellPageTitle? _titleRow;
  late Widget _title = FrostText(widget.name);

  @override
  void didUpdateWidget(FrostShellPageName oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.name != oldWidget.name) _title = FrostText(widget.name);
  }

  @override
  void dispose() {
    _titleRow?.release(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final titleRow = FrostShellPageTitleScope.maybeOf(context);
    if (!identical(titleRow, _titleRow)) _titleRow?.release(this);
    _titleRow = titleRow;
    if (titleRow != null && titleRow.pageVisible(context) && !FrostShellPageTitle.pageLeaving(context)) {
      titleRow.claim(this, _title, within: FrostShellPageNameScope.maybeOf(context), spoken: true);
    } else {
      titleRow?.release(this);
    }
    return FrostShellPageNameScope(owner: this, child: widget.child);
  }
}
