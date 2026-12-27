part of 'components.dart';

/// Runtime gate and loader for the Impeller Metal Liquid Glass engine.
abstract final class LiquidGlass {
  /// Active on iOS 26+ (when [SystemGlass.enabled] is true) or legacy iOS when
  /// the user opted into glass style, outside [PlainUiScope] and reader HUD
  /// [GlassControlScope].
  static bool active(BuildContext context) =>
      (SystemGlass.enabled ||
          (App.isIOS && appdata.settings['ui_style'] == 'glass')) &&
      !PlainUiScope.active(context) &&
      !GlassControlScope.isolated(context);
}

abstract final class LiquidGlassShader {
  static ui.FragmentProgram? _program;
  static Future<void>? _loading;

  static bool get ready =>
      _program != null && ui.ImageFilter.isShaderFilterSupported;

  static Future<void> ensureLoaded() {
    if (_program != null) return Future.value();
    return _loading ??= () async {
      try {
        _program = await ui.FragmentProgram.fromAsset(
          'shaders/liquid_glass.frag',
        );
      } catch (error) {
        debugPrint('LiquidGlassShader fallback to blur: $error');
      } finally {
        _loading = null;
      }
    }();
  }

  static ui.FragmentShader? createShader() => _program?.fragmentShader();
}

enum LiquidGlassVariant {
  /// Standard iOS 26 `.glass` button, search bar, or toolbar capsule.
  regular,

  /// Ultra-clear floating optical lens (segmented thumb, circular FABs).
  clear,

  /// iOS 26 `.glassProminent` luminous tinted crystal primary control.
  prominent,

  /// Lightweight specular bevel surface for dense scrolling grids/tiles
  /// (no per-cell BackdropFilter pass, keeps 120fps scrolling).
  subtle,
}

