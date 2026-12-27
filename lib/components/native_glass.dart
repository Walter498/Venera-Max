part of 'components.dart';

@immutable
class NativeGlassAction {
  const NativeGlassAction(
    this.id,
    this.title,
    this.symbol,
    this.onTap, {
    this.onHold,
    this.primary = false,
    this.selected = false,
    this.loading = false,
    this.enabled = true,
  });

  final String id, title, symbol;
  final VoidCallback onTap;
  final VoidCallback? onHold;
  final bool primary, selected, loading, enabled;

  Map<String, Object?> toNative() => {
    'id': id,
    'title': title,
    'icon': symbol,
    'primary': primary,
    'selected': selected,
    'loading': loading,
    'enabled': enabled && !loading,
    'hold': onHold != null,
  };
}

class NativeGlassActions extends StatelessWidget {
  const NativeGlassActions({
    super.key,
    required this.actions,
    required this.identity,
  });

  final List<NativeGlassAction> actions;
  final String identity;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      key: ValueKey(identity),
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in actions)
          SystemGlass.button(
            context,
            item.title,
            item.enabled && !item.loading ? item.onTap : null,
            symbol: item.symbol,
            hold: item.enabled && !item.loading ? item.onHold : null,
            primary: item.primary,
            active: item.selected,
            loading: item.loading,
          ),
      ],
    );
  }
}

/// Unified icon button rendered inside Flutter's single compositor so plain
/// icons and Badged icons share identical hit targets, metrics, and layering
/// without spawning per-widget UIKit platform views or rasterizing glyph PNGs.
class LiquidIconButton extends IconButton {
  const LiquidIconButton({
    super.key,
    required super.icon,
    required super.onPressed,
    super.tooltip,
    super.color,
    super.iconSize,
    super.padding,
    super.constraints,
    super.style,
    super.visualDensity,
    super.alignment,
    super.isSelected,
    super.selectedIcon,
    super.splashRadius,
    super.splashColor,
    super.highlightColor,
    super.disabledColor,
    super.enableFeedback,
    super.focusNode,
    super.autofocus,
    super.mouseCursor,
    super.hoverColor,
  });

  @override
  Widget build(BuildContext context) => super.build(context);
}

enum _LiquidButtonKind { text, filled, tonal, outlined }

class _LiquidStyledButton extends StatelessWidget {
  const _LiquidStyledButton({
    super.key,
    required this.kind,
    required this.onPressed,
    required this.child,
    this.leading,
    this.onLongPress,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.clipBehavior = Clip.none,
    this.statesController,
  });

  final _LiquidButtonKind kind;
  final VoidCallback? onPressed, onLongPress;
  final Widget child;
  final Widget? leading;
  final ButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;
  final Clip? clipBehavior;
  final WidgetStatesController? statesController;

  @override
  Widget build(BuildContext context) {
    if (kind == _LiquidButtonKind.text) {
      if (leading != null) {
        return TextButton.icon(
          onPressed: onPressed,
          onLongPress: onLongPress,
          style: style,
          focusNode: focusNode,
          autofocus: autofocus,
          clipBehavior: clipBehavior,
          statesController: statesController,
          icon: leading,
          label: child,
        );
      }
      return TextButton(
        onPressed: onPressed,
        onLongPress: onLongPress,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
        clipBehavior: clipBehavior,
        statesController: statesController,
        child: child,
      );
    }
    if (kind == _LiquidButtonKind.filled) {
      if (leading != null) {
        return FilledButton.icon(
          onPressed: onPressed,
          onLongPress: onLongPress,
          style: style,
          focusNode: focusNode,
          autofocus: autofocus,
          clipBehavior: clipBehavior,
          statesController: statesController,
          icon: leading,
          label: child,
        );
      }
      return FilledButton(
        onPressed: onPressed,
        onLongPress: onLongPress,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
        clipBehavior: clipBehavior,
        statesController: statesController,
        child: child,
      );
    }
    if (kind == _LiquidButtonKind.tonal) {
      if (leading != null) {
        return FilledButton.tonalIcon(
          onPressed: onPressed,
          onLongPress: onLongPress,
          style: style,
          focusNode: focusNode,
          autofocus: autofocus,
          clipBehavior: clipBehavior,
          statesController: statesController,
          icon: leading,
          label: child,
        );
      }
      return FilledButton.tonal(
        onPressed: onPressed,
        onLongPress: onLongPress,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
        clipBehavior: clipBehavior,
        statesController: statesController,
        child: child,
      );
    }
    if (kind == _LiquidButtonKind.outlined) {
      if (leading != null) {
        return OutlinedButton.icon(
          onPressed: onPressed,
          onLongPress: onLongPress,
          style: style,
          focusNode: focusNode,
          autofocus: autofocus,
          clipBehavior: clipBehavior,
          statesController: statesController,
          icon: leading,
          label: child,
        );
      }
      return OutlinedButton(
        onPressed: onPressed,
        onLongPress: onLongPress,
        style: style,
        focusNode: focusNode,
        autofocus: autofocus,
        clipBehavior: clipBehavior,
        statesController: statesController,
        child: child,
      );
    }
    throw StateError("Unknown button kind");
  }
}

