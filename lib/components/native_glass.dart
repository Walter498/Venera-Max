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
    return Wrap(spacing:6,runSpacing:6,children:[for(final action in actions)
      SystemGlass.button(context,action.title,action.enabled?action.onTap:null,symbol:action.symbol,
        hold:action.onHold,primary:action.primary,active:action.selected,loading:action.loading)]);
  }
}

/// Keep glass-looking controls in Flutter's render tree. No platform overlay
/// may cover a scrolling or transformed Flutter surface.
class LiquidIconButton extends IconButton {
  const LiquidIconButton({super.key, required super.icon, required super.onPressed,
    super.tooltip, super.color, super.iconSize, super.padding, super.constraints,
    super.style, super.visualDensity, super.alignment, super.isSelected,
    super.selectedIcon, super.splashRadius, super.splashColor, super.highlightColor,
    super.disabledColor, super.enableFeedback, super.focusNode, super.autofocus,
    super.mouseCursor, super.hoverColor});
  @override
  Widget build(BuildContext context) {
    final glyph = isSelected == true ? selectedIcon ?? icon : icon;
    if (!SystemGlass.forContext(context) || GlassControlScope.isolated(context) || glyph is! Icon) return super.build(context);
    return SizedBox(width:44,height:44,child:CompositedGlassButton(
      onTap:onPressed,hint:tooltip,active:isSelected==true,child:Icon(glyph.icon,size:iconSize??22,color:color)));
  }
}