/// One Liquid Glass body rendered inside Flutter's single Metal compositor:
/// - On Impeller (iOS), runs `shaders/liquid_glass.frag` via `ImageFilter.shader`
///   for true convex bezel refraction, chromatic dispersion, Fresnel specular
///   rim, and interactive touch illumination.
/// - On non-Impeller backends (Skia / widget tests), renders frosted
///   `BackdropFilter` blur + directional Fresnel rim + cutout ambient shadow.
/// - Zero `UiKitView` hybrid composition, zero dialog/sheet occlusion black holes.
class LiquidGlassSurface extends StatefulWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.capsule = false,
    this.variant = LiquidGlassVariant.regular,
    this.tint,
    this.shadow = true,
    this.grouped = false,
    this.press = 0.0,
    this.touchGlobal,
    this.padding,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final bool capsule;
  final LiquidGlassVariant variant;
  final Color? tint;
  final bool shadow;
  final bool grouped;
  final double press;
  final Offset? touchGlobal;
  final EdgeInsetsGeometry? padding;

  @override
  State<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends State<LiquidGlassSurface> {
  Rect? _screenRect;
  bool _measureScheduled = false;
  ScrollPosition? _scrollPosition;

  bool get _wantsShader =>
      widget.variant != LiquidGlassVariant.subtle && LiquidGlassShader.ready;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncScrollListener();
  }

  @override
  void didUpdateWidget(covariant LiquidGlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.variant != widget.variant) {
      _syncScrollListener();
    }
    if (_wantsShader) _scheduleMeasure();
  }

  void _syncScrollListener() {
    final next = _wantsShader ? Scrollable.maybeOf(context)?.position : null;
    if (identical(next, _scrollPosition)) return;
    _scrollPosition?.removeListener(_onScroll);
    _scrollPosition = next;
    _scrollPosition?.addListener(_onScroll);
  }

  void _onScroll() {
    if (mounted && _wantsShader) _scheduleMeasure();
  }

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback(_measure);
  }

  void _measure(Duration _) {
    _measureScheduled = false;
    if (!mounted) return;
    final render = context.findRenderObject();
    if (render is! RenderBox || !render.hasSize || !render.attached) return;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final origin = render.localToGlobal(Offset.zero);
    final size = render.size;
    if (!origin.dx.isFinite ||
        !origin.dy.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }
    final next = Rect.fromLTWH(
      origin.dx * dpr,
      origin.dy * dpr,
      size.width * dpr,
      size.height * dpr,
    );
    if (_screenRect == null ||
        (_screenRect!.left - next.left).abs() > 0.5 ||
        (_screenRect!.top - next.top).abs() > 0.5 ||
        (_screenRect!.width - next.width).abs() > 0.5 ||
        (_screenRect!.height - next.height).abs() > 0.5) {
      setState(() => _screenRect = next);
    }
  }

  @override
  void dispose() {
    _scrollPosition?.removeListener(_onScroll);
    _scrollPosition = null;
    super.dispose();
  }

  double _resolvedRadiusValue() {
    if (widget.capsule) return 999.0;
    return widget.borderRadius?.topLeft.x ?? 18.0;
  }

  Color _resolveFill(
    ColorScheme scheme,
    bool dark,
    bool highContrast,
    bool usingShader,
  ) {
    final accent = widget.tint ?? scheme.primary;
    if (highContrast) {
      return switch (widget.variant) {
        LiquidGlassVariant.prominent => accent.withValues(alpha: 0.96),
        _ => dark ? const Color(0xEC26262C) : const Color(0xF0FFFFFF),
      };
    }
    return switch (widget.variant) {
      LiquidGlassVariant.regular =>
        dark
            ? (widget.tint != null
                  ? widget.tint!.withValues(alpha: usingShader ? 0.36 : 0.48)
                  : Color.fromRGBO(38, 38, 46, usingShader ? 0.44 : 0.66))
            : (widget.tint != null
                  ? widget.tint!.withValues(alpha: usingShader ? 0.24 : 0.34)
                  : Color.fromRGBO(255, 255, 255, usingShader ? 0.46 : 0.72)),
      LiquidGlassVariant.clear =>
        dark
            ? Color.fromRGBO(255, 255, 255, usingShader ? 0.16 : 0.22)
            : Color.fromRGBO(255, 255, 255, usingShader ? 0.38 : 0.62),
      LiquidGlassVariant.prominent => accent.withValues(
        alpha: usingShader ? 0.80 : 0.88,
      ),
      LiquidGlassVariant.subtle =>
        dark
            ? (widget.tint != null
                  ? widget.tint!.withValues(alpha: 0.32)
                  : const Color(0x8826262E))
            : (widget.tint != null
                  ? widget.tint!.withValues(alpha: 0.22)
                  : const Color(0xB8FFFFFF)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final radiusValue = _resolvedRadiusValue();
    final radius = widget.capsule
        ? BorderRadius.circular(999)
        : (widget.borderRadius ?? BorderRadius.circular(radiusValue));
    final innerChild = widget.padding != null
        ? Padding(padding: widget.padding!, child: widget.child)
        : widget.child;

    // Lightweight specular bevel path for dense chapter grids & list tiles.
    if (widget.variant == LiquidGlassVariant.subtle) {
      final fill = _resolveFill(scheme, dark, highContrast, false);
      return CustomPaint(
        painter: _LiquidGlassOutsidePainter(
          radius: radiusValue,
          dark: dark,
          shadow: false,
          highContrast: highContrast,
        ),
        child: ClipRSuperellipse(
          borderRadius: radius,
          child: CustomPaint(
            foregroundPainter: _LiquidGlassRimPainter(
              radius: radiusValue,
              dark: dark,
              prominent: false,
              press: widget.press,
              touchLocal: null,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: fill,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: dark ? 0.08 : 0.28),
                    Colors.transparent,
                    Colors.black.withValues(alpha: dark ? 0.10 : 0.03),
                  ],
                ),
              ),
              child: innerChild,
            ),
          ),
        ),
      );
    }

    if (_wantsShader) {
      _scheduleMeasure();
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final rect = _screenRect;
    final useShader = !highContrast && _wantsShader && rect != null;
    final fill = _resolveFill(scheme, dark, highContrast, useShader);

    final (bezel, disp, frost, rimStrength, fallbackSigma) =
        switch (widget.variant) {
          LiquidGlassVariant.clear => (
            18.0,
            9.5,
            0.18,
            dark ? 0.90 : 1.10,
            6.0,
          ),
          LiquidGlassVariant.prominent => (
            14.0,
            7.0,
            0.35,
            dark ? 1.00 : 1.15,
            10.0,
          ),
          _ => (14.0, 7.2, 0.45, dark ? 0.80 : 1.05, 14.0),
        };

    ui.ImageFilter filter;
    if (useShader) {
      final shader = LiquidGlassShader.createShader();
      if (shader != null) {
        final clampedRadius = math.min(
          radiusValue * dpr,
          math.min(rect.width, rect.height) * 0.5,
        );
        final touchPx = widget.touchGlobal != null
            ? widget.touchGlobal! * dpr
            : rect.center;
        // Slots 0..1 are uRes (auto-bound by Impeller).
        shader
          ..setFloat(2, rect.left)
          ..setFloat(3, rect.top)
          ..setFloat(4, rect.width)
          ..setFloat(5, rect.height)
          ..setFloat(6, clampedRadius)
          ..setFloat(7, math.min(bezel * dpr, math.min(rect.width, rect.height) * 0.5))
          ..setFloat(8, disp * dpr)
          ..setFloat(9, frost)
          ..setFloat(10, rimStrength)
          ..setFloat(11, widget.press.clamp(0.0, 1.0).toDouble())
          ..setFloat(12, touchPx.dx)
          ..setFloat(13, touchPx.dy)
          ..setFloat(14, fill.r)
          ..setFloat(15, fill.g)
          ..setFloat(16, fill.b)
          ..setFloat(17, fill.a);
        filter = ui.ImageFilter.shader(shader, filterQuality: FilterQuality.low);
      } else {
        filter = ui.ImageFilter.blur(
          sigmaX: fallbackSigma,
          sigmaY: fallbackSigma,
          tileMode: TileMode.mirror,
        );
      }
    } else {
      filter = ui.ImageFilter.blur(
        sigmaX: highContrast ? 2.0 : fallbackSigma,
        sigmaY: highContrast ? 2.0 : fallbackSigma,
        tileMode: TileMode.mirror,
      );
    }

    // Shader renders its own refracted fill, specular rim, and touch bloom;
    // fallback paints the frosted tint + Fresnel rim + press sheen over blur.
    final Widget bodyContent = useShader
        ? innerChild
        : CustomPaint(
            foregroundPainter: _LiquidGlassRimPainter(
              radius: radiusValue,
              dark: dark,
              prominent: widget.variant == LiquidGlassVariant.prominent,
              press: widget.press,
              touchLocal: null,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: fill,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(
                      alpha: widget.variant == LiquidGlassVariant.prominent
                          ? 0.24
                          : (dark ? 0.14 : 0.42),
                    ),
                    Colors.transparent,
                    Colors.black.withValues(alpha: dark ? 0.12 : 0.04),
                  ],
                  stops: const [0.0, 0.48, 1.0],
                ),
              ),
              child: innerChild,
            ),
          );

    final useGrouped = widget.grouped && BackdropGroup.of(context) != null;
    final backdrop = useGrouped
        ? BackdropFilter.grouped(filter: filter, child: bodyContent)
        : BackdropFilter(filter: filter, child: bodyContent);

    return CustomPaint(
      painter: _LiquidGlassOutsidePainter(
        radius: radiusValue,
        dark: dark,
        shadow: widget.shadow,
        highContrast: highContrast,
      ),
      child: ClipRSuperellipse(borderRadius: radius, child: backdrop),
    );
  }
}

