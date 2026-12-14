part of 'components.dart';

/// Queried once before the first route. Tests and older hosts default to Flutter.
class GlassGroup extends InheritedWidget {
  const GlassGroup({required super.child, super.key});
  @override
  bool updateShouldNotify(GlassGroup oldWidget) => false;
}

abstract final class SystemGlass {
  static String? symbol(Widget? icon) => icon is Icon ? _glassSymbol(icon.icon) : null;
  static const bridge = MethodChannel('venera/method_channel');
  static bool _available = false;
  static bool get enabled => _available && App.isIOS;
  static Future<void> initialize() async {
    if (!App.isIOS) return;
    try {
      _available = await bridge.invokeMethod<bool>('supportsGlass') == true;
    } on PlatformException { _available = false; }
      on MissingPluginException { _available = false; }
  }

  static Widget button(BuildContext context, String title, VoidCallback? tap, {
    String? symbol, String? hint, VoidCallback? hold, bool primary = false,
    bool active = false, bool loading = false, double? width, double height = 44,
    List<String>? labels, int index = -1, ValueChanged<int>? pick, Color? tint,
  }) {
    final theme = Theme.of(context);
    final painter = TextPainter(text: TextSpan(text: title,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1)..layout();
    final needed = title.isEmpty ? 44.0 : painter.width.ceilToDouble() + (symbol == null ? 32 : 60);
    final h = math.max(height, painter.height + 14);
    painter.dispose();
    return SizedBox(height: h, width: width ?? needed, child: GlassNode({
      'kind':'button','title':title,'symbol':symbol,'hint':hint ?? title,'long':hold != null,
      'enabled': !loading && (tap != null || pick != null || hold != null),
      'active':active,'primary':primary,'loading':loading,'labels':labels,'index':index,
      'tint':(tint ?? (primary || active ? theme.colorScheme.primary : null))?.toARGB32(),
    }, tap:tap, hold:hold, pick:pick));
  }

  static Widget slider({required double min, required double max, required double value,
      required int divisions,required ValueChanged<double> onChanged,
      ValueChanged<double>? onChangeEnd, bool reversed=false, String label=''}) {
    if (!enabled || divisions < 1 || max <= min) {
      return Slider(value:value,min:min,max:max,divisions:divisions > 0 ? divisions : null,
        onChanged:onChanged,onChangeEnd:onChangeEnd);
    }
    final index = ((value-min)/(max-min)*divisions).round().clamp(0,divisions);
    var current = value;
    return SizedBox(height:44,child:GlassNode({'kind':'slider','index':index,
      'steps':divisions,'reversed':reversed,'title':label},pick:(i){
        final next = min + i * (max - min) / divisions;
        if (current != next) { current = next; onChanged(next); }
      },hold:()=>onChangeEnd?.call(current)));
  }

  static Widget toggle(String label, bool value, ValueChanged<bool>? changed) {
    if (!enabled) return Switch(value:value, onChanged:changed);
    return SizedBox(width: 64, height:44, child: Center(child: SizedBox(width:62, height:31,
      child:GlassNode({'kind':'toggle','index':value ? 1 : 0,'title':label,
        'enabled':changed != null},pick:(i)=>changed?.call(i == 1)))));
  }

  static Widget layer(Widget child, {double radius = 24, Color? tint, bool? dark}) {
    if (!enabled) return child;
    // Only the non-positioned child contributes intrinsic measurements.
    return Stack(fit: StackFit.passthrough, children:[
      Positioned.fill(child: IgnorePointer(child: ExcludeSemantics(child: GlassNode({
        'kind':'surface','radius':radius,'tint':tint?.toARGB32(), 'dark':dark,
      })))), child,
    ]);
  }

  static Widget background(BuildContext context, Set<WidgetState> states, Widget? child) {
    final pressed = states.contains(WidgetState.pressed);
    if (!enabled || states.contains(WidgetState.disabled) || context.dependOnInheritedWidgetOfExactType<GlassGroup>() != null) return child ?? const SizedBox.shrink();
    return layer(child ?? const SizedBox.shrink(), radius: 22,
        tint: pressed ? Theme.of(context).colorScheme.primary.withValues(alpha:.17) : null);
  }
}

/// Single owner for a platform view's event channel. State updates do not recreate
/// a pressed button or change the mapping of an open menu to its actions.
class GlassNode extends StatefulWidget {
  const GlassNode(this.params,{this.tap,this.hold,this.pick,super.key});
  final Map<String,Object?> params;
  final VoidCallback? tap, hold;
  final ValueChanged<int>? pick;
  @override
  State<GlassNode> createState()=>_GlassNodeState();
}

class _GlassNodeState extends State<GlassNode> {
  MethodChannel? _channel;
  Map<String,Object?> _current = const {};
  String? _sent;
  void _sync() {
    final channel = _channel;
    if (channel == null) return;
    final next = jsonEncode(_current);
    if (_sent == next) return;
    _sent = next;
    channel.invokeMethod<void>('update',_current).catchError((Object e) {
      if (mounted && _channel == channel) debugPrint('Glass update: $e');
    });
  }
  void _created(int id) {
    if (!mounted) return;
    _channel?.setMethodCallHandler(null);
    final channel = MethodChannel('venera/glass/$id');
    _channel = channel;
    channel.setMethodCallHandler((call) async {
      if (!mounted || _channel != channel || _current['enabled'] == false) return;
      if (call.method == 'tap') widget.tap?.call();
      if (call.method == 'hold' || call.method == 'end') widget.hold?.call();
      if (call.method == 'pick' && call.arguments is int) {
        final i = call.arguments as int;
        final count = (_current['labels'] as List?)?.length ?? ((_current['steps'] as int? ?? 1) + 1);
        if (i >= 0 && i < count) widget.pick?.call(i);
      }
    });
    _sent = null;
    _sync();
  }
  @override
  void dispose(){ _channel?.setMethodCallHandler(null); _channel = null; super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final p = widget.params;
    final kind = p['kind'];
    _current = {...p, 'dark':p['dark'] ?? (Theme.of(context).brightness == Brightness.dark)};
    _sync();
    final surface = kind == 'surface';
    return UiKitView(key:ValueKey(jsonEncode([kind,p['labels'],p['long']])),
      viewType:'venera/glass', creationParams:_current,
      creationParamsCodec: const StandardMessageCodec(), onPlatformViewCreated:_created,
      hitTestBehavior:surface ? PlatformViewHitTestBehavior.transparent : PlatformViewHitTestBehavior.opaque,
      gestureRecognizers: surface ? null : <Factory<OneSequenceGestureRecognizer>>{
        Factory<TapGestureRecognizer>(() => TapGestureRecognizer()..onTap = () {}),
        if (p['long'] == true) Factory<LongPressGestureRecognizer>(() => LongPressGestureRecognizer()..onLongPress = () {}),
        if (kind == 'toggle' || kind == 'segments' || kind == 'slider')
          Factory<HorizontalDragGestureRecognizer>(() => HorizontalDragGestureRecognizer()..onUpdate = (_) {}),
      });
  }
}

String? _glassSymbol(IconData? glyph) => switch(glyph) {
  Icons.favorite_border_rounded => 'heart', Icons.favorite_rounded => 'heart.fill',
  Icons.bookmark_border_rounded => 'bookmark', Icons.bookmark_rounded => 'bookmark.fill',
  Icons.schedule_rounded => 'clock', Icons.watch_later_rounded => 'clock.fill',
  Icons.my_location_rounded => 'scope', Icons.chat_bubble_outline_rounded => 'bubble.left',
  Icons.translate_rounded => 'translate', Icons.refresh => 'arrow.clockwise',
  Icons.copy => 'doc.on.doc', Icons.share => 'square.and.arrow.up',
  Icons.download => 'arrow.down.circle', Icons.edit => 'pencil', _ => null,
};

Future<Object?> _sheetPreview(BuildContext context, ImageProvider provider) async {
  final stream = provider.resolve(createLocalImageConfiguration(context));
  final ready = Completer<ImageInfo?>();
  final listener = ImageStreamListener((info, _) {
    if (!ready.isCompleted) { ready.complete(info); } else { info.dispose(); }
  }, onError:(Object e,StackTrace? stack){ if (!ready.isCompleted) ready.complete(null); });
  stream.addListener(listener);
  try {
    final info = await ready.future.timeout(const Duration(milliseconds:120),onTimeout:()=>null);
    if (info == null) return null;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    try {
      paintImage(canvas:canvas,rect:const Rect.fromLTWH(0,0,168,228),image:info.image,fit:BoxFit.cover);
      final picture = recorder.endRecording();
      try {
        final preview = await picture.toImage(168,228);
        try {
          final bytes = await preview.toByteData(format:ui.ImageByteFormat.png);
          return bytes?.buffer.asUint8List();
        } finally { preview.dispose(); }
      } finally { picture.dispose(); }
    } finally { info.dispose(); }
  } catch (_) { return null; } finally { stream.removeListener(listener); }
}