enum _LiquidButtonKind { text,filled,tonal,outlined }
class _LiquidStyledButton extends StatelessWidget {
  const _LiquidStyledButton({super.key,required this.kind,required this.onPressed,
    required this.child,this.leading,this.onLongPress,this.style,this.focusNode,
    this.autofocus=false,this.clipBehavior=Clip.none,this.statesController});
  final _LiquidButtonKind kind;
  final VoidCallback? onPressed,onLongPress;
  final Widget child;
  final Widget? leading;
  final ButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;
  final Clip? clipBehavior;
  final WidgetStatesController? statesController;
  @override
  Widget build(BuildContext context) {
    final label=child;
    if(SystemGlass.forContext(context)&&!GlassControlScope.isolated(context)&&label is Text&&label.data!=null) {
      return SystemGlass.button(context,label.data!,onPressed,hold:onLongPress,
        symbol:SystemGlass.symbol(leading),
        height:style?.minimumSize?.resolve(const <WidgetState>{})?.height??44,
        width:style?.fixedSize?.resolve(const <WidgetState>{})?.width,
        primary:kind==_LiquidButtonKind.filled||kind==_LiquidButtonKind.tonal);
    }
    if(kind==_LiquidButtonKind.text) {
      if(leading!=null)return TextButton.icon(onPressed:onPressed,onLongPress:onLongPress,
        style:style,focusNode:focusNode,autofocus:autofocus,clipBehavior:clipBehavior,
        statesController:statesController,icon:leading,label:child);
      return TextButton(onPressed:onPressed,onLongPress:onLongPress,
        style:style,focusNode:focusNode,autofocus:autofocus,clipBehavior:clipBehavior,
        statesController:statesController,child:child);
    }
    if(kind==_LiquidButtonKind.filled) {
      if(leading!=null)return FilledButton.icon(onPressed:onPressed,onLongPress:onLongPress,
        style:style,focusNode:focusNode,autofocus:autofocus,clipBehavior:clipBehavior,
        statesController:statesController,icon:leading,label:child);
      return FilledButton(onPressed:onPressed,onLongPress:onLongPress,
        style:style,focusNode:focusNode,autofocus:autofocus,clipBehavior:clipBehavior,
        statesController:statesController,child:child);
    }
    if(kind==_LiquidButtonKind.tonal) {
      if(leading!=null)return FilledButton.tonalIcon(onPressed:onPressed,onLongPress:onLongPress,
        style:style,focusNode:focusNode,autofocus:autofocus,clipBehavior:clipBehavior,
        statesController:statesController,icon:leading,label:child);
      return FilledButton.tonal(onPressed:onPressed,onLongPress:onLongPress,
        style:style,focusNode:focusNode,autofocus:autofocus,clipBehavior:clipBehavior,
        statesController:statesController,child:child);
    }
    if(kind==_LiquidButtonKind.outlined) {
      if(leading!=null)return OutlinedButton.icon(onPressed:onPressed,onLongPress:onLongPress,
        style:style,focusNode:focusNode,autofocus:autofocus,clipBehavior:clipBehavior,
        statesController:statesController,icon:leading,label:child);
      return OutlinedButton(onPressed:onPressed,onLongPress:onLongPress,
        style:style,focusNode:focusNode,autofocus:autofocus,clipBehavior:clipBehavior,
        statesController:statesController,child:child);
    }
    throw StateError("Unknown button kind");
  }
}
class LiquidTextButton extends _LiquidStyledButton {
  const LiquidTextButton({super.key,required super.onPressed,required super.child,
    super.onLongPress,super.style,super.focusNode,super.autofocus,
    super.clipBehavior,super.statesController}):super(kind:_LiquidButtonKind.text);
  const LiquidTextButton.icon({super.key,required super.onPressed,required Widget label,Widget? icon,
    super.onLongPress,super.style,super.focusNode,super.autofocus,
    super.clipBehavior,super.statesController}):super(kind:_LiquidButtonKind.text,child:label,leading:icon);
}
class LiquidFilledButton extends _LiquidStyledButton {
  const LiquidFilledButton({super.key,required super.onPressed,required super.child,
    super.onLongPress,super.style,super.focusNode,super.autofocus,
    super.clipBehavior,super.statesController}):super(kind:_LiquidButtonKind.filled);
  const LiquidFilledButton.icon({super.key,required super.onPressed,required Widget label,Widget? icon,
    super.onLongPress,super.style,super.focusNode,super.autofocus,
    super.clipBehavior,super.statesController}):super(kind:_LiquidButtonKind.filled,child:label,leading:icon);
  const LiquidFilledButton.tonalIcon({super.key,required super.onPressed,required Widget label,Widget? icon,
    super.onLongPress,super.style,super.focusNode,super.autofocus,super.clipBehavior,super.statesController})
      :super(kind:_LiquidButtonKind.tonal,child:label,leading:icon);
  const LiquidFilledButton.tonal({super.key,required super.onPressed,required super.child,
    super.onLongPress,super.style,super.focusNode,super.autofocus,
    super.clipBehavior,super.statesController}):super(kind:_LiquidButtonKind.tonal);
}
class LiquidOutlinedButton extends _LiquidStyledButton {
  const LiquidOutlinedButton({super.key,required super.onPressed,required super.child,
    super.onLongPress,super.style,super.focusNode,super.autofocus,
    super.clipBehavior,super.statesController}):super(kind:_LiquidButtonKind.outlined);
  const LiquidOutlinedButton.icon({super.key,required super.onPressed,required Widget label,Widget? icon,
    super.onLongPress,super.style,super.focusNode,super.autofocus,
    super.clipBehavior,super.statesController}):super(kind:_LiquidButtonKind.outlined,child:label,leading:icon);
}

/// Native two-line chapter control. The original chapter identity is owned by
/// Dart; read/selection/long-press never use the displayed or sorted slot.
class LiquidChapterButton extends StatelessWidget {
  const LiquidChapterButton({super.key,required this.title,required this.onTap,
    this.onHold,this.date,this.likes,this.selected=false,this.visited=false});
  final String title;
  final String? date,likes;
  final VoidCallback onTap;
  final VoidCallback? onHold;
  final bool selected,visited;
  @override
  Widget build(BuildContext context)=>GlassNode({
    'kind':'chapter','title':title,
    'subtitle':[if(date!=null)date!,if(likes!=null)'赞 $likes'].join('  |  '),
    'long':onHold!=null,'active':selected,'visited':visited,'enabled':true,
    'primary':selected,'hint':[title,if(date!=null)date,if(likes!=null)'点赞 $likes'].join('，'),
    'tint':selected?0xFF0066CC:null,
  },tap:onTap,hold:onHold);
}

