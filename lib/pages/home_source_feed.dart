import 'dart:math';

import 'package:flutter/material.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/home_layout.dart';
import 'package:venera/utils/ext.dart';
import 'package:venera/pages/search_page.dart';
import 'package:venera/utils/translations.dart';

/// ⑩ 首頁「源內容」區塊：把「首頁顯示源」的推薦內容直接鋪在首頁。
///
/// 對應設計圖（圖七）：頂部源分頁 → 分區標題 → 三列網格 → 「换一换 / 更多」。
/// 內容來自每個源自己的探索頁資料（multiPart 探索頁的每個 part 就是一個分區）。
class HomeSourceFeed extends StatefulWidget {
  const HomeSourceFeed({super.key,this.nativeViewport=false,this.onEdit,
    this.nativeSections=const [],this.nativeBooks=const [],this.nativeCommand,
    this.nativeOrder=const [],this.nativeSync=const {}});
  final bool nativeViewport;
  final VoidCallback? onEdit;
  final List<String> nativeOrder;
  final Map<String,Object?> nativeSync;
  final List<Map<String,Object?>> nativeSections;
  final List<Comic> nativeBooks;
  final void Function(String)? nativeCommand;

  @override
  State<HomeSourceFeed> createState() => _HomeSourceFeedState();
}

/// 每個分區最多顯示幾部漫畫（4 列 x 2 排）。
const int kHomeFeedMaxPerSection = 8;

/// 周期更新：4 列 x 2 排。
const int kHomeWeekdayMaxPerSection = 8;

/// 首頁分區固定 4 列。
const int kHomeFeedColumns = 4;

/// 首頁當前選中的源（首頁內的「更新」「排行」頁籤共用，適配所有源）
class HomeSourceScope {
  static String? currentKey;
}

class _HomeSourceFeedState extends State<HomeSourceFeed> {
  int _selected = 0;
  bool _loading = false;
  String? _error;
  List<ExplorePagePart> _parts = const [];

  static const _weekdayNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"];

  /// 首頁快取：整個源的探索結果（推薦 + 周一~周日）一次存一次讀，
  /// 「全有全無」，不會只緩一半。⟳ 按鈕會清掉它並重抓。
  static final Map<String, ({DateTime time, List<ExplorePagePart> parts})>
  _cache = {};

  static const _cacheTtl = Duration(minutes: 10);

  /// 「换一换」用：換個種子 = 換一批推薦（立即有變化，不依賴網路）。
  /// 每個分區【獨立種子】：點推荐的换一换不會連動刷新周期更新。
  final Map<String, int> _seeds = {};
  int _seedFor(String partTitle) => _seeds[partTitle] ?? 0;

  /// 周期更新目前選中的星期（0 = 周一）。
  int _weekday = 0;

  /// 標題是不是星期幾（支援周/週、星期一）。回傳 0..6（周一=0）。
  int? _weekdayOf(String title) {
    final t = title.replaceAll("週", "周").replaceAll(" ", "").trim();
    if (t == "周天") return 6;
    for (var i = 0; i < _weekdayNames.length; i++) {
      final n = _weekdayNames[i].substring(1);
      if (t == "周$n" || t == "星期$n") return i;
    }
    return null;
  }

  /// 推薦分區（非星期分區）。
  List<ExplorePagePart> get _recommendParts =>
      [for (final p in _parts) if (_weekdayOf(p.title) == null) p];

  /// 星期分區，按周一..周日排好（缺的就跳過）。
  List<(int, ExplorePagePart)> get _weekdayParts => [
    for (final p in _parts)
      if (_weekdayOf(p.title) != null) (_weekdayOf(p.title)!, p),
  ]..sort((a, b) => a.$1.compareTo(b.$1));



