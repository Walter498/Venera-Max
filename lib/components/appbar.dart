part of 'components.dart';

/// Builds Venera's text selection menu for editable search fields.
///
/// iOS 16 and later render the menu in UIKit. The native path receives the
/// regular Flutter-generated items (including Cut/Copy/Paste/Share/Scan Text)
/// plus the two OpenCC actions. Older iOS versions and other platforms use the
/// same item list with [AdaptiveTextSelectionToolbar.buttonItems].
Widget veneraTextContextMenuBuilder(
  BuildContext context,
  EditableTextState editableTextState,
) {
  final systemSupported =
      SystemContextMenu.isSupportedByField(editableTextState);
  _probeSystemContextMenu(context, editableTextState, systemSupported);

  final selectedText = _selectedText(editableTextState);
  if (systemSupported) {
    final items = SystemContextMenu.getDefaultItems(editableTextState);
    items.addAll(
      _openCcSystemItems(editableTextState, selectedText),
    );
    return SystemContextMenu.editableText(
      editableTextState: editableTextState,
      // Supplying the defaults explicitly is important: custom native items
      // otherwise replace, rather than extend, the system menu.
      items: items,
    );
  }

  final buttonItems = <ContextMenuButtonItem>[
    ...editableTextState.contextMenuButtonItems,
    ..._openCcButtonItems(editableTextState, selectedText),
  ];
  return AdaptiveTextSelectionToolbar.buttonItems(
    buttonItems: buttonItems,
    anchors: editableTextState.contextMenuAnchors,
  );
}

String? _selectedText(EditableTextState editableTextState) {
  try {
    final value = editableTextState.textEditingValue;
    final selection = value.selection;
    if (!selection.isValid || selection.isCollapsed) return null;
    if (selection.start < 0 || selection.end > value.text.length) return null;
    final text = selection.textInside(value.text);
    if (text.isEmpty ||
        (!_containsChinese(text) &&
            !OpenCC.hasChineseSimplified(text) &&
            !OpenCC.hasChineseTraditional(text))) {
      return null;
    }
    return text;
  } catch (_) {
    // OpenCC is initialized during app startup. A field opened before startup
    // completes keeps the normal system menu instead of crashing the editor.
    return null;
  }
}

bool _containsChinese(String text) {
  return text.runes.any(
    (rune) =>
        (rune >= 0x3400 && rune <= 0x4DBF) ||
        (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0xF900 && rune <= 0xFAFF),
  );
}

List<ContextMenuButtonItem> _openCcButtonItems(
  EditableTextState editableTextState,
  String? selectedText,
) {
  if (selectedText == null) return const <ContextMenuButtonItem>[];
  return [
    ContextMenuButtonItem(
      label: 'Simplified'.tl,
      onPressed: () => _replaceSelection(
        editableTextState,
        OpenCC.traditionalToSimplified,
      ),
    ),
    ContextMenuButtonItem(
      label: 'Traditional'.tl,
      onPressed: () => _replaceSelection(
        editableTextState,
        OpenCC.simplifiedToTraditional,
      ),
    ),
  ];
}

List<IOSSystemContextMenuItem> _openCcSystemItems(
  EditableTextState editableTextState,
  String? selectedText,
) {
  if (selectedText == null) return const <IOSSystemContextMenuItem>[];
  return [
    IOSSystemContextMenuItemCustom(
      title: 'Simplified'.tl,
      onPressed: () => _replaceSelection(
        editableTextState,
        OpenCC.traditionalToSimplified,
      ),
    ),
    IOSSystemContextMenuItemCustom(
      title: 'Traditional'.tl,
      onPressed: () => _replaceSelection(
        editableTextState,
        OpenCC.simplifiedToTraditional,
      ),
    ),
  ];
}

void _replaceSelection(
  EditableTextState editableTextState,
  String Function(String) convert,
) {
  final value = editableTextState.textEditingValue;
  final selection = value.selection;
  if (!selection.isValid || selection.isCollapsed) return;
  if (selection.start < 0 || selection.end > value.text.length) return;

  // Re-read the current selection when the action is tapped. This avoids
  // replacing a stale range if the field changed while the menu was visible.
  final currentText = selection.textInside(value.text);
  if (currentText.isEmpty) return;
  final String converted;
  try {
    converted = convert(currentText);
  } catch (_) {
    editableTextState.hideToolbar(false);
    return;
  }
  if (converted != currentText) {
    // TextEditingValue.replaced adjusts both selection endpoints and composing
    // ranges. OpenCC is one code point to one code point, so an existing
    // selection remains valid after conversion instead of jumping the caret.
    editableTextState.userUpdateTextEditingValue(
      value.replaced(selection, converted),
      SelectionChangedCause.toolbar,
    );
  }
  editableTextState.hideToolbar(false);
}

bool _didProbeSystemContextMenu = false;