class NativeGlassTools extends StatelessWidget {
  const NativeGlassTools({super.key,required this.actions,this.showAll=false});
  final List<NativeGlassAction> actions;
  final bool showAll;
  @override
  Widget build(BuildContext context) {
    final tools=List<NativeGlassAction>.unmodifiable(actions);
    if(showAll)return Wrap(spacing:2,runSpacing:3,alignment:WrapAlignment.end,children:[
      for(final item in tools)SizedBox(width:38,height:44,child:SystemGlass.button(context,'',item.enabled&&!item.loading?item.onTap:null,
        symbol:item.symbol,hint:item.title,active:item.selected,width:38,height:44)),
    ]);
    return LayoutBuilder(builder:(context,constraints){
      final slots=(constraints.maxWidth/48).floor().clamp(1,math.max(1,tools.length)).toInt();
      final overflow=tools.length>slots;
      final shown=tools.take(overflow?slots-1:slots).toList();
      return SizedBox(height:44,child:GlassNode({
        'kind':'tools','labels':[for(final item in shown)item.title,if(overflow)'More'.tl],
        'symbols':[for(final item in shown)item.symbol,if(overflow)'ellipsis'],
        'activeIndices':[for(var i=0;i<shown.length;i++)if(shown[i].selected)i],
        'disabledIndices':[for(var i=0;i<shown.length;i++)if(!shown[i].enabled||shown[i].loading)i],
      },pick:(i){
        if(i<shown.length){final item=shown[i];if(item.enabled&&!item.loading)item.onTap();}
        else if(overflow){showMenuX(context,Offset.zero,[for(final item in tools.skip(shown.length))
          if(item.enabled&&!item.loading)MenuEntry(text:item.title,isSelected:item.selected,onClick:item.onTap)]);}
      }));
    });
  }
}

/// A complete native field with the existing Dart controller as its data owner.
class LiquidTextField extends StatefulWidget {
  const LiquidTextField({super.key,this.controller,this.focusNode,this.autofocus=false,
    this.decoration=const InputDecoration(),this.onChanged,this.onSubmitted,
    this.minLines,this.maxLines=1,this.obscureText=false,this.enabled,
    this.contextMenuBuilder,this.textInputAction,this.keyboardType});
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus,obscureText;
  final bool? enabled;
  final InputDecoration decoration;
  final ValueChanged<String>? onChanged,onSubmitted;
  final int? minLines,maxLines;
  final EditableTextContextMenuBuilder? contextMenuBuilder;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  @override
  State<LiquidTextField> createState()=>_LiquidTextFieldState();
}
class _LiquidTextFieldState extends State<LiquidTextField> {
  @override
  Widget build(BuildContext context){
    final field=TextField(controller:widget.controller,focusNode:widget.focusNode,
      autofocus:widget.autofocus,decoration:widget.decoration,onChanged:widget.onChanged,
      onSubmitted:widget.onSubmitted,minLines:widget.minLines,maxLines:widget.maxLines,
      obscureText:widget.obscureText,enabled:widget.enabled,keyboardType:widget.keyboardType,
      textInputAction:widget.textInputAction,contextMenuBuilder:widget.contextMenuBuilder);
    if(!SystemGlass.forContext(context))return field;
    return ControlGlassSurface(borderRadius:BorderRadius.circular(22),child:Padding(
      padding:const EdgeInsets.symmetric(horizontal:14),child:field));
  }
}

