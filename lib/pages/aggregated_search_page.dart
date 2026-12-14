import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/merged_search.dart';
import 'package:venera/foundation/res.dart';
import 'package:venera/utils/translations.dart';

class AggregatedSearchPage extends StatefulWidget {
  const AggregatedSearchPage({super.key,required this.keyword,this.sourceKeys});
  final String keyword;
  final List<String>? sourceKeys;
  @override
  State<AggregatedSearchPage> createState()=>_AggregatedSearchPageState();
}
class _SourceResults {
  _SourceResults(this.source);
  final ComicSource source;
  final books=<Comic>[];
  int page=0;
  String? cursor;
  bool more=true,busy=false;
  String? error;
}
class _AggregatedSearchPageState extends State<AggregatedSearchPage> {
  late final SearchBarController controller;
  final _scroll=ScrollController();
  final _sources=<_SourceResults>[];
  final _counts=<String,int>{};
  final _resolved=<String>{};
  late String _keyword;
  int _generation=0;
  bool _counting=false;
  String _identity(Comic comic)=>'${comic.sourceKey}:${comic.id}';
  String _normal(Comic comic)=>comic.title.toLowerCase().replaceAll(RegExp(r'[\s　]+'),'');
  int _count(Comic comic) {
    final real=_counts[_identity(comic)];
    if(real!=null)return real;
    var result=0;
    for(final match in RegExp(r'(\d+)\s*[话話]').allMatches('${comic.subtitle??''} ${comic.description}')) {
      result=math.max(result,int.tryParse(match.group(1)!)??0);
    }
    return result;
  }
  List<Comic> get _merged=>mergeSearchEditions(_sources.map((source)=>source.books),
    title:(comic)=>comic.title,identity:_identity,chapters:_count);
  bool get _busy=>_sources.any((source)=>source.busy);
  bool get _hasMore=>_sources.any((source)=>source.more&&source.error==null);
  @override
  void initState() {
    super.initState();
    _keyword=widget.keyword.trim();
    controller=SearchBarController(currentText:_keyword,onSearch:_search);
    _scroll.addListener(_nearEnd);
    _resetSources();
  }
  @override
  void dispose(){_generation++;_scroll.dispose();super.dispose();}
  void _search(String value) {
    final query=value.trim();
    if(query.isEmpty)return;
    setState(()=>_keyword=query);
    if(_scroll.hasClients)_scroll.jumpTo(0);
    _resetSources();
  }
  void _resetSources() {
    _generation++;_counting=false;_counts.clear();_resolved.clear();_sources.clear();
    final supported=ComicSource.all().where((source)=>source.searchPageData!=null).toList();
    final keys=widget.sourceKeys??List<String>.from(appdata.settings['searchSources'] as List);
    for(final key in keys.toSet()) {
      final index=supported.indexWhere((source)=>source.key==key);
      if(index>=0)_sources.add(_SourceResults(supported[index]));
    }
    if(_keyword.isNotEmpty){appdata.addSearchHistory(_keyword);unawaited(_loadMore());}
  }
  void _nearEnd() {
    if(_scroll.hasClients&&_scroll.position.extentAfter<500&&!_busy&&_hasMore)unawaited(_loadMore());
  }
  Future<void> _loadMore({bool retry=false}) async {
    final generation=_generation;
    final rows=_sources.where((row)=>!row.busy&&(retry?row.error!=null:row.more&&row.error==null)).toList();
    if(rows.isEmpty)return;
    setState((){for(final row in rows){row.busy=true;row.error=null;}});
    await Future.wait(rows.map((row)async {
      try {
        final data=row.source.searchPageData!;
        final options=[for(final option in data.searchOptions??<SearchOptions>[])option.defaultValue];
        final page=row.page+1;
        final Future<Res<List<Comic>>> request;
        if(data.loadPage!=null)request=data.loadPage!(_keyword,page,options);
        else if(data.loadNext!=null)request=data.loadNext!(_keyword,row.cursor,options);
        else throw StateError('This source does not support searching'.tl);
        final response=await request.timeout(const Duration(seconds:20));
        if(!mounted||generation!=_generation)return;
        if(!response.success)throw StateError(response.errorMessage??'Unknown error'.tl);
        final known=row.books.map(_identity).toSet();
        final additions=response.data.where((book)=>known.add(_identity(book))).toList();
        setState((){
          row.books.addAll(additions);row.page=page;row.busy=false;
          if(data.loadPage!=null) {
            final maxPage=response.subData is num?(response.subData as num).toInt():int.tryParse('${response.subData}');
            row.more=additions.isNotEmpty&&(maxPage==null||page<maxPage);
          } else {
            final next=response.subData?.toString();
            row.more=additions.isNotEmpty&&next!=null&&next.isNotEmpty&&next!=row.cursor;
            row.cursor=next;
          }
        });
        unawaited(_resolveCounts(generation));
      } catch(error) {
        if(mounted&&generation==_generation)setState((){row.busy=false;row.error=error.toString();});
      }
    }));
    if(mounted&&generation==_generation)unawaited(_resolveCounts(generation));
  }
  Future<void> _resolveCounts(int generation) async {
    if(_counting||!mounted||generation!=_generation)return;
    final groups=<String,List<Comic>>{};
    for(final row in _sources)for(final comic in row.books)groups.putIfAbsent(_normal(comic),()=>[]).add(comic);
    final queue=[for(final group in groups.values)if(group.length>1)for(final comic in group)if(_resolved.add(_identity(comic)))comic];
    if(queue.isEmpty)return;
    _counting=true;
    var cursor=0;
    Future<void> worker() async {
      while(mounted&&generation==_generation&&cursor<queue.length) {
        final comic=queue[cursor++];
        try {
          final load=ComicSource.find(comic.sourceKey)?.loadComicInfo;
          if(load==null)continue;
          final response=await load(comic.id).timeout(const Duration(seconds:15));
          if(!mounted||generation!=_generation)return;
          final count=response.dataOrNull?.chapters?.length;
          if(count!=null&&count>0)setState(()=>_counts[_identity(comic)]=count);
        } catch(_) { /* An unavailable edition never blocks the merged list. */ }
      }
    }
    try {await Future.wait(List.generate(math.min(4,queue.length),(_)=>worker()));}
    finally {if(generation==_generation)_counting=false;}
    if(mounted&&generation==_generation)unawaited(_resolveCounts(generation));
  }
  @override
  Widget build(BuildContext context) {
    final books=_merged;
    final failed=_sources.where((source)=>source.error!=null).length;
    final complete=_sources.where((source)=>!source.busy&&source.page>0).length;
    return Material(color:Theme.of(context).scaffoldBackgroundColor,
      child:SmoothCustomScrollView(controller:_scroll,scrollbarTopPadding:context.padding.top+56,
        slivers:[
          SliverSearchBar(controller:controller,action:LiquidIconButton(icon:const Icon(Icons.refresh),
            tooltip:'Refresh'.tl,onPressed:()=>setState(_resetSources))),
          SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(16,8,16,4),
            child:Text('已找到 ${books.length} 本 · $complete/${_sources.length} 个源已返回',
              style:Theme.of(context).textTheme.bodySmall))),
          if(failed>0)SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:4),
            child:Row(children:[Expanded(child:Text('$failed 个源暂未返回结果，其他源正常显示',style:Theme.of(context).textTheme.bodySmall)),
              LiquidTextButton(onPressed:()=>_loadMore(retry:true),child:Text('Retry'.tl))]))),
          if(books.isNotEmpty)SliverGridComics(comics:books,forceDetailedMode:true,
            chapterCountBuilder:(comic){final count=_counts[_identity(comic)];return count==null?null:'$count';}),
          if(books.isEmpty&&!_busy)SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.all(32),
            child:Center(child:Text(_sources.isEmpty?'请先选择参与搜索的漫画源':'No search results found'.tl)))),
          if(_busy)const SliverToBoxAdapter(child:Padding(padding:EdgeInsets.all(20),child:Center(child:CircularProgressIndicator()))),
          if(!_busy&&_hasMore)SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.all(12),
            child:Center(child:LiquidTextButton(onPressed:_loadMore,child:const Text('加载更多'))))),
          SliverPadding(padding:EdgeInsets.only(bottom:context.padding.bottom+16)),
        ]));
  }
}
