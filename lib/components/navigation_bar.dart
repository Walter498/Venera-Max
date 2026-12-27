part of 'components.dart';

class PaneItemEntry {
  String label;

  IconData icon;

  IconData activeIcon;

  PaneItemEntry({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

class PaneActionEntry {
  String label;

  IconData icon;

  VoidCallback onTap;

  PaneActionEntry({
    required this.label,
    required this.icon,
    required this.onTap,
  });
}

class NaviPane extends StatefulWidget {
  const NaviPane({
    required this.paneItems,
    required this.paneActions,
    required this.pageBuilder,
    this.initialPage = 0,
    this.onPageChanged,
    required this.observer,
    required this.navigatorKey,
    super.key,
  });

  final List<PaneItemEntry> paneItems;

  final List<PaneActionEntry> paneActions;

  final Widget Function(int page) pageBuilder;

  final void Function(int index)? onPageChanged;

  final int initialPage;

  final NaviObserver observer;

  final GlobalKey<NavigatorState> navigatorKey;

  @override
  State<NaviPane> createState() => NaviPaneState();

  static NaviPaneState of(BuildContext context) {
    return context.findAncestorStateOfType<NaviPaneState>()!;
  }
}

typedef NaviItemTapListener = void Function(int);

class NaviPaneState extends State<NaviPane>
    with SingleTickerProviderStateMixin {
  bool _canPop = true;

  late int _currentPage = widget.initialPage;

  int get currentPage => _currentPage;

  set currentPage(int value) {
    if (value == _currentPage) return;
    _currentPage = value;
    widget.onPageChanged?.call(value);
  }

  void Function()? mainViewUpdateHandler;

  late AnimationController controller;

  final _naviItemTapListeners = <NaviItemTapListener>[];

  void addNaviItemTapListener(NaviItemTapListener listener) {
    _naviItemTapListeners.add(listener);
  }

  void removeNaviItemTapListener(NaviItemTapListener listener) {
    _naviItemTapListeners.remove(listener);
  }

  // Leave enough room for the icon and its short navigation label.
  static const _kBottomBarHeight = 64.0;

  static const _kFoldedSideBarWidth = 72.0;

  static const _kSideBarWidth = 224.0;

  static const _kTopBarHeight = 48.0;

  double get bottomBarHeight =>
      _kBottomBarHeight + MediaQuery.paddingOf(context).bottom;

  void onNavigatorStateChange() {
    onRebuild(context);
  }

  void updatePage(int index) {
    for (var listener in _naviItemTapListeners) {
      listener(index);
    }
    if (widget.observer.routes.length > 1) {
      widget.navigatorKey.currentState!.popUntil((route) => route.isFirst);
    }
    if (currentPage == index) {
      return;
    }
    setState(() {
      currentPage = index;
    });
    mainViewUpdateHandler?.call();
  }

  @override
  void initState() {
    controller = AnimationController(
      duration: const Duration(milliseconds: 250),
      lowerBound: 0,
      upperBound: 3,
      vsync: this,
    );
    widget.observer.addListener(onNavigatorStateChange);
    super.initState();
  }

  @override
  void dispose() {
    controller.dispose();
    widget.observer.removeListener(onNavigatorStateChange);
    super.dispose();
  }

  double targetFormContext(BuildContext context) {
    var width = MediaQuery.sizeOf(context).width;
    double target = 0;
    if (width > changePoint) {
      target = 2;
    }
    if (width > changePoint2) {
      target = 3;
    }
    return target;
  }

  double? animationTarget;

  void onRebuild(BuildContext context) {
    double target = targetFormContext(context);
    if (controller.value != target || animationTarget != target) {
      if (controller.isAnimating) {
        if (animationTarget == target) {
          return;
        } else {
          controller.stop();
        }
      }
      controller.animateTo(target);
      animationTarget = target;
    }
  }

  @override
  Widget build(BuildContext context) {
    onRebuild(context);
    // Aspect-scoped reads: the shell must not rebuild on every keyboard
    // inset frame (#107), so avoid a full MediaQuery.of subscription here.
    final sideInsets =
        (App.isMobile &&
            MediaQuery.orientationOf(context) == Orientation.landscape)
        ? EdgeInsets.only(
            left: math.max(
              MediaQuery.viewPaddingOf(context).left,
              MediaQuery.systemGestureInsetsOf(context).left,
            ),
            right: math.max(
              MediaQuery.viewPaddingOf(context).right,
              MediaQuery.systemGestureInsetsOf(context).right,
            ),
          )
        : EdgeInsets.zero;
    return _NaviPopScope(
      action: () {
        if (App.mainNavigatorKey!.currentState!.canPop()) {
          App.mainNavigatorKey!.currentState!.maybePop();
        } else {
          SystemNavigator.pop();
        }
      },
      popGesture: App.isIOS && context.width >= changePoint,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, child) {
          final value = controller.value;
          Widget content = Stack(
            children: [
              Positioned(
                left: _kFoldedSideBarWidth * ((value - 2.0).clamp(-1.0, 0.0)),
                top: 0,
                bottom: 0,
                child: buildLeft(),
              ),
              Positioned.fill(
                left:
                    _kFoldedSideBarWidth * ((value - 1).clamp(0, 1)) +
                    (_kSideBarWidth - _kFoldedSideBarWidth) *
                        ((value - 2).clamp(0, 1)),
                child: buildMainView(),
              ),
            ],
          );
          if (sideInsets != EdgeInsets.zero) {
            content = Padding(padding: sideInsets, child: content);
          }
          return content;
        },
      ),
    );
  }

  Widget buildMainView() {
    return HeroControllerScope(
      controller: MaterialApp.createMaterialHeroController(),
      child: PopScope(
        canPop: _canPop,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) {
            return;
          }
          widget.navigatorKey.currentState?.maybePop(result);
        },
        child: NotificationListener<NavigationNotification>(
          onNotification: (NavigationNotification notification) {
            final bool nextCanPop = !notification.canHandlePop;
            if (nextCanPop != _canPop) {
              setState(() {
                _canPop = nextCanPop;
              });
            }
            return false;
          },
          child: Navigator(
            observers: [widget.observer],
            key: widget.navigatorKey,
            onGenerateRoute: (settings) => AppPageRoute(
              preventRebuild: false,
              builder: (context) {
                return _NaviMainView(state: this);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget buildMainViewContent() {
    return widget.pageBuilder(currentPage);
  }

  Widget buildTop() {
    final tokens = VeneraDesignTokens.of(context);
    final useGlass = LiquidGlass.active(context);
    final backgroundColor = useGlass
        ? Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.78)
        : App.isIOS
        ? tokens.glassSurface
        : tokens.contentSurface;
    final actions = widget.paneActions;
    final bar = Material(
      color: backgroundColor,
      child: Container(
        padding: const EdgeInsets.only(left: 16, right: 12),
        height: _kTopBarHeight,
        width: double.infinity,
        child: Row(
          children: [
            Expanded(
              child: Text(
                widget.paneItems[currentPage].label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    (useGlass
                            ? Theme.of(context).textTheme.headlineLarge
                            : Theme.of(context).textTheme.titleLarge)
                        ?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.2,
                        ),
              ),
            ),
            if (useGlass && actions.isNotEmpty)
              BackdropGroup(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Tooltip(
                        message: actions[i].label,
                        child: SizedBox.square(
                          dimension: 42,
                          child: LiquidGlassInteractive(
                            capsule: true,
                            variant: LiquidGlassVariant.regular,
                            shadow: false,
                            grouped: true,
                            child: IconButton(
                              icon: Icon(actions[i].icon, size: 21),
                              color: Theme.of(context).colorScheme.onSurface,
                              constraints: const BoxConstraints.tightFor(
                                width: 42,
                                height: 42,
                              ),
                              padding: EdgeInsets.zero,
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                overlayColor: Colors.transparent,
                              ),
                              onPressed: actions[i].onTap,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              )
            else
              for (var action in actions)
                Tooltip(
                  message: action.label,
                  child: IconButton(
                    icon: Icon(action.icon),
                    color: tokens.mutedText,
                    constraints: const BoxConstraints.tightFor(
                      width: 44,
                      height: 44,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: action.onTap,
                  ),
                ),
          ],
        ),
      ),
    );
    return App.isIOS ? BlurEffect(blur: tokens.blurSigma, child: bar) : bar;
  }

  Widget buildBottom() {
    final tokens = VeneraDesignTokens.of(context);
    if (App.isIOS) {
      return _NativeIosTabBar(
        items: widget.paneItems,
        selectedIndex: currentPage,
        onSelected: updatePage,
      );
    }
    // Non-iOS platforms keep the existing adaptive Flutter navigation.
    // iOS uses the UIKit UITabBar above and never paints this custom bar.
    // Liquid Glass：全寬毛玻璃條（含底部安全區，不留黑色空隙）
    if (appdata.settings['ui_style'] == 'glass') {
      return ClipRRect(
        borderRadius: BorderRadius.zero,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: tokens.blurSigma,
            sigmaY: tokens.blurSigma,
          ),
          child: Container(
            // 高度含安全區，由本組件自己吃（外層不再 paddingBottom）
            height: _kBottomBarHeight + context.padding.bottom,
            padding: EdgeInsets.only(bottom: context.padding.bottom),
            decoration: BoxDecoration(
              color: tokens.glassSurface,
              borderRadius: BorderRadius.zero,
              border: Border(
                top: BorderSide(
                  color: tokens.separator,
                  width: VeneraDesignTokens.hairline,
                ),
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              textStyle: Theme.of(context).textTheme.labelSmall,
              child: Row(
                children:
                    List<Widget>.generate(widget.paneItems.length, (index) {
                  return Expanded(
                    child: _SingleBottomNaviWidget(
                      enabled: currentPage == index,
                      entry: widget.paneItems[index],
                      onTap: () {
                        updatePage(index);
                      },
                      key: ValueKey(index),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      );
    }
    return Material(
      textStyle: Theme.of(context).textTheme.labelSmall,
      elevation: 0,
      child: Container(
        height: _kBottomBarHeight,
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
              width: 1,
            ),
          ),
        ),
        child: Row(
          children: List<Widget>.generate(widget.paneItems.length, (index) {
            return Expanded(
              child: _SingleBottomNaviWidget(
                enabled: currentPage == index,
                entry: widget.paneItems[index],
                onTap: () {
                  updatePage(index);
                },
                key: ValueKey(index),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget buildAppLogo({double size = 32}) {
    return ClipOval(
      child: Image.asset(
        LauncherIconService.current.inAppLogoAsset,
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }

  Widget buildLeft() {
    final value = controller.value;
    const paddingHorizontal = 12.0;
    return Material(
      child: Container(
        width:
            _kFoldedSideBarWidth +
            (_kSideBarWidth - _kFoldedSideBarWidth) * ((value - 2).clamp(0, 1)),
        height: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: paddingHorizontal),
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
              width: 1.0,
            ),
          ),
        ),
        child: Column(
          children: [
            // Align the logo block with the main view's search bar: mirror the
            // search bar's top margin (8) and height (mobile 52 / desktop 46)
            // so the logo's vertical center lines up with the search box across
            // the divider. Keep these in sync with `_SearchBar` in home_page.dart.
            const SizedBox(height: 8),
            SizedBox(height: MediaQuery.paddingOf(context).top),
            SizedBox(
              height: App.isMobile ? 52 : 46,
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => updatePage(0),
                  child: value == 3
                      ? Row(
                          children: [
                            const SizedBox(width: 8),
                            buildAppLogo(),
                            const SizedBox(width: 10),
                            const Text(
                              'VeneraX',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        )
                      : Center(child: buildAppLogo()),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: buildLeftScrollable(value)),
          ],
        ),
      ),
    );
  }

  /// Builds the scrollable body of the side bar (nav items + actions).
  ///
  /// Uses the "scroll only when overflowing" pattern: the content fills the
  /// available height (keeping the actions pinned to the bottom via [Spacer])
  /// when there is room, but becomes scrollable in constrained heights such as
  /// landscape on phones, where it would otherwise overflow and be unreachable.
  Widget buildLeftScrollable(double value) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                children: [
                  ...List<Widget>.generate(
                    widget.paneItems.length,
                    (index) => _SideNaviWidget(
                      enabled: currentPage == index,
                      entry: widget.paneItems[index],
                      showTitle: value == 3,
                      onTap: () {
                        updatePage(index);
                      },
                      key: ValueKey(index),
                    ),
                  ),
                  const Spacer(),
                  ...List<Widget>.generate(
                    widget.paneActions.length,
                    (index) => _PaneActionWidget(
                      entry: widget.paneActions[index],
                      showTitle: value == 3,
                      key: ValueKey(index + widget.paneItems.length),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SideNaviWidget extends StatelessWidget {
  const _SideNaviWidget({
    required this.enabled,
    required this.entry,
    required this.onTap,
    required this.showTitle,
    super.key,
  });

  final bool enabled;

  final PaneItemEntry entry;

  final VoidCallback onTap;

  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final tokens = VeneraDesignTokens.of(context);
    final icon = Icon(
      enabled ? entry.activeIcon : entry.icon,
      color: enabled ? tokens.accent : tokens.mutedText,
    );
    final radius = BorderRadius.circular(tokens.controlRadius);
    return InkWell(
      borderRadius: radius,
      onTap: onTap,
      child: AnimatedContainer(
        duration: VeneraDesignTokens.motionFast,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        constraints: const BoxConstraints(minHeight: 44),
        decoration: BoxDecoration(
          color: enabled ? tokens.selectedSurface : null,
          borderRadius: radius,
        ),
        child: showTitle
            ? Row(
                children: [icon, const SizedBox(width: 12), Text(entry.label)],
              )
            : Align(alignment: Alignment.centerLeft, child: icon),
      ),
    ).paddingVertical(4);
  }
}

class _PaneActionWidget extends StatelessWidget {
  const _PaneActionWidget({
    required this.entry,
    required this.showTitle,
    super.key,
  });

  final PaneActionEntry entry;

  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(entry.icon);
    return InkWell(
      onTap: entry.onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        height: 38,
        child: showTitle
            ? Row(
                children: [icon, const SizedBox(width: 12), Text(entry.label)],
              )
            : Align(alignment: Alignment.centerLeft, child: icon),
      ),
    ).paddingVertical(4);
  }
}

class _SingleBottomNaviWidget extends StatefulWidget {
  const _SingleBottomNaviWidget({
    required this.enabled,
    required this.entry,
    required this.onTap,
    super.key,
  });

  final bool enabled;

  final PaneItemEntry entry;

  final VoidCallback onTap;

  @override
  State<_SingleBottomNaviWidget> createState() =>
      _SingleBottomNaviWidgetState();
}

class _SingleBottomNaviWidgetState extends State<_SingleBottomNaviWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController controller;

  bool isHovering = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _SingleBottomNaviWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      if (widget.enabled) {
        controller.forward(from: 0);
      } else {
        controller.reverse(from: 1);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    controller = AnimationController(
      value: widget.enabled ? 1 : 0,
      vsync: this,
      duration: _fastAnimationDuration,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: CurvedAnimation(parent: controller, curve: Curves.ease),
      builder: (context, child) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (details) => setState(() => isHovering = true),
          onExit: (details) => setState(() => isHovering = false),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: widget.onTap,
            child: buildContent(),
          ),
        );
      },
    );
  }

  Widget buildContent() {
    final value = controller.value;
    final tokens = VeneraDesignTokens.of(context);
    final icon = Icon(
      widget.enabled ? widget.entry.activeIcon : widget.entry.icon,
      color: widget.enabled ? tokens.accent : tokens.mutedText,
    );
    final iconSlot = SizedBox(
      height: 30,
      child: Container(
        width: 64,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          color: isHovering ? tokens.controlSurfacePressed : Colors.transparent,
        ),
        child: Center(
          child: Container(
            width: 32 + value * 32,
            height: 28,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              color: value != 0 ? tokens.selectedSurface : Colors.transparent,
            ),
            child: Center(child: icon),
          ),
        ),
      ),
    );
    final content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        iconSlot,
        const SizedBox(height: 2),
        Text(
          widget.entry.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            height: 1.1,
            fontWeight: widget.enabled ? FontWeight.w600 : FontWeight.w500,
            color: widget.enabled ? tokens.accent : tokens.mutedText,
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      label: widget.entry.label,
      selected: widget.enabled,
      child: Tooltip(
        message: widget.entry.label,
        child: SizedBox(width: double.infinity, height: 60, child: content),
      ),
    );
  }
}

class NaviObserver extends NavigatorObserver implements Listenable {
  var routes = Queue<Route>();

  int get pageCount {
    int count = 0;
    for (var route in routes) {
      if (route is AppPageRoute) {
        count++;
      }
    }
    return count;
  }

  @override
  void didPop(Route route, Route? previousRoute) {
    routes.removeLast();
    notifyListeners();
  }

  @override
  void didPush(Route route, Route? previousRoute) {
    routes.addLast(route);
    notifyListeners();
  }

  @override
  void didRemove(Route route, Route? previousRoute) {
    routes.remove(route);
    notifyListeners();
  }

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) {
    routes.remove(oldRoute);
    if (newRoute != null) {
      routes.add(newRoute);
    }
    notifyListeners();
  }

  List<VoidCallback> listeners = [];

  @override
  void addListener(VoidCallback listener) {
    listeners.add(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners.remove(listener);
  }

  void notifyListeners() {
    for (var listener in listeners) {
      listener();
    }
  }
}

class _NaviPopScope extends StatelessWidget {
  const _NaviPopScope({
    required this.child,
    this.popGesture = false,
    required this.action,
  });

  final Widget child;
  final bool popGesture;
  final VoidCallback action;

  static bool panStartAtEdge = false;

  @override
  Widget build(BuildContext context) {
    Widget res = child;
    if (popGesture) {
      res = GestureDetector(
        onPanStart: (details) {
          if (details.globalPosition.dx < 64) {
            panStartAtEdge = true;
          }
        },
        onPanEnd: (details) {
          if (details.velocity.pixelsPerSecond.dx < 0 ||
              details.velocity.pixelsPerSecond.dx > 0) {
            if (panStartAtEdge) {
              action();
            }
          }
          panStartAtEdge = false;
        },
        child: res,
      );
    }
    return res;
  }
}

class _NaviMainView extends StatefulWidget {
  const _NaviMainView({required this.state});

  final NaviPaneState state;

  @override
  State<_NaviMainView> createState() => _NaviMainViewState();
}

class _NaviMainViewState extends State<_NaviMainView> {
  NaviPaneState get state => widget.state;

  @override
  void initState() {
    state.mainViewUpdateHandler = () {
      setState(() {});
    };
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    var shouldShowAppBar = state.controller.value < 2;
    final media = MediaQuery.of(context);
    final bottomInsetForContent = (App.isIOS && shouldShowAppBar)
        ? math.max(0.0, state.bottomBarHeight - media.viewInsets.bottom)
        : media.padding.bottom;
    final topAndContent = Column(
      children: [
        if (shouldShowAppBar) state.buildTop().paddingTop(context.padding.top),
        Expanded(
          child: MediaQuery(
            data: media.copyWith(
              padding: media.padding.copyWith(
                top: shouldShowAppBar ? 0 : media.padding.top,
                bottom: bottomInsetForContent,
              ),
            ),
            // Keep the page slot tight to the main pane width and let scroll
            // content glide underneath the floating iOS Liquid Glass tab bar,
            // while propagating bottomBarHeight through MediaQuery.padding so
            // scrollable tails and SafeArea footers clear the bar cleanly.
            child: SizedBox.expand(
              child: App.isIOS
                  ? state.buildMainViewContent()
                  : AnimatedSwitcher(
                      duration: _fastAnimationDuration,
                      child: state.buildMainViewContent(),
                    ),
            ),
          ),
        ),
      ],
    );

    if (App.isIOS && shouldShowAppBar) {
      final bg = Theme.of(context).scaffoldBackgroundColor;
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: bg, child: topAndContent),
          if (SystemGlass.enabled)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: state.bottomBarHeight + 28,
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const ValueKey('liquid-tab-bar-scrim'),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        bg.withValues(alpha: 0),
                        bg.withValues(alpha: 0.06),
                        bg.withValues(alpha: 0.22),
                        bg.withValues(alpha: 0.56),
                        bg.withValues(alpha: 0.84),
                      ],
                      stops: const [0.0, 0.24, 0.52, 0.78, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: state.buildBottom(),
          ),
        ],
      );
    }

    return Column(
      children: [
        Expanded(child: topAndContent),
        if (shouldShowAppBar)
          appdata.settings['ui_style'] == 'glass'
              ? state.buildBottom()
              : state.buildBottom().paddingBottom(context.padding.bottom),
      ],
    );
  }
}
