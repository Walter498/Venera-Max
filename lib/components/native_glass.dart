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

/// Complete UIKit controls, not decorative platform views behind Flutter buttons.
/// Keep the caller's position, callbacks and sizing on every existing page.
class LiquidIconButton extends IconButton {
  const LiquidIconButton({super.key, required super.icon, required super.onPressed,
    super.tooltip, super.color, super.iconSize, super.padding, super.constraints,
    super.style, super.visualDensity, super.alignment, super.isSelected,
    super.selectedIcon, super.splashRadius, super.splashColor, super.highlightColor,
    super.disabledColor, super.enableFeedback, super.focusNode, super.autofocus,
    super.mouseCursor, super.hoverColor});
  @override
  Widget build(BuildContext context) {
    final raw = isSelected == true ? selectedIcon ?? icon : icon;
    Icon? glyph;
    String? badge;
    if (raw is Icon) {
      glyph = raw;
    } else if (raw is Badge && raw.child is Icon) {
      glyph = raw.child as Icon;
      if (raw.isLabelVisible) {
        final lbl = raw.label;
        badge = lbl is Text ? (lbl.data ?? '') : '•';
      }
    }
    if (!SystemGlass.forContext(context) || GlassControlScope.isolated(context) || glyph == null) {
      return super.build(context);
    }
    final width = constraints?.maxWidth.isFinite == true
        ? constraints!.maxWidth.clamp(36.0, 48.0).toDouble()
        : 44.0;
    final height = constraints?.maxHeight.isFinite == true
        ? constraints!.maxHeight.clamp(36.0, 48.0).toDouble()
        : 44.0;
    return _LiquidGlyphButton(
      icon: glyph,
      onTap: onPressed,
      hint: tooltip,
      selected: isSelected == true,
      tint: color,
      badge: badge,
      width: width,
      height: height,
    );
  }
}