/// Records the runtime conditions that select native vs Flutter rendering.
/// This is deliberately emitted only on the first real menu invocation; it is
/// useful in a device log without adding a visible diagnostic UI.
void _probeSystemContextMenu(
  BuildContext context,
  EditableTextState editableTextState,
  bool systemSupported,
) {
  if (_didProbeSystemContextMenu) return;
  _didProbeSystemContextMenu = true;
  final dispatcher = WidgetsBinding.instance.platformDispatcher;
  final mediaQuerySupport =
      MediaQuery.maybeSupportsShowingSystemContextMenu(context) ?? false;
  final appLocale = Localizations.maybeLocaleOf(context);
  Log.info(
    'Text selection menu',
    '${systemSupported ? 'renderer=SystemContextMenu' : 'renderer=AdaptiveTextSelectionToolbar'} '
        'platform=${defaultTargetPlatform.name} '
        'engineSupport=${dispatcher.supportsShowingSystemContextMenu} '
        'mediaQuerySupport=$mediaQuerySupport '
        'fieldSupport=${SystemContextMenu.isSupportedByField(editableTextState)} '
        'appLocale=${appLocale?.toLanguageTag() ?? 'none'} '
        'systemLocales=${dispatcher.locales.map((locale) => locale.toLanguageTag()).join(',')}',
  );
}

class Appbar extends StatefulWidget implements PreferredSizeWidget {
  const Appbar({
    required this.title,
    this.leading,
    this.actions,
    this.backgroundColor,
    this.style = AppbarStyle.blur,
    super.key,
  });

  final Widget title;

  final Widget? leading;

  final List<Widget>? actions;

  final Color? backgroundColor;

  final AppbarStyle style;

  @override
  State<Appbar> createState() => _AppbarState();

  @override
  Size get preferredSize => const Size.fromHeight(56);
}

