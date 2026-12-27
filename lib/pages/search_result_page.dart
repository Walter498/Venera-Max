import 'package:flutter/material.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/author_index.dart';
import 'package:venera/foundation/res.dart';
import 'package:venera/foundation/category_filter_plan.dart';
import 'package:venera/foundation/comic_tag_enricher.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/global_state.dart';
import 'package:venera/pages/aggregated_search_page.dart';
import 'package:venera/pages/search_page.dart';
import 'package:venera/utils/ext.dart';
import 'package:venera/utils/tags_translation.dart';
import 'package:venera/utils/translations.dart';

class SearchResultPage extends StatefulWidget {
  const SearchResultPage({
    super.key,
    required this.text,
    required this.sourceKey,
    this.options,
    this.author,
    this.localAuthorResults,
    this.keywordFallback = false,
    this.initialTags = const <String>{},
  });

  final String text;

  final String sourceKey;

  final String? author;

  /// Explicit local associations; the page also checks the source and name.
  final List<AuthorIndexEntry>? localAuthorResults;

  final bool keywordFallback;

  final List<String>? options;

  final Set<String> initialTags;

  @override
  State<SearchResultPage> createState() => _SearchResultPageState();
}

class _SearchResultPageState extends State<SearchResultPage> {
  late SearchBarController controller;

  late String sourceKey;

  late List<String> options;

  late String text;
  bool get _authorMode => widget.author?.trim().isNotEmpty == true;
  final Set<String> _tagFilter = {};
  final Set<String> _availableTags = {};
  int? _resultTotal;
  int _loadedCount = 0;

  OverlayEntry? get suggestionOverlay => suggestionsController.entry;

  late _SuggestionsController suggestionsController;

  /// Set by [ComicList] via selectionHandlerCallback; enters multi-select mode.
  VoidCallback? _enterSelection;

