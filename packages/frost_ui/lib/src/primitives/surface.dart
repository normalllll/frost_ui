import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/_ambient_material.dart';
import '../foundation/_glass_material.dart';
import '../foundation/_media_contrast.dart';
import '../foundation/_premultiplied_lerp.dart';
import '../foundation/density.dart';
import '../foundation/metrics.dart';
import '../foundation/scope.dart';
import '../foundation/tokens.dart';
import '../motion/_material_reveal.dart';
import '../surface/_backdrop_veil.dart';
import '../surface/_window_background.dart';
import '../surface/ambient_backdrop.dart';
import '_on_media_chrome_scope.dart';
import '_page_outline.dart';
import '_shape_fill.dart';
import '_surface_geometry.dart';
import 'keyline.dart';

enum FrostSurfaceRole {
  chrome,
  panel,
  glassPanel,
  overlay,
  reading,
  base,
  sheet,
  module,

  /// Dark media controls in either page theme. Uses onMediaScrim/onMediaInk,
  /// chrome blur/reveal, and an opaque scrim with reduced transparency.
  /// Place onMedia icon buttons inside; no page-theme colour override is made.
  onMediaChrome,
}

/// The local surface after transparency preferences and composition.
class FrostSurfaceScope extends InheritedWidget {
  const FrostSurfaceScope({required this.isGlass, required this.background, required super.child, super.key});
  final bool isGlass;
  final Color background;
  static FrostSurfaceScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostSurfaceScope>();
  @override
  bool updateShouldNotify(FrostSurfaceScope oldWidget) => isGlass != oldWidget.isGlass || background != oldWidget.background;
}

/// Makes the popovers, menus, sheets and dialogs opened from inside it
/// opaque, so content beneath them never shows through their controls. The
/// page's own surfaces keep their material. For a page whose content reads
/// poorly under glass, such as dense body text.
class FrostSolidMaterial extends InheritedTheme {
  const FrostSolidMaterial({required super.child, super.key});

  /// Whether overlay material at [context] is solid.
  static bool _applies(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostSolidMaterial>() != null;

  @override
  Widget wrap(BuildContext context, Widget child) => FrostSolidMaterial(child: child);

  @override
  bool updateShouldNotify(FrostSolidMaterial oldWidget) => false;
}

enum FrostSurfaceEdge { material, none }

/// The side where a surface continues straight into a neighbouring one, the
/// two reading as one panel (a pinned header above its tab bar). That side
/// has square corners, no edge line and casts no shadow onto the other.
enum FrostSurfaceJoin { none, above, below }

/// A bounded material layer. Blur is confined to this surface, never to an
/// entire scrolling list or an opaque page background.
class FrostSurface extends StatefulWidget {
  const FrostSurface({
    required this.role,
    required this.child,
    this.borderRadius,
    this.edge = FrostSurfaceEdge.material,
    this.elevated = true,
    this.join = FrostSurfaceJoin.none,
    super.key,
  });

  final FrostSurfaceRole role;
  final Widget child;

  /// Zero radius on onMediaChrome denotes a continuous media band and omits
  /// the rim, highlight and shadow. Rounded media cards retain their edges.
  final BorderRadiusGeometry? borderRadius;
  final FrostSurfaceEdge edge;

  /// Chrome stacked directly above another chrome layer omits its shadow so
  /// the two read as one bar.
  final bool elevated;
  final FrostSurfaceJoin join;

  @override
  State<FrostSurface> createState() => _FrostSurfaceState();
}

class _FrostSurfaceState extends State<FrostSurface> with SingleTickerProviderStateMixin {
  // Theme, transparency and window-material changes can insert or remove
  // decoration wrappers. Retain the actual content rather than remounting
  // forms, focus nodes, scroll views or media beneath those paint changes.
  final _content = GlobalKey();

  // Chrome: 1 while registered media lies under this surface, which
  // then takes the black/white-safe fill instead of the content model's.
  AnimationController? _mediaCover;
  ValueListenable<List<Rect>>? _mediaRects;
  bool _mediaCheckScheduled = false;
  double _mediaTarget = 0;

  void _watchMedia(ValueListenable<List<Rect>>? rects) {
    if (identical(rects, _mediaRects)) return;
    _mediaRects?.removeListener(_checkMedia);
    _mediaRects = rects?..addListener(_checkMedia);
  }