class _AppbarState extends State<Appbar> {
  ScrollNotificationObserverState? _scrollNotificationObserver;
  bool _scrolledUnder = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scrollNotificationObserver?.removeListener(_handleScrollNotification);
    _scrollNotificationObserver = ScrollNotificationObserver.maybeOf(context);
    _scrollNotificationObserver?.addListener(_handleScrollNotification);
  }

  @override
  void dispose() {
    if (_scrollNotificationObserver != null) {
      _scrollNotificationObserver!.removeListener(_handleScrollNotification);
      _scrollNotificationObserver = null;
    }
    super.dispose();
  }

  void _handleScrollNotification(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification &&
        defaultScrollNotificationPredicate(notification)) {
      final bool oldScrolledUnder = _scrolledUnder;
      final ScrollMetrics metrics = notification.metrics;
      switch (metrics.axisDirection) {
        case AxisDirection.up:
          // Scroll view is reversed
          _scrolledUnder = metrics.extentAfter > 0;
        case AxisDirection.down:
          _scrolledUnder = metrics.extentBefore > 0;
        case AxisDirection.right:
        case AxisDirection.left:
          // Scrolled under is only supported in the vertical axis, and should
          // not be altered based on horizontal notifications of the same
          // predicate since it could be a 2D scroller.
          break;
      }

      if (_scrolledUnder != oldScrolledUnder) {
        setState(() {
          // React to a change in MaterialState.scrolledUnder
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = VeneraDesignTokens.of(context);
    var content = Container(
      decoration: BoxDecoration(
        color:
            widget.backgroundColor ??
            Theme.of(context).appBarTheme.backgroundColor ??
            (widget.style == AppbarStyle.blur
                ? (App.isIOS ? tokens.glassStrongSurface : tokens.glassSurface)
                : context.colorScheme.surface.toOpacity(0.86)),
      ),
      height: _kAppBarHeight + context.padding.top,
      child: Row(
        children: [
          const SizedBox(width: 4),
          widget.leading ??
              Tooltip(
                message: "Back".tl,
                child: LiquidIconButton(
                  icon: Icon(
                    App.isIOS
                        ? Icons.arrow_back_ios_new_rounded
                        : Icons.arrow_back_rounded,
                    size: App.isIOS ? 20 : 24,
                  ),
                  onPressed: () => Navigator.maybePop(context),
                ),
              ),
          const SizedBox(width: 12),
          Expanded(
            child: DefaultTextStyle(
              style: DefaultTextStyle.of(context).style.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: widget.title,
            ),
          ),
          ...?widget.actions,
          const SizedBox(width: 8),
        ],
      ).paddingTop(context.padding.top),
    );
    if (PlainUiScope.active(context)) {
      return Material(
        color:
            widget.backgroundColor ??
            Theme.of(context).scaffoldBackgroundColor,
        child: content,
      );
    }
    if (LiquidGlass.active(context)) {
      return BackdropGroup(
        child: BlurEffect(
          blur: _scrolledUnder ? tokens.blurSigma : 10,
          child: content,
        ),
      );
    }
    if (widget.style == AppbarStyle.shadow) {
      return Material(
        color:
            widget.backgroundColor ??
            Theme.of(context).appBarTheme.backgroundColor ??
            context.colorScheme.surface,
        elevation: _scrolledUnder ? 0.5 : 0,
        shadowColor: context.colorScheme.shadow.toOpacity(0.2),
        child: content,
      );
    } else {
      return BlurEffect(
        blur: _scrolledUnder ? tokens.blurSigma : 0,
        child: content,
      );
    }
  }
}

enum AppbarStyle { blur, shadow }

class SliverAppbar extends StatelessWidget {
  const SliverAppbar({
    super.key,
    required this.title,
    this.leading,
    this.actions,
    this.radius = 0,
    this.style = AppbarStyle.blur,
  });

  final Widget? leading;

  final Widget title;

  final List<Widget>? actions;

  final double radius;

  final AppbarStyle style;

  @override
  Widget build(BuildContext context) {
    return SliverPersistentHeader(
      pinned: true,
      delegate: _MySliverAppBarDelegate(
        leading: leading,
        title: title,
        actions: actions,
        topPadding: MediaQuery.paddingOf(context).top,
        radius: radius,
        style: style,
      ),
    );
  }
}

const _kAppBarHeight = 52.0;

class _MySliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  final Widget? leading;

  final Widget title;

  final List<Widget>? actions;

  final double topPadding;

  final double radius;

  final AppbarStyle style;

  _MySliverAppBarDelegate({
    this.leading,
    required this.title,
    this.actions,
    required this.topPadding,
    this.radius = 0,
    this.style = AppbarStyle.blur,
  });

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    var body = Row(
      children: [
        const SizedBox(width: 4),
        leading ??
            (Navigator.of(context).canPop()
                ? Tooltip(
                    message: "Back".tl,
                    child: LiquidIconButton(
                      icon: Icon(
                        App.isIOS
                            ? Icons.arrow_back_ios_new_rounded
                            : Icons.arrow_back_rounded,
                        size: App.isIOS ? 20 : 24,
                      ),
                      onPressed: () => Navigator.maybePop(context),
                    ),
                  )
                : const SizedBox()),
        const SizedBox(width: 12),
        Expanded(
          child: DefaultTextStyle(
            style: DefaultTextStyle.of(context).style.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            child: title,
          ),
        ),
        ...?actions,
        const SizedBox(width: 8),
      ],
    ).paddingTop(topPadding);

    if (PlainUiScope.active(context)) {
      return SizedBox.expand(
        child: Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: body,
        ),
      );
    }
    if (LiquidGlass.active(context)) {
      return SizedBox.expand(
        child: BackdropGroup(
          child: BlurEffect(
            blur: VeneraDesignTokens.of(context).blurSigma,
            child: Material(
              color:
                  Theme.of(context).appBarTheme.backgroundColor ??
                  Theme.of(
                    context,
                  ).scaffoldBackgroundColor.withValues(alpha: 0.72),
              elevation: 0,
              borderRadius: BorderRadius.circular(radius),
              child: body,
            ),
          ),
        ),
      );
    }
    if (style == AppbarStyle.blur) {
      return SizedBox.expand(
        child: BlurEffect(
          blur: VeneraDesignTokens.of(context).blurSigma,
          child: Material(
            color:
                Theme.of(context).appBarTheme.backgroundColor ??
                (App.isIOS
                    ? VeneraDesignTokens.of(context).glassStrongSurface
                    : context.colorScheme.surface.toOpacity(0.86)),
            elevation: 0,
            borderRadius: BorderRadius.circular(radius),
            child: body,
          ),
        ),
      );
    } else {
      return SizedBox.expand(
        child: Material(
          color:
              Theme.of(context).appBarTheme.backgroundColor ??
              context.colorScheme.surface,
          elevation: shrinkOffset == 0 ? 0 : 0.5,
          shadowColor: context.colorScheme.shadow.toOpacity(0.2),
          borderRadius: BorderRadius.circular(radius),
          child: body,
        ),
      );
    }
  }

  @override
  double get maxExtent => _kAppBarHeight + topPadding;

  @override
  double get minExtent => _kAppBarHeight + topPadding;

  @override
  bool shouldRebuild(SliverPersistentHeaderDelegate oldDelegate) {
    return oldDelegate is! _MySliverAppBarDelegate ||
        leading != oldDelegate.leading ||
        title != oldDelegate.title ||
        actions != oldDelegate.actions ||
        topPadding != oldDelegate.topPadding ||
        radius != oldDelegate.radius ||
        style != oldDelegate.style;
  }
}

class AppTabBar extends StatefulWidget {
  const AppTabBar({
    super.key,
    this.controller,
    required this.tabs,
    this.actionButton,
    this.trailing,
    this.withUnderLine = true,
  });

  final TabController? controller;

  final List<Tab> tabs;

  final Widget? actionButton;

  /// A fixed action shown after the horizontally scrollable tabs.
  final Widget? trailing;

  final bool withUnderLine;

  @override
  State<AppTabBar> createState() => _AppTabBarState();
}

class _AppTabBarState extends State<AppTabBar> {
  late TabController _controller;

  late List<GlobalKey> keys;

  static const _kTabHeight = 48.0;

  static const tabPadding = EdgeInsets.symmetric(horizontal: 6, vertical: 6);

