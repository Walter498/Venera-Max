import 'package:venera/foundation/lizi_api_client.dart';
import 'package:flutter/material.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/home_layout.dart';
import 'package:venera/foundation/image_provider/cached_image.dart';

import 'package:venera/pages/comic_details_page/comic_page.dart';
import 'package:venera/pages/home_source_feed.dart';
import 'package:venera/utils/user_error.dart';

/// 首頁「更新」「排行」兩個頁籤的內聯視圖（2026-09-18）。
/// 不跳頁：直接嵌在首頁，跟首頁一樣是第一層級。
/// 適配所有源：跟著首頁當前選中的源（HomeSourceScope.currentKey）；
/// 栗子源額外用官方 API 拿「更新時間」做徽章、排行榜分地區。
/// 其他源走源的通用分類接口（有榜單分類就用，沒有就提示）。

const _kLiziImg = 'https://cdn.lzimg.xyz';

/// 當前首頁選中的源（找不到就退回第一個首頁顯示源）
ComicSource? _currentSource() {
  final chosen = appdata.settings['rankUpdatesSourceKey'];
  if (chosen is String && chosen.isNotEmpty) {
    final picked = ComicSource.find(chosen);
    if (picked != null) return picked;
  }
  final key = HomeSourceScope.currentKey;
  if (key != null) {
    final s = ComicSource.find(key);
    if (s != null) return s;
  }
  for (final k in effectiveHomeDisplaySourceKeys()) {
    final s = ComicSource.find(k);
    if (s != null) return s;
  }
  return ComicSource.all().isEmpty ? null : ComicSource.all().first;
}

bool _isLizi(ComicSource? s) => s?.key == 'lizimh';

/// Source chips for the updates / rank sections, so the two can follow a
/// source of their own instead of whatever the home feed is set to.
Widget sourceSelectorChips(BuildContext context, VoidCallback onChanged) {
  final keys = effectiveHomeDisplaySourceKeys();
  final sources = <ComicSource>[];
  for (final key in keys) {
    final source = ComicSource.find(key);
    if (source != null) sources.add(source);
  }
  if (sources.isEmpty) return const SizedBox.shrink();
  final current = appdata.settings['rankUpdatesSourceKey'];
  var selectedIndex = -1;
  for (var i = 0; i < sources.length; i++) {
    final key = sources[i].key;
    if ((current is String && current == key) ||
        (current == null && HomeSourceScope.currentKey == key)) {
      selectedIndex = i;
      break;
    }
  }
  if (SystemGlass.forContext(context)) {
    return SystemGlass.strip(
      [for (final source in sources) source.name],
      selectedIndex,
      (i) {
        if (i < 0 || i >= sources.length) return;
        appdata.settings['rankUpdatesSourceKey'] = sources[i].key;
        appdata.saveData();
        onChanged();
      },
    );
  }
  return SizedBox(
    height: 44,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemCount: sources.length,
      separatorBuilder: (_, __) => const SizedBox(width: 8),
      itemBuilder: (context, i) {
        final source = sources[i];
        final selected = i == selectedIndex;
        return ChoiceChip(
          label: Text(source.name, style: const TextStyle(fontSize: 12)),
          selected: selected,
          onSelected: (_) {
            appdata.settings['rankUpdatesSourceKey'] = source.key;
            appdata.saveData();
            onChanged();
          },
        );
      },
    ),
  );
}


Future<Map<String, dynamic>> _getJson(String path) =>
    LiziApiClient.instance.getJson(path);

/// 栗子 API 漫畫 → Comic（機讀欄位塞進 description）
Comic _comicFromApi(Map<String, dynamic> m) {
  var cover = (m['picY'] ?? m['picX'] ?? '').toString();
  if (cover.isNotEmpty && !cover.startsWith('http')) cover = _kLiziImg + cover;
  final nums = (m['nums'] as num?)?.toInt() ?? 0;
  final sub = m['sub']?.toString() ?? '';
  final upd = (m['updatedAt'] as num?)?.toInt() ?? 0;
  return Comic(
    m['name']?.toString() ?? '',
    cover,
    (m['id'] as num?)?.toInt().toString() ?? '',
    m['author']?.toString() ?? '',
    (m['tags']?.toString() ?? '').split(',').where((e) => e.isNotEmpty).toList(),
    'upd@$upd|nums@$nums|sub@$sub\n${m['content']?.toString() ?? ''}',
    'lizimh',
    null,
    null,
  );
}