/// Keep the same live UIView mounted throughout route animations and app
/// switcher snapshots. Native views must never be replaced by stale PNGs.
class GlassRouteSnapshot extends StatelessWidget {
  const GlassRouteSnapshot({super.key,required this.child,this.image});
  final Widget child;
  final Uint8List? image;
  @override
  Widget build(BuildContext context)=>ClipRect(clipBehavior:Clip.hardEdge,child:child);
}

/// Reader chrome already owns a continuous glass surface. Its children use
/// ordinary targets so no nested UIKit plane can occlude the HUD blur.
class GlassControlScope extends InheritedWidget {
  const GlassControlScope({super.key,required super.child,this.enabled=true});
  final bool enabled;
  static bool isolated(BuildContext context)=>context.dependOnInheritedWidgetOfExactType<GlassControlScope>()?.enabled==true;
  @override
  bool updateShouldNotify(GlassControlScope oldWidget)=>oldWidget.enabled!=enabled;
}

/// Metadata bridge for settings labels that retain their reset/inheritance rules.
abstract interface class LiquidSettingDescriptor {
  String get liquidTitle;
  String? liquidSubtitle(BuildContext context);
  VoidCallback? liquidReset(BuildContext context);
}

class LiquidListTile extends ListTile {
  const LiquidListTile({super.key,super.leading,super.title,super.subtitle,super.trailing,
    super.isThreeLine,super.dense,super.visualDensity,super.shape,super.style,
    super.selectedColor,super.iconColor,super.textColor,super.titleTextStyle,
    super.subtitleTextStyle,super.leadingAndTrailingTextStyle,super.contentPadding,
    super.enabled,super.onTap,super.onLongPress,super.onFocusChange,super.mouseCursor,
    super.selected,super.focusColor,super.hoverColor,super.splashColor,super.focusNode,
    super.autofocus,super.tileColor,super.selectedTileColor,super.enableFeedback,
    super.horizontalTitleGap,super.minVerticalPadding,super.minLeadingWidth,
    super.minTileHeight,super.titleAlignment,super.statesController});
  static String? _text(Widget? widget)=>switch(widget){
    Text(:final data)=>data,
    LiquidSettingDescriptor descriptor=>descriptor.liquidTitle,
    Expanded(:final child)=>_text(child),
    Flexible(:final child)=>_text(child),
    Padding(:final child)=>_text(child),
    Row(:final children)=>children.map(_text).whereType<String>().firstOrNull,
    _=>null,
  };
  static LiquidSettingDescriptor? _descriptor(Widget? widget)=>switch(widget){
    LiquidSettingDescriptor descriptor=>descriptor,
    Expanded(:final child)=>_descriptor(child),
    Padding(:final child)=>_descriptor(child),
    Row(:final children)=>children.map(_descriptor).whereType<LiquidSettingDescriptor>().firstOrNull,
    _=>null,
  };
  static VoidCallback? _help(Widget? widget)=>switch(widget){
    Button(:final onPressed)=>onPressed,
    Row(:final children)=>children.map(_help).whereType<VoidCallback>().firstOrNull,
    Padding(:final child)=>_help(child),
    _=>null,
  };
  @override
  Widget build(BuildContext context){
    if(!SystemGlass.forContext(context))return super.build(context);
    return Padding(padding:const EdgeInsets.symmetric(horizontal:4,vertical:3),
      child:VeneraGlass(borderRadius:BorderRadius.circular(14),child:super.build(context)));
  }

}