  static const tabRadius = 8.0;

  _IndicatorPainter? painter;

  var scrollController = ScrollController();

  TabController? _controllerWithListener;

  Animation<double>? _tabAnimation;

  var tabBarKey = GlobalKey();

  var scrollViewportKey = GlobalKey();

  var offsets = <double>[];

  @override
  void initState() {
    keys = widget.tabs.map((e) => GlobalKey()).toList();
    super.initState();
  }

  @override
  void dispose() {
    _tabAnimation?.removeListener(onTabChanged);
    scrollController.dispose();
    super.dispose();
  }

  PageStorageBucket get bucket => PageStorage.of(context);

  @override
  void didChangeDependencies() {
    _setController(widget.controller ?? DefaultTabController.of(context));
    initPainter();
    super.didChangeDependencies();
    var prevIndex = bucket.readState(context) as int?;
    if (prevIndex != null &&
        prevIndex != _controller.index &&
        prevIndex >= 0 &&
        prevIndex < widget.tabs.length) {
      _controller.index = prevIndex;
    }
  }

  @override
  void didUpdateWidget(covariant AppTabBar oldWidget) {
    if (widget.controller != oldWidget.controller) {
      _setController(widget.controller ?? DefaultTabController.of(context));
      initPainter();
    }
    super.didUpdateWidget(oldWidget);
  }

  void _setController(TabController controller) {
    var animation = controller.animation;
    if (_controllerWithListener == controller && _tabAnimation == animation) {
      return;
    }
    _tabAnimation?.removeListener(onTabChanged);
    _controller = controller;
    _controllerWithListener = controller;
    _tabAnimation = animation;
    _tabAnimation?.addListener(onTabChanged);
  }

  void initPainter() {
    var old = painter;
    painter = _IndicatorPainter(
      controller: _controller,
      color: context.colorScheme.primary,
      padding: tabPadding,
      radius: tabRadius,
    );
    if (old != null && old.offsets != null && old.itemHeight != null) {
      painter!.update(old.offsets!, old.itemHeight!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller.animation ?? _controller,
      builder: buildTabBar,
    );
  }

  void _tabLayoutCallback(List<double> offsets, double itemHeight) {
    painter!.update(offsets, itemHeight);
    this.offsets = offsets;
  }

  Widget buildTabBar(BuildContext context, Widget? _) {
    var scrollable = SmoothScrollProvider(
      controller: scrollController,
      builder: (context, controller, physics) {
        return SingleChildScrollView(
          key: const PageStorageKey('scroll'),
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          controller: controller,
          physics: physics is BouncingScrollPhysics
              ? const ClampingScrollPhysics()
              : physics,
          child: CustomPaint(
            painter: painter,
            child: _TabRow(
              callback: _tabLayoutCallback,
              children: List.generate(widget.tabs.length, buildTab)
                ..addIfNotNull(widget.actionButton?.padding(tabPadding)),
            ),
          ).paddingHorizontal(4),
        );
      },
    );
    Widget child;
    if (widget.trailing == null) {
      child = SizedBox(
        key: scrollViewportKey,
        width: double.infinity,
        child: scrollable,
      );
    } else {
      child = Row(
        children: [
          Expanded(key: scrollViewportKey, child: scrollable),
          Container(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: context.colorScheme.outlineVariant,
                  width: 0.6,
                ),
              ),
            ),
            child: widget.trailing,
          ),
        ],
      );
    }
    return Container(
      key: tabBarKey,
      height: _kTabHeight,
      width: double.infinity,
      decoration: widget.withUnderLine
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: context.colorScheme.outlineVariant,
                  width: 0.6,
                ),
              ),
            )
          : null,
      child: widget.tabs.isEmpty ? const SizedBox() : child,
    );
  }

  int? previousIndex;

  void onTabChanged() {
    if (!mounted) {
      return;
    }
    final int i = _controller.index;
    if (i == previousIndex) {
      return;
    }
    previousIndex = i;
    bucket.writeState(context, i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _controller.index != i) {
        return;
      }
      updateScrollOffset(i);
    });
  }

  void updateScrollOffset(int i) {
    if (!mounted ||
        i < 0 ||
        i + 1 >= offsets.length ||
        !scrollController.hasClients) {
      return;
    }
    final tabBarContext =
        scrollViewportKey.currentContext ?? tabBarKey.currentContext;
    final renderObject = tabBarContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) {
      return;
    }
    // try to scroll to center the tab
    final double tabLeft = offsets[i];
    final double tabRight = offsets[i + 1];
    final double tabWidth = tabRight - tabLeft;
    final double tabCenter = tabLeft + tabWidth / 2;
    final double tabBarWidth = renderObject.size.width;
    double scrollOffset = tabCenter - tabBarWidth / 2;
    if (scrollOffset == scrollController.offset) {
      return;
    }
    scrollOffset = scrollOffset.clamp(
      0.0,
      scrollController.position.maxScrollExtent,
    );
    scrollController.animateTo(
      scrollOffset,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
    );
  }

  void onTabClicked(int i) {
    _controller.animateTo(i);
  }

  Widget buildTab(int i) {
    final isSelected = i == _controller.animation?.value.round();
    return InkWell(
      onTap: () => onTabClicked(i),
      borderRadius: BorderRadius.circular(tabRadius),
      child: KeyedSubtree(
        key: keys[i],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DefaultTextStyle(
            style: DefaultTextStyle.of(context).style.copyWith(
              color: isSelected
                  ? context.colorScheme.primary
                  : context.colorScheme.onSurfaceVariant,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            ),
            child: widget.tabs[i],
          ),
        ),
      ),
    ).padding(tabPadding);
  }
}

