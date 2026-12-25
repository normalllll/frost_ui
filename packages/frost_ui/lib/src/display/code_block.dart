import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show SelectableText;

import '../controls/_copy_feedback.dart';
import '../feedback/_skeleton_geometry.dart';
import '../foundation/radius.dart';
import '../foundation/spacing.dart';
import '../foundation/tokens.dart';
import '../foundation/typography.dart';
import '../primitives/_local_scroll_view.dart';
import '../primitives/_text_selection_chrome.dart';

/// Diagnostic prose can wrap while source listings retain their original lines.
/// Wrapping uses the engine's line breaking, without inserting copy/semantics data.
enum FrostCodeWrap { none, anywhere }

// Source code has a fixed inset; the copy action owns a separate end column.
const _codeInset = 12.0;

class FrostCodeBlock extends StatelessWidget {
  const FrostCodeBlock({required this.text, this.copyable = true, this.wrap = FrostCodeWrap.none, super.key});
  final String text;
  final bool copyable;

  /// None retains horizontally scrollable source lines. Anywhere wraps within
  /// the text column, including long identifiers, and preserves the raw string.
  final FrostCodeWrap wrap;

  TextStyle _style(BuildContext context) =>
      FrostTypography.of(context).style(FrostTextRole.callout, tabular: true, monospace: true).copyWith(color: FrostThemeTokens.of(context).textPrimary);

  Widget _text(BuildContext context) => FrostSkeletonText(
    child: FrostLocalTextStorage(
      child: SelectableText(text, selectionControls: frostTextSelectionControls, contextMenuBuilder: frostTextSelectionMenu, style: _style(context)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final source = wrap == FrostCodeWrap.anywhere ? _text(context) : FrostLocalScrollView(child: _text(context));
    return FrostCopyFeedback(
      text: text,
      enabled: copyable,
      builder: (context, copied, copy) => DecoratedBox(
        decoration: ShapeDecoration(color: FrostThemeTokens.of(context).fillSubtle, shape: FrostRadius.shape(context, FrostRadius.md)),
        child: copyable
            ? _CodeBlockLayout(
                firstLineHeight: _firstLineHeight(context),
                textDirection: Directionality.of(context),
                children: [
                  source,
                  FrostCopyFeedbackButton(copied: copied, onCopy: copy),
                ],
              )
            : Padding(padding: const EdgeInsets.all(_codeInset), child: source),
      ),
    );
  }

  double _firstLineHeight(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: ' ', style: _style(context)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final height = painter.preferredLineHeight;
    painter.dispose();
    return height;
  }
}

/// Lays the source out at the block's inset and centres the copy button on the
/// first line. The button may reach into the inset instead of growing the
/// block, so a one-line block is as tall as its line plus the inset.
class _CodeBlockLayout extends MultiChildRenderObjectWidget {
  const _CodeBlockLayout({required this.firstLineHeight, required this.textDirection, required super.children});
  final double firstLineHeight;
  final TextDirection textDirection;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCodeBlockLayout(firstLineHeight, textDirection);

  @override
  void updateRenderObject(BuildContext context, _RenderCodeBlockLayout renderObject) => renderObject
    ..firstLineHeight = firstLineHeight
    ..textDirection = textDirection;
}

class _CodeBlockParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderCodeBlockLayout extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _CodeBlockParentData>, RenderBoxContainerDefaultsMixin<RenderBox, _CodeBlockParentData> {
  _RenderCodeBlockLayout(this._firstLineHeight, this._textDirection);

  double _firstLineHeight;
  set firstLineHeight(double value) {
    if (value == _firstLineHeight) return;
    _firstLineHeight = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CodeBlockParentData) child.parentData = _CodeBlockParentData();
  }

  RenderBox get _source => firstChild!;
  RenderBox get _button => lastChild!;

  @override
  void performLayout() {
    _button.layout(const BoxConstraints(), parentUsesSize: true);
    final button = _button.size;
    final reserved = button.width + FrostGap.related;
    final maxWidth = math.max(0.0, constraints.maxWidth - 2 * _codeInset - reserved);
    _source.layout(BoxConstraints(maxWidth: maxWidth), parentUsesSize: true);
    final source = _source.size;
    // A button taller than the line and both insets still fits inside the block.
    final height = math.max(source.height + 2 * _codeInset, button.height);
    size = constraints.constrain(Size(constraints.hasBoundedWidth ? constraints.maxWidth : source.width + reserved + 2 * _codeInset, height));
    final buttonTop = (_codeInset + _firstLineHeight / 2 - button.height / 2).clamp(0.0, math.max(0.0, size.height - button.height)).toDouble();
    final ltr = _textDirection == TextDirection.ltr;
    (_source.parentData! as _CodeBlockParentData).offset = Offset(ltr ? _codeInset : size.width - _codeInset - source.width, _codeInset);
    (_button.parentData! as _CodeBlockParentData).offset = Offset(ltr ? size.width - _codeInset - button.width : _codeInset, buttonTop);
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      _source.getMinIntrinsicWidth(height) + _button.getMinIntrinsicWidth(height) + FrostGap.related + 2 * _codeInset;
  @override
  double computeMaxIntrinsicWidth(double height) =>
      _source.getMaxIntrinsicWidth(height) + _button.getMaxIntrinsicWidth(height) + FrostGap.related + 2 * _codeInset;
  @override
  double computeMinIntrinsicHeight(double width) => _intrinsicHeight(width, min: true);
  @override
  double computeMaxIntrinsicHeight(double width) => _intrinsicHeight(width, min: false);

  double _intrinsicHeight(double width, {required bool min}) {
    final buttonWidth = _button.getMaxIntrinsicWidth(double.infinity);
    final sourceWidth = math.max(0.0, width - 2 * _codeInset - buttonWidth - FrostGap.related);
    final source = min ? _source.getMinIntrinsicHeight(sourceWidth) : _source.getMaxIntrinsicHeight(sourceWidth);
    final button = min ? _button.getMinIntrinsicHeight(buttonWidth) : _button.getMaxIntrinsicHeight(buttonWidth);
    return math.max(source + 2 * _codeInset, button);
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}