class _LiquidGlyphButton extends StatefulWidget {
  const _LiquidGlyphButton({
    required this.icon,
    this.onTap,
    this.hint,
    this.selected = false,
    this.tint,
    this.badge,
    this.width = 44,
    this.height = 44,
  });
  final Icon icon;
  final VoidCallback? onTap;
  final String? hint;
  final bool selected;
  final Color? tint;
  final String? badge;
  final double width;
  final double height;
  @override
  State<_LiquidGlyphButton> createState()=>_LiquidGlyphButtonState();
}
class _LiquidGlyphButtonState extends State<_LiquidGlyphButton> {
  static final _cache=<IconData,Future<Uint8List?>>{};
  Future<Uint8List?> _render(IconData icon) => _cache.putIfAbsent(icon,()async{
    final recorder=ui.PictureRecorder();
    final canvas=Canvas(recorder)..scale(3);
    final painter=TextPainter(text:TextSpan(text:String.fromCharCode(icon.codePoint),
      style:TextStyle(fontSize:22,color:Colors.white,fontFamily:icon.fontFamily,
        package:icon.fontPackage)),textDirection:TextDirection.ltr)..layout();
    painter.paint(canvas,Offset((24-painter.width)/2,(24-painter.height)/2));
    painter.dispose();
    final picture=recorder.endRecording();
    try {
      final image=await picture.toImage(72,72);
      try {return (await image.toByteData(format:ui.ImageByteFormat.png))?.buffer.asUint8List();}
      finally {image.dispose();}
    } finally {picture.dispose();}
  });
  @override
  Widget build(BuildContext context) {
    final symbol=SystemGlass.symbol(widget.icon);
    Widget buildButton(Uint8List? image)=>SizedBox(width:widget.width,height:widget.height,child:GlassNode({
      'kind':'button','title':'','symbol':symbol,'iconPng':image,'hint':widget.hint??'',
      'enabled':widget.onTap!=null,'primary':widget.selected,'active':widget.selected,
      if (widget.badge != null && widget.badge!.isNotEmpty) 'badge': widget.badge,
      'tint':widget.selected?0xFF0066CC:widget.tint?.toARGB32(),
    },tap:widget.onTap));
    if(symbol!=null||widget.icon.icon==null)return buildButton(null);
    return FutureBuilder<Uint8List?>(future:_render(widget.icon.icon!),
      builder:(context,snapshot)=>buildButton(snapshot.data));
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
  TextEditingController? _owned;
  FocusNode? _ownedFocus;
  TextEditingController get _controller=>widget.controller??(_owned??=TextEditingController());
  FocusNode get _focus=>widget.focusNode??(_ownedFocus??=FocusNode(debugLabel:'LiquidTextField'));
  bool _dartFocused=false;
  int _dismiss=0;
  @override
  void initState(){
    super.initState();
    _controller.addListener(_changed);
    _focus.addListener(_changed);
    _dartFocused=_focus.hasFocus;
  }
  @override
  void didUpdateWidget(LiquidTextField old){
    super.didUpdateWidget(old);
    if(old.controller!=widget.controller){(old.controller??_owned)?.removeListener(_changed);_controller.addListener(_changed);}
    if(old.focusNode!=widget.focusNode){
      (old.focusNode??_ownedFocus)?.removeListener(_changed);
      _focus.addListener(_changed);
      _dartFocused=_focus.hasFocus;
    }
  }
  void _changed(){
    final focused=_focus.hasFocus;
    if(_dartFocused&&!focused)_dismiss++;
    _dartFocused=focused;
    if(mounted)setState((){});
  }
  void _text(String text){
    if(_controller.text!=text)_controller.value=TextEditingValue(text:text,selection:TextSelection.collapsed(offset:text.length));
    widget.onChanged?.call(text);
  }
  @override
  void dispose(){
    _controller.removeListener(_changed);
    _focus.removeListener(_changed);
    _owned?.dispose();
    _ownedFocus?.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context){
    if(!SystemGlass.enabled)return TextField(controller:_controller,focusNode:widget.focusNode,
      autofocus:widget.autofocus,decoration:widget.decoration,onChanged:widget.onChanged,
      onSubmitted:widget.onSubmitted,minLines:widget.minLines,maxLines:widget.maxLines,
      obscureText:widget.obscureText,enabled:widget.enabled,keyboardType:widget.keyboardType,
      textInputAction:widget.textInputAction,contextMenuBuilder:widget.contextMenuBuilder);
    final multiline=(widget.maxLines??2)>1;
    final focus=_focus;
    return SizedBox(height:multiline?76:44,child:Focus(
      focusNode:focus,skipTraversal:true,includeSemantics:false,
      canRequestFocus:widget.enabled!=false,
      child:GlassNode({
        'kind':'input','text':_controller.text,'hint':widget.decoration.hintText??widget.decoration.labelText??'',
        'autofocus':widget.autofocus,'enabled':widget.enabled??true,'obscure':widget.obscureText,
        'search':widget.textInputAction==TextInputAction.search,'multiline':multiline,
        'requestFocus':focus.hasFocus,
        // One-shot command only: ordinary rebuilds must never resign a live
        // UIKit first responder (the keyboard otherwise closes mid-animation).
        'dismiss':_dismiss,
      },text:_text,submit:widget.onSubmitted,focus:(value){
        if(value){if(!focus.hasFocus)focus.requestFocus();}
        else if(focus.hasFocus)focus.unfocus();
      })));
  }
}

/// Keep the same live UIView mounted throughout route animations and app
/// switcher snapshots. Native views must never be replaced by stale PNGs, and
/// must not sit under a Flutter clip layer: clipping hybrid platform views
/// creates black rectangular holes at the cut edges.
class GlassRouteSnapshot extends StatelessWidget {
  const GlassRouteSnapshot({super.key,required this.child,this.image});
  final Widget child;
  final Uint8List? image;
  @override
  Widget build(BuildContext context)=>child;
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

/// Only top-right Settings, comments, and search-source manager inherit this.
class PlainUiScope extends InheritedWidget {
  const PlainUiScope({super.key,required super.child});
  static bool active(BuildContext context)=>context.dependOnInheritedWidgetOfExactType<PlainUiScope>()!=null;
  @override
  bool updateShouldNotify(PlainUiScope oldWidget)=>false;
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
    final name=_text(title);
    final control=trailing;
    final selector=control is Select?control:null;
    final switchControl=control is Switch?control:null;
    final descriptor=_descriptor(title);
    final extra=_text(subtitle);
    final detail=[if(extra!=null)extra,if(descriptor?.liquidSubtitle(context) case final String value)value].join('\n');
    VoidCallback? action=onTap;
    if(action==null&&switchControl!=null&&switchControl.onChanged!=null){
      action=()=>switchControl.onChanged!(!switchControl.value);
    }
    if(action==null&&selector!=null&&selector.onTap!=null){
      action=()async{
        final i=await SystemGlass.choose(context,name??'',selector.values,selected:selector.values.indexOf(selector.current??''));
        if(i!=null&&context.mounted)selector.onTap?.call(i);
      };
    }
    final help=_help(title);
    final simpleLabel=title is Text||title is LiquidSettingDescriptor||descriptor!=null;
    final supported=simpleLabel&&(subtitle==null||subtitle is Text)&&(control==null||control is Icon||control is Text||selector!=null||switchControl!=null);
    if(!SystemGlass.forContext(context))return super.build(context);
    if(name==null||!supported)return Padding(padding:const EdgeInsets.symmetric(horizontal:4,vertical:3),
      child:VeneraGlass(borderRadius:BorderRadius.circular(14),child:super.build(context)));

