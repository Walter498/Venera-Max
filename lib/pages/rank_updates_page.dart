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

/// 首頁「更新」「排行」兩個頁籤的單層 Sliver 視圖。
/// 直接嵌入首頁唯一 SmoothCustomScrollView，避免多層嵌套豎向滾動衝突。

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

/// Source chips for the updates / rank sections, so the two can follow a
/// source of their own instead of whatever the home feed is set to.
Widget sourceSelectorChips(BuildContext context, VoidCallback onChanged) {
  final keys = effectiveHomeDisplaySourceKeys();
  final current = appdata.settings['rankUpdatesSourceKey'];
  final sources = [
    for (final key in keys)
      if (ComicSource.find(key) != null) (key, ComicSource.find(key)!),
  ];
  if (sources.isEmpty) return const SizedBox.shrink();
  return BackdropGroup(
    child: SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: sources.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final (key, source) = sources[i];
          final selected =
              (current is String && current == key) ||
              (current == null && HomeSourceScope.currentKey == key);
          return Center(
            child: VeneraChip(
              label: source.name,
              selected: selected,
              onTap: () {
                appdata.settings['rankUpdatesSourceKey'] = key;
                appdata.saveData();
                onChanged();
              },
            ),
          );
        },
      ),
    ),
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
  return ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (c.cover.isEmpty)
          Container(
            color: context.colorScheme.surfaceContainerHighest,
            child: const Icon(Icons.book_outlined),
          )
        else
          Image(
            image: CachedImageProvider(
              c.cover,
              sourceKey: c.sourceKey,
              cid: c.id,
            ),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              color: context.colorScheme.surfaceContainerHighest,
              child: const Icon(Icons.book_outlined),
            ),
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
                  bottomRight: Radius.circular(8),
                ),
              ),
              child: Text(
                badge,
                style: TextStyle(
                  fontSize: 10,
                  color: context.colorScheme.onPrimary,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

Widget _sectionTitle(BuildContext context, String title) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: context.colorScheme.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

Widget _hint(BuildContext context, String text) {
  return Padding(
    padding: const EdgeInsets.all(24),
    child: Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.colorScheme.outline),
      ),
    ),
  );
}

/// 封面網格 Sliver（4 欄，帶徽章，零嵌套滾動）
Widget _coverSliverGrid(
  int count,
  (Comic, String, VoidCallback) Function(int) item, {
  String? Function(int)? subOf,
}) {
  return SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    sliver: SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 0.56,
      ),
      delegate: SliverChildBuilderDelegate((context, i) {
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
      }, childCount: count),
    ),
  );
}

void _openComic(
  BuildContext context,
  String id,
  String sourceKey,
  String cover,
  String title,
) {
  context.to(
    () => ComicPage(id: id, sourceKey: sourceKey, cover: cover, title: title),
  );
}