abstract final class SystemGlass {
  static String? symbol(Widget? icon) => icon is Icon ? _glassSymbol(icon.icon) : null;
  static const bridge = MethodChannel('venera/method_channel');
  static bool _available = false;
  static bool get enabled => _available && App.isIOS;
  // Inline UIKit views create independent compositor overlays. Interactive
  // Flutter transforms/backdrops must stay in one render tree.
  static bool get platformViewsEnabled=>false;
  static bool forContext(BuildContext context)=>enabled&&!PlainUiScope.active(context);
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
    if(PlainUiScope.active(context)){
      var current=selected??-1;
      return showDialog<int>(context:context,builder:(dialog)=>PlainUiScope(child:StatefulBuilder(
        builder:(context,setDialog)=>AlertDialog(title:Text(title),content:ConstrainedBox(
          constraints:BoxConstraints(maxHeight:MediaQuery.sizeOf(context).height*.55),
          child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
            for(var i=0;i<labels.length;i++)ListTile(title:Text(labels[i]),
              leading:Icon(current==i?Icons.radio_button_checked:Icons.radio_button_off),
              onTap:(){if(immediate){Navigator.pop(context,i);}else{setDialog(()=>current=i);}}),
          ]))),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:Text('Cancel'.tl)),
          if(!immediate)TextButton(onPressed:current<0?null:()=>Navigator.pop(context,current),child:Text(confirm??'Confirm'.tl)),
          if(secondary!=null)TextButton(onPressed:current<0?null:()=>Navigator.pop(context,current+labels.length),child:Text(secondary)),
        ]))));
    }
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
    if(GlassControlScope.isolated(context)||PlainUiScope.active(context)){
      final action=tap??(pick==null?null:()async{
        final selected=await choose(context,hint??title,labels??const [],selected:index);
        if(selected!=null&&context.mounted)pick(selected);
      });
      final icon=_glassIcon(symbol);
      return SizedBox(height:height,child:TextButton(onPressed:loading?null:action,onLongPress:hold,
        style:TextButton.styleFrom(foregroundColor:Theme.of(context).colorScheme.onSurface,
          backgroundColor:Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha:.66),
          side:BorderSide(color:Colors.white.withValues(alpha:.18),width:.7),
          shape:const StadiumBorder(),padding:const EdgeInsets.symmetric(horizontal:12),minimumSize:const Size(44,44)),
        child:Row(mainAxisSize:MainAxisSize.min,children:[if(icon!=null)Icon(icon,size:19),
          if(icon!=null&&title.isNotEmpty)const SizedBox(width:6),
          if(title.isNotEmpty)Flexible(child:Text(title,maxLines:1,overflow:TextOverflow.ellipsis))])));
    }
    final painter = TextPainter(text: TextSpan(text: title,
        style: TextStyle(fontFamily:AppTypeface.family,fontSize:17,fontWeight:FontWeight.w600)),
      textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1)..layout();
    final needed = title.isEmpty ? 44.0 : math.max(44.0,painter.width.ceilToDouble() + (symbol == null ? 24 : 48));
    final h = math.max(height, painter.height + 14);
    painter.dispose();
    return LayoutBuilder(builder:(context,constraints){
      final available=constraints.hasBoundedWidth?constraints.maxWidth:MediaQuery.sizeOf(context).width-32;
      return SizedBox(height:h,width:math.min(width??needed,math.max(0,available)),child:GlassNode({
        'kind':'button','title':title,'symbol':symbol,'hint':hint??title,'long':hold!=null,
        'enabled':!loading&&(tap!=null||pick!=null||hold!=null),
        'active':active,'primary':primary||active,'loading':loading,'labels':labels,'index':index,
        'tint':(tint??(primary||active?const Color(0xFF0066CC):null))?.toARGB32(),
      },tap:tap,hold:hold,pick:pick));
    });
  }

  static Widget slider({required double min, required double max, required double value,
      required int divisions,required ValueChanged<double> onChanged,
      ValueChanged<double>? onChangeEnd, bool reversed=false, String label=''}) {
    if (!enabled || divisions < 1 || max <= min) {
      return Slider(value:value,min:min,max:max,divisions:divisions > 0 ? divisions : null,
        onChanged:onChanged,onChangeEnd:onChangeEnd);
    }
    return Slider(value:value,min:min,max:max,divisions:divisions,
      onChanged:onChanged,onChangeEnd:onChangeEnd,label:label.isEmpty?null:label);
  }

  static Widget settingSwitch(bool value,ValueChanged<bool>? changed) => enabled
      ? Switch.adaptive(value:value,onChanged:changed)
      : Switch(value:value,onChanged:changed);

  static Widget strip(List<String> labels, int selected, ValueChanged<int> pick,
      {List<String>? symbols, bool stretch=false}) => SizedBox(height:52,
      child:GlassNode({'kind':'strip','labels':labels,'index':selected,
        'symbols':symbols,'stretch':stretch},pick:pick));

}