class TabPageSelectorItem {
  const TabPageSelectorItem({
    required this.label,
    this.subtitle,
    this.searchTerms = '',
  });

  final String label;

  final String? subtitle;

  final String searchTerms;
}

class TabPageSelectorButton extends StatelessWidget {
  const TabPageSelectorButton({
    super.key,
    required this.controller,
    required this.items,
    this.onManage,
  });

  final TabController controller;

  final List<TabPageSelectorItem> items;

  final VoidCallback? onManage;

  Future<void> _openSelector(BuildContext context) async {
    if (items.isEmpty) {
      return;
    }
    var selectedIndex = controller.index;
    if (selectedIndex < 0 || selectedIndex >= items.length) {
      selectedIndex = 0;
    }
    final result = await showPopUpWidget<Object?>(
      context,
      _TabPageSelectorPanel(
        items: items,
        selectedIndex: selectedIndex,
        canManage: onManage != null,
      ),
    );
    if (!context.mounted) {
      return;
    }
    if (result is int && result >= 0 && result < controller.length) {
      controller.animateTo(result);
    } else if (result == _TabPageSelectorAction.manage) {
      onManage?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: _AppTabBarState._kTabHeight,
      child: LiquidIconButton(
        tooltip: 'Select Source'.tl,
        icon: const Icon(Icons.format_list_bulleted_rounded),
        onPressed: items.isEmpty ? null : () => _openSelector(context),
      ),
    );
  }
}

enum _TabPageSelectorAction { manage }

class _TabPageSelectorPanel extends StatefulWidget {
  const _TabPageSelectorPanel({
    required this.items,
    required this.selectedIndex,
    required this.canManage,
  });

  final List<TabPageSelectorItem> items;

  final int selectedIndex;

  final bool canManage;

  @override
  State<_TabPageSelectorPanel> createState() => _TabPageSelectorPanelState();
}

class _TabPageSelectorPanelState extends State<_TabPageSelectorPanel> {
  static const _itemExtent = 64.0;

  late final TextEditingController searchController;

  late final ScrollController scrollController;

  var query = '';

  @override
  void initState() {
    super.initState();
    searchController = TextEditingController();
    final initialOffset = widget.selectedIndex * _itemExtent - _itemExtent;
    scrollController = ScrollController(
      initialScrollOffset: initialOffset > 0 ? initialOffset : 0,
    );
  }

  @override
  void dispose() {
    searchController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  List<int> get filteredIndexes {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) {
      return List.generate(widget.items.length, (index) => index);
    }
    return List.generate(widget.items.length, (index) => index).where((index) {
      final item = widget.items[index];
      return item.label.toLowerCase().contains(normalizedQuery) ||
          (item.subtitle?.toLowerCase().contains(normalizedQuery) ?? false) ||
          item.searchTerms.toLowerCase().contains(normalizedQuery);
    }).toList();
  }

  void updateQuery(String value) {
    setState(() {
      query = value;
    });
    if (scrollController.hasClients) {
      scrollController.jumpTo(0);
    }
  }