  void _publishResultCount(int? total, int loaded) {
    if (!mounted || (_resultTotal == total && _loadedCount == loaded)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (_resultTotal == total && _loadedCount == loaded)) return;
      setState(() {
        _resultTotal = total;
        _loadedCount = loaded;
      });
    });
  }

  void search([String? text]) {
    if (text != null) {
      text = text.trim();
      if (text.isEmpty) return;
      if (suggestionsController.entry != null) {
        suggestionsController.remove();
      }
      if (_authorMode) {
        final data = _searchData;
        if (data?.loadPage == null && data?.loadNext == null &&
            data?.loadWithFilters == null) {
          context.to(() => AggregatedSearchPage(keyword: text!));
        } else {
          context.to(() => SearchResultPage(text: text!, sourceKey: sourceKey));
        }
        return;
      }
      text = checkAutoLanguage(text);
      // Re-searching the current target is pointless when it can't search, so
      // hand the keyword to the aggregated search rather than leaving the user
      // typing into a dead search bar.
      if (_searchData == null) {
        context.to(() => AggregatedSearchPage(keyword: text!));
        return;
      }
      setState(() {
        this.text = text!;
      });
      appdata.addSearchHistory(text);
      controller.currentText = text;
    }
  }

  void onChanged(String s) {
    if (ComicSource.find(sourceKey)?.enableTagsSuggestions != true) {
      return;
    }
    suggestionsController.findSuggestions();
    if (suggestionOverlay != null) {
      if (suggestionsController.suggestions.isEmpty) {
        suggestionsController.remove();
      } else {
        suggestionsController.updateWidget();
      }
    } else if (suggestionsController.suggestions.isNotEmpty) {
      suggestionsController.entry = OverlayEntry(
        builder: (context) {
          return Positioned(
            top: context.padding.top + 56,
            left: 0,
            right: 0,
            bottom: 0,
            child: Material(
              child: _Suggestions(controller: suggestionsController),
            ),
          );
        },
      );
      Overlay.of(context).insert(suggestionOverlay!);
    }
  }

  @override
  void dispose() {
    Future.microtask(() {
      suggestionsController.remove();
    });
    super.dispose();
  }

  String checkAutoLanguage(String text) => applyAutoLanguageFilter(
    text,
    sourceKey: sourceKey,
    language: appdata.settings["autoAddLanguageFilter"],
    enabledSources: appdata.settings["languageFilterSources"],
  );

  @override
  void initState() {
    sourceKey = widget.sourceKey;
    text = _authorMode ? widget.author! : checkAutoLanguage(widget.text);
    controller = SearchBarController(currentText: text, onSearch: search);
    options = widget.options ?? const [];
    if (!_authorMode) _tagFilter.addAll(widget.initialTags);
    validateOptions();
    if (!_authorMode) appdata.addSearchHistory(text);
    suggestionsController = _SuggestionsController(controller, sourceKey);
    super.initState();
  }

  void validateOptions() {
    var searchOptions = _searchData?.searchOptions;
    if (searchOptions == null) {
      return;
    }
    if (options.length != searchOptions.length) {
      options = searchOptions.map((e) => e.defaultValue).toList();
    }
  }

  /// Null when the target can't search: collections and online libraries are
  /// native sources built without a search implementation, and a source may also
  /// have been uninstalled since the tag or shared link was created.
  SearchPageData? get _searchData => ComicSource.find(sourceKey)?.searchPageData;

  @override
  Widget build(BuildContext context) {
    // AppPageRoute pushes the page directly; the previous route's Scaffold is
    // not an ancestor of this route's search TextField and ink controls.
    return Material(child: _buildResults(context));
  }

  Widget _buildResults(BuildContext context) {
    var searchData = _searchData;
    if (_authorMode &&
        (widget.localAuthorResults != null ||
            searchData == null ||
            searchData.loadAuthor == null && searchData.loadAuthorNext == null)) {
      return _buildLocalAuthorResults(context);
    }
    final unsupported = searchData == null || (_authorMode
        ? searchData.loadAuthor == null && searchData.loadAuthorNext == null
        : searchData.loadPage == null && searchData.loadNext == null &&
            searchData.loadWithFilters == null);
    if (unsupported) {
      return Column(
        children: [
          AppSearchBar(controller: controller),
          if (_authorMode) Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Author works · @author'.tlParams({'author': widget.author!})),
          ),
          Expanded(
            child: NetworkError(
              withAppbar: false,
              message: _authorMode
                  ? '此源未提供作者作品查詢'
                  : "This source does not support searching".tl,
            ),
          ),
        ],
      );
    }
    final serverFilter = !_authorMode && searchData.loadWithFilters != null &&
        (_tagFilter.isNotEmpty || searchData.loadPage == null && searchData.loadNext == null);
    final filterKey = [..._tagFilter]..sort();
    return ComicList(
      key: Key('${widget.author ?? ''}|$text|$options|$sourceKey|$filterKey'),
      enableSelection: true,
      // Server-filtered results have already satisfied every selected tag.
      // Local fallback is used only when the source has no filter loader.
      filterTags: serverFilter ? const <String>{} : _tagFilter,
      emptyFilterText: '沒有同時符合標籤和搜索結果的漫畫',
      // Author results have no tag-filter UI. For keyword results, ComicList
      // reports tags after every grid build; unchanged tags must not schedule
      // another parent build (including an empty successfully loaded page).
      onAvailableTags: _authorMode
          ? null
          : (tags) {
              if (!mounted ||
                  (_availableTags.length == tags.length &&
                      _availableTags.containsAll(tags))) {
                return;
              }
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted ||
                    (_availableTags.length == tags.length &&
                        _availableTags.containsAll(tags))) {
                  return;
                }
                setState(() {
                  _availableTags
                    ..clear()
                    ..addAll(tags);
                });
              });
            },
      selectionHandlerCallback: (fn) => _enterSelection = fn,
      scrollbarTopPadding: context.padding.top + 56,
      errorLeading: AppSearchBar(controller: controller, action: buildAction()),
      onResultCount: _publishResultCount,
      leadingSliver: SliverMainAxisGroup(
        slivers: [
          SliverSearchBar(
            controller: controller,
            onChanged: onChanged,
            action: buildAction(),
          ),
          if (_authorMode || widget.keywordFallback)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  _authorMode
                      ? 'Author works · @author'.tlParams({'author': widget.author!})
                      : 'Keyword search · Keyword candidates · Author association not confirmed'.tl,
                ),
              ),
            ),
          if (_resultTotal != null || _loadedCount > 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  _resultTotal == null
                      ? 'Loaded @count'.tlParams({'count': _loadedCount})
                      : 'Total @total · Loaded @count'.tlParams({
                          'total': _resultTotal!,
                          'count': _loadedCount,
                        }),
                  style: TextStyle(color: context.colorScheme.outline),
                ),
              ),
            ),
        ],
      ),
      loadPage: _authorMode
          ? (searchData.loadAuthor == null
              ? null
              : (i) => searchData.loadAuthor!(widget.author!, i, options))
          : (serverFilter
              ? (i) => searchData.loadWithFilters!(SearchFilterRequest(
                    keyword: text,
                    selections: _selectedSearchFilters(),
                    options: options,
                    page: i,
                  ))
              : (searchData.loadPage == null
                  ? null
                  : (i) => searchData.loadPage!(text, i, options))),
      loadWithFilters: !_authorMode && serverFilter
          ? (i) => searchData.loadWithFilters!(SearchFilterRequest(
                keyword: text,
                selections: _selectedSearchFilters(),
                options: options,
                page: i,
              ))
          : null,
      loadNext: _authorMode
          ? (searchData.loadAuthorNext == null
              ? null
              : (i) => searchData.loadAuthorNext!(widget.author!, i, options))
          : (searchData.loadNext == null
              ? null
              : (i) => searchData.loadNext!(text, i, options)),
    );
  }

  Widget _buildLocalAuthorResults(BuildContext context) {
    final entries = widget.localAuthorResults ??
        App.authorIndex.find(sourceKey, widget.author!);
    final comicsById = <String, Comic>{};
    for (final entry in entries) {
      if (entry.sourceKey != sourceKey || entry.author != widget.author) {
        continue;
      }
      comicsById[entry.comicId] = Comic(
        entry.title,
        entry.cover,
        entry.comicId,
        null,
        ['author:${entry.author}'],
        '',
        entry.sourceKey,
        null,
        null,
      );
    }
    final comics = comicsById.values.toList();
    final sourceName = ComicSource.find(sourceKey)?.name ?? sourceKey;
    return ComicList(
      key: Key('local-author|$sourceKey|${widget.author}'),
      leadingSliver: SliverMainAxisGroup(
        slivers: [
          SliverSearchBar(controller: controller),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Author works · @author'.tlParams({'author': widget.author!})),
                  Text('Source indexed @count comics'.tlParams({
                    'source': sourceName,
                    'count': comics.length,
                  })),
                  Text('Only lists opened comics with an explicit author marker'.tl),
                  LiquidTextButton(
                    onPressed: _findMoreAuthorCandidates,
                    child: Text('Find more (keyword candidates)'.tl),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      loadPage: (page) async => Res<List<Comic>>(
        page == 1 ? comics : const <Comic>[],
        subData: 1,
        total: comics.length,
      ),
    );
  }

  void _findMoreAuthorCandidates() {
    final searchData = _searchData;
    if (searchData?.loadPage != null ||
        searchData?.loadNext != null ||
        searchData?.loadWithFilters != null) {
      context.to(() => SearchResultPage(
        text: widget.author!,
        sourceKey: sourceKey,
        keywordFallback: true,
      ));
      return;
    }
    // Keep cross-source keyword candidates on a separate, labelled page.
    context.to(() => Column(
      children: [
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Keyword candidates · @author · Author association not confirmed'.tlParams({
              'author': widget.author!,
            })),
          ),
        ),
        Expanded(child: AggregatedSearchPage(keyword: widget.author!)),
      ],
    ));
  }

  Map<String, List<String>> _sourceTagGroups() {
    final data = ComicSource.find(sourceKey)?.categoryData;
    if (data == null) return const {};
    final groups = <String, List<String>>{};
    for (final part in data.categories) {
      if (part is! FixedCategoryPart) continue;
      final labels = <String>[];
      for (final item in part.categories) {
        final label = item.label.trim();
        final param = item.target.attributes?['param']?.toString();
        if (label.isNotEmpty && param != null && param != 'rank') {
          labels.add(label);
        }
      }
      if (labels.isNotEmpty) groups[part.title] = labels.toSet().toList();
    }
    return groups;
  }

  bool _canMultiSelectGroup(String group) {
    final source = ComicSource.find(sourceKey);
    final params = <String?>[];
    for (final part in source?.categoryData?.categories ?? const <BaseCategoryPart>[]) {
      if (part.title != group) continue;
      for (final item in part.categories) {
        params.add(item.target.attributes?['param']?.toString());
      }
    }
    return filterGroupAllowsMultiple(
      hasServerLoader: _searchData?.loadWithFilters != null,
      group: group,
      params: params,
      declaredGroups: source?.categoryComicsData?.multiSelectGroups?.toSet(),
    );
  }

  String? _tagGroupFor(String label) {
    final data = ComicSource.find(sourceKey)?.categoryData;
    if (data == null) return null;
    for (final part in data.categories) {
      if (part is! FixedCategoryPart) continue;
      for (final item in part.categories) {
        if (item.label.trim() == label.trim()) return part.title;
      }
    }
    return null;
  }

  List<CategoryFilterSelection> _selectedSearchFilters() {
    final data = ComicSource.find(sourceKey)?.categoryData;
    if (data == null) return const [];
    final selected = <CategoryFilterSelection>[];
    for (final part in data.categories) {
      if (part is! FixedCategoryPart) continue;
      for (final item in part.categories) {
        final label = item.label.trim();
        if (!_tagFilter.contains(label)) continue;
        final attr = item.target.attributes;
        final param = attr?['param']?.toString();
        if (param == null || param == 'rank') continue;
        selected.add(CategoryFilterSelection(
          group: part.title,
          label: label,
          param: param,
          category: attr?['category']?.toString() ?? part.title,
        ));
      }
    }
    return normalizeCategorySelections(selected);
  }

  bool _comicMatchesTag(Comic comic, String wanted) {
    return ComicTagEnricher.instance
        .tagsFor(comic)
        .any((tag) => categoryTagMatches(tag, wanted));
  }

  Future<void> _showTagFilter() async {
    final groups = _sourceTagGroups();
    final fallback = groups.isEmpty ? _availableTags.toList() : const <String>[];
    if (SystemGlass.forContext(context)) {
      final nativeGroups = groups.isNotEmpty
          ? [
              for (final entry in groups.entries)
                {
                  'title': entry.key,
                  'tags': entry.value,
                  'multi': _canMultiSelectGroup(entry.key),
                },
            ]
          : [
              if (fallback.isNotEmpty)
                {
                  'title': '',
                  'tags': fallback,
                  'multi': true,
                },
            ];
      final picked = await SystemGlass.tagFilter(
        context,
        title: "Filter by tag".tl,
        subtitle: "Source categories".tl,
        groups: nativeGroups,
        selected: _tagFilter,
        emptyText: "This source provides no filter tags".tl,
      );
      if (picked != null && mounted) {
        setState(() {
          _tagFilter
            ..clear()
            ..addAll(picked);
        });
      }
      return;
    }
    var picked = {..._tagFilter};
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (context, setSheet) {
          return SizedBox(
            height: context.height * .68,
            child: Column(children: [
              ListTile(
                title: Text("Filter by tag".tl),
                subtitle: Text("Source categories".tl),
                trailing: LiquidTextButton(
                  onPressed: () => setSheet(picked.clear),
                  child: Text("Clear".tl),
                ),
              ),
              Expanded(
                child: groups.isEmpty && fallback.isEmpty
                    ? Center(
                        child: Text(
                          "This source provides no filter tags".tl,
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                          if (groups.isNotEmpty)
                            for (final entry in groups.entries) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
                                child: Text(
                                  entry.key,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final tag in entry.value)
                                    FilterChip(
                                      label: Text(tag),
                                      selected: picked.contains(tag),
                                      onSelected: (on) => setSheet(() {
                                        if (on) {
                                          if (!_canMultiSelectGroup(entry.key)) {
                                            picked.removeWhere((existing) =>
                                                _tagGroupFor(existing) == entry.key);
                                          }
                                          picked.add(tag);
                                        } else {
                                          picked.remove(tag);
                                        }
                                      }),
                                    ),
                                ],
                              ),
                            ]
                          else
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final tag in fallback)
                                  FilterChip(
                                    label: Text(tag),
                                    selected: picked.contains(tag),
                                    onSelected: (on) => setSheet(() {
                                      if (on) picked.add(tag); else picked.remove(tag);
                                    }),
                                  ),
                              ],
                            ),
                        ],
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: LiquidFilledButton(
                    onPressed: () {
                      setState(() { _tagFilter..clear()..addAll(picked); });
                      Navigator.pop(sheet);
                    },
                    child: Text("Apply".tl),
                  ),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }

  Future<void> _showSearchSettings() async {
    if (suggestionOverlay != null) {
      suggestionsController.remove();
    }

    var previousOptions = List<String>.from(options);
    var previousSourceKey = sourceKey;
    await showDialog(
      context: context,
      useRootNavigator: true,
      builder: (context) {
        return _SearchSettingsDialog(state: this);
      },
    );
    if (!mounted) return;
    if (!previousOptions.isEqualTo(options) ||
        previousSourceKey != sourceKey) {
      if (!_authorMode) {
        text = checkAutoLanguage(controller.text);
        controller.currentText = text;
      }
      suggestionsController.remove();
      suggestionsController = _SuggestionsController(controller, sourceKey);
      _resultTotal = null;
      _loadedCount = 0;
      _enterSelection = null;
      setState(() {});
    }
  }

  Widget buildAction() {
    final showSelect = !_authorMode || _loadedCount > 0;
    final showFilter = !_authorMode;
    final showSettings = !_authorMode || (_searchData?.searchOptions?.isNotEmpty ?? false);
    if (SystemGlass.forContext(context)) {
      final labels = <String>[];
      final symbols = <String>[];
      final badges = <String>[];
      final callbacks = <VoidCallback>[];
      if (showSelect) {
        labels.add("Multi-Select".tl);
        symbols.add('checklist');
        badges.add('');
        callbacks.add(() => _enterSelection?.call());
      }
      if (showFilter) {
        labels.add("Filter by tag".tl);
        symbols.add('line.3.horizontal.decrease.circle');
        badges.add(_tagFilter.isNotEmpty ? '${_tagFilter.length}' : '');
        callbacks.add(_showTagFilter);
      }
      if (showSettings) {
        labels.add("Settings".tl);
        symbols.add('slider.horizontal.3');
        badges.add('');
        callbacks.add(_showSearchSettings);
      }
      if (labels.isEmpty) return const SizedBox.shrink();
      final stripWidth = 4.0 + labels.length * 38.0 + (labels.length - 1) * 4.0;
      return SizedBox(
        width: stripWidth,
        height: 44,
        child: GlassNode(
          {
            'kind': 'tools',
            'compact': true,
            'labels': labels,
            'symbols': symbols,
            'badges': badges,
          },
          pick: (i) {
            if (i >= 0 && i < callbacks.length) callbacks[i]();
          },
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showSelect) Tooltip(
          message: "Multi-Select".tl,
          child: LiquidIconButton(
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
            iconSize: 21,
            icon: const Icon(Icons.checklist),
            onPressed: () => _enterSelection?.call(),
          ),
        ),
        if (showFilter) Tooltip(
          message: "Filter by tag".tl,
          child: LiquidIconButton(
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
            iconSize: 21,
            icon: Badge(
              isLabelVisible: _tagFilter.isNotEmpty,
              label: Text('${_tagFilter.length}'),
              child: const Icon(Icons.filter_alt_outlined),
            ),
            onPressed: _showTagFilter,
          ),
        ),
        if (showSettings) Tooltip(
          message: "Settings".tl,
          child: LiquidIconButton(
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            padding: EdgeInsets.zero,
            iconSize: 21,
            icon: const Icon(Icons.tune_outlined),
            onPressed: _showSearchSettings,
          ),
        ),
      ],
    );
  }
}