    return LayoutBuilder(builder:(context,constraints){
      final width=constraints.hasBoundedWidth?constraints.maxWidth:MediaQuery.sizeOf(context).width;
      final textWidth=math.max(80.0,width-140);
      double measure(String value,double size){final p=TextPainter(text:TextSpan(text:value,style:TextStyle(fontSize:size)),
        textDirection:Directionality.of(context),textScaler:MediaQuery.textScalerOf(context))..layout(maxWidth:textWidth);
        final h=p.height;p.dispose();return h;}
      final height=math.max(minTileHeight??52,measure(name,16)+(detail.isEmpty?0:measure(detail,12)+3)+22);
      final reset=descriptor?.liquidReset(context);
      return Padding(padding:const EdgeInsets.symmetric(horizontal:4,vertical:3),child:SizedBox(height:height,
        child:GlassNode({'kind':'setting','title':name,'subtitle':detail.isEmpty?null:detail,
          'value':selector?.current??(control is Text?control.data:null),
          if(switchControl!=null)'toggle':switchControl.value,
          'enabled':enabled&&(switchControl==null||switchControl.onChanged!=null),'chevron':action!=null&&switchControl==null,
          'long':onLongPress!=null,'reset':reset!=null,'help':help!=null},tap:action,hold:onLongPress,reset:reset,help:help)));
    });
  }
}

abstract final class SystemGlass {
  static String? symbol(Widget? icon) => icon is Icon ? _glassSymbol(icon.icon) : null;
  static const bridge = MethodChannel('venera/method_channel');
  static bool _available = false;
  @visibleForTesting
  static bool? debugOverrideEnabled;
  static bool get enabled => debugOverrideEnabled ?? (_available && App.isIOS);
  static bool get platformViewsEnabled=>true;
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

  static Future<List<String>?> tagFilter(
    BuildContext context, {
    required String title,
    required String subtitle,
    required List<Map<String, Object?>> groups,
    required Set<String> selected,
    required String emptyText,
  }) async {
    final route = ModalRoute.of(context);
    try {
      final result = await bridge.invokeListMethod<String>('glassTagFilter', {
        'title': title,
        'subtitle': subtitle,
        'groups': groups,
        'selected': selected.toList(growable: false),
        'empty': emptyText,
        'clear': 'Clear'.tl,
        'apply': 'Apply'.tl,
        'close': 'Close'.tl,
        'dark': Theme.of(context).brightness == Brightness.dark,
      });
      if (!context.mounted || route?.isCurrent == false) return null;
      return result;
    } on PlatformException catch (error) {
      if (context.mounted) {
        context.showMessage(message: error.message ?? '筛选面板暂时无法打开');
      }
      return null;
    } on MissingPluginException {
      if (context.mounted) {
        context.showMessage(message: '原生筛选组件未注册');
      }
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
    final index = ((value-min)/(max-min)*divisions).round().clamp(0,divisions);
    var current = value;
    return SizedBox(height:44,child:GlassNode({'kind':'slider','index':index,
      'steps':divisions,'reversed':reversed,'title':label},pick:(i){
        final next = min + i * (max - min) / divisions;
        if (current != next) { current = next; onChanged(next); }
      },text:(raw){final i=int.tryParse(raw);if(i!=null){current=min+i*(max-min)/divisions;}},
        hold:()=>onChangeEnd?.call(current)));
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
      if(mounted&&_channel==channel)debugPrint('Glass update: $e');
    });
  }
  void _created(int id) {
    if (!mounted) return;
    _channel?.setMethodCallHandler(null);
    final channel = MethodChannel('venera/glass/$id');
    _channel = channel;
    channel.setMethodCallHandler((call) async {
      if (!mounted || _channel != channel || _current['enabled'] == false) return;
      if (call.method == 'text' && call.arguments is String)widget.text?.call(call.arguments as String);
      if (call.method == 'submit' && call.arguments is String)widget.submit?.call(call.arguments as String);
      if (call.method == 'focus')widget.focus?.call(call.arguments=='true');
      if (call.method == 'reset')widget.reset?.call();
      if (call.method == 'help')widget.help?.call();
      if (call.method == 'toggle')widget.tap?.call();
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
    _current = {...p,...AppTypeface.native, 'dark':p['dark'] ?? (Theme.of(context).brightness == Brightness.dark)};
    _sync();

    return GlassRouteSnapshot(child:UiKitView(key:ValueKey(jsonEncode([kind,p['labels'],p['long']])),
      viewType:'venera/glass', creationParams:_current,
      creationParamsCodec: const StandardMessageCodec(), onPlatformViewCreated:_created,
      hitTestBehavior:PlatformViewHitTestBehavior.opaque,
      gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
        if(kind=='input')Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new)
        else Factory<TapGestureRecognizer>(() => TapGestureRecognizer()..onTap = () {}),
        if (p['long'] == true) Factory<LongPressGestureRecognizer>(() => LongPressGestureRecognizer()..onLongPress = () {}),
        if (kind == 'tools' || kind == 'strip' || kind == 'segments' || kind == 'slider')
          Factory<HorizontalDragGestureRecognizer>(() => HorizontalDragGestureRecognizer()..onUpdate = (_) {}),
      }));
  }
}