/// Shared control payload rendered without platform views or method-channel focus.
class GlassNode extends StatefulWidget {
  const GlassNode(this.params,{this.tap,this.hold,this.pick,this.text,this.submit,this.focus,this.reset,this.help,super.key});
  final Map<String,Object?> params;
  final VoidCallback? tap, hold;
  final ValueChanged<int>? pick;
  final ValueChanged<String>? text,submit;
  final ValueChanged<bool>? focus;
  final VoidCallback? reset,help;
  @override
  State<GlassNode> createState()=>_GlassNodeState();
}

class _GlassNodeState extends State<GlassNode> {
  @override
  Widget build(BuildContext context){
    final p=widget.params;
    final kind=p['kind'];
    final title=p['title'] as String? ?? '';
    final enabled=p['enabled']!=false;
    final primary=p['primary']==true;
    if(kind=='slider'){
      final steps=(p['steps'] as num? ?? 1).toInt();
      return Slider(value:(p['index'] as num? ?? 0).toDouble().clamp(0,steps.toDouble()).toDouble(),
        max:steps.toDouble(),divisions:steps,onChanged:enabled?(v)=>widget.pick?.call(v.round()):null,
        onChangeEnd:(v){widget.text?.call('${v.round()}');widget.hold?.call();});
    }
    if(kind=='tools'||kind=='strip'||kind=='segments'){
      final labels=List<String>.from(p['labels'] as List? ?? const []);
      final symbols=List<String>.from(p['symbols'] as List? ?? const []);
      final selected=p['index'] as int? ?? -1;
      final disabled=List<int>.from(p['disabledIndices'] as List? ?? const []);
      final active=List<int>.from(p['activeIndices'] as List? ?? const []);
      final tools=kind=='tools';
      Widget item(int i)=>Padding(padding:const EdgeInsets.symmetric(horizontal:2),child:CompositedGlassButton(
        onTap:!enabled||disabled.contains(i)?null:()=>widget.pick?.call(i),hint:labels[i],active:selected==i||active.contains(i),
        child:Row(mainAxisSize:MainAxisSize.min,mainAxisAlignment:MainAxisAlignment.center,children:[
          if(i<symbols.length&&_glassIcon(symbols[i])!=null)Icon(_glassIcon(symbols[i]),size:tools?20:18),
          if(!tools||i>=symbols.length) ...[if(i<symbols.length)const SizedBox(width:6),Text(labels[i],maxLines:1,overflow:TextOverflow.ellipsis)],
        ])));
      if(p['stretch']==true)return Row(children:[for(var i=0;i<labels.length;i++)Expanded(child:item(i))]);
      return SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[for(var i=0;i<labels.length;i++)SizedBox(width:tools?44:null,child:item(i))]));
    }
    final labels=List<String>.from(p['labels'] as List? ?? const []);
    VoidCallback? action=enabled?widget.tap:null;
    if(enabled&&labels.isNotEmpty)action=()async{
      final i=await SystemGlass.choose(context,p['hint'] as String? ?? title,labels,selected:p['index'] as int?);
      if(i!=null&&mounted)widget.pick?.call(i);
    };
    final icon=_glassIcon(p['symbol'] as String?);
    final subtitle=p['subtitle'] as String?;
    return CompositedGlassButton(onTap:action,onHold:enabled?widget.hold:null,
      hint:p['hint'] as String?,active:primary||p['active']==true,chapter:kind=='chapter',
      child:p['loading']==true?const SizedBox(width:20,height:20,child:CircularProgressIndicator(strokeWidth:2)):
        Row(mainAxisSize:MainAxisSize.min,mainAxisAlignment:MainAxisAlignment.center,children:[
          if(icon!=null)Icon(icon,size:21),if(icon!=null&&title.isNotEmpty)const SizedBox(width:6),
          if(title.isNotEmpty)Flexible(child:Column(mainAxisSize:MainAxisSize.min,children:[
            Text(title,maxLines:1,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center),
            if(subtitle!=null&&subtitle.isNotEmpty)Text(subtitle,maxLines:1,overflow:TextOverflow.ellipsis,
              style:TextStyle(fontSize:11,color:primary?Colors.white70:Theme.of(context).colorScheme.onSurfaceVariant)),
          ])),
        ]));
  }
}