/// Appends `language:<language>` for sources the user opted into.
String applyAutoLanguageFilter(
  String text, {
  required String sourceKey,
  Object? language,
  Object? enabledSources,
}) {
  if (language is! String || language.isEmpty || language == 'none') {
    return text;
  }
  if (enabledSources is! List || !enabledSources.contains(sourceKey)) {
    return text;
  }
  if (text.contains('language:')) {
    return text;
  }
  return '$text language:$language';
}

class _SuggestionsController {
  _SuggestionsState? _state;

  final SearchBarController controller;

  final String sourceKey;

  OverlayEntry? entry;

  void updateWidget() {
    _state?.update();
  }

  void remove() {
    entry?.remove();
    entry = null;
  }

  var suggestions = <Pair<String, TranslationType>>[];

  void findSuggestions() {
    var text = controller.text.split(" ").last;
    var suggestions = this.suggestions;

    suggestions.clear();

    bool check(String text, String key, String value) {
      if (text.removeAllBlank == "") {
        return false;
      }
      if (key.length >= text.length && key.substring(0, text.length) == text ||
          (key.contains(" ") &&
              key.split(" ").last.length >= text.length &&
              key.split(" ").last.substring(0, text.length) == text)) {
        return true;
      } else if (value.length >= text.length && value.contains(text)) {
        return true;
      }
      return false;
    }

    void find(Map<String, String> map, TranslationType type) {
      for (var element in map.entries) {
        if (suggestions.length > 200) {
          break;
        }
        if (check(text, element.key, element.value)) {
          suggestions.add(Pair(element.key, type));
        }
      }
    }

    find(TagsTranslation.femaleTags, TranslationType.female);
    find(TagsTranslation.maleTags, TranslationType.male);
    find(TagsTranslation.parodyTags, TranslationType.parody);
    find(TagsTranslation.characterTranslations, TranslationType.character);
    find(TagsTranslation.otherTags, TranslationType.other);
    find(TagsTranslation.mixedTags, TranslationType.mixed);
    find(TagsTranslation.languageTranslations, TranslationType.language);
    find(TagsTranslation.artistTags, TranslationType.artist);
    find(TagsTranslation.groupTags, TranslationType.group);
    find(TagsTranslation.cosplayerTags, TranslationType.cosplayer);
  }