int _apiUpd(Comic c) {
  final m = RegExp(r'upd@(\d+)').firstMatch(c.description);
  return m != null ? int.tryParse(m.group(1)!) ?? 0 : 0;
}

int _apiNums(Comic c) {
  final m = RegExp(r'nums@(\d+)').firstMatch(c.description);
  return m != null ? int.tryParse(m.group(1)!) ?? 0 : 0;
}

String _apiSub(Comic c) {
  final m = RegExp(r'sub@([^\n]*)').firstMatch(c.description);
  return m?.group(1) ?? '';
}

/// 「多久前」
String _agoText(int epochSec) {
  if (epochSec <= 0) return '';
  final t = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
  final diff = DateTime.now().difference(t);
  if (diff.inMinutes < 1) return '剛剛';
  if (diff.inHours < 1) return '${diff.inMinutes}分鐘前';
  if (diff.inDays < 1) return '${diff.inHours}小時前';
  if (diff.inDays < 30) return '${diff.inDays}天前';
  return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
}

Widget _coverBadge(BuildContext context, Comic c, String badge) {
  final placeholder = Container(
    color: context.colorScheme.surfaceContainerHighest,
    child: const Icon(Icons.book_outlined),
  );
  return ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (c.cover.trim().isEmpty)
          placeholder
        else
          Image(
            image: CachedImageProvider(c.cover, sourceKey: c.sourceKey, cid: c.id),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => placeholder,
          ),
        if (badge.isNotEmpty)
          Positioned(
            left: 0,
            top: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: context.colorScheme.primary,
                borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(8),
                    bottomRight: Radius.circular(8)),
              ),
              child: Text(badge,
                  style: TextStyle(
                      fontSize: 10, color: context.colorScheme.onPrimary)),
            ),
          ),
      ],
    ),
  );
}

Widget _sectionTitle(BuildContext context, String title) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(children: [
      Container(
        width: 4,
        height: 18,
        decoration: BoxDecoration(
          color: context.colorScheme.primary,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 8),
      Text(title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
    ]),
  );
}

Widget _hint(BuildContext context, String text) {
  return Padding(
    padding: const EdgeInsets.all(24),
    child: Center(
      child: Text(text,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.colorScheme.outline)),
    ),
  );
}

/// 封面網格（4 欄，帶徽章，單層懶加載 SliverGrid）
Widget _sliverCoverGrid(
  BuildContext context,
  int count,
  (Comic, String, VoidCallback) Function(int) item, {
  String? Function(int)? subOf,
}) {
  return SliverGrid(
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 4,
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      childAspectRatio: 0.56,
    ),
    delegate: SliverChildBuilderDelegate(
      (context, i) {
        final (c, badge, onTap) = item(i);
        final sub = subOf?.call(i);
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _coverBadge(context, c, badge)),
              const SizedBox(height: 4),
              Text(
                c.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (sub != null && sub.isNotEmpty)
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.colorScheme.outline,
                  ),
                ),
            ],
          ),
        );
      },
      childCount: count,
    ),
  );
}

void _openComic(BuildContext context, String id, String sourceKey, String cover,
    String title) {
  context.to(() => ComicPage(
      id: id, sourceKey: sourceKey, cover: cover, title: title));
}

/// ==================== 更新（首頁頁籤，內聯） ====================
class HomeUpdatesView extends StatefulWidget {
  const HomeUpdatesView({super.key});

  @override
  State<HomeUpdatesView> createState() => _HomeUpdatesViewState();
}

class _HomeUpdatesViewState extends State<HomeUpdatesView> {
  List<Comic>? _latest;
  String? _error;

  @override
  void initState() {
    super.initState();
    HistoryManager().addListener(_onChange);
    _load();
  }