  void closeWith(Object result) {
    Navigator.of(context, rootNavigator: true).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final indexes = filteredIndexes;
    return PopUpWidgetScaffold(
      title: 'Select Source'.tl,
      tailing: [
        if (widget.canManage)
          TextButton.icon(
            icon: const Icon(Icons.tune_rounded),
            label: Text('Manage'.tl),
            onPressed: () => closeWith(_TabPageSelectorAction.manage),
          ),
      ],
      body: Material(
        color: context.colorScheme.surface,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: AppSearchField(
                controller: searchController,
                hintText: 'Search Sources'.tl,
                autofocus: true,
                onChanged: updateQuery,
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${'Enabled'.tl} ${widget.items.length}',
                style: ts.s12.withColor(context.colorScheme.onSurfaceVariant),
              ).paddingHorizontal(16).paddingVertical(6),
            ),
            Expanded(
              child: ClipRect(
                child: indexes.isEmpty
                    ? Center(
                        child: Text(
                          'No matching items'.tl,
                          style: ts.withColor(
                            context.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        itemExtent: _itemExtent,
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                        itemCount: indexes.length,
                        itemBuilder: (context, visibleIndex) {
                          final index = indexes[visibleIndex];
                          final item = widget.items[index];
                          final selected = index == widget.selectedIndex;
                          return ListTile(
                            selected: selected,
                            selectedTileColor:
                                context.colorScheme.secondaryContainer,
                            selectedColor:
                                context.colorScheme.onSecondaryContainer,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            title: Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: item.subtitle == null
                                ? null
                                : Text(
                                    item.subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                            trailing: selected
                                ? const Icon(Icons.check_rounded)
                                : null,
                            onTap: () => closeWith(index),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _TabRenderCallback =
    void Function(List<double> offsets, double itemHeight);

class _TabRow extends Row {
  const _TabRow({required this.callback, required super.children});

  final _TabRenderCallback callback;

  @override
  RenderFlex createRenderObject(BuildContext context) {
    return _RenderTabFlex(
      direction: Axis.horizontal,
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.center,
      textDirection: Directionality.of(context),
      verticalDirection: VerticalDirection.down,
      callback: callback,
    );
  }

  @override
  void updateRenderObject(BuildContext context, _RenderTabFlex renderObject) {
    super.updateRenderObject(context, renderObject);
    renderObject.callback = callback;
  }
}

class _RenderTabFlex extends RenderFlex {
  _RenderTabFlex({
    required super.direction,
    required super.mainAxisSize,
    required super.mainAxisAlignment,
    required super.crossAxisAlignment,
    required TextDirection super.textDirection,
    required super.verticalDirection,
    required this.callback,
  });

  _TabRenderCallback callback;

  @override
  void performLayout() {
    super.performLayout();
    RenderBox? child = firstChild;
    final List<double> xOffsets = <double>[];
    while (child != null) {
      final FlexParentData childParentData =
          child.parentData! as FlexParentData;
      xOffsets.add(childParentData.offset.dx);
      assert(child.parentData == childParentData);
      child = childParentData.nextSibling;
    }
    xOffsets.add(size.width);
    callback(xOffsets, firstChild!.size.height);
  }
}

class _IndicatorPainter extends CustomPainter {
  _IndicatorPainter({
    required this.controller,
    required this.color,
    required this.padding,
    this.radius = 4.0,
  }) : super(repaint: controller.animation);

  final TabController controller;
  final Color color;
  final EdgeInsets padding;
  final double radius;

  List<double>? offsets;
  double? itemHeight;
  Rect? _currentRect;

  void update(List<double> offsets, double itemHeight) {
    this.offsets = offsets;
    this.itemHeight = itemHeight;
  }

  int get maxTabIndex => offsets!.length - 2;

  Rect indicatorRect(Size tabBarSize, int tabIndex) {
    assert(offsets != null);
    assert(offsets!.isNotEmpty);
    assert(tabIndex >= 0);
    assert(tabIndex <= maxTabIndex);
    var (tabLeft, tabRight) = (offsets![tabIndex], offsets![tabIndex + 1]);

    const horizontalPadding = 12.0;

    var rect = Rect.fromLTWH(
      tabLeft + padding.left + horizontalPadding,
      _AppTabBarState._kTabHeight - 3.6,
      tabRight - tabLeft - padding.horizontal - horizontalPadding * 2,
      3,
    );

    return rect;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (offsets == null || itemHeight == null) {
      return;
    }
    final double index = controller.index.toDouble();
    final double value = controller.animation!.value;
    final bool ltr = index > value;
    final int from = (ltr ? value.floor() : value.ceil()).clamp(0, maxTabIndex);
    final int to = (ltr ? from + 1 : from - 1).clamp(0, maxTabIndex);
    final Rect fromRect = indicatorRect(size, from);
    final Rect toRect = indicatorRect(size, to);
    _currentRect = Rect.lerp(fromRect, toRect, (value - from).abs());
    final Paint paint = Paint()..color = color;
    final RRect rrect = RRect.fromRectAndCorners(
      _currentRect!,
      topLeft: Radius.circular(radius),
      topRight: Radius.circular(radius),
    );
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}

class TabViewBody extends StatefulWidget {
  /// Create a tab view body, which will show the child at the current tab index.
  const TabViewBody({super.key, required this.children, this.controller});

  final List<Widget> children;

  final TabController? controller;

  @override
  State<TabViewBody> createState() => _TabViewBodyState();
}

class _TabViewBodyState extends State<TabViewBody> {
  late TabController _controller;

  int _currentIndex = 0;

  void updateIndex() {
    if (_controller.index != _currentIndex) {
      setState(() {
        _currentIndex = _controller.index;
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller = widget.controller ?? DefaultTabController.of(context);
    _currentIndex = _controller.index;
    _controller.addListener(updateIndex);
  }

  @override
  void dispose() {
    super.dispose();
    _controller.removeListener(updateIndex);
  }

  @override
  Widget build(BuildContext context) {
    return widget.children[_currentIndex];
  }
}

class SearchBarController {
  _SearchBarMixin? _state;

  final void Function(String text)? onSearch;

  String currentText;

  void setText(String text) {
    currentText = text;
    _state?.setText(text);
  }

  String get text => _state?.getText() ?? '';

  set text(String text) {
    setText(text);
  }

  SearchBarController({this.onSearch, this.currentText = ''});
}

abstract mixin class _SearchBarMixin {
  void setText(String text);

  String getText();
}

class SliverSearchBar extends StatefulWidget {
  const SliverSearchBar({
    super.key,
    required this.controller,
    this.onChanged,
    this.action,
    this.focusNode,
  });

  final SearchBarController controller;

  final void Function(String)? onChanged;

  final Widget? action;

  final FocusNode? focusNode;

  @override
  State<SliverSearchBar> createState() => _SliverSearchBarState();
}

class _SliverSearchBarState extends State<SliverSearchBar>
    with _SearchBarMixin {
  late TextEditingController _editingController;

  late SearchBarController _controller;

  @override
  void initState() {
    _controller = widget.controller;
    _controller._state = this;
    _editingController = TextEditingController(text: _controller.currentText);
    super.initState();
  }

  @override
  void didUpdateWidget(covariant SliverSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller == oldWidget.controller) {
      return;
    }
    _controller.currentText = _editingController.text;
    if (_controller._state == this) {
      _controller._state = null;
    }
    _controller = widget.controller;
    _controller._state = this;
    _editingController.text = _controller.currentText;
  }

  @override
  void dispose() {
    _controller.currentText = _editingController.text;
    if (_controller._state == this) {
      _controller._state = null;
    }
    _editingController.dispose();
    super.dispose();
  }

  @override
  void setText(String text) {
    _controller.currentText = text;
    _editingController.text = text;
  }

  @override
  String getText() {
    return _editingController.text;
  }

  @override
  Widget build(BuildContext context) {
    return SliverPersistentHeader(
      pinned: true,
      delegate: _SliverSearchBarDelegate(
        editingController: _editingController,
        controller: _controller,
        topPadding: MediaQuery.paddingOf(context).top,
        onChanged: widget.onChanged,
        action: widget.action,
        focusNode: widget.focusNode,
      ),
    );
  }
}

class _SliverSearchBarDelegate extends SliverPersistentHeaderDelegate {
  final TextEditingController editingController;

  final SearchBarController controller;

  final double topPadding;

  final void Function(String)? onChanged;

  final Widget? action;

  final FocusNode? focusNode;

  const _SliverSearchBarDelegate({
    required this.editingController,
    required this.controller,
    required this.topPadding,
    this.onChanged,
    this.action,
    this.focusNode,
  });

  static const _kAppBarHeight = 52.0;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final tokens = VeneraDesignTokens.of(context);
    final useGlass = LiquidGlass.active(context);
    final searchRow = Row(
      children: [
        Expanded(
          child: LiquidTextField(
            textInputAction: TextInputAction.search,
            focusNode: focusNode,
            controller: editingController,
            contextMenuBuilder: veneraTextContextMenuBuilder,
            decoration: InputDecoration(
              hintText: "Search".tl,
              border: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
            ),
            onSubmitted: (text) {
              controller.onSearch?.call(text);
            },
            onChanged: (value) {
              controller.currentText = value;
              onChanged?.call(value);
            },
          ),
        ),
        ListenableBuilder(
          listenable: editingController,
          builder: (context, child) {
            if (editingController.text.isEmpty) {
              return const SizedBox.shrink();
            }
            return SizedBox(
              width: 32,
              height: 32,
              child: IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                iconSize: 18,
                tooltip: 'Clear'.tl,
                icon: const Icon(Icons.clear_rounded),
                onPressed: () {
                  editingController.clear();
                  controller.currentText = '';
                  onChanged?.call("");
                },
              ),
            );
          },
        ),
        const SizedBox(width: 2),
      ],
    );
    final Widget searchField = useGlass
        ? SizedBox(
            height: 40,
            child: LiquidGlassSurface(
              capsule: true,
              variant: LiquidGlassVariant.regular,
              shadow: false,
              grouped: true,
              child: searchRow,
            ),
          )
        : Container(
            height: 40,
            decoration: BoxDecoration(
              color: tokens.controlSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: tokens.borderSubtle,
                width: VeneraDesignTokens.hairline,
              ),
            ),
            child: searchRow,
          );
    final bar = Container(
      height: _kAppBarHeight + topPadding,
      width: double.infinity,
      padding: EdgeInsets.only(top: topPadding),
      decoration: BoxDecoration(
        color: useGlass
            ? Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.72)
            : Theme.of(context).colorScheme.surface,
        border: useGlass
            ? null
            : Border(
                bottom: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 4),
          Tooltip(
            message: 'Back'.tl,
            child: LiquidIconButton(
              constraints: const BoxConstraints.tightFor(width: 40, height: 44),
              padding: EdgeInsets.zero,
              icon: Icon(
                App.isIOS
                    ? Icons.arrow_back_ios_new_rounded
                    : Icons.arrow_back_rounded,
                size: App.isIOS ? 20 : 22,
              ),
              onPressed: () => Navigator.maybePop(context),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(child: searchField),
          if (action != null) ...[
            const SizedBox(width: 4),
            action!,
          ],
          const SizedBox(width: 4),
        ],
      ),
    );
    return useGlass
        ? BackdropGroup(child: BlurEffect(blur: tokens.blurSigma, child: bar))
        : bar;
  }

  @override
  double get maxExtent => _kAppBarHeight + topPadding;

  @override
  double get minExtent => _kAppBarHeight + topPadding;

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) {
    return oldDelegate is! _SliverSearchBarDelegate ||
        editingController != oldDelegate.editingController ||
        controller != oldDelegate.controller ||
        topPadding != oldDelegate.topPadding ||
        action != oldDelegate.action ||
        onChanged != oldDelegate.onChanged ||
        focusNode != oldDelegate.focusNode;
  }
}

class AppSearchBar extends StatefulWidget {
  const AppSearchBar({super.key, required this.controller, this.action});

  final SearchBarController controller;

  final Widget? action;

  @override
  State<AppSearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<AppSearchBar> with _SearchBarMixin {
  late TextEditingController _editingController;

  late SearchBarController _controller;

  @override
  void setText(String text) {
    _controller.currentText = text;
    _editingController.text = text;
  }

  @override
  String getText() {
    return _editingController.text;
  }

  @override
  void initState() {
    _controller = widget.controller;
    _controller._state = this;
    _editingController = TextEditingController(text: _controller.currentText);
    super.initState();
  }

  @override
  void didUpdateWidget(covariant AppSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller == oldWidget.controller) {
      return;
    }
    _controller.currentText = _editingController.text;
    if (_controller._state == this) {
      _controller._state = null;
    }
    _controller = widget.controller;
    _controller._state = this;
    _editingController.text = _controller.currentText;
  }

  @override
  void dispose() {
    _controller.currentText = _editingController.text;
    if (_controller._state == this) {
      _controller._state = null;
    }
    _editingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    final tokens = VeneraDesignTokens.of(context);
    final useGlass = LiquidGlass.active(context);
    final searchRow = Row(
      children: [
        Expanded(
          child: LiquidTextField(
            textInputAction: TextInputAction.search,
            controller: _editingController,
            contextMenuBuilder: veneraTextContextMenuBuilder,
            decoration: InputDecoration(
              hintText: "Search".tl,
              border: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
            ),
            onChanged: (value) => _controller.currentText = value,
            onSubmitted: (text) {
              _controller.onSearch?.call(text);
            },
          ),
        ),
        ListenableBuilder(
          listenable: _editingController,
          builder: (context, child) {
            if (_editingController.text.isEmpty) {
              return const SizedBox.shrink();
            }
            return SizedBox(
              width: 32,
              height: 32,
              child: IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                iconSize: 18,
                tooltip: 'Clear'.tl,
                icon: const Icon(Icons.clear_rounded),
                onPressed: () {
                  _editingController.clear();
                  _controller.currentText = '';
                },
              ),
            );
          },
        ),
        const SizedBox(width: 2),
      ],
    );
    final Widget searchField = useGlass
        ? SizedBox(
            height: 40,
            child: LiquidGlassSurface(
              capsule: true,
              variant: LiquidGlassVariant.regular,
              shadow: false,
              grouped: true,
              child: searchRow,
            ),
          )
        : Container(
            height: 40,
            decoration: BoxDecoration(
              color: tokens.controlSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: tokens.borderSubtle,
                width: VeneraDesignTokens.hairline,
              ),
            ),
            child: searchRow,
          );
    final bar = Container(
      height: _kAppBarHeight + topPadding,
      width: double.infinity,
      padding: EdgeInsets.only(top: topPadding),
      decoration: BoxDecoration(
        color: useGlass
            ? Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.72)
            : null,
        border: useGlass
            ? null
            : Border(
                bottom: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 4),
          Tooltip(
            message: 'Back'.tl,
            child: LiquidIconButton(
              constraints: const BoxConstraints.tightFor(width: 40, height: 44),
              padding: EdgeInsets.zero,
              icon: Icon(
                App.isIOS
                    ? Icons.arrow_back_ios_new_rounded
                    : Icons.arrow_back_rounded,
                size: App.isIOS ? 20 : 22,
              ),
              onPressed: () => Navigator.maybePop(context),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(child: searchField),
          if (widget.action != null) ...[
            const SizedBox(width: 4),
            widget.action!,
          ],
          const SizedBox(width: 4),
        ],
      ),
    );
    return useGlass
        ? BackdropGroup(child: BlurEffect(blur: tokens.blurSigma, child: bar))
        : bar;
  }
}

class TabActionButton extends StatelessWidget {
  const TabActionButton({
    super.key,
    required this.icon,
    required this.text,
    required this.onPressed,
  });

  final Icon icon;

  final String text;

  final void Function() onPressed;

  static const _kTabHeight = 46.0;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: _kTabHeight,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: IconTheme(
          data: IconThemeData(size: 20, color: context.colorScheme.primary),
          child: Row(
            children: [
              icon,
              const SizedBox(width: 8),
              Text(text, style: ts.withColor(context.colorScheme.primary)),
            ],
          ),
        ),
      ),
    );
  }
}