String? _glassSymbol(IconData? glyph) => switch(glyph) {
  Icons.favorite_border_rounded => 'heart', Icons.favorite_rounded => 'heart.fill',
  Icons.bookmark_border_rounded => 'bookmark', Icons.bookmark_rounded => 'bookmark.fill',
  Icons.bookmark_add_outlined => 'bookmark', Icons.bookmark_added_rounded => 'bookmark.fill',
  Icons.schedule_rounded => 'clock', Icons.watch_later_rounded => 'clock.fill',
  Icons.my_location_rounded => 'scope', Icons.chat_bubble_outline_rounded => 'bubble.left',
  Icons.translate_rounded => 'translate', Icons.refresh => 'arrow.clockwise',
  Icons.copy => 'doc.on.doc', Icons.share => 'square.and.arrow.up',
  Icons.download => 'arrow.down.circle', Icons.edit => 'pencil',
  Icons.sort_rounded => 'line.3.horizontal.decrease',Icons.sort => 'line.3.horizontal.decrease',
  Icons.refresh_rounded => 'arrow.clockwise',Icons.add => 'plus',Icons.send => 'paperplane',
  Icons.settings => 'gearshape',Icons.more_horiz => 'ellipsis',
  Icons.style_rounded => 'rectangle.on.rectangle.angled', Icons.replay_rounded => 'arrow.counterclockwise',
  Icons.info_outline_rounded => 'info.circle',
  Icons.arrow_back_ios_new => 'chevron.backward', Icons.arrow_back_ios_new_rounded => 'chevron.backward',
  Icons.arrow_back_rounded => 'chevron.backward',
  Icons.close_rounded => 'xmark', Icons.clear => 'xmark', Icons.clear_rounded => 'xmark',
  Icons.checklist => 'checklist', Icons.filter_alt_outlined => 'line.3.horizontal.decrease.circle',
  Icons.tune_outlined => 'slider.horizontal.3', Icons.tune_rounded => 'slider.horizontal.3',
  Icons.bolt_outlined => 'bolt', Icons.bolt_rounded => 'bolt.fill',
  Icons.menu_book_rounded => 'book.fill',
  Icons.delete_sweep_outlined => 'trash',
  Icons.auto_awesome_outlined => 'sparkles', Icons.fast_forward_rounded => 'forward.fill',
  _ => null,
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
      paintImage(canvas:canvas,rect:const Rect.fromLTWH(0,0,240,326),image:info.image,fit:BoxFit.cover);
      final picture = recorder.endRecording();
      try {
        final preview = await picture.toImage(240,326);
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
  'arrow.clockwise'=>Icons.refresh,'bubble.left'=>Icons.chat_bubble_outline,
  'line.3.horizontal.decrease'=>Icons.sort,'magnifyingglass'=>Icons.search,
  'calendar'=>Icons.calendar_month,'book.fill'=>Icons.menu_book,
  'chevron.down'=>Icons.expand_more,'ellipsis'=>Icons.more_horiz,_=>null,
};