  _SuggestionsController(this.controller, this.sourceKey);
}

class _Suggestions extends StatefulWidget {
  const _Suggestions({required this.controller});

  final _SuggestionsController controller;

  @override
  State<_Suggestions> createState() => _SuggestionsState();
}

class _SuggestionsState extends State<_Suggestions> {
  void update() {
    setState(() {});
  }

  @override
  void initState() {
    widget.controller._state = this;
    super.initState();
  }

  @override
  void didUpdateWidget(covariant _Suggestions oldWidget) {
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller._state = null;
      widget.controller._state = this;
    }
    super.didUpdateWidget(oldWidget);
  }

  @override
  Widget build(BuildContext context) {
    return buildSuggestions(context);
  }

  Widget buildSuggestions(BuildContext context) {
    bool showMethod = MediaQuery.of(context).size.width < 600;
    bool showTranslation = App.locale.languageCode == "zh";

    Widget buildItem(Pair<String, TranslationType> value) {
      var subTitle = TagsTranslation.translationTagWithNamespace(
        value.left,
        value.right.name,
      );
      return ListTile(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Expanded(child: Text(value.left, maxLines: 2)),
            if (!showMethod) const SizedBox(width: 12),
            if (!showMethod && showTranslation)
              Text(
                subTitle,
                style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
          ],
        ),
        subtitle: (showMethod && showTranslation) ? Text(subTitle) : null,
        trailing: Text(value.right.name, style: const TextStyle(fontSize: 13)),
        onTap: () => onSelected(value.left, value.right),
      );
    }

    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.hub_outlined),
          title: Text("Suggestions".tl),
          trailing: Tooltip(
            message: "Clear".tl,
            child: LiquidIconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () {
                widget.controller.suggestions.clear();
                widget.controller.remove();
              },
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: widget.controller.suggestions.length,
            itemBuilder: (context, index) =>
                buildItem(widget.controller.suggestions[index]),
          ),
        ),
      ],
    );
  }

  bool check(String text, String key, String value) {
    if (text.removeAllBlank == "") {
      return false;
    }
    if (key.length >= text.length && key.substring(0, text.length) == text ||
        (key.contains(" ") &&
            key.split(" ").last.length >= text.length &&
            key.split(" ").last.substring(0, text.length) == text)) {
      return true;
    } else if (value.length >= text.length && value.contains(text)) {
      return true;
    }
    return false;
  }

  void onSelected(String text, TranslationType? type) {
    var controller = widget.controller.controller;
    var words = controller.text.split(" ");
    if (words.length >= 2 &&
        check(
          "${words[words.length - 2]} ${words[words.length - 1]}",
          text,
          text.translateTagsToCN,
        )) {
      controller.text = controller.text.replaceLast(
        "${words[words.length - 2]} ${words[words.length - 1]}",
        "",
      );
    } else {
      controller.text = controller.text.replaceLast(
        words[words.length - 1],
        "",
      );
    }
    final source = ComicSource.find(widget.controller.sourceKey);
    String insert;
    if (source?.onTagSuggestionSelected != null) {
      insert = source!.onTagSuggestionSelected!(type?.name ?? '', text);
    } else {
      var t = text;
      if (t.contains(' ')) t = "'$t'";
      insert = type != null ? "${type.name}:$t" : t;
    }
    controller.text += "$insert ";
    widget.controller.suggestions.clear();
    widget.controller.remove();
  }
}