/// Interactive iOS 26 Liquid Glass button/capsule wrapper: observes pointer
/// press via [Listener] (never competing in the gesture arena with inner
/// buttons) to drive convex lens swell + live optical touch illumination.
class LiquidGlassInteractive extends StatefulWidget {
  const LiquidGlassInteractive({
    super.key,
    required this.child,
    this.borderRadius,
    this.capsule = true,
    this.variant = LiquidGlassVariant.regular,
    this.tint,
    this.shadow = true,
    this.grouped = false,
    this.enabled = true,
    this.swellScale = 1.035,
    this.padding,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final bool capsule;
  final LiquidGlassVariant variant;
  final Color? tint;
  final bool shadow;
  final bool grouped;
  final bool enabled;
  final double swellScale;
  final EdgeInsetsGeometry? padding;

  @override
  State<LiquidGlassInteractive> createState() => _LiquidGlassInteractiveState();
}

class _LiquidGlassInteractiveState extends State<LiquidGlassInteractive>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
    reverseDuration: const Duration(milliseconds: 220),
  );
  Offset? _touchGlobal;

  void _down(PointerDownEvent event) {
    if (!widget.enabled) return;
    _touchGlobal = event.position;
    _pressController.forward();
  }

  void _move(PointerMoveEvent event) {
    if (!widget.enabled || _pressController.value <= 0) return;
    _touchGlobal = event.position;
    if (LiquidGlassShader.ready) setState(() {});
  }