/// ==================== 更新（首頁頁籤，單層 Sliver） ====================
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

  int _generation = 0;

  Future<void> _load() async {
    final generation = ++_generation;
    final source = _currentSource();
    if (source == null) {
      setState(() => _error = '沒有可用的源');
      return;
    }
    // Every source, including Lizimh, loads through its own category loader.
    // The direct API call this used to make was rejected by the CDN while the
    // source's own request path worked, so the source is the single transport.
    final loader = source.categoryComicsData?.load;
    if (loader == null) {
      setState(() => _error = '此源不支持更新列表');
      return;
    }
    try {
      final res = await loader('', null, const <String>[], 1);
      if (!mounted || generation != _generation) return;
      setState(() {
        if (res.success) {
          _latest = res.data;
        } else {
          _error = res.errorMessage ?? '載入失敗';
        }
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() => _error = userFacingNetworkError(e));
      }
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
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: sourceSelectorChips(context, () {
              setState(() {
                _latest = null;
                _error = null;
              });
              _load();
            }),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverToBoxAdapter(child: _sectionTitle(context, '最近觀看')),
        ),
        if (recentTop.isEmpty)
          SliverToBoxAdapter(child: _hint(context, '還沒有閱讀記錄'))
        else
          _coverSliverGrid(recentTop.length, (i) {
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
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverToBoxAdapter(child: _sectionTitle(context, '最新更新')),
        ),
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
          _coverSliverGrid(
            _latest!.take(4).length,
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

/// ==================== 排行（首頁頁籤，單層 Sliver） ====================
/// 單層滾動：不再使用固定高度 SizedBox(620) + TabBarView + 嵌套 ListView。
class HomeRankView extends StatefulWidget {
  const HomeRankView({super.key, this.initialGroups});

  /// Optional pre-populated rank groups for widget testing without network I/O.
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

  int _generation = 0;

  Future<void> _load() async {
    final generation = ++_generation;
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
        if (!mounted || generation != _generation) return;
        setState(() {
          if (res.error) {
            _error = res.errorMessage ?? '榜單載入失敗';
          } else if (res.data.isEmpty) {
            _error = '榜單為空';
          } else {
            _groups = [('熱門排行', res.data)];
            _selectedGroup = 0;
            _error = null;
          }
        });
      } catch (e) {
        if (mounted && generation == _generation) {
          setState(() => _error = userFacingNetworkError(e));
        }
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
      if (!mounted || generation != _generation) return;
      setState(() {
        if (groups.isEmpty) {
          _error = '榜單為空';
        } else {
          _groups = groups;
          _selectedGroup = 0;
        }
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() => _error = userFacingNetworkError(e));
      }
    }
  }

  Widget _buildGroupSelector(List<(String, List<Comic>)> groups, int selected) {
    if (groups.length <= 1) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
        child: _sectionTitle(context, groups.first.$1),
      );
    }
    if (groups.length <= 4) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: VeneraSegmentedControl(
          labels: [for (final g in groups) g.$1],
          selectedIndex: selected,
          onChanged: (i) => setState(() => _selectedGroup = i),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: groups.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, i) => Center(
            child: VeneraChip(
              label: groups[i].$1,
              selected: i == selected,
              onTap: () => setState(() => _selectedGroup = i),
            ),
          ),
        ),
      ),
    );
  }

  Widget _topCard(BuildContext context, int rank, Comic c) {
    const colors = [Color(0xFFFFB300), Color(0xFF90A4AE), Color(0xFFCD7F32)];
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
              SizedBox(
                width: 56,
                height: 76,
                child: _coverBadge(context, c, ''),
              ),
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

  @override
  Widget build(BuildContext context) {
    final sourceStrip = SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: sourceSelectorChips(context, () {
          setState(() {
            _groups = null;
            _error = null;
            _selectedGroup = 0;
          });
          _load();
        }),
      ),
    );

    if (_error != null) {
      return SliverMainAxisGroup(
        slivers: [
          sourceStrip,
          SliverToBoxAdapter(child: _hint(context, _error!)),
        ],
      );
    }

    final groups = _groups;
    if (groups == null) {
      return SliverMainAxisGroup(
        slivers: [
          sourceStrip,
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
          sourceStrip,
          SliverToBoxAdapter(child: _hint(context, '榜單為空')),
        ],
      );
    }

    final selected = _selectedGroup.clamp(0, groups.length - 1).toInt();
    final comics = groups[selected].$2;
    final top3 = comics.take(3).toList();
    final rest = comics.skip(3).toList();

    return SliverMainAxisGroup(
      slivers: [
        sourceStrip,
        SliverToBoxAdapter(child: _buildGroupSelector(groups, selected)),
        if (top3.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            sliver: SliverToBoxAdapter(
              child: SizedBox(
                height: 190,
                child: Row(
                  children: [
                    for (var i = 0; i < top3.length; i++) ...[
                      Expanded(child: _topCard(context, i + 1, top3[i])),
                      if (i < top3.length - 1) const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ),
          ),
        if (rest.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverList.builder(
              itemCount: rest.length,
              itemBuilder: (context, i) => _rankRow(context, i + 4, rest[i]),
            ),
          ),
      ],
    );
  }
}
