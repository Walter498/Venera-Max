part of 'components.dart';

class HoverBox extends StatefulWidget {
  const HoverBox({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
  });

  final Widget child;

  final BorderRadius borderRadius;

  @override
  State<HoverBox> createState() => _HoverBoxState();
}

class _HoverBoxState extends State<HoverBox> {
  bool isHover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => isHover = true),
      onExit: (_) => setState(() => isHover = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: isHover
              ? Theme.of(context).colorScheme.surfaceContainerLow
              : null,
          borderRadius: widget.borderRadius,
        ),
        child: widget.child,
      ),
    );
  }
}

enum ButtonType { filled, outlined, text, normal }

class Button extends StatefulWidget {
  const Button({
    super.key,
    required this.type,
    required this.child,
    this.isLoading = false,
    this.width,
    this.height,
    this.padding,
    this.color,
    this.onPressedAt,
    required this.onPressed,
  });

  const Button.filled({
    super.key,
    required this.child,
    required this.onPressed,
    this.width,
    this.height,
    this.padding,
    this.color,
    this.onPressedAt,
    this.isLoading = false,
  }) : type = ButtonType.filled;

  const Button.outlined({
    super.key,
    required this.child,
    required this.onPressed,
    this.width,
    this.height,
    this.padding,
    this.color,
    this.onPressedAt,
    this.isLoading = false,
  }) : type = ButtonType.outlined;

  const Button.text({
    super.key,
    required this.child,
    required this.onPressed,
    this.width,
    this.height,
    this.padding,
    this.color,
    this.onPressedAt,
    this.isLoading = false,
  }) : type = ButtonType.text;

  const Button.normal({
    super.key,
    required this.child,
    required this.onPressed,
    this.width,
    this.height,
    this.padding,
    this.color,
    this.onPressedAt,
    this.isLoading = false,
  }) : type = ButtonType.normal;

  static Widget icon({
    Key? key,
    required Widget icon,
    required VoidCallback onPressed,
    double? size,
    Color? color,
    String? tooltip,
    bool isLoading = false,
    HitTestBehavior behavior = HitTestBehavior.deferToChild,
  }) {
    return _IconButton(
      key: key,
      icon: icon,
      onPressed: onPressed,
      size: size,
      color: color,
      tooltip: tooltip,
      behavior: behavior,
      isLoading: isLoading,
    );
  }

  final ButtonType type;

  final Widget child;

  final bool isLoading;

  final void Function() onPressed;

  final void Function(Offset location)? onPressedAt;

  final double? width;

  final double? height;

  final EdgeInsets? padding;

  final Color? color;

  @override
  State<Button> createState() => _ButtonState();
}

class _ButtonState extends State<Button> {
  bool isHover = false;

  bool isPressed = false;

  bool isLoading = false;

  @override
  void initState() {
    isLoading = widget.isLoading;
    super.initState();
  }

  @override
  void didUpdateWidget(covariant Button oldWidget) {
    if (oldWidget.isLoading != widget.isLoading) {
      setState(() => isLoading = widget.isLoading);
    }
    super.didUpdateWidget(oldWidget);
  }