class _SearchSettingsDialog extends StatefulWidget {
  const _SearchSettingsDialog({required this.state});

  final _SearchResultPageState state;

  @override
  State<_SearchSettingsDialog> createState() => _SearchSettingsDialogState();
}

class _SearchSettingsDialogState extends State<_SearchSettingsDialog> {
  late String searchTarget;

  late List<String> options;

  @override
  void initState() {
    searchTarget = widget.state.sourceKey;
    options = List<String>.from(widget.state.options);
    super.initState();
  }

  void onChanged() {
    widget.state.sourceKey = searchTarget;
    widget.state.options = options;
  }

  @override
  Widget build(BuildContext context) {
    var sources = ComicSource.all();
    var enabled = (appdata.settings['searchSources'] as List?) ?? const [];
    // Drop the ones that can't search: the enabled list is a plain key list and
    // may still name a source whose search implementation is gone, or one that
    // never had one.
    sources.removeWhere((e) {
      final data = e.searchPageData;
      return !enabled.contains(e.key) || data == null ||
          (widget.state._authorMode
              ? data.loadAuthor == null && data.loadAuthorNext == null
              : data.loadPage == null && data.loadNext == null &&
                  data.loadWithFilters == null);
    });
    return ContentDialog(
      title: "Settings".tl,
      content: Column(
        children: [
          if (!widget.state._authorMode) ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            title: Text("Search in".tl),
          ),
          if (!widget.state._authorMode) Wrap(
            spacing: 8,
            runSpacing: 8,
            children: sources.map((e) {
              return OptionChip(
                text: e.name.tl,
                isSelected: searchTarget == e.key,
                onTap: () {
                  setState(() {
                    searchTarget = e.key;
                    options.clear();
                    final searchOptions =
                        ComicSource.find(
                          searchTarget,
                        )?.searchPageData?.searchOptions ??
                        <SearchOptions>[];
                    options = searchOptions.map((e) => e.defaultValue).toList();
                    onChanged();
                  });
                },
              );
            }).toList(),
          ).fixWidth(double.infinity).paddingHorizontal(16),
          buildSearchOptions(),
          const SizedBox(height: 24),
          LiquidFilledButton(
            child: Text("Confirm".tl),
            onPressed: () {
              context.pop();
            },
          ),
        ],
      ).fixWidth(double.infinity),
    );
  }

  Widget buildSearchOptions() {
    var children = <Widget>[];

    final searchOptions =
        ComicSource.find(searchTarget)?.searchPageData?.searchOptions ??
        <SearchOptions>[];
    if (searchOptions.length != options.length) {
      options = searchOptions.map((e) => e.defaultValue).toList();
    }
    if (searchOptions.isEmpty) {
      return const SizedBox();
    }
    for (int i = 0; i < searchOptions.length; i++) {
      final option = searchOptions[i];
      children.add(
        SearchOptionWidget(
          option: option,
          value: options[i],
          onChanged: (value) {
            setState(() {
              options[i] = value;
            });
          },
          sourceKey: searchTarget,
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}