  /// 從某個分區裡挑 [count] 部；帶入 [_seed] 讓「换一换」選到不同的一批。
  List<Comic> _pick(ExplorePagePart part, int count) {
    final list = List<Comic>.from(part.comics);
    if (list.length <= count || count <= 0) return list;
    list.shuffle(Random(_seedFor(part.title) * 31 + part.title.hashCode));
    return list.take(count).toList();
  }

  List<ComicSource> get _sources => [
    for (final key in effectiveHomeDisplaySourceKeys())
      if (ComicSource.find(key)?.explorePages.isNotEmpty ?? false)
        ComicSource.find(key)!,
  ];

  ComicSource? get _source {
    final list = _sources;
    if (list.isEmpty) return null;
    return list[_selected.clamp(0, list.length - 1)];
  }

  @override
  void initState() {
    super.initState();
    ComicSourceManager().addListener(_sourcesChanged);
    appdata.settings.addListener(_sourcesChanged);
    _load();
  }

  int _loadGeneration = 0;
  String? _sourceSignature;
  void _sourcesChanged() {
    final signature = _sources.map((source) => '${source.key}:${source.version}').join('|');
    if (!mounted || signature == _sourceSignature) return;
    _sourceSignature = signature;
    setState(() { _selected = 0; _parts = const []; });
    _load();
  }

  @override
  void dispose() {
    _loadGeneration++;
    ComicSourceManager().removeListener(_sourcesChanged);
    appdata.settings.removeListener(_sourcesChanged);
    super.dispose();
  }

  /// 優先挑「多分區」探索頁（能一次拿到多個分區標題），
  /// 其次單頁列表，最後退回第一個探索頁。
  ExplorePageData? _pickPage(ComicSource source) {
    for (final page in source.explorePages) {
      if (page.loadMultiPart != null) return page;
    }
    for (final page in source.explorePages) {
      if (page.loadPage != null) return page;
    }
    return source.explorePages.isEmpty ? null : source.explorePages.first;
  }

  @override
  void didUpdateWidget(HomeSourceFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if(widget.nativeViewport && oldWidget.nativeOrder.contains('sourceHome')!=widget.nativeOrder.contains('sourceHome')) {
      _load();
    }
  }