  @override
  Widget build(BuildContext context) {
    var padding = widget.padding ?? const EdgeInsets.symmetric(horizontal: 16);
    var width = widget.width;
    if (width != null) {
      width = width - padding.horizontal;
    }
    var height = widget.height;
    if (height != null) {
      height = height - padding.vertical;
    }
    Widget child = IconTheme(
      data: IconThemeData(color: textColor),
      child: DefaultTextStyle(
        style: TextStyle(color: textColor, fontSize: 14),
        child: isLoading
            ? CircularProgressIndicator(
                color: textColor,
                strokeWidth: 1.8,
              ).fixWidth(16).fixHeight(16)
            : widget.child,
      ),
    );
    if (width != null || height != null) {
      child = child.toCenter();
    }
    if (LiquidGlass.active(context) && widget.type != ButtonType.text) {
      final isFilled = widget.type == ButtonType.filled;
      return MouseRegion(
        onEnter: (_) => setState(() => isHover = true),
        onExit: (_) => setState(() => isHover = false),
        cursor: SystemMouseCursors.click,
        child: LiquidGlassInteractive(
          capsule: true,
          variant: isFilled
              ? LiquidGlassVariant.prominent
              : LiquidGlassVariant.regular,
          tint: widget.color,
          shadow: isFilled,
          grouped: true,
          enabled: !isLoading,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              onTap: () {
                if (isLoading) return;
                widget.onPressed();
                if (widget.onPressedAt != null) {
                  var renderBox = context.findRenderObject() as RenderBox;
                  var offset = renderBox.localToGlobal(Offset.zero);
                  widget.onPressedAt!(offset);
                }
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 76, minHeight: 44),
                child: Padding(
                  padding: padding,
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: Center(widthFactor: 1, child: child),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return MouseRegion(
      onEnter: (_) => setState(() => isHover = true),
      onExit: (_) => setState(() => isHover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) {
          if (!isLoading) setState(() => isPressed = true);
        },
        onTapUp: (_) {
          if (isPressed) setState(() => isPressed = false);
        },
        onTapCancel: () {
          if (isPressed) setState(() => isPressed = false);
        },
        onTap: () {
          if (isLoading) return;
          widget.onPressed();
          if (widget.onPressedAt != null) {
            var renderBox = context.findRenderObject() as RenderBox;
            var offset = renderBox.localToGlobal(Offset.zero);
            widget.onPressedAt!(offset);
          }
        },
        child: AnimatedScale(
          scale: isPressed && !isLoading ? 0.97 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: padding,
            constraints: const BoxConstraints(minWidth: 76, minHeight: 44),
            decoration: BoxDecoration(
              color: buttonColor,
              borderRadius: BorderRadius.circular(
                VeneraDesignTokens.of(context).controlRadius,
              ),
              boxShadow:
                  (isHover &&
                      !isLoading &&
                      (widget.type == ButtonType.filled ||
                          widget.type == ButtonType.normal))
                  ? [
                      BoxShadow(
                        color: Colors.black.toOpacity(0.08),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
              border: widget.type == ButtonType.outlined ||
                      widget.type == ButtonType.normal
                  ? Border.all(
                      color: widget.color ??
                          VeneraDesignTokens.of(context).borderStrong,
                      width: 1,
                    )
                  : null,
            ),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 160),
              child: SizedBox(
                width: width,
                height: height,
                child: Center(widthFactor: 1, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color get buttonColor {
    if (widget.type == ButtonType.filled) {
      var color = widget.color ?? context.colorScheme.primary;
      if (isHover) {
        return color.toOpacity(0.9);
      } else {
        return color;
      }
    }
    if (widget.type == ButtonType.normal) {
      var color = widget.color ?? VeneraDesignTokens.of(context).controlSurface;
      if (isHover) {
        return color.toOpacity(0.9);
      } else {
        return color;
      }
    }
    if (isHover) {
      return context.colorScheme.outline.toOpacity(0.2);
    }
    return Colors.transparent;
  }

  // A custom fill is not necessarily the theme primary (e.g. a pale
  // destructive/container colour). Choose its actual readable foreground.
  Color get fillForeground {
    final fill = widget.color ?? context.colorScheme.primary;
    final luminance = fill.computeLuminance();
    final blackContrast = (luminance + .05) / .05;
    final whiteContrast = 1.05 / (luminance + .05);
    return blackContrast >= whiteContrast ? Colors.black : Colors.white;
  }

  Color get textColor {
    if (widget.type == ButtonType.outlined) {
      return widget.color ?? context.colorScheme.primary;
    }
    if (widget.type == ButtonType.normal && widget.color != null) {
      return fillForeground;
    }
    return widget.type == ButtonType.filled
        ? fillForeground
        : (widget.type == ButtonType.text
              ? widget.color ?? context.colorScheme.primary
              : context.colorScheme.onSurface);
  }
}

class _IconButton extends StatefulWidget {
  const _IconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.size,
    this.color,
    this.tooltip,
    this.isLoading = false,
    this.behavior = HitTestBehavior.deferToChild,
  });

  final Widget icon;

  final VoidCallback onPressed;

  final double? size;

  final String? tooltip;

  final Color? color;

  final HitTestBehavior behavior;

  final bool isLoading;

  @override
  State<_IconButton> createState() => _IconButtonState();
}

class _IconButtonState extends State<_IconButton> {
  bool isHover = false;

  @override
  Widget build(BuildContext context) {
    var iconSize = widget.size ?? 24;
    Widget icon = IconTheme(
      data: IconThemeData(
        size: iconSize,
        color: widget.color ?? context.colorScheme.primary,
      ),
      child: widget.icon,
    );
    if (widget.isLoading) {
      icon = const CircularProgressIndicator(
        strokeWidth: 1.5,
      ).paddingAll(2).fixWidth(iconSize).fixHeight(iconSize);
    }
    return MouseRegion(
      onEnter: (_) => setState(() => isHover = true),
      onExit: (_) => setState(() => isHover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: widget.behavior,
        onTap: () {
          if (widget.isLoading) return;
          widget.onPressed();
        },
        child: Tooltip(
          message: widget.tooltip ?? "",
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: VeneraDesignTokens.minTouchTarget,
              minHeight: VeneraDesignTokens.minTouchTarget,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: isHover
                    ? Theme.of(context).colorScheme.outlineVariant.toOpacity(0.4)
                    : null,
                borderRadius: BorderRadius.circular((iconSize + 12) / 2),
              ),
              padding: const EdgeInsets.all(6),
              child: icon,
            ),
          ),
        ),
      ),
    );
  }
}

class MenuButton extends StatefulWidget {
  const MenuButton({super.key, required this.entries});

  final List<MenuEntry> entries;

  @override
  State<MenuButton> createState() => _MenuButtonState();
}

class _MenuButtonState extends State<MenuButton> {
  @override
  Widget build(BuildContext context) {
    if(GlassControlScope.isolated(context))return IconButton(
      tooltip:'more'.tl,icon:const Icon(Icons.more_horiz),color:Colors.white,
      onPressed:()=>showMenuX(context,Offset.zero,widget.entries));
    return LiquidIconButton(
      tooltip: 'more'.tl,
      icon: const Icon(Icons.more_horiz),
      style: IconButton.styleFrom(
        fixedSize: const Size.square(48),
        foregroundColor: context.colorScheme.onSurfaceVariant,
      ),
      onPressed: () {
        var renderBox = context.findRenderObject() as RenderBox;
        var offset = renderBox.localToGlobal(Offset.zero);
        showMenuX(context, offset, widget.entries);
      },
    );
  }
}