/// One Flutter layer owns material, text, hit testing, clipping and animation.
class CompositedGlassButton extends StatelessWidget {
  const CompositedGlassButton({super.key,required this.child,this.onTap,this.onHold,this.hint,this.active=false,this.chapter=false});
  final Widget child;
  final VoidCallback? onTap,onHold;
  final String? hint;
  final bool active,chapter;
  @override
  Widget build(BuildContext context){
    final radius=BorderRadius.circular(chapter?12:24);
    final colors=Theme.of(context).colorScheme;
    final foreground=active?Colors.white:colors.onSurface;
    final content=Material(color:Colors.transparent,child:InkWell(onTap:onTap,onLongPress:onHold,borderRadius:radius,
      child:ConstrainedBox(constraints:const BoxConstraints(minHeight:44),child:Padding(
        padding:EdgeInsets.symmetric(horizontal:chapter?8:8,vertical:4),child:Center(widthFactor:1,heightFactor:1,child:IconTheme.merge(
          data:IconThemeData(color:foreground),child:DefaultTextStyle.merge(style:TextStyle(color:foreground,fontSize:16,fontWeight:FontWeight.w600),child:child)))))));
    final surface=active?DecoratedBox(decoration:BoxDecoration(borderRadius:radius,
      gradient:const LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xff087bdd),Color(0xff0058b6)]),
      border:Border.all(color:Colors.white24,width:.7)),child:content):ControlGlassSurface(borderRadius:radius,child:content);
    return Semantics(button:true,enabled:onTap!=null,selected:active,label:hint,child:Tooltip(message:hint??'',child:surface));
  }
}

/// Pages explicitly requested to use the original UI, inherited by pushed routes.
class PlainUiScope extends InheritedWidget {
  const PlainUiScope({super.key,required super.child});
  static bool active(BuildContext context)=>context.dependOnInheritedWidgetOfExactType<PlainUiScope>()!=null;
  @override
  bool updateShouldNotify(PlainUiScope oldWidget)=>false;
}