  void _up() {
    _pressController.reverse();
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: (_) => _up(),
      onPointerCancel: (_) => _up(),
      child: AnimatedBuilder(
        animation: _pressController,
        child: widget.child,
        builder: (context, child) {
          final p = Curves.easeOutCubic.transform(_pressController.value);
          final scale = reduceMotion
              ? 1.0
              : (1.0 + (widget.swellScale - 1.0) * p);
          Widget surface = LiquidGlassSurface(
            borderRadius: widget.borderRadius,
            capsule: widget.capsule,
            variant: widget.variant,
            tint: widget.tint,
            shadow: widget.shadow,
            grouped: widget.grouped,
            press: p,
            touchGlobal: _touchGlobal,
            padding: widget.padding,
            child: child!,
          );
          if (scale != 1.0) {
            surface = Transform.scale(scale: scale, child: surface);
          }
          return surface;
        },
      ),
    );
  }
}

Path _liquidSuperellipsePath(Rect rect, double radius) {
  final clamped = math.max(
    0.0,
    math.min(radius, math.min(rect.width, rect.height) * 0.5),
  );
  return RoundedSuperellipseBorder(
    borderRadius: BorderRadius.circular(clamped),
  ).getOuterPath(rect);
}

class _LiquidGlassRimPainter extends CustomPainter {
  const _LiquidGlassRimPainter({
    required this.radius,
    required this.dark,
    required this.prominent,
    required this.press,
    required this.touchLocal,
  });

  final double radius;
  final bool dark;
  final bool prominent;
  final double press;
  final Offset? touchLocal;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1 || size.height <= 1) return;
    final rect = (Offset.zero & size).deflate(0.5);
    final path = _liquidSuperellipsePath(rect, math.max(0.0, radius - 0.5));
    final alphas = prominent
        ? const [0.76, 0.22, 0.16, 0.44]
        : (dark ? const [0.58, 0.16, 0.14, 0.30] : const [0.95, 0.28, 0.22, 0.58]);
    final boost = press * 0.18;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.35, 0.68, 1.0],
          colors: [
            for (final a in alphas)
              Colors.white.withValues(
                alpha: (a + boost).clamp(0.0, 1.0).toDouble(),
              ),
          ],
        ).createShader(rect),
    );
    if (press > 0.01) {
      final center = touchLocal ?? rect.center;
      final glowRadius = math.max(size.width, size.height) * 0.7;
      canvas.drawPath(
        path,
        Paint()
          ..shader = RadialGradient(
            center: Alignment(
              ((center.dx / size.width) * 2 - 1).clamp(-1.0, 1.0).toDouble(),
              ((center.dy / size.height) * 2 - 1).clamp(-1.0, 1.0).toDouble(),
            ),
            radius: glowRadius / math.max(size.shortestSide, 1.0),
            colors: [
              Colors.white.withValues(alpha: 0.26 * press),
              Colors.transparent,
            ],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(_LiquidGlassRimPainter old) =>
      old.radius != radius ||
      old.dark != dark ||
      old.prominent != prominent ||
      (old.press - press).abs() > 0.005 ||
      old.touchLocal != touchLocal;
}

/// Paints the ambient glass shadow with the glass body cut out (so the shadow
/// is never sampled back through the backdrop filter to muddy the glass) plus
/// a subtle hairline outer edge definition.
class _LiquidGlassOutsidePainter extends CustomPainter {
  const _LiquidGlassOutsidePainter({
    required this.radius,
    required this.dark,
    required this.shadow,
    required this.highContrast,
  });

  final double radius;
  final bool dark;
  final bool shadow;
  final bool highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 1 || size.height <= 1) return;
    final rect = Offset.zero & size;
    final body = _liquidSuperellipsePath(rect, radius);
    if (shadow) {
      canvas.save();
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(rect.inflate(48))
          ..addPath(body, Offset.zero),
      );
      canvas.drawPath(
        body.shift(const Offset(0, 4)),
        Paint()
          ..color = Colors.black.withValues(alpha: dark ? 0.34 : 0.11)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
      canvas.restore();
    }
    canvas.drawPath(
      _liquidSuperellipsePath(rect.inflate(0.5), radius + 0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75
        ..color = highContrast
            ? (dark
                  ? Colors.white.withValues(alpha: 0.36)
                  : Colors.black.withValues(alpha: 0.24))
            : Colors.black.withValues(alpha: dark ? 0.34 : 0.09),
    );
  }

  @override
  bool shouldRepaint(_LiquidGlassOutsidePainter old) =>
      old.radius != radius ||
      old.dark != dark ||
      old.shadow != shadow ||
      old.highContrast != highContrast;
}
