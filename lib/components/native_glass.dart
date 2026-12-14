part of 'components.dart';

@immutable
class NativeGlassAction {
  const NativeGlassAction(this.id,this.title,this.symbol,this.onTap,
    {this.onHold,this.primary=false,this.selected=false,this.loading=false,this.enabled=true});
  final String id,title,symbol;
  final VoidCallback onTap;
  final VoidCallback? onHold;
  final bool primary,selected,loading,enabled;
  Map<String,Object?> toNative()=>{'id':id,'title':title,'icon':symbol,'primary':primary,
    'selected':selected,'loading':loading,'enabled':enabled&&!loading,'hold':onHold!=null};
}

class NativeGlassActions extends StatelessWidget {
  const NativeGlassActions({super.key,required this.actions,required this.identity});
  final List<NativeGlassAction> actions;
  final String identity;
  @override
  Widget build(BuildContext context) {
    final snapshot=List<NativeGlassAction>.unmodifiable(actions);
    return NativeCatalog(key:ValueKey(identity),books:const [],fitContent:true,inset:0,
      data:{'screen':'detailControls','epoch':identity.hashCode,
        'tools':[for(final action in snapshot)action.toNative()]},
      command:(op,row,index,key){
        if(index<0||index>=snapshot.length||snapshot[index].id!=key)return;
        final item=snapshot[index];
        if(!item.enabled||item.loading)return;
        if(op=='tool')item.onTap();
        if(op=='toolHold')item.onHold?.call();
      });
  }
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
      App.systemGlassAvailable = _available;
    } on PlatformException { _available = false; }
      on MissingPluginException { _available = false; }
  }

  static Future<Map<String,dynamic>?> form(BuildContext context,String title,
      List<Map<String,Object?>> fields) async {
    final route=ModalRoute.of(context);
    try {
      final result=await bridge.invokeMapMethod<String,dynamic>('glassForm',{
        'title':title,'fields':fields,'cancel':'Cancel'.tl,'confirm':'Confirm'.tl,
        'invalid':'开始日期须早于结束日期','dark':Theme.of(context).brightness==Brightness.dark,
      });
      if(!context.mounted || route?.isCurrent==false)return null;
      return result;
    } on PlatformException catch(error) {
      if(context.mounted)context.showMessage(message:error.message??'选项面板暂时无法打开');
      return null;
    } on MissingPluginException {
      if(context.mounted)context.showMessage(message:'原生表单组件未注册');
      return null;
    }
  }

  static Future<int?> choose(BuildContext context, String title, List<String> labels,
      {int? selected, String? confirm, String? secondary, bool immediate = true}) async {
    if (labels.isEmpty || !context.mounted) return null;
    final route = ModalRoute.of(context);
    int? value;
    try { value = await bridge.invokeMethod<int>('glassChoice', {
      'title': title, 'options': labels, 'selected': selected,
      'confirm': confirm ?? 'Confirm'.tl, 'cancel': 'Cancel'.tl,
      'secondary': secondary, 'immediate': immediate,
      'dark': Theme.of(context).brightness == Brightness.dark,
    }); } on PlatformException catch(error) {
      if(context.mounted) context.showMessage(message:error.message??'选择菜单暂时无法打开');
      return null;
    } on MissingPluginException {
      if(context.mounted) context.showMessage(message:'原生选择器组件未注册');
      return null;
    }
    if (!context.mounted || route?.isCurrent == false || value == null) return null;
    if (value >= 0 && value < labels.length) return value;
    if (secondary != null && value >= labels.length && value < labels.length * 2) return value;
    return null;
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
    final needed = title.isEmpty ? 44.0 : math.max(44.0,painter.width.ceilToDouble() + (symbol == null ? 32 : 60));
    final h = math.max(height, painter.height + 14);
    painter.dispose();
    return SizedBox(height: h, width: math.min(width ?? needed,math.max(44.0,MediaQuery.sizeOf(context).width - 32.0)), child: GlassNode({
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

  static Widget settingSwitch(bool value,ValueChanged<bool>? changed) => enabled
      ? Switch.adaptive(value:value,onChanged:changed)
      : Switch(value:value,onChanged:changed);

  static Widget strip(List<String> labels, int selected, ValueChanged<int> pick,
      {List<String>? symbols, bool stretch=false}) => SizedBox(height:52,
      child:GlassNode({'kind':'strip','labels':labels,'index':selected,
        'symbols':symbols,'stretch':stretch},pick:pick));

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

    return UiKitView(key:ValueKey(jsonEncode([kind,p['labels'],p['long']])),
      viewType:'venera/glass', creationParams:_current,
      creationParamsCodec: const StandardMessageCodec(), onPlatformViewCreated:_created,
      hitTestBehavior:PlatformViewHitTestBehavior.opaque,
      gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
        Factory<TapGestureRecognizer>(() => TapGestureRecognizer()..onTap = () {}),
        if (p['long'] == true) Factory<LongPressGestureRecognizer>(() => LongPressGestureRecognizer()..onLongPress = () {}),
        if (kind == 'tools' || kind == 'strip' || kind == 'segments' || kind == 'slider')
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

Future<Object?> _sheetPreview(BuildContext context, ImageProvider provider, {Duration timeout = const Duration(milliseconds:120)}) async {
  final stream = provider.resolve(createLocalImageConfiguration(context));
  final ready = Completer<ImageInfo?>();
  bool closed = false;
  final listener = ImageStreamListener((info, _) {
    if (!closed && !ready.isCompleted) { ready.complete(info); } else { info.dispose(); }
  }, onError:(Object e,StackTrace? stack){ if (!ready.isCompleted) ready.complete(null); });
  stream.addListener(listener);
  try {
    final info = await ready.future.timeout(timeout,onTimeout:()=>null);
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
  } catch (_) { return null; } finally {
    closed = true;
    stream.removeListener(listener);
  }
}