  // Window-level fills follow the ambient art's fade frame by frame.
  ValueListenable<Object?>? _windowFade;
  void _watchWindowFade(ValueListenable<Object?>? fade) {
    if (identical(fade, _windowFade)) return;
    _windowFade?.removeListener(_windowFaded);
    _windowFade = fade?..addListener(_windowFaded);
  }

  void _windowFaded() => setState(() {});

  void _scheduleMediaCheck() {
    if (_mediaCheckScheduled) return;
    _mediaCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mediaCheckScheduled = false;
      _checkMedia();
    });
  }

  void _checkMedia() {
    final rects = _mediaRects;
    if (!mounted || rects == null) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final own = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
    final covered = rects.value.any((media) {
      final overlap = own.intersect(media);
      return overlap.width > 0 && overlap.height > 0;
    });
    final controller = _mediaCover ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 200))..addListener(() => setState(() {}));
    final target = covered ? 1.0 : 0.0;
    if (target == _mediaTarget && (controller.isAnimating || controller.value == target)) return;
    _mediaTarget = target;
    // Rising is immediate: [FrostChromeMediaGuard] already painted the safe
    // fill in the frame the media arrived. Only the fall eases.
    if (covered || MediaQuery.disableAnimationsOf(context)) {
      controller.stop();
      controller.value = target;
    } else {
      controller.animateTo(target, curve: Curves.easeInOut);
    }
  }

  @override
  void dispose() {
    _mediaRects?.removeListener(_checkMedia);
    _windowFade?.removeListener(_windowFaded);
    _mediaCover?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.role, join = widget.join;
    final mediaChrome = role == FrostSurfaceRole.onMediaChrome;
    // A square media surface is a continuous band, not a floating card.
    // Its rim and shadow would draw a spurious line across the media.
    final mediaBand = mediaChrome && frostSurfaceRadius(widget).resolve(Directionality.of(context)) == BorderRadius.zero;
    final edge = mediaBand ? FrostSurfaceEdge.none : widget.edge;
    final elevated = !mediaBand && widget.elevated;
    final contentSheet = role == FrostSurfaceRole.panel && identical(FrostPageOutline.maybeOf(context)?.sheet, widget);
    final child = KeyedSubtree(key: _content, child: widget.child);
    final tokens = FrostThemeTokens.of(context);
    final reveal = FrostMaterialRevealScope.maybeOf(context);
    final ownsReveal = reveal != null && !reveal.claimed;
    final materialProgress = ownsReveal ? reveal.progress : 1.0;
    Widget revealContent(Widget content) => ownsReveal ? reveal.consume(context, content) : content;
    final highContrast = MediaQuery.highContrastOf(context);
    final solid =
        FrostScope.solidSurfaces(context) ||
        (widget.role == FrostSurfaceRole.overlay || widget.role == FrostSurfaceRole.sheet) && FrostSolidMaterial._applies(context);
    final translucentWindow = frostHasTranslucentWindowBase(context);
    _watchWindowFade(FrostWindowBackgroundScope.maybeOf(context)?.fade);
    final actualWindow = frostWindowBackgroundOf(context, tokens);
    final behind = FrostSurfaceScope.maybeOf(context)?.background ?? actualWindow ?? tokens.canvas;
    final radius = frostSurfaceRadius(widget);
    final continuous = FrostScope.configOf(context).continuousCorners && join == FrostSurfaceJoin.none;
    // While ambient art fades in or out, window-level fills move between the
    // opaque base and the translucent one with the glow.
    final windowWeight = frostWindowBaseWeight(context);
    // A system material (Mica, acrylic) is the platform's: the window base and
    // the content sheet lay nothing over it and show it as it is; only cards
    // and selected items rise above it.
    final systemMaterial = frostShowsSystemMaterial(context);
    if (role == FrostSurfaceRole.base) {
      // The window base, behind the sidebar and the title row, sits one
      // fillSubtle step from the window material towards the ink in both
      // themes: darker than the white content sheet in light, lighter than the
      // dark content sheet in dark. The step lies over the opaque base or
      // ambient art, so the two layers stay apart with or without a glow.
      final lift = systemMaterial ? tokens.fillSubtle.withValues(alpha: 0) : tokens.fillSubtle;
      final step = ColoredBox(color: lift.withValues(alpha: lift.a * materialProgress));
      final translucent = translucentWindow && windowWeight >= 1;
      final material = translucent ? behind : Color.lerp(tokens.canvas, behind, windowWeight)!;
      return FrostSurfaceScope(
        isGlass: false,
        background: Color.alphaBlend(lift, material),
        child: FrostSurfaceGeometry(
          radius: radius,
          continuous: continuous,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              if (!translucent)
                Positioned.fill(
                  child: context.findAncestorWidgetOfExactType<FrostAmbientBackdropHost>() == null
                      ? FrostWindowBaseMesh(opacity: materialProgress)
                      : FrostContentFade(opacity: materialProgress, child: const FrostAmbientBackdrop()),
                ),
              Positioned.fill(child: step),
              revealContent(child),
            ],
          ),
        ),
      );
    }
    OutlinedBorder shapeFor([BorderSide side = BorderSide.none]) =>
        continuous ? RoundedSuperellipseBorder(borderRadius: radius, side: side) : RoundedRectangleBorder(borderRadius: radius, side: side);
    // Panel and card layers tint a shared ambient or system backdrop without
    // another blur.
    // In the dark theme the content sheet (the panel the shell marks
    // as its sheet) is the window's darkest layer, never lighter than the window
    // base beside it: artwork and long reading read best on it, and a lighter
    // grey over that area looks washed out. Over ambient art its layer
    // darkens instead of lifting, which already gives light ink more contrast
    // than the window it covers. Over a system material the sheet, in either
    // theme, lays nothing.
    final darkContent = contentSheet && tokens.isDark;
    final referenceFill = switch (role) {
      FrostSurfaceRole.panel when contentSheet && systemMaterial => tokens.canvas.withValues(alpha: 0),
      FrostSurfaceRole.panel when translucentWindow && darkContent => frostDarkContentLayer(tokens.canvas, actualWindow, lift: tokens.fillSubtle),
      FrostSurfaceRole.panel when translucentWindow => frostWindowLayerFill(tokens.isDark),
      FrostSurfaceRole.module when translucentWindow => frostWindowCardFill(tokens.isDark),
      _ => null,
    };
    final windowFill = referenceFill == null || actualWindow == null || darkContent
        ? referenceFill
        : frostReadableWindowFill(tokens, referenceFill, behind, tokens.textSecondary);
    final opaqueFill = switch (role) {
      FrostSurfaceRole.glassPanel || FrostSurfaceRole.overlay => tokens.surfaceRaised,
      FrostSurfaceRole.module => _moduleFill(tokens, behind),
      // Sidebar touch pages share the canvas used by bottom navigation,
      // keeping light groups visibly above their page as well.
      FrostSurfaceRole.panel when darkContent || contentSheet && !FrostDensity.of(context).usesPointer => tokens.canvas,
      FrostSurfaceRole.onMediaChrome => frostOnMediaChromeBase(tokens),
      _ => tokens.surface,
    };
    final surfaceColor = windowFill == null ? opaqueFill : frostLerpColorPremultiplied(opaqueFill, windowFill, windowWeight)!;
    // A nested light panel must not reset a lifted module to a darker base.
    // Compare the composed fill so the same rule covers an actual translucent
    // window.
    final color = role == FrostSurfaceRole.panel && !darkContent && Color.alphaBlend(surfaceColor, behind).computeLuminance() < behind.computeLuminance()
        ? (tokens.surfaceRaised.computeLuminance() >= behind.computeLuminance() ? tokens.surfaceRaised : behind)
        : surfaceColor;
    final glass = mediaChrome || role == FrostSurfaceRole.chrome || role == FrostSurfaceRole.glassPanel || role == FrostSurfaceRole.overlay;
    final baseAlpha =
        (windowFill == null ? null : surfaceColor.a) ??
        (mediaChrome
            ? frostOnMediaChromeOpacity(tokens)
            : glass
            ? frostGlassFillOpacity(color, tokens.textPrimary, tokens.isDark)
            : 1.0);
    final targetSigma = solid
        ? 0.0
        : switch (role) {
            FrostSurfaceRole.chrome || FrostSurfaceRole.onMediaChrome => 18.0,
            FrostSurfaceRole.glassPanel => 14.0,
            FrostSurfaceRole.overlay => 24.0,
            _ => 0.0,
          };
    // Nested sampling still follows the deferred 0-to-target blur, with no
    // sampler below a content opacity layer. The outer reveal keeps its
    // static sigma and fades the filtered contribution, not the blur radius.
    final blurFactor = FrostContentRevealScope.blurFactorOf(context);
    final sigma = targetSigma * blurFactor;
    // Unblurred chrome needs a heavier fill than blurred chrome. While a route
    // turns its blur on or off the fill moves with the blur, so the band never
    // jumps between the two in one frame.
    final unblurredAlpha = role == FrostSurfaceRole.chrome ? frostChromeFillOpacity(color, baseAlpha, 0) : baseAlpha;
    var alpha = role == FrostSurfaceRole.chrome && targetSigma > 0
        ? frostChromeFillOpacity(color, baseAlpha, targetSigma, secondary: tokens.textSecondary, dark: tokens.isDark)
        : unblurredAlpha;
    // Blurred chrome under an ambient host solves against the Frost content
    // it can show, and returns to the black/white-safe alpha over registered
    // media. Without a host media cannot be seen, so the safe alpha stays.
    final mediaScope = role == FrostSurfaceRole.chrome && sigma > 0 ? FrostAmbientCardScope.scopeOf(context) : null;
    final modelled = mediaScope?.media != null;
    _watchMedia(mediaScope?.mediaRects);
    var mediaSafe = alpha;
    if (modelled) {
      final content = frostChromeModelFillOpacity(
        color,
        frostChromeContentBackdrops(tokens, actualWindow),
        primary: tokens.textPrimary,
        secondary: tokens.textSecondary,
        dark: tokens.isDark,
      );
      alpha = lerpDouble(content, alpha, _mediaCover?.value ?? 0)!;
      if (_mediaRects != null) _scheduleMediaCheck();
    }
    if (role == FrostSurfaceRole.chrome && targetSigma > 0 && blurFactor < 1) {
      alpha = lerpDouble(unblurredAlpha, alpha, blurFactor)!;
      mediaSafe = lerpDouble(unblurredAlpha, mediaSafe, blurFactor)!;
    }
    // Raised dark fills stay close to the page. One shared hairline and
    // two shadows establish elevation in both glass and opaque rendering.
    final separatesRaised =
        role == FrostSurfaceRole.glassPanel || edge == FrostSurfaceEdge.material && (role == FrostSurfaceRole.overlay || role == FrostSurfaceRole.sheet);
    // With reduced transparency the opaque fill already sets a panel apart,
    // so its edge is a soft 1px line, not a full-strength one; only high
    // contrast keeps a strong 1.5px outline.
    final targetBorderColor = mediaBand || role == FrostSurfaceRole.module
        ? null
        : highContrast
        ? (mediaChrome ? tokens.onMediaInk : tokens.textSecondary)
        : separatesRaised
        ? tokens.edgeHairline
        : edge == FrostSurfaceEdge.none
        ? null
        : switch (role) {
            FrostSurfaceRole.onMediaChrome => solid ? tokens.onMediaInk.withValues(alpha: tokens.edgeHairline.a) : null,
            FrostSurfaceRole.chrome || FrostSurfaceRole.glassPanel => solid ? tokens.panelEdge : null,
            FrostSurfaceRole.overlay => solid ? tokens.line : tokens.edgeHairline,
            FrostSurfaceRole.sheet => tokens.edgeHairline,
            // A hairline crisps the edge where the dark content sheet meets the
            // lighter base.
            FrostSurfaceRole.panel => darkContent ? tokens.edgeHairline : null,
            FrostSurfaceRole.reading || FrostSurfaceRole.base || FrostSurfaceRole.module => null,
          };
    final borderColor = targetBorderColor?.withValues(alpha: targetBorderColor.a * materialProgress);
    // The upper piece of a joined panel would shade the lower one. Over a
    // system material a soft shadow turns into a light band, so raised layers
    // stand apart by their fill and edge alone.
    final targetShadow = !elevated || join == FrostSurfaceJoin.below || systemMaterial
        ? const <BoxShadow>[]
        : switch (role) {
            FrostSurfaceRole.chrome ||
            FrostSurfaceRole.onMediaChrome ||
            FrostSurfaceRole.glassPanel ||
            FrostSurfaceRole.overlay ||
            FrostSurfaceRole.sheet => [...tokens.shadowAmbient, ...tokens.shadowContact],
            _ => const <BoxShadow>[],
          };

    final shadow = [for (final value in targetShadow) value.copyWith(color: value.color.withValues(alpha: value.color.a * materialProgress))];
    final highlight =
        (mediaChrome || role == FrostSurfaceRole.chrome || role == FrostSurfaceRole.glassPanel) &&
        edge == FrostSurfaceEdge.material &&
        !solid &&
        !separatesRaised;
    final borderWidth = role == FrostSurfaceRole.sheet
        ? 1 / MediaQuery.devicePixelRatioOf(context)
        : highContrast
        ? 1.5
        : 1 / MediaQuery.devicePixelRatioOf(context);
    final highlightWidth = 1 / MediaQuery.devicePixelRatioOf(context);
    final highlightColor = tokens.edgeHighlight.withValues(alpha: tokens.edgeHighlight.a * materialProgress);
    Widget scopedChild = child;
    if (const {FrostSurfaceRole.sheet, FrostSurfaceRole.module, FrostSurfaceRole.panel, FrostSurfaceRole.glassPanel}.contains(role)) {
      // Surface owns no padding. Composed containers provide their own nested
      // content keyline when they add padding.
      scopedChild = FrostKeyline(
        leadingRoom: 0,
        trailingRoom: 0,
        edgeDistanceStart: 0,
        edgeDistanceEnd: 0,
        insideContainer: true,
        contentStart: 0,
        child: scopedChild,
      );
    }
    scopedChild = revealContent(scopedChild);
    if (role == FrostSurfaceRole.sheet && tokens.isDark) {
      scopedChild = Stack(
        fit: StackFit.passthrough,
        children: [
          scopedChild,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 1 / MediaQuery.devicePixelRatioOf(context),
            child: IgnorePointer(child: ColoredBox(color: highlightColor)),
          ),
        ],
      );
    }
    Widget inner = Material(
      type: MaterialType.transparency,
      child: mediaChrome
          ? FrostOnMediaChromeScope(
              child: DefaultTextStyle.merge(
                style: TextStyle(color: tokens.onMediaInk),
                child: IconTheme.merge(
                  data: IconThemeData(color: tokens.onMediaInk),
                  child: scopedChild,
                ),
              ),
            )
          : frostWithoutOnMediaChrome(scopedChild),
    );
    if (mediaScope?.media case final media? when !solid) {
      inner = FrostChromeMediaGuard(
        registry: media,
        color: color,
        fillAlpha: alpha * materialProgress,
        safeAlpha: mediaSafe * materialProgress,
        onCovered: _scheduleMediaCheck,
        child: RepaintBoundary(child: inner),
      );
    }
    final targetFill = color.withValues(alpha: solid ? 1 : alpha);
    final fill = targetFill.withValues(alpha: targetFill.a * materialProgress);
    // A joined surface leaves its edge lines open on the joined side, and the
    // content sheet draws its edge only where it meets the window base, on
    // its top and start sides; a box border can do neither. Other surfaces
    // use plain borders.
    Widget decorate(Color fill, Widget body) {
      if (join != FrostSurfaceJoin.none || contentSheet) {
        final strokes = [if (borderColor != null) (color: borderColor, width: borderWidth), if (highlight) (color: highlightColor, width: highlightWidth)];
        final resolved = radius.resolve(Directionality.of(context));
        return DecoratedBox(
          decoration: BoxDecoration(color: fill, borderRadius: radius),
          child: CustomPaint(
            foregroundPainter: contentSheet
                ? _SheetEdgePainter(radius: resolved, rtl: Directionality.of(context) == TextDirection.rtl, strokes: strokes)
                : _JoinedEdgePainter(radius: resolved, join: join, strokes: strokes),
            child: body,
          ),
        );
      }
      final shape = shapeFor(borderColor == null ? BorderSide.none : BorderSide(color: borderColor, width: borderWidth));
      final rectangular = frostNeedsClippedFill(shape, Directionality.maybeOf(context) ?? TextDirection.ltr);
      Widget outlined = highlight
          ? DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: ShapeDecoration(
                shape: shapeFor(BorderSide(color: highlightColor, width: highlightWidth)),
              ),
              child: body,
            )
          : body;
      if (rectangular && borderColor != null) {
        outlined = DecoratedBox(
          decoration: ShapeDecoration(shape: shape),
          child: outlined,
        );
      }
      // The existing surface clip owns the outline; avoid Impeller's asymmetric fill.
      return DecoratedBox(
        decoration: rectangular ? BoxDecoration(color: fill) : ShapeDecoration(color: fill, shape: shape),
        child: outlined,
      );
    }

    final content = windowFill == null
        ? decorate(fill, inner)
        : TweenAnimationBuilder<Color?>(
            tween: FrostPremultipliedColorTween(end: fill),
            duration: FrostMotion.duration(context, FrostMotion.hover),
            curve: FrostMotion.hoverCurve,
            builder: (context, color, _) => decorate(color!, inner),
          );
    Widget layered = content;
    if (glass) {
      // The page is transparent where a system material shows through it.
      // Laid over that page, its blurred copy is transparent as well and
      // leaves the sharp original visible, so there the copy replaces the
      // page. A faded copy would then thin the page, so the reveal moves its
      // radius instead.
      final filter = sigma == 0
          ? ImageFilter.blur()
          : systemMaterial
          ? frostGlassFilter(sigma: sigma * materialProgress, opacity: 1)
          : frostGlassFilter(sigma: sigma, opacity: frostGlassFilterOpacity(materialProgress, alpha));
      final blendMode = systemMaterial ? BlendMode.src : BlendMode.srcOver;
      final enabled = sigma > 0 && materialProgress > 0;
      // Chrome bars under a group (a page's pinned header and the bottom
      // navigation) read the backdrop once between them. Where one lies over
      // another, the overlap shows the blurred page, not the bar below.
      layered = role == FrostSurfaceRole.chrome && BackdropGroup.of(context) != null
          ? BackdropFilter.grouped(filter: filter, blendMode: blendMode, enabled: enabled, child: content)
          : BackdropFilter(filter: filter, blendMode: blendMode, enabled: enabled, child: content);
    }
    Widget shaded = DecoratedBox(
      decoration: ShapeDecoration(shape: shapeFor(), shadows: shadow),
      child: continuous
          ? ClipRSuperellipse(borderRadius: radius, clipBehavior: Clip.antiAlias, child: layered)
          : ClipRRect(borderRadius: radius, clipBehavior: Clip.antiAlias, child: layered),
    );
    if (join == FrostSurfaceJoin.above && shadow.isNotEmpty) {
      // Keep the lower piece's shadow off the piece it continues from.
      shaded = ClipRect(
        clipper: const _BelowTopEdge(),
        child: FrostSurfaceGeometry(radius: radius, continuous: continuous, child: shaded),
      );
    }
    // Opaque raised surfaces keep the lower window glow beneath them.
    final cards = const {FrostSurfaceRole.module, FrostSurfaceRole.sheet, FrostSurfaceRole.reading}.contains(role)
        ? FrostAmbientCardScope.maybeOf(context)
        : null;
    if (cards != null) shaded = FrostAmbientCardRegistration(registry: cards, child: shaded);
    // Content on an opaque fill fades its edges into that fill; on glass or a
    // translucent or changing fill it masks them. A surface that paints nothing
    // leaves content on what lies behind it. A window layer over the window
    // backdrop says so, for a moving page to carry, while its edges keep the
    // mask.
    if (targetSigma > 0 || fill.a > 0 || windowFill != null) {
      shaded = FrostBackdropVeilScope(
        veil: targetSigma > 0
            ? null
            : windowFill != null
            // The content sheet rests on the window base's step as well; over a
            // system material the base has none.
            ? FrostBackdropVeil.windowLayer(
                contentSheet && !systemMaterial ? Color.alphaBlend(fill, tokens.fillSubtle.withValues(alpha: tokens.fillSubtle.a * materialProgress)) : fill,
                context.dependOnInheritedWidgetOfExactType<FrostBackdropVeilScope>()?.veil,
              )
            : fill.a >= 1
            ? FrostBackdropVeil.solid(fill)
            : null,
        child: shaded,
      );
    }
    return FrostSurfaceScope(
      // Semantic ink follows the target material, including deferred sampling.
      isGlass: targetSigma > 0,
      background: Color.alphaBlend(targetFill, behind),
      child: FrostGlassRegistration(
        enabled: targetSigma > 0,
        child: FrostSurfaceGeometry(radius: radius, continuous: continuous, child: shaded),
      ),
    );
  }
}