class LiquidTextButton extends _LiquidStyledButton {
  const LiquidTextButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.onLongPress,
    super.style,
    super.focusNode,
    super.autofocus,
    super.clipBehavior,
    super.statesController,
  }) : super(kind: _LiquidButtonKind.text);

  const LiquidTextButton.icon({
    super.key,
    required super.onPressed,
    required Widget label,
    Widget? icon,
    super.onLongPress,
    super.style,
    super.focusNode,
    super.autofocus,
    super.clipBehavior,
    super.statesController,
  }) : super(kind: _LiquidButtonKind.text, child: label, leading: icon);
}

class LiquidFilledButton extends _LiquidStyledButton {
  const LiquidFilledButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.onLongPress,
    super.style,
    super.focusNode,
    super.autofocus,
    super.clipBehavior,
    super.statesController,
  }) : super(kind: _LiquidButtonKind.filled);

  const LiquidFilledButton.icon({
    super.key,
    required super.onPressed,
    required Widget label,
    Widget? icon,
    super.onLongPress,
    super.style,
    super.focusNode,
    super.autofocus,
    super.clipBehavior,
    super.statesController,
  }) : super(kind: _LiquidButtonKind.filled, child: label, leading: icon);

  const LiquidFilledButton.tonalIcon({
    super.key,
    required super.onPressed,
    required Widget label,
    Widget? icon,
    super.onLongPress,
    super.style,
    super.focusNode,
    super.autofocus,
    super.clipBehavior,
    super.statesController,
  }) : super(kind: _LiquidButtonKind.tonal, child: label, leading: icon);

  const LiquidFilledButton.tonal({
    super.key,
    required super.onPressed,
    required super.child,
    super.onLongPress,
    super.style,
    super.focusNode,
    super.autofocus,
    super.clipBehavior,
    super.statesController,
  }) : super(kind: _LiquidButtonKind.tonal);
}

class LiquidOutlinedButton extends _LiquidStyledButton {
  const LiquidOutlinedButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.onLongPress,
    super.style,
    super.focusNode,
    super.autofocus,
    super.clipBehavior,
    super.statesController,
  }) : super(kind: _LiquidButtonKind.outlined);

  const LiquidOutlinedButton.icon({
    super.key,
    required super.onPressed,
    required Widget label,
    Widget? icon,
    super.onLongPress,
    super.style,
    super.focusNode,
    super.autofocus,
    super.clipBehavior,
    super.statesController,
  }) : super(kind: _LiquidButtonKind.outlined, child: label, leading: icon);
}

/// Two-line chapter control rendered in Flutter's compositor without spawning
/// per-cell UIKit platform views inside scrolling chapter grids.
class LiquidChapterButton extends StatelessWidget {
  const LiquidChapterButton({
    super.key,
    required this.title,
    required this.onTap,
    this.onHold,
    this.date,
    this.likes,
    this.selected = false,
    this.visited = false,
  });

