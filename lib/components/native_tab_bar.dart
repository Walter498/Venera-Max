part of 'components.dart';

class _NativeIosTabBar extends StatelessWidget {
  const _NativeIosTabBar({required this.items,required this.selectedIndex,required this.onSelected});
  final List<PaneItemEntry> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context){
    final colors=Theme.of(context).colorScheme;
    final bottom=MediaQuery.paddingOf(context).bottom;
    return SizedBox(height:NaviPaneState._kBottomBarHeight+bottom,child:Stack(fit:StackFit.expand,children:[
      IgnorePointer(child:DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
        begin:Alignment.topCenter,end:Alignment.bottomCenter,
        colors:[colors.surface.withValues(alpha:0),colors.surface.withValues(alpha:.78)])))),
      Padding(padding:EdgeInsets.fromLTRB(16,0,16,bottom),child:ControlGlassSurface(borderRadius:BorderRadius.circular(30),
        child:Row(children:[for(var i=0;i<items.length;i++)Expanded(child:Padding(padding:const EdgeInsets.all(3),
          child:Material(color:i==selectedIndex?(Theme.of(context).brightness==Brightness.dark?const Color(0xff151922):colors.primary.withValues(alpha:.10)):Colors.transparent,
            borderRadius:BorderRadius.circular(27),child:InkWell(onTap:()=>onSelected(i),borderRadius:BorderRadius.circular(27),
              child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
                Icon(i==selectedIndex?items[i].activeIcon:items[i].icon,size:27,color:i==selectedIndex?colors.primary:colors.onSurface),
                Text(items[i].label,maxLines:1,overflow:TextOverflow.ellipsis,
                  style:TextStyle(fontSize:11,fontWeight:FontWeight.w600,color:i==selectedIndex?colors.primary:colors.onSurface)),
              ])))))]))),
    ]));
  }
}