Color _moduleFill(FrostThemeTokens tokens, Color behind) {
  if (!tokens.isDark) {
    // A card stands apart from the page it sits on: a quiet grey card on a
    // white content page, a white card on a grey canvas page. The grey lies
    // between the palette's surface and canvas, nearer the canvas, so it reads
    // as a card rather than a hole and cool and warm palettes keep their tone.
    final grey = Color.lerp(tokens.surface, tokens.canvas, .6)!;
    return behind.computeLuminance() > grey.computeLuminance() ? grey : tokens.surfaceRaised;
  }
  // Lift the actual parent before applying the floor. An alpha-composited
  // parent can differ from surface even when both paint the same 8-bit RGB.
  final lifted = Color.alphaBlend(tokens.fillSubtle, behind);
  return lifted.computeLuminance() < tokens.surface.computeLuminance() ? tokens.surface : lifted;
}

/// A joined surface's edge lines, drawn just inside its outline and left
/// open on the joined side, so two pieces meet without a line between them.
class _JoinedEdgePainter extends CustomPainter {
  const _JoinedEdgePainter({required this.radius, required this.strokes, required this.join});

  final BorderRadius radius;
  final List<({Color color, double width})> strokes;
  final FrostSurfaceJoin join;

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      final inset = stroke.width / 2;
      final outline = radius.toRRect(Offset.zero & size).deflate(inset);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke.width
        ..color = stroke.color;
      canvas.drawPath(_openPath(outline), paint);
    }
  }

  Path _openPath(RRect outline) {
    // Joined sides have square corners, so the open side is a straight edge
    // between the two side lines.
    final (from, to) = join == FrostSurfaceJoin.below ? (outline.bottom, outline.top) : (outline.top, outline.bottom);
    final corner = join == FrostSurfaceJoin.below ? outline.tlRadiusY : outline.blRadiusY;
    final towards = to > from ? 1.0 : -1.0;
    return Path()
      ..moveTo(outline.left, from)
      ..lineTo(outline.left, to - towards * corner)
      ..arcToPoint(Offset(outline.left + corner, to), radius: Radius.circular(corner), clockwise: towards < 0)
      ..lineTo(outline.right - corner, to)
      ..arcToPoint(Offset(outline.right, to - towards * corner), radius: Radius.circular(corner), clockwise: towards < 0)
      ..lineTo(outline.right, from);
  }

  @override
  bool shouldRepaint(_JoinedEdgePainter oldDelegate) => radius != oldDelegate.radius || strokes != oldDelegate.strokes || join != oldDelegate.join;
}