  final String title;
  final String? date, likes;
  final VoidCallback onTap;
  final VoidCallback? onHold;
  final bool selected, visited;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = [
      if (date != null) date!,
      if (likes != null) '赞 $likes',
    ].join('  |  ');
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        onLongPress: onHold,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: selected
                      ? scheme.onPrimaryContainer
                      : visited
                      ? scheme.outline
                      : scheme.onSurface,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: selected
                        ? scheme.onPrimaryContainer.withValues(alpha: 0.85)
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class NativeGlassTools extends StatelessWidget {
  const NativeGlassTools({
    super.key,
    required this.actions,
    this.showAll = false,
  });

  final List<NativeGlassAction> actions;
  final bool showAll;

  Widget _toolButton(BuildContext context, NativeGlassAction item) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = item.enabled && !item.loading;
    return Tooltip(
      message: item.title,
      child: IconButton(
        onPressed: enabled ? item.onTap : null,
        isSelected: item.selected,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        padding: EdgeInsets.zero,
        style: item.selected
            ? IconButton.styleFrom(
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.primary,
              )
            : null,
        icon: Icon(_glassIcon(item.symbol) ?? Icons.more_horiz, size: 20),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tools = List<NativeGlassAction>.unmodifiable(actions);
    if (showAll) {
      return Wrap(
        spacing: 2,
        runSpacing: 2,
        alignment: WrapAlignment.end,
        children: [for (final item in tools) _toolButton(context, item)],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final slots = (maxWidth / 42)
            .floor()
            .clamp(1, math.max(1, tools.length))
            .toInt();
        final overflow = tools.length > slots;
        final shown = tools.take(overflow ? slots - 1 : slots).toList();
        return Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            for (final item in shown) _toolButton(context, item),
            if (overflow)
              Tooltip(
                message: 'More'.tl,
                child: IconButton(
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 40,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.more_horiz, size: 20),
                  onPressed: () {
                    showMenuX(context, Offset.zero, [
                      for (final item in tools.skip(shown.length))
                        if (item.enabled && !item.loading)
                          MenuEntry(
                            text: item.title,
                            isSelected: item.selected,
                            onClick: item.onTap,
                          ),
                    ]);
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Editable text field rendered through Flutter's native UITextInput bridge so
/// focus, keyboard dismissal, and clipping remain synchronized with routes.
class LiquidTextField extends StatefulWidget {
  const LiquidTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.autofocus = false,
    this.decoration = const InputDecoration(),
    this.onChanged,
    this.onSubmitted,
    this.minLines,
    this.maxLines = 1,
    this.obscureText = false,
    this.enabled,
    this.contextMenuBuilder,
    this.textInputAction,
    this.keyboardType,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus, obscureText;
  final bool? enabled;
  final InputDecoration decoration;
  final ValueChanged<String>? onChanged, onSubmitted;
  final int? minLines, maxLines;
  final EditableTextContextMenuBuilder? contextMenuBuilder;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;

  @override
  State<LiquidTextField> createState() => _LiquidTextFieldState();
}

class _LiquidTextFieldState extends State<LiquidTextField> {
  TextEditingController? _owned;

  TextEditingController get _controller =>
      widget.controller ?? (_owned ??= TextEditingController());

  @override
  void dispose() {
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      decoration: widget.decoration,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      obscureText: widget.obscureText,
      enabled: widget.enabled,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      contextMenuBuilder: widget.contextMenuBuilder,
    );
  }
}

/// Pass-through route wrapper kept for API compatibility.
class GlassRouteSnapshot extends StatelessWidget {
  const GlassRouteSnapshot({super.key, required this.child, this.image});
  final Widget child;
  final Uint8List? image;

  @override
  Widget build(BuildContext context) => child;
}

/// Reader chrome already owns a continuous glass surface. Its children use
/// ordinary targets so no nested layer can occlude the HUD blur.
class GlassControlScope extends InheritedWidget {
  const GlassControlScope({super.key, required super.child, this.enabled = true});
  final bool enabled;
  static bool isolated(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassControlScope>()?.enabled ==
      true;

  @override
  bool updateShouldNotify(GlassControlScope oldWidget) =>
      oldWidget.enabled != enabled;
}

/// Settings, comments, and search-source manager inherit this scope so modal
/// pickers and surfaces remain plain Flutter dialogs when required.
class PlainUiScope extends InheritedWidget {
  const PlainUiScope({super.key, required super.child});
  static bool active(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PlainUiScope>() != null;

  @override
  bool updateShouldNotify(PlainUiScope oldWidget) => false;
}

/// Metadata bridge for settings labels that retain their reset/inheritance rules.
abstract interface class LiquidSettingDescriptor {
  String get liquidTitle;
  String? liquidSubtitle(BuildContext context);
  VoidCallback? liquidReset(BuildContext context);
}

class LiquidListTile extends ListTile {
  const LiquidListTile({
    super.key,
    super.leading,
    super.title,
    super.subtitle,
    super.trailing,
    super.isThreeLine,
    super.dense,
    super.visualDensity,
    super.shape,
    super.style,
    super.selectedColor,
    super.iconColor,
    super.textColor,
    super.titleTextStyle,
    super.subtitleTextStyle,
    super.leadingAndTrailingTextStyle,
    super.contentPadding,
    super.enabled,
    super.onTap,
    super.onLongPress,
    super.onFocusChange,
    super.mouseCursor,
    super.selected,
    super.focusColor,
    super.hoverColor,
    super.splashColor,
    super.focusNode,
    super.autofocus,
    super.tileColor,
    super.selectedTileColor,
    super.enableFeedback,
    super.horizontalTitleGap,
    super.minVerticalPadding,
    super.minLeadingWidth,
    super.minTileHeight,
    super.titleAlignment,
    super.statesController,
  });

  @override
  Widget build(BuildContext context) => super.build(context);
}

abstract final class SystemGlass {
  static String? symbol(Widget? icon) =>
      icon is Icon ? _glassSymbol(icon.icon) : null;
  static const bridge = MethodChannel('venera/method_channel');
  static bool _available = false;

  /// Test-only hook to exercise iOS 26 glass branches on non-iOS test runners.
  @visibleForTesting
  static bool? debugOverrideEnabled;

  /// True on iOS 26+ where real native Liquid Glass tab bar, alerts, action
  /// sheets, choice pickers, and option forms are available.
  static bool get enabled => debugOverrideEnabled ?? (_available && App.isIOS);

  /// Per-widget / full-page UiKitView hybrid composition is disabled to avoid
  /// clipping black holes, z-order occlusion, and Dart-to-PNG cover re-encoding.
  /// Only the root UITabBarController tab bar uses a platform view.
  static bool get platformViewsEnabled => false;

  static bool forContext(BuildContext context) =>
      enabled && !PlainUiScope.active(context);

  static Future<void> initialize() async {
    if (!App.isIOS) return;
    try {
      _available = await bridge.invokeMethod<bool>('supportsGlass') == true;
      App.systemGlassAvailable = _available;
    } on PlatformException {
      _available = false;
    } on MissingPluginException {
      _available = false;
    }
  }

  static Future<Map<String, dynamic>?> form(
    BuildContext context,
    String title,
    List<Map<String, Object?>> fields,
  ) async {
    final route = ModalRoute.of(context);
    try {
      final result = await bridge.invokeMapMethod<String, dynamic>('glassForm', {
        'title': title,
        'fields': fields,
        'cancel': 'Cancel'.tl,
        'confirm': 'Confirm'.tl,
        'invalid': '开始日期须早于结束日期',
        'dark': Theme.of(context).brightness == Brightness.dark,
      });
      if (!context.mounted || route?.isCurrent == false) return null;
      return result;
    } on PlatformException catch (error) {
      if (context.mounted) {
        context.showMessage(message: error.message ?? '选项面板暂时无法打开');
      }
      return null;
    } on MissingPluginException {
      if (context.mounted) {
        context.showMessage(message: '原生表单组件未注册');
      }
      return null;
    }
  }

  static Future<int?> choose(
    BuildContext context,
    String title,
    List<String> labels, {
    int? selected,
    String? confirm,
    String? secondary,
    bool immediate = true,
  }) async {
    if (labels.isEmpty || !context.mounted) return null;
    if (PlainUiScope.active(context)) {
      var current = selected ?? -1;
      return showDialog<int>(
        context: context,
        builder: (dialog) => PlainUiScope(
          child: StatefulBuilder(
            builder: (context, setDialog) => AlertDialog(
              title: Text(title),
              content: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .55,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < labels.length; i++)
                        ListTile(
                          title: Text(labels[i]),
                          leading: Icon(
                            current == i
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                          ),
                          onTap: () {
                            if (immediate) {
                              Navigator.pop(context, i);
                            } else {
                              setDialog(() => current = i);
                            }
                          },
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancel'.tl),
                ),
                if (!immediate)
                  TextButton(
                    onPressed: current < 0
                        ? null
                        : () => Navigator.pop(context, current),
                    child: Text(confirm ?? 'Confirm'.tl),
                  ),
                if (secondary != null)
                  TextButton(
                    onPressed: current < 0
                        ? null
                        : () => Navigator.pop(context, current + labels.length),
                    child: Text(secondary),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    final route = ModalRoute.of(context);
    int? value;
    try {
      value = await bridge.invokeMethod<int>('glassChoice', {
        'title': title,
        'options': labels,
        'selected': selected,
        'confirm': confirm ?? 'Confirm'.tl,
        'cancel': 'Cancel'.tl,
        'secondary': secondary,
        'immediate': immediate,
        'dark': Theme.of(context).brightness == Brightness.dark,
      });
    } on PlatformException catch (error) {
      if (context.mounted) {
        context.showMessage(message: error.message ?? '选择菜单暂时无法打开');
      }
      return null;
    } on MissingPluginException {
      if (context.mounted) {
        context.showMessage(message: '原生选择器组件未注册');
      }
      return null;
    }
    if (!context.mounted || route?.isCurrent == false || value == null) {
      return null;
    }
    if (value >= 0 && value < labels.length) return value;
    if (secondary != null && value >= labels.length && value < labels.length * 2) {
      return value;
    }
    return null;
  }

  static Widget button(
    BuildContext context,
    String title,
    VoidCallback? tap, {
    String? symbol,
    String? hint,
    VoidCallback? hold,
    bool primary = false,
    bool active = false,
    bool loading = false,
    double? width,
    double height = 44,
    List<String>? labels,
    int index = -1,
    ValueChanged<int>? pick,
    Color? tint,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = VeneraDesignTokens.of(context);
    final highlighted = primary || active;
    final action =
        tap ??
        (pick == null
            ? null
            : () async {
                final selected = await choose(
                  context,
                  hint ?? title,
                  labels ?? const [],
                  selected: index,
                );
                if (selected != null && context.mounted) pick(selected);
              });
    final iconData = _glassIcon(symbol);
    final backgroundColor = highlighted
        ? (tint ?? scheme.primary)
        : tokens.controlSurface;
    final foregroundColor = highlighted
        ? (tint != null
              ? (tint.computeLuminance() > 0.5 ? Colors.black : Colors.white)
              : scheme.onPrimary)
        : (tint ?? scheme.onSurface);
    final borderColor = highlighted ? backgroundColor : tokens.borderSubtle;
    final isIconOnly = title.isEmpty;

    Widget content;
    if (loading) {
      content = SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: foregroundColor,
        ),
      );
    } else if (isIconOnly) {
      content = Icon(iconData ?? Icons.circle_outlined, size: 20);
    } else {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (iconData != null) Icon(iconData, size: 18),
          if (iconData != null) const SizedBox(width: 6),
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: highlighted ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ],
      );
    }

    Widget button = SizedBox(
      width: width,
      height: height,
      child: TextButton(
        onPressed: loading ? null : action,
        onLongPress: loading ? null : hold,
        style: TextButton.styleFrom(
          foregroundColor: foregroundColor,
          backgroundColor: backgroundColor,
          disabledForegroundColor: foregroundColor.withValues(alpha: 0.45),
          disabledBackgroundColor: backgroundColor.withValues(alpha: 0.65),
          side: BorderSide(color: borderColor, width: VeneraDesignTokens.hairline),
          shape: isIconOnly ? const CircleBorder() : const StadiumBorder(),
          padding: isIconOnly
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 14),
          minimumSize: Size(isIconOnly ? height : 44, height),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: content,
      ),
    );

    final tooltipText = hint ?? (isIconOnly ? '' : title);
    if (tooltipText.isNotEmpty && isIconOnly) {
      button = Tooltip(message: tooltipText, child: button);
    }
    return button;
  }

  static Widget slider({
    required double min,
    required double max,
    required double value,
    required int divisions,
    required ValueChanged<double> onChanged,
    ValueChanged<double>? onChangeEnd,
    bool reversed = false,
    String label = '',
  }) {
    final safeMax = max > min ? max : min + 1;
    final slider = Slider(
      value: value.clamp(min, safeMax).toDouble(),
      min: min,
      max: safeMax,
      divisions: divisions > 0 ? divisions : null,
      label: label.isEmpty ? null : label,
      onChanged: max > min ? onChanged : null,
      onChangeEnd: max > min ? onChangeEnd : null,
    );
    return reversed
        ? Directionality(textDirection: TextDirection.rtl, child: slider)
        : slider;
  }

  static Widget settingSwitch(bool value, ValueChanged<bool>? changed) =>
      enabled
          ? Switch.adaptive(value: value, onChanged: changed)
          : Switch(value: value, onChanged: changed);

  static Widget strip(
    List<String> labels,
    int selected,
    ValueChanged<int> pick, {
    List<String>? symbols,
    bool stretch = false,
  }) {
    if (labels.isEmpty) return const SizedBox.shrink();
    return Builder(
      builder: (context) {
        final tokens = VeneraDesignTokens.of(context);
        final scheme = Theme.of(context).colorScheme;
        if (stretch) {
          return DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.controlSurface,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(color: tokens.borderSubtle, width: 0.7),
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: i == selected,
                        label: labels[i],
                        child: InkWell(
                          borderRadius: BorderRadius.circular(
                            math.max(10, tokens.controlRadius - 3),
                          ),
                          onTap: () => pick(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: i == selected
                                  ? scheme.surface
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                math.max(10, tokens.controlRadius - 3),
                              ),
                              boxShadow: i == selected
                                  ? [
                                      BoxShadow(
                                        color: scheme.shadow.withValues(
                                          alpha: 0.12,
                                        ),
                                        blurRadius: 3,
                                        offset: const Offset(0, 1),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (symbols != null &&
                                    i < symbols.length &&
                                    _glassIcon(symbols[i]) != null) ...[
                                  Icon(
                                    _glassIcon(symbols[i]),
                                    size: 16,
                                    color: i == selected
                                        ? scheme.primary
                                        : tokens.mutedText,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Flexible(
                                  child: Text(
                                    labels[i],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          color: i == selected
                                              ? scheme.primary
                                              : tokens.mutedText,
                                          fontWeight: i == selected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        }
        return SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: labels.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final icon = (symbols != null && i < symbols.length)
                  ? _glassIcon(symbols[i])
                  : null;
              return Center(
                child: VeneraChip(
                  label: labels[i],
                  selected: i == selected,
                  leading: icon != null ? Icon(icon, size: 16) : null,
                  onTap: () => pick(i),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

String? _glassSymbol(IconData? glyph) => switch (glyph) {
  Icons.favorite_border_rounded => 'heart',
  Icons.favorite_rounded => 'heart.fill',
  Icons.bookmark_border_rounded => 'bookmark',
  Icons.bookmark_rounded => 'bookmark.fill',
  Icons.schedule_rounded => 'clock',
  Icons.watch_later_rounded => 'clock.fill',
  Icons.my_location_rounded => 'scope',
  Icons.chat_bubble_outline_rounded => 'bubble.left',
  Icons.translate_rounded => 'translate',
  Icons.refresh => 'arrow.clockwise',
  Icons.copy => 'doc.on.doc',
  Icons.share => 'square.and.arrow.up',
  Icons.download => 'arrow.down.circle',
  Icons.edit => 'pencil',
  Icons.sort_rounded => 'line.3.horizontal.decrease',
  Icons.sort => 'line.3.horizontal.decrease',
  Icons.refresh_rounded => 'arrow.clockwise',
  Icons.add => 'plus',
  Icons.send => 'paperplane',
  Icons.settings => 'gearshape',
  Icons.more_horiz => 'ellipsis',
  Icons.style_rounded => 'rectangle.on.rectangle.angled',
  Icons.replay_rounded => 'arrow.counterclockwise',
  Icons.info_outline_rounded => 'info.circle',
  _ => null,
};

Future<Object?> _sheetPreview(
  BuildContext context,
  ImageProvider provider, {
  Duration timeout = const Duration(milliseconds: 120),
}) async {
  final stream = provider.resolve(createLocalImageConfiguration(context));
  final ready = Completer<ImageInfo?>();
  bool closed = false;
  final listener = ImageStreamListener(
    (info, _) {
      if (!closed && !ready.isCompleted) {
        ready.complete(info);
      } else {
        info.dispose();
      }
    },
    onError: (Object e, StackTrace? stack) {
      if (!ready.isCompleted) ready.complete(null);
    },
  );
  stream.addListener(listener);
  try {
    final info = await ready.future.timeout(timeout, onTimeout: () => null);
    if (info == null) return null;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    try {
      paintImage(
        canvas: canvas,
        rect: const Rect.fromLTWH(0, 0, 168, 228),
        image: info.image,
        fit: BoxFit.cover,
      );
      final picture = recorder.endRecording();
      try {
        final preview = await picture.toImage(168, 228);
        try {
          final bytes = await preview.toByteData(
            format: ui.ImageByteFormat.png,
          );
          return bytes?.buffer.asUint8List();
        } finally {
          preview.dispose();
        }
      } finally {
        picture.dispose();
      }
    } finally {
      info.dispose();
    }
  } catch (_) {
    return null;
  } finally {
    closed = true;
    stream.removeListener(listener);
  }
}

IconData? _glassIcon(String? symbol) => switch (symbol) {
  'arrow.clockwise' => Icons.refresh_rounded,
  'arrow.counterclockwise' => Icons.restart_alt_rounded,
  'arrow.down.circle' => Icons.download_outlined,
  'arrow.triangle.2.circlepath' => Icons.sync_rounded,
  'arrow.up' => Icons.arrow_upward_rounded,
  'arrow.up.arrow.down' => Icons.swap_vert_rounded,
  'book' => Icons.menu_book_outlined,
  'book.fill' => Icons.menu_book_rounded,
  'bookmark' => Icons.bookmark_border_rounded,
  'bookmark.fill' => Icons.bookmark_rounded,
  'bubble.left' => Icons.chat_bubble_outline_rounded,
  'calendar' => Icons.calendar_month_outlined,
  'checkmark' => Icons.check_rounded,
  'checkmark.circle' => Icons.check_circle_outline_rounded,
  'checkmark.square.fill' => Icons.check_box_rounded,
  'chevron.backward' => Icons.arrow_back_ios_new_rounded,
  'chevron.down' => Icons.keyboard_arrow_down_rounded,
  'chevron.right' => Icons.chevron_right_rounded,
  'chevron.up' => Icons.keyboard_arrow_up_rounded,
  'clock' => Icons.schedule_rounded,
  'clock.fill' => Icons.watch_later_rounded,
  'doc.on.doc' => Icons.copy_rounded,
  'ellipsis' => Icons.more_horiz_rounded,
  'folder' => Icons.folder_outlined,
  'gearshape' => Icons.settings_outlined,
  'heart' => Icons.favorite_border_rounded,
  'heart.fill' => Icons.favorite_rounded,
  'info.circle' => Icons.info_outline_rounded,
  'line.3.horizontal.decrease' => Icons.sort_rounded,
  'list.number' => Icons.reorder_rounded,
  'magnifyingglass' => Icons.search_rounded,
  'minus.circle' => Icons.remove_circle_outline_rounded,
  'paperplane' => Icons.send_rounded,
  'pencil' => Icons.edit_outlined,
  'play.fill' => Icons.play_arrow_rounded,
  'plus' => Icons.add_rounded,
  'rectangle.on.rectangle.angled' => Icons.style_outlined,
  'rectangle.split.3x1' => Icons.view_carousel_outlined,
  'scope' => Icons.my_location_rounded,
  'shuffle' => Icons.shuffle_rounded,
  'slider.horizontal.3' => Icons.tune_rounded,
  'square' => Icons.check_box_outline_blank_rounded,
  'square.and.arrow.up' => Icons.share_outlined,
  'square.and.pencil' => Icons.edit_note_rounded,
  'square.grid.2x2' => Icons.grid_view_rounded,
  'translate' => Icons.translate_rounded,
  'xmark' => Icons.close_rounded,
  _ => null,
};
