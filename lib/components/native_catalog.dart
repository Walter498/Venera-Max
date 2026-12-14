part of 'components.dart';

/// Reuses the 3012 layout/data contract. All surfaces now share Flutter's
/// compositor, so restoring the home layout never restores platform overlays.
class NativeCatalog extends StatefulWidget {
  const NativeCatalog({super.key,required this.data,required this.books,
    required this.command,this.inset=0,this.fitContent=false});
  final bool fitContent;
  final double inset;
  final Map<String,Object?> data;
  final List<Comic> books;
  final void Function(String operation,int row,int index,String key) command;
  @override
  State<NativeCatalog> createState()=>_NativeCatalogState();
}
class _NativeCatalogState extends State<NativeCatalog> {
  final _expanded=<String>{};
  final _scroll=ScrollController();
  @override
  void dispose(){_scroll.dispose();super.dispose();}
  @override
  void didUpdateWidget(NativeCatalog old){
    super.didUpdateWidget(old);
    if(old.data['source']!=widget.data['source']&&_scroll.hasClients)_scroll.jumpTo(0);
  }
  void _send(String op,{int row=-1,int index=0,String key=''})=>widget.command(op,row,index,key);
  Widget _grid(List<int> indices){
    final books=[for(final index in indices)if(index>=0&&index<widget.books.length&&isBlocked(widget.books[index])==null)widget.books[index]];
    if(books.isEmpty)return const SizedBox.shrink();
    return CustomScrollView(shrinkWrap:true,primary:false,physics:const NeverScrollableScrollPhysics(),slivers:[
      SliverGridComics(comics:books,forceBriefMode:true,forceColumns:4),
    ]);
  }
  Widget _section(Map<String,Object?> group,int row){
    final id=group['id'] as String? ?? '';
    final title=group['title'] as String? ?? '';
    final launch=group['launch']==true;
    final indices=List<int>.from(group['indices'] as List? ?? const []);
    final weeks=List<String>.from(group['weekdays'] as List? ?? const []);
    final expanded=_expanded.contains(id);
    return Padding(padding:const EdgeInsets.symmetric(horizontal:14),child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(launch)SystemGlass.button(context,title,(){
          if(indices.isEmpty){_send('launch',row:row,key:id);}
          else {setState((){if(!_expanded.remove(id))_expanded.add(id);});}
        },symbol:indices.isEmpty?'chevron.right':expanded?'chevron.up':'chevron.down',width:double.infinity)
        else Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Text(title,
          style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w600))),
        if(weeks.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:5),
          child:SystemGlass.strip(weeks,group['weekday'] as int? ?? 0,
            (i)=>_send('weekday',row:row,index:i,key:id))),
        if(!launch||expanded)...[
          const SizedBox(height:6),_grid(indices),
          if(launch)Align(alignment:Alignment.centerRight,child:LiquidTextButton(
            onPressed:()=>_send('launch',row:row,key:id),child:Text(widget.data['moreLabel'] as String? ?? 'View more'.tl))),
        ],
        if(group['actions']==true)Padding(padding:const EdgeInsets.only(top:6),child:Row(children:[
          Expanded(child:SystemGlass.button(context,widget.data['shuffleLabel'] as String? ?? 'Shuffle'.tl,
            ()=>_send('shuffle',row:row,key:id),symbol:'arrow.clockwise',width:double.infinity)),
          const SizedBox(width:8),
          Expanded(child:SystemGlass.button(context,widget.data['moreLabel'] as String? ?? 'View more'.tl,
            ()=>_send('sectionMore',row:row,key:id),symbol:'chevron.right',width:double.infinity)),
        ])),
      ]));
  }
  Widget _home(){
    final sources=List<String>.from(widget.data['sources'] as List? ?? const []);
    final sections=[for(final item in widget.data['sections'] as List? ?? const [])Map<String,Object?>.from(item as Map)];
    return ListView(controller:_scroll,padding:EdgeInsets.only(top:8,bottom:16+widget.inset),children:[
      Padding(padding:const EdgeInsets.symmetric(horizontal:14),child:Row(children:[
        Expanded(child:SystemGlass.button(context,widget.data['searchLabel'] as String? ?? 'Search'.tl,
          ()=>_send('search'),symbol:'magnifyingglass',width:double.infinity)),
        if(widget.data['hasSync']==true)...[const SizedBox(width:6),SystemGlass.button(context,'',()=>_send('sync'),symbol:'arrow.triangle.2.circlepath',loading:widget.data['syncBusy']==true,hint:'Sync Data'.tl)],
        const SizedBox(width:6),SystemGlass.button(context,'',()=>_send('edit'),symbol:'slider.horizontal.3',hint:'Edit Home'.tl),
      ])),
      if(widget.data['showSources']!=false)Padding(padding:const EdgeInsets.fromLTRB(0,6,14,0),child:Row(children:[
        Expanded(child:SystemGlass.strip(sources,widget.data['source'] as int? ?? 0,
          (i)=>_send('source',index:i,key:sources[i]))),
        SystemGlass.button(context,'',()=>_send('refresh'),symbol:'arrow.clockwise',hint:'Refresh'.tl),
      ])),
      if(widget.data['loading']==true)const Padding(padding:EdgeInsets.all(20),child:Center(child:CircularProgressIndicator())),
      if(widget.data['error'] case final String error)Padding(padding:const EdgeInsets.all(14),
        child:Column(children:[Text(error),LiquidTextButton(onPressed:()=>_send('refresh'),child:Text('Retry'.tl))])),
      for(var i=0;i<sections.length;i++)Padding(padding:const EdgeInsets.only(top:8),child:_section(sections[i],i)),
      if(sections.isEmpty&&widget.data['loading']!=true)Padding(padding:const EdgeInsets.all(24),
        child:Text(widget.data['emptyLabel'] as String? ?? 'No items'.tl)),
    ]);
  }
  @override
  Widget build(BuildContext context){
    if(widget.data['screen']=='home')return _home();
    // Existing category/library pages render their own original widgets.
    return _grid(List.generate(widget.books.length,(i)=>i));
  }
}