String? _glassSymbol(IconData? glyph) => switch(glyph) {
  Icons.favorite_border_rounded => 'heart', Icons.favorite_rounded => 'heart.fill',
  Icons.bookmark_border_rounded => 'bookmark', Icons.bookmark_rounded => 'bookmark.fill',
  Icons.schedule_rounded => 'clock', Icons.watch_later_rounded => 'clock.fill',
  Icons.my_location_rounded => 'scope', Icons.chat_bubble_outline_rounded => 'bubble.left',
  Icons.translate_rounded => 'translate', Icons.refresh => 'arrow.clockwise',
  Icons.copy => 'doc.on.doc', Icons.share => 'square.and.arrow.up',
  Icons.download => 'arrow.down.circle', Icons.edit => 'pencil',
  Icons.sort_rounded => 'line.3.horizontal.decrease',Icons.sort => 'line.3.horizontal.decrease',
  Icons.refresh_rounded => 'arrow.clockwise',Icons.add => 'plus',Icons.send => 'paperplane',
  Icons.settings => 'gearshape',Icons.more_horiz => 'ellipsis',
  Icons.style_rounded => 'rectangle.on.rectangle.angled', Icons.replay_rounded => 'arrow.counterclockwise',
  Icons.info_outline_rounded => 'info.circle',_ => null,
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

IconData? _glassIcon(String? symbol)=>switch(symbol){
  'arrow.clockwise'=>Icons.refresh,'bubble.left'=>Icons.chat_bubble_outline,'line.3.horizontal.decrease'=>Icons.sort,
  'magnifyingglass'=>Icons.search,'calendar'=>Icons.calendar_month,'book.fill'||'book'=>Icons.menu_book,
  'chevron.down'=>Icons.expand_more,'chevron.up'=>Icons.expand_less,'chevron.backward'=>Icons.arrow_back_ios_new,
  'ellipsis'=>Icons.more_horiz,'bookmark'=>Icons.bookmark_border,'bookmark.fill'=>Icons.bookmark,
  'clock'||'clock.fill'=>Icons.schedule,'scope'=>Icons.my_location,'translate'=>Icons.translate,
  'square.and.arrow.up'=>Icons.ios_share,'arrow.counterclockwise'=>Icons.restart_alt,
  'square.grid.2x2'=>Icons.grid_view,'list.number'=>Icons.format_list_numbered,
  'arrow.up.arrow.down'=>Icons.swap_vert,'checkmark.circle'=>Icons.check_circle_outline,
  'arrow.up'=>Icons.arrow_upward,'slider.horizontal.3'=>Icons.tune,'plus'=>Icons.add,
  'square.and.pencil'||'pencil'=>Icons.edit,'gearshape'=>Icons.settings,'folder'=>Icons.folder_outlined,
  'rectangle.on.rectangle.angled'=>Icons.style,'rectangle.split.3x1'=>Icons.view_carousel_outlined,
  'arrow.down.circle'=>Icons.download_outlined,'paperplane'=>Icons.send,'heart'=>Icons.favorite_border,
  'heart.fill'=>Icons.favorite,'xmark'=>Icons.close,'info.circle'=>Icons.info_outline,
  'shuffle'=>Icons.shuffle,'checklist'=>Icons.checklist,
  'arrow.triangle.2.circlepath'=>Icons.sync,'chevron.right'=>Icons.chevron_right,
  'square'=>Icons.check_box_outline_blank,'checkmark.square.fill'=>Icons.check_box,
  'list.bullet'=>Icons.list,'checkmark'=>Icons.check,'minus.circle'=>Icons.remove_circle_outline,
  'doc.on.doc'=>Icons.copy,'arrow.down'=>Icons.arrow_downward,
  _=>symbol==null?null:Icons.circle_outlined,
};

/// Neutral liquid material matching the original control pills. It shares the
/// route's own canvas, so clipping and interactive return cannot split layers.
class ControlGlassSurface extends StatelessWidget {
  const ControlGlassSurface({super.key,required this.child,required this.borderRadius});
  final Widget child;
  final BorderRadius borderRadius;
  @override
  Widget build(BuildContext context){
    if(!SystemGlass.forContext(context))return child;
    final dark=Theme.of(context).brightness==Brightness.dark;
    return ClipRRect(borderRadius:borderRadius,child:BackdropFilter(
      filter:ui.ImageFilter.blur(sigmaX:18,sigmaY:18),
      child:DecoratedBox(decoration:BoxDecoration(borderRadius:borderRadius,
        gradient:LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:dark
          ?[const Color(0xff454751).withValues(alpha:.80),const Color(0xff2a2c35).withValues(alpha:.84)]
          :[Colors.white.withValues(alpha:.88),const Color(0xffe8ebf2).withValues(alpha:.74)]),
        border:Border.all(color:dark?Colors.white.withValues(alpha:.20):Colors.white.withValues(alpha:.9),width:.7)),
        child:DecoratedBox(decoration:BoxDecoration(borderRadius:borderRadius,
          gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,
            colors:[Colors.white.withValues(alpha:dark ? .055 : .30),Colors.transparent],stops:const [0,.32])),child:child))));
  }
}