  @override
  void dispose() {
    HistoryManager().removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  int _generation=0;
  Future<void> _load() async {
    final generation=++_generation;
    final source = _currentSource();
    if (source == null) {
      setState(() => _error = '沒有可用的源');
      return;
    }
    // Every source, including Lizimh, loads through its own category loader.
    // The direct API call this used to make was rejected by the CDN while the
    // source's own request path worked, so the source is the single transport.
    // 其他源：走源的通用分類接口（無篩選 = 站的默認/最新列表）
    final loader = source.categoryComicsData?.load;
    if (loader == null) {
      setState(() => _error = '此源不支持更新列表');
      return;
    }
    try {
      final res = await loader('', null, const <String>[], 1);
      if (!mounted||generation!=_generation) return;
      setState(() {
        if (res.success) {
          _latest = res.data;
        } else {
          _error = res.errorMessage ?? '載入失敗';
        }
      });
    } catch (e) {
      if (mounted&&generation==_generation) setState(() => _error = userFacingNetworkError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final recent = List<History>.from(HistoryManager().getAll())
      ..sort((a, b) => b.time.compareTo(a.time));
    final recentTop = recent.take(4).toList();
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: sourceSelectorChips(context, () {
            setState(() {
              _latest = null;
              _error = null;
            });
            _load();
          }),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
        SliverToBoxAdapter(child: _sectionTitle(context, '最近觀看')),
        if (recentTop.isEmpty)
          SliverToBoxAdapter(child: _hint(context, '還沒有閱讀記錄'))
        else
          _sliverCoverGrid(context, recentTop.length, (i) {
            final h = recentTop[i];
            return (
              Comic(
                h.title,
                h.cover,
                h.id,
                null,
                null,
                '',
                h.sourceKey,
                null,
                null,
              ),
              _agoText(h.time.millisecondsSinceEpoch ~/ 1000),
              () => _openComic(context, h.id, h.sourceKey, h.cover, h.title),
            );
          }),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        SliverToBoxAdapter(child: _sectionTitle(context, '最新更新')),
        if (_latest == null)
          SliverToBoxAdapter(
            child: _error != null
                ? _hint(context, _error!)
                : const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
          )
        else
          _sliverCoverGrid(
            context,
            _latest!.length,
            (i) {
              final c = _latest![i];
              return (
                c,
                _agoText(_apiUpd(c)),
                () => _openComic(context, c.id, c.sourceKey, c.cover, c.title),
              );
            },
            subOf: (i) {
              final c = _latest![i];
              final sub = _apiSub(c);
              if (sub.isNotEmpty) return sub;
              final nums = _apiNums(c);
              return nums > 0 ? '更新至$nums話' : (c.subtitle ?? '');
            },
          ),
      ],
    );
  }
}

/// ==================== 排行（首頁頁籤，內聯） ====================
/// 栗子：官方 API（日漫/国漫/韩漫 分組）；其他源：找源的榜單分類，
/// 沒有就提示（不假造數據）。
class HomeRankView extends StatefulWidget {
  const HomeRankView({super.key, this.initialGroups});

  final List<(String, List<Comic>)>? initialGroups;

