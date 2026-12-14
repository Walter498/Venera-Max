part of 'components.dart';

/// The iOS home shell uses a real UIKit UITabBar for items and interaction.
/// Only legacy iOS receives a Flutter backdrop. UIKit owns all modern touches.
class _NativeIosTabBar extends StatefulWidget {
  const _NativeIosTabBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<PaneItemEntry> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  State<_NativeIosTabBar> createState() => _NativeIosTabBarState();
}

class _NativeIosTabBarState extends State<_NativeIosTabBar> {
  MethodChannel? _channel;
  bool? _usesSystemGlass;

  String get _viewType => 'venera/native_tab_bar';

  @override
  void didUpdateWidget(covariant _NativeIosTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _setSelectedIndex(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    _channel = null;
    super.dispose();
  }

  void _setSelectedIndex(int index) {
    _channel?.invokeMethod<void>('setSelectedIndex', index);
  }

  void _onPlatformViewCreated(int viewId) {
    final channel = MethodChannel('venera/native_tab_bar/$viewId');
    if (!mounted) return;
    _channel?.setMethodCallHandler(null);
    _channel = channel;
    channel.setMethodCallHandler((call) async {
      if (!mounted || !identical(_channel, channel)) return;
      if (call.method != 'onTabSelected') return;
      final index = call.arguments is int ? call.arguments as int : -1;
      if (index < 0 || index >= widget.items.length) return;
      widget.onSelected(index);
    });
    _setSelectedIndex(widget.selectedIndex);
    // Query the actual UIKit implementation, not a guessed OS version string.
    channel.invokeMethod<String>('getPresentation').then((presentation) {
      if (!mounted || !identical(_channel, channel)) return;
      setState(() => _usesSystemGlass = presentation == 'system');
    }).catchError((_) {
      if (mounted && identical(_channel, channel)) setState(() => _usesSystemGlass = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final labels = widget.items.map((item) => item.label).toList(growable: false);
    if (SystemGlass.enabled) {
      return SizedBox(height:NaviPaneState._kBottomBarHeight + bottomInset,
        child:Stack(fit:StackFit.expand,children:[
          IgnorePointer(child:DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
            begin:Alignment.topCenter,end:Alignment.bottomCenter,
            colors:[Theme.of(context).scaffoldBackgroundColor.withValues(alpha:0),
              Theme.of(context).scaffoldBackgroundColor.withValues(alpha:.32),
              Theme.of(context).scaffoldBackgroundColor.withValues(alpha:.86)],stops:const [0,.48,1])))),
          UiKitView(key:ValueKey(labels.join('\u0000')),viewType:_viewType,
          gestureRecognizers:<Factory<OneSequenceGestureRecognizer>>{
            Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
          },
          creationParams:{'labels':labels,'selectedIndex':widget.selectedIndex,
            'dark':Theme.of(context).brightness == Brightness.dark},
          creationParamsCodec:const StandardMessageCodec(),onPlatformViewCreated:_onPlatformViewCreated)]));
    }
    final radius = _usesSystemGlass == false
        ? const BorderRadius.vertical(top: Radius.circular(28)) : BorderRadius.zero;
    return SizedBox(
      height: NaviPaneState._kBottomBarHeight + bottomInset,
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // UIKit effects cannot reliably sample Flutter's composited
            // texture. Paint the backdrop in Flutter, below the real UITabBar.
            // Masking the material (not the content) keeps the upper edge clear.
            if (_usesSystemGlass == false) IgnorePointer(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Color(0x55000000),
                    Color(0xD9000000),
                    Colors.black,
                  ],
                  stops: [0, .34, .74, 1],
                ).createShader(bounds),
                child: BackdropFilter(
                  // ShaderMask creates a saveLayer; src prevents the filtered
                  // backdrop from being blended twice into that layer.
                  blendMode: BlendMode.src,
                  filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Theme.of(context).colorScheme.surface.withValues(alpha: 0),
                          Theme.of(context).colorScheme.surface.withValues(alpha: .20),
                          Colors.black.withValues(alpha: .26),
                          Colors.black.withValues(alpha: .40),
                        ],
                        stops: const [0, .34, .72, 1],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            UiKitView(
              key: ValueKey(labels.join('\u0000')),
              viewType: _viewType,
              hitTestBehavior: PlatformViewHitTestBehavior.opaque,
              creationParams: <String, Object>{
                'labels': labels,
                'selectedIndex': widget.selectedIndex,
              },
              creationParamsCodec: const StandardMessageCodec(),
              onPlatformViewCreated: _onPlatformViewCreated,
            ),
          ],
        ),
      ),
    );
  }
}