  Future<void> _load() async {
    if(widget.nativeViewport&&!widget.nativeOrder.contains('sourceHome')) {
      ++_loadGeneration;
      if(mounted)setState((){_loading=false;_error=null;});
      return;
    }
    final generation = ++_loadGeneration;
    _sourceSignature = _sources.map((source) => '${source.key}:${source.version}').join('|');
    final source = _source;
    HomeSourceScope.currentKey = source?.key;
    if (source == null) {
      if (mounted) setState(() => _parts = const []);
      return;
    }
    final page = _pickPage(source);
    if (page == null) {
      if (mounted) setState(() => _parts = const []);
      return;
    }
    final cacheKey = source.key;
    final cached = _cache[cacheKey];
    if (cached != null && _parts.isEmpty) {
      // 先进先出：立刻显示上次的完整结果（推荐 + 周期更新一起）
      setState(() {
        _parts = cached.parts;
        _loading = false;
        _error = null;
      });
      if (DateTime.now().difference(cached.time) < _cacheTtl) {
        return;
      }
    }
    if (_parts.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      // 提速：主源探索並行發射；只有主源失敗才顯示錯誤。
      // （跨源合池已按用戶要求移除：推荐池只留主源）
      final mainFuture = () async {
        if (page.loadMultiPart != null) {
          final res = await page.loadMultiPart!();
          if (!res.success) throw res.errorMessage ?? '探索頁載入失敗';
          return res.data;
        } else if (page.loadPage != null) {
          final res = await page.loadPage!(1);
          if (!res.success) throw res.errorMessage ?? '探索頁載入失敗';
          return [ExplorePagePart(page.title, res.data, null)];
        }
        return <ExplorePagePart>[];
      }();
      // 2026-09-17 用戶要求：首頁推荐【只顯示主源】，不再併入騰訊等其他源
      var result = await mainFuture;

      // 只有拿到兩個以上分區（推薦 + 周期更新）才寫，避免緩一半
      if (result.length >= 2) {
        _cache[cacheKey] = (time: DateTime.now(), parts: result);
      }
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _parts = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _select(int index) {
    if (index == _selected) return;
    final s = _sources;
    if (index >= 0 && index < s.length) {
      HomeSourceScope.currentKey = s[index].key;
    }
    setState(() {
      _selected = index;
      _parts = const [];
    });
    _load();
  }

  Widget _nativeFeed() {
    final sources=_sources;
    final books=<Comic>[];
    final groups=<Map<String,Object?>>[];
    final original=<ExplorePagePart>[];
    void add(ExplorePagePart part,List<Comic> list,{bool actions=false,List<(int,ExplorePagePart)>? weeks}) {
      final index=original.length;
      original.add(part);
      final start=books.length;
      books.addAll(list);
      groups.add({'id':'source:$index','title':weeks==null?part.title:'周期更新',
        'indices':[for(var i=start;i<books.length;i++)i],'actions':actions,
        if(weeks!=null)'weekdays':[for(final w in weeks)_weekdayNames[w.$1]],
        if(weeks!=null)'weekday':weeks.indexWhere((w)=>w.$1==_weekday)});
    }
    final showSource=widget.nativeOrder.contains('sourceHome');
    final recs=showSource?_recommendParts:<ExplorePagePart>[];
    for(var i=0;i<recs.length;i++) {
      add(recs[i],i==0?_pick(recs[i],kHomeFeedMaxPerSection):recs[i].comics.take(kHomeFeedMaxPerSection).toList(),actions:i==0);
    }
    final weeks=showSource?_weekdayParts:<(int,ExplorePagePart)>[];
    if(weeks.isNotEmpty) {
      final current=weeks.firstWhere((w)=>w.$1==_weekday,orElse:()=>weeks.first);
      add(current.$2,_pick(current.$2,kHomeWeekdayMaxPerSection),actions:true,weeks:weeks);
    }
    final offset=books.length;
    books.addAll(widget.nativeBooks);
    for(final section in widget.nativeSections) {
      final copy=Map<String,Object?>.from(section);
      if(copy['indices'] case final List indices) {
        copy['indices']=[for(final i in indices)offset+(i as int)];
      }
      groups.add(copy);
    }
    final ordered=<Map<String,Object?>>[];
    for(final id in widget.nativeOrder) {
      if(id=='sourceHome'){ordered.addAll(groups.where((g)=>(g['id'] as String).startsWith('source:')));}
      else { ordered.addAll(groups.where((g)=>g['id']==id)); }
    }
    return NativeCatalog(books:books,data:{'screen':'home','epoch':_loadGeneration,
      'source':_selected,'sources':[for(final source in sources)source.name],'showSources':showSource,
      'sections':widget.nativeOrder.isEmpty?groups:ordered,
      ...widget.nativeSync, 'loading':_loading,'error':_error,
      'searchLabel':'Search'.tl,'shuffleLabel':'Shuffle'.tl,'moreLabel':'View more'.tl,
      'emptyLabel':'No items'.tl},command:(op,row,index,key){
      if(!mounted)return;
      if(op=='source' && index<sources.length && sources[index].name==key){_select(index);return;}
      if(op=='refresh'){
        final source=_source;if(source!=null)_cache.remove(source.key);
        setState((){_parts=const [];_loading=true;_error=null;});_load();return;
      }
      if(op=='search'){context.to(()=>const SearchPage());return;}
      if(op=='edit'){widget.onEdit?.call();return;}
      if(op=='launch'){widget.nativeCommand?.call(key);return;}
      if(op=='sync'){widget.nativeCommand?.call('sync');return;}
      if(!key.startsWith('source:'))return;
      final sourceRow=int.tryParse(key.substring(7));
      if(sourceRow==null||sourceRow<0||sourceRow>=original.length)return;
      final part=original[sourceRow];
      if(op=='shuffle'){setState(()=>_seeds[part.title]=_seedFor(part.title)+1);}
      if(op=='sectionMore'){context.to(()=>HomeSectionListPage(title:part.title,comics:part.comics));}
      if(op=='weekday'&&index<weeks.length){setState(()=>_weekday=weeks[index].$1);}
    });
  }

  @override
  Widget build(BuildContext context) {
    if (SystemGlass.forContext(context) &&
        SystemGlass.platformViewsEnabled &&
        widget.nativeViewport) {
      return _nativeFeed();
    }
    final sources = _sources;
    if (sources.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final slivers = <Widget>[SliverToBoxAdapter(child: _buildTabs(sources))];
    if (_loading) {
      slivers.add(
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      );
    } else if (_error != null) {
      slivers.add(
        SliverToBoxAdapter(
          child: NetworkError(
            message: _error!,
            retry: _load,
            withAppbar: false,
          ),
        ),
      );
    } else if (_parts.isEmpty) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                "No items".tl,
                style: ts.s14.copyWith(color: context.colorScheme.outline),
              ),
            ),
          ),
        ),
      );
    } else {
      // ① 首頁推薦（栗子漫畫精選國漫）+ 换一换 / 更多
      final recommends = _recommendParts;
      if (recommends.isNotEmpty) {
        final first = recommends.first;
        slivers.add(SliverToBoxAdapter(child: _buildSectionTitle(first)));
        // 4 列 x 2 排 = 8 本，固定簡潔網格（不受「漫畫顯示模式」影響）
        slivers.add(
          SliverGridComics(
            comics: _pick(first, kHomeFeedMaxPerSection),
            forceBriefMode: true,
            forceColumns: kHomeFeedColumns,
          ),
        );
        slivers.add(SliverToBoxAdapter(child: _buildActions(first)));
        for (final part in recommends.skip(1)) {
          slivers.add(SliverToBoxAdapter(child: _buildSectionTitle(part)));
          slivers.add(
            SliverGridComics(
              comics: part.comics.take(kHomeFeedMaxPerSection).toList(),
              forceBriefMode: true,
              forceColumns: kHomeFeedColumns,
            ),
          );
        }
      }

      // ② 周期更新：周一~周日 分頁，資料由源按 updatedAt 事先分好桶
      final weeks = _weekdayParts;
      if (weeks.isNotEmpty) {
        slivers.add(
          SliverToBoxAdapter(
            child: _buildSectionTitle(
              ExplorePagePart("周期更新", const [], null),
            ),
          ),
        );
        slivers.add(
          SliverToBoxAdapter(child: _buildWeekdayChips(weeks)),
        );
        final current = weeks.firstWhere(
          (e) => e.$1 == _weekday,
          orElse: () => weeks.first,
        );
        // 4 列 x 2 排 = 8 本
        slivers.add(
          SliverGridComics(
            comics: _pick(current.$2, kHomeWeekdayMaxPerSection),
            forceBriefMode: true,
            forceColumns: kHomeFeedColumns,
          ),
        );
        slivers.add(SliverToBoxAdapter(child: _buildActions(current.$2)));
      }
    }
    return SliverMainAxisGroup(slivers: slivers);
  }

  Widget _buildTabs(List<ComicSource> sources) {
    return BackdropGroup(
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            Expanded(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                itemCount: sources.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final selected = i == _selected;
                  return SizedBox(
                    height: 44,
                    child: Center(
                      child: VeneraChip(
                        label: sources[i].name,
                        selected: selected,
                        onTap: () => _select(i),
                      ),
                    ),
                  );
                },
              ),
            ),
            // 排行/更新入口已改到首頁頂部 Tab 條（用戶指定位置）
            LiquidIconButton(
              // 刷新首頁：清掉快取並重新抓這個源的推薦 + 周期更新
              icon: const Icon(Icons.refresh),
              tooltip: "Refresh".tl,
              onPressed: () {
                final source = _source;
                if (source != null) {
                  _cache.remove(source.key);
                }
                setState(() {
                  _parts = const [];
                  _loading = true;
                });
                _load();
              },
            ),
            // 搜索入口统一放在首页顶部，避免在源内容区重复出现。
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(ExplorePagePart part) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              part.title.isEmpty ? "Recommended".tl : part.title,
              style: ts.s20.copyWith(fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  /// 周期更新的星期分頁。
  Widget _buildWeekdayChips(List<(int, ExplorePagePart)> weeks) {
    return BackdropGroup(
      child: SizedBox(
        height: 52,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          itemCount: weeks.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, i) {
            final entry = weeks[i];
            final selected = entry.$1 == _weekday;
            return SizedBox(
              height: 44,
              child: Center(
                child: VeneraChip(
                  label: _weekdayNames[entry.$1],
                  selected: selected,
                  onTap: () => setState(() => _weekday = entry.$1),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildActions(ExplorePagePart part) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: LiquidOutlinedButton.icon(
              // 换一换：只換【這個分區】的一批（各分區種子獨立，互不連動）
              onPressed: () => setState(() =>
                  _seeds[part.title] = (_seeds[part.title] ?? 0) + 1),
              icon: const Icon(Icons.refresh, size: 18),
              label: Text("Shuffle".tl),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: LiquidOutlinedButton.icon(
              // 查看更多：用 App 的漫畫列表樣式直直列出（最多 10 本）
              onPressed: () => context.to(
                () => HomeSectionListPage(
                  title: part.title,
                  comics: part.comics,
                ),
              ),
              icon: const Icon(Icons.chevron_right, size: 18),
              label: Text("View more".tl),
            ),
          ),
        ],
      ),
    );
  }
}

/// 「更多」的完整分區列表頁：把某個源的所有探索分區完整列出來。
class SourcePartsPage extends StatefulWidget {
  const SourcePartsPage({required this.source, super.key});

  final ComicSource source;

  @override
  State<SourcePartsPage> createState() => _SourcePartsPageState();
}

class _SourcePartsPageState extends State<SourcePartsPage> {
  bool _loading = true;
  String? _error;
  List<ExplorePagePart> _parts = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      var result = <ExplorePagePart>[];
      for (final page in widget.source.explorePages) {
        if (page.loadMultiPart != null) {
          final res = await page.loadMultiPart!();
          if (res.success) result = res.data;
          if (!res.success) {
            if (mounted) {
              setState(() {
                _error = res.errorMessage;
                _loading = false;
              });
            }
            return;
          }
          break;
        }
        if (page.loadPage != null) {
          final res = await page.loadPage!(1);
          if (!res.success) {
            if (mounted) {
              setState(() {
                _error = res.errorMessage;
                _loading = false;
              });
            }
            return;
          }
          result = [ExplorePagePart(page.title, res.data, null)];
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _parts = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: Appbar(title: Text(widget.source.name)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? NetworkError(message: _error!, retry: _load, withAppbar: false)
          : SmoothCustomScrollView(
              slivers: [
                for (final part in _parts) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Text(
                        part.title,
                        style: ts.s18.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  SliverGridComics(comics: part.comics),
                ],
              ],
            ),
    );
  }
}

/// 「查看更多」頁：用 App 預設的漫畫列表樣式（詳細／簡潔跟隨設定）
/// 直直列出該分區的漫畫 —— 不限量，源給多少顯示多少。
class HomeSectionListPage extends StatelessWidget {
  const HomeSectionListPage({
    required this.title,
    required this.comics,
    super.key,
  });

  final String title;

  final List<Comic> comics;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: Appbar(title: Text(title)),
      body: SmoothCustomScrollView(
        slivers: [SliverGridComics(comics: comics)],
      ),
    );
  }
}