  @override
  State<HomeRankView> createState() => _HomeRankViewState();
}

class _HomeRankViewState extends State<HomeRankView> {
  List<(String, List<Comic>)>? _groups; // (分組名, 漫畫)
  String? _error;
  int _selectedGroup = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialGroups != null) {
      _groups = widget.initialGroups;
    } else {
      _load();
    }
  }

  /// 在源的分類設定裡找榜單類分類（param == rank 或名稱含 榜/排行）
  List<(String, String?)> _rankCategories(ComicSource source) {
    final out = <(String, String?)>[];
    for (final part in source.categoryData?.categories ?? const []) {
      for (final item in part.categories) {
        final param = item.target.attributes?['param']?.toString();
        if (param == 'rank' ||
            item.label.contains('榜') ||
            item.label.contains('排行')) {
          out.add((item.label, param));
        }
      }
    }
    return out;
  }

  int _generation=0;
  Future<void> _load() async {
    final generation=++_generation;
    final source = _currentSource();
    if (source == null) {
      setState(() => _error = '沒有可用的源');
      return;
    }
    // The source performs this request itself: its path is the one that works
    // from the device, while a direct Dart call is rejected by the CDN.
    final rankLoader = source.categoryComicsData?.load;
    if (rankLoader != null) {
      try {
        final res = await rankLoader('热门排行', 'rank', const <String>[], 1);
        if (!mounted||generation!=_generation) return;
        setState(() {
          if (res.error) {
            _error = res.errorMessage ?? '榜單載入失敗';
          } else if (res.data.isEmpty) {
            _error = '榜單為空';
          } else {
            _groups = [('熱門排行', res.data)];
            _error = null;
          }
        });
      } catch (e) {
        if (mounted&&generation==_generation) setState(() => _error = userFacingNetworkError(e));
      }
      return;
    }
    final loader = source.categoryComicsData?.load;
    final cats = _rankCategories(source);
    if (loader == null || cats.isEmpty) {
      setState(() => _error = '此源沒有排行榜\n（可切回栗子漫畫查看）');
      return;
    }
    try {
      final groups = <(String, List<Comic>)>[];
      for (final (label, param) in cats) {
        final res = await loader(label, param, const <String>[], 1);
        if (res.success && res.data.isNotEmpty) {
          groups.add((label, res.data));
        }
      }
      if (!mounted||generation!=_generation) return;
      setState(() {
        if (groups.isEmpty) {
          _error = '榜單為空';
        } else {
          _groups = groups;
        }
      });
    } catch (e) {
      if (mounted&&generation==_generation) setState(() => _error = userFacingNetworkError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sourceBar = SliverToBoxAdapter(
      child: sourceSelectorChips(context, () {
        setState(() {
          _groups = null;
          _error = null;
          _selectedGroup = 0;
        });
        _load();
      }),
    );
    if (_error != null) {
      return SliverMainAxisGroup(
        slivers: [
          sourceBar,
          SliverToBoxAdapter(child: _hint(context, _error!)),
        ],
      );
    }
    final groups = _groups;
    if (groups == null) {
      return SliverMainAxisGroup(
        slivers: [
          sourceBar,
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        ],
      );
    }
    if (groups.isEmpty) {
      return SliverMainAxisGroup(
        slivers: [
          sourceBar,
          SliverToBoxAdapter(child: _hint(context, '榜單為空')),
        ],
      );
    }
    final activeIndex = _selectedGroup.clamp(0, groups.length - 1).toInt();
    final comics = groups[activeIndex].$2;
    final top3 = comics.take(3).toList();
    final rest = comics.skip(3).toList();
    return SliverMainAxisGroup(
      slivers: [
        sourceBar,
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
        SliverToBoxAdapter(
          child: SystemGlass.forContext(context)
              ? SystemGlass.strip(
                  [for (final group in groups) group.$1],
                  activeIndex,
                  (i) => setState(() => _selectedGroup = i),
                  stretch: true,
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < groups.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(groups[i].$1),
                            selected: i == activeIndex,
                            onSelected: (_) =>
                                setState(() => _selectedGroup = i),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
        if (top3.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
              child: SizedBox(
                height: 190,
                child: Row(
                  children: [
                    for (var i = 0; i < top3.length; i++) ...[
                      Expanded(child: _rankTopCard(context, i + 1, top3[i])),
                      if (i < top3.length - 1) const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ),
          ),
        if (rest.isNotEmpty)
          SliverList.builder(
            itemCount: rest.length,
            itemBuilder: (context, i) => _rankRow(context, i + 4, rest[i]),
          ),
      ],
    );
  }
}

Widget _rankTopCard(BuildContext context, int rank, Comic c) {
  const colors = [
    Color(0xFFFFB300),
    Color(0xFF90A4AE),
    Color(0xFFCD7F32),
  ];
  final badgeColor = (rank >= 1 && rank <= colors.length)
      ? colors[rank - 1]
      : colors.last;
  return InkWell(
    borderRadius: BorderRadius.circular(10),
    onTap: () => _openComic(context, c.id, c.sourceKey, c.cover, c.title),
    child: Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _coverBadge(context, c, ''),
              Positioned(
                left: 0,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(8),
                      bottomRight: Radius.circular(8),
                    ),
                  ),
                  child: Text(
                    'TOP·$rank',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          c.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

Widget _rankRow(BuildContext context, int rank, Comic c) {
  final nums = _apiNums(c);
  return Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openComic(context, c.id, c.sourceKey, c.cover, c.title),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: Text(
                '$rank',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: context.colorScheme.outline,
                ),
              ),
            ),
            SizedBox(width: 56, height: 76, child: _coverBadge(context, c, '')),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (c.subtitle?.isNotEmpty == true)
                    Text(
                      c.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.colorScheme.outline,
                      ),
                    ),
                  if (nums > 0)
                    Text(
                      '更新至$nums話',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.colorScheme.primary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