/// The content sheet's edge: up its start side from the window's bottom
/// border, around its rounded top-start corner and along its top to the
/// window's end border.
class _SheetEdgePainter extends CustomPainter {
  const _SheetEdgePainter({required this.radius, required this.rtl, required this.strokes});

  final BorderRadius radius;
  final bool rtl;
  final List<({Color color, double width})> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      final inset = stroke.width / 2;
      final corner = rtl ? radius.topRight.x : radius.topLeft.x;
      final side = rtl ? size.width - inset : inset, away = rtl ? -1.0 : 1.0;
      final path = Path()
        ..moveTo(side, size.height)
        ..lineTo(side, inset + corner)
        ..arcToPoint(Offset(side + away * corner, inset), radius: Radius.circular(corner), clockwise: !rtl)
        ..lineTo(rtl ? 0 : size.width, inset);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke.width
          ..color = stroke.color,
      );
    }
  }

  @override
  bool shouldRepaint(_SheetEdgePainter oldDelegate) => radius != oldDelegate.radius || rtl != oldDelegate.rtl || strokes != oldDelegate.strokes;
}

class _BelowTopEdge extends CustomClipper<Rect> {
  const _BelowTopEdge();

  // Generous room for the shadow's blur on the other three sides.
  static const _shadowRoom = 64.0;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-_shadowRoom, 0, size.width + _shadowRoom, size.height + _shadowRoom);

  @override
  bool shouldReclip(_BelowTopEdge oldClipper) => false;
}
