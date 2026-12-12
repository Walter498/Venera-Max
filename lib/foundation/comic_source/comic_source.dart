library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'package:venera/foundation/chapter_metadata.dart';
import 'package:venera/foundation/category_filter_plan.dart';

import 'package:flutter/widgets.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_collection_store.dart';
import 'package:venera/foundation/comic_source/collection_source.dart';
import 'package:venera/foundation/comic_source/source_library.dart';
import 'package:venera/foundation/comic_source/webdav_source.dart';
import 'package:venera/foundation/webdav_library_store.dart';
import 'package:venera/foundation/comic_type.dart';
import 'package:venera/foundation/history.dart';
import 'package:venera/foundation/res.dart';
import 'package:venera/foundation/source_platform.dart';
import 'package:venera/pages/category_comics_page.dart';
import 'package:venera/pages/search_result_page.dart';
import 'package:venera/utils/data_sync.dart';
import 'package:venera/utils/ext.dart';
import 'package:venera/utils/init.dart';
import 'package:venera/utils/io.dart';
import 'package:venera/utils/translations.dart';

import '../js_engine.dart';
import '../log.dart';

export 'package:venera/components/comment_provider_selector.dart';

part 'category.dart';

part 'favorites.dart';

part 'parser.dart';

part 'models.dart';

part 'types.dart';

class CommentSettingsNotifier extends ChangeNotifier {
  void changed() => notifyListeners();
}

class ComicSourceManager with ChangeNotifier, Init {
  final List<ComicSource> _sources = [];

  static ComicSourceManager? _instance;

  ComicSourceManager._create();

  final _recoverableParseWarnings = <String>{};

  /// Keys of the sources this manager registered for WebDAV libraries. Tracked
  /// exactly rather than matched by prefix so a re-registration can never
  /// unregister a user's own script source that happens to be named like one.
  final _webdavLibrarySourceKeys = <String>{};

  /// Keys of the sources this manager registered for comic collections. Same
  /// rationale as [_webdavLibrarySourceKeys]: tracked exactly so refreshing them
  /// can never unregister an unrelated source.
  final _collectionSourceKeys = <String>{};

  factory ComicSourceManager() => _instance ??= ComicSourceManager._create();

  /// User-arranged source order, as a list of source keys. Synced with the rest
  /// of the settings, so the arrangement travels between devices.
  static const orderKey = 'comicSourceOrder';

  List<ComicSource> all() => List.from(_sources);

  /// key -> position in the stored order. Empty when the user never arranged
  /// anything, in which case registration order stands.
  static Map<String, int> _orderRank(dynamic raw) {
    if (raw is! List) return const {};
    final rank = <String, int>{};
    for (final entry in raw) {
      final key = entry?.toString();
      if (key == null || key.isEmpty) continue;
      rank.putIfAbsent(key, () => rank.length);
    }
    return rank;
  }

  /// Positions of [keys] under the arrangement stored in [raw], as indices into
  /// [keys]. Keys with no stored position (a freshly installed source) land
  /// after the arranged ones, keeping their relative order in [keys]. Stored
  /// keys naming a source that is no longer installed are simply absent.
  @visibleForTesting
  static List<int> sortedIndices(List<String> keys, dynamic raw) {
    final rank = _orderRank(raw);
    int rankOf(int i) => rank[keys[i]] ?? rank.length + i;
    return List<int>.generate(keys.length, (i) => i)..sort((a, b) {
      final byRank = rankOf(a).compareTo(rankOf(b));
      // Stable: equal rank can only mean the same key twice, so fall back to
      // the incoming position rather than leaving the result unspecified.
      return byRank != 0 ? byRank : a.compareTo(b);
    });
  }

  /// Sorts [_sources] into the stored order.
  ///
  /// Called from every path that inserts into [_sources] rather than from
  /// [all]: the getter runs on build and image-load paths, where re-sorting on
  /// each call would be pure waste.
  void _applyOrder() {
    final raw = appdata.settings[orderKey];
    if (_orderRank(raw).isEmpty) return;
    final original = List<ComicSource>.from(_sources);
    final order = sortedIndices(original.map((e) => e.key).toList(), raw);
    _sources
      ..clear()
      ..addAll(order.map((i) => original[i]));
  }

  /// Merges [orderedKeys] into [currentKeys]: the named keys are laid back into
  /// the slots they collectively occupy today, so keys absent from
  /// [orderedKeys] keep their current positions.
  @visibleForTesting
  static List<String> mergeOrder(
    List<String> currentKeys,
    List<String> orderedKeys,
  ) {
    final keys = List<String>.from(currentKeys);
    // Drop names that are not registered: writing one into a slot would evict
    // the real key that lives there, losing its position entirely.
    final moving = orderedKeys.where(currentKeys.contains).toList();
    final slots = <int>[];
    for (var i = 0; i < keys.length; i++) {
      if (moving.contains(keys[i])) {
        slots.add(i);
      }
    }
    for (var i = 0; i < slots.length && i < moving.length; i++) {
      keys[slots[i]] = moving[i];
    }
    return keys;
  }

  /// Re-sorts the registered sources from the stored arrangement. For callers
  /// that replaced the settings behind our back (a sync download or backup
  /// restore) without re-registering any source.
  void reapplySourceOrder() {
    _applyOrder();
    notifyListeners();
  }

  /// Records [orderedKeys] as the arrangement of the sources it names, then
  /// re-sorts.
  ///
  /// Only the named sources move: they are laid back into the slots they
  /// collectively occupy today, so sources the caller does not list — the
  /// native library and collection sources, which the manage screen hides —
  /// keep their current positions instead of being pushed to the end.
  void setSourceOrder(List<String> orderedKeys) {
    appdata.settings[orderKey] = mergeOrder(
      _sources.map((e) => e.key).toList(),
      orderedKeys,
    );
    appdata.saveData();
    _applyOrder();
    notifyListeners();
  }

  ComicSource? find(String key) =>
      _findRegistered(key) ?? _adoptWebdavLibrary(key) ?? _adoptCollection(key);

  /// Plain lookup among the sources already registered. Used internally where
  /// [find]'s self-healing must not kick in — notably the duplicate check in
  /// [_addParsedSource], which would otherwise see the source that check is
  /// about to add.
  ComicSource? _findRegistered(String key) =>
      _sources.firstWhereOrNull((element) => element.key == key);

  /// Registers a WebDAV comic library that exists in the configuration but has
  /// no source yet, then returns it.
  ///
  /// Settings can be replaced wholesale behind our back — a sync download, a
  /// backup restore, or a scanned config transfer can all introduce a library
  /// without going through the manage screen that re-registers sources. Without
  /// this, such a library would list and browse fine (those read the config
  /// directly) but fail the moment a comic was opened, since the reader and the
  /// image loader resolve everything through [find]. Healing it here covers
  /// every one of those paths at the single point they all funnel through.
  ///
  /// Deliberately does not notify listeners: [find] is called during builds and
  /// image loads, where a notification would be re-entrant.
  ComicSource? _adoptWebdavLibrary(String key) {
    if (!WebdavLibraryStore.isLibrarySourceKey(key)) return null;
    final config = WebdavLibraryStore.findBySourceKey(key);
    if (config == null) return null;
    final source = buildWebdavComicSource(config);
    _sources.add(source);
    _webdavLibrarySourceKeys.add(key);
    _applyOrder();
    SourcePlatformResolver.registerLegacyIntSourceKey(key.hashCode, key);
    return source;
  }

  /// Registers a comic collection that exists in the configuration but has no
  /// source yet, then returns it. Same self-healing role as
  /// [_adoptWebdavLibrary]: a sync download or backup restore can introduce a
  /// collection without passing through the screen that registers sources, and
  /// every read path (reader, image loader, history) resolves through [find].
  ComicSource? _adoptCollection(String key) {
    if (!ComicCollectionStore.isCollectionSourceKey(key)) return null;
    final collection = ComicCollectionStore.findBySourceKey(key);
    if (collection == null) return null;
    final source = buildComicCollectionSource(collection);
    _sources.add(source);
    _collectionSourceKeys.add(key);
    _applyOrder();
    SourcePlatformResolver.registerLegacyIntSourceKey(key.hashCode, key);
    return source;
  }

  ComicSource? fromIntKey(int key) =>
      _sources.firstWhereOrNull((element) => element.key.hashCode == key) ??
      switch (SourcePlatformResolver.sourceKeyFromLegacyInt(key)) {
        final sourceKey? => find(sourceKey),
        null => null,
      };

  @override
  @protected
  Future<void> doInit() async {
    await JsEngine().ensureInit();
    ComicSourceLibraryManager.migrateIfNeeded();
    adoptSyncedProvenance();
    WebdavLibraryStore.migrateIfNeeded();
    // WebDAV comic libraries are native (non-script) sources, so they are
    // registered directly rather than parsed from disk. Registered before the
    // script scan (which may early-return when no scripts exist) so they are
    // always present.
    _registerWebdavLibrarySources();
    // Same for user-assembled collections: native sources, registered before
    // the script scan so they exist even when no scripts are installed.
    _registerCollectionSources();
    final path = "${App.dataPath}/comic_source";
    if (!(await Directory(path).exists())) {
      await Directory(path).create(recursive: true);
      _applyOrder();
      return;
    }
    await for (var entity in Directory(path).list()) {
      if (entity is File && entity.path.endsWith(".js")) {
        try {
          var source = await ComicSourceParser().parse(
            await entity.readAsString(),
            entity.absolute.path,
          );
          _addParsedSource(source, entity.name);
        } catch (e, s) {
          if (e is ComicSourceParseException && e.isRecoverable) {
            _logRecoverableParseWarning(entity.name, e);
          } else {
            Log.error("ComicSource", e, s);
          }
        }
      }
    }
    // Directory listing order is filesystem-defined, so the arrangement has to
    // be re-applied after the scan on every startup and reload.
    _applyOrder();
  }

  Future reload() async {
    // Drop native function references before replacing their JS source objects.
    for (final source in _sources) {
      ComicSourceParser.releaseSourceFunctions(source.key);
    }
    _sources.clear();
    _recoverableParseWarnings.clear();
    _webdavLibrarySourceKeys.clear();
    _collectionSourceKeys.clear();
    JsEngine().runCode("ComicSource.sources = {};");
    await doInit();
    notifyListeners();
  }

  /// Registers one native source per configured WebDAV comic library.
  void _registerWebdavLibrarySources() {
    for (final config in WebdavLibraryStore.effective()) {
      if (_addParsedSource(buildWebdavComicSource(config), config.sourceKey)) {
        _webdavLibrarySourceKeys.add(config.sourceKey);
      }
    }
  }

  /// Re-registers the WebDAV library sources after the user added, edited,
  /// removed or reordered libraries.
  ///
  /// Only these sources are rebuilt — a full [reload] would re-parse every
  /// script and reset the JS engine, dropping source login state for an edit
  /// that has nothing to do with scripts. A library that was deleted loses its
  /// source, which is intended: its comics are no longer reachable, and the
  /// detail/reader pages already handle an unknown source key.
  void refreshWebdavLibrarySources() {
    _sources.removeWhere((e) => _webdavLibrarySourceKeys.contains(e.key));
    _webdavLibrarySourceKeys.clear();
    _registerWebdavLibrarySources();
    _applyOrder();
    notifyListeners();
  }

  /// Registers one native source per comic collection.
  void _registerCollectionSources() {
    for (final collection in ComicCollectionStore.all()) {
      if (_addParsedSource(
        buildComicCollectionSource(collection),
        collection.sourceKey,
      )) {
        _collectionSourceKeys.add(collection.sourceKey);
      }
    }
  }

  /// Re-registers the collection sources after the user created, edited or
  /// deleted a collection. Same narrow-rebuild rationale as
  /// [refreshWebdavLibrarySources].
  ///
  /// Must be called after any change to a collection's members or display mode:
  /// the built source captures the configuration, so a stale one would keep
  /// serving the previous chapter layout.
  void refreshCollectionSources() {
    _sources.removeWhere((e) => _collectionSourceKeys.contains(e.key));
    _collectionSourceKeys.clear();
    _registerCollectionSources();
    _applyOrder();
    notifyListeners();
  }

  /// Adds a parsed source. Returns false if a source with the same key is
  /// already installed (the duplicate is rejected), so callers can clean up the
  /// just-downloaded script and surface a message instead of silently
  /// half-installing it.
  bool add(ComicSource source) {
    final added = _addParsedSource(source, source.filePath);
    if (added) {
      _applyOrder();
      notifyListeners();
    }
    return added;
  }

  bool _addParsedSource(ComicSource source, String sourceName) {
    if (_findRegistered(source.key) != null) {
      _logRecoverableParseWarning(
        sourceName,
        ComicSourceParseException(
          "key(${source.key}) already exists",
          isRecoverable: true,
        ),
      );
      return false;
    }
    _sources.add(source);
    SourcePlatformResolver.registerLegacyIntSourceKey(
      source.key.hashCode,
      source.key,
    );
    return true;
  }

  void _logRecoverableParseWarning(
    String sourceName,
    ComicSourceParseException error,
  ) {
    if (error.message == "Invalid Content") {
      return;
    }
    if (error.message.startsWith("key(") &&
        error.message.endsWith("already exists")) {
      return;
    }
    final warningKey = "$sourceName:${error.message}";
    if (!_recoverableParseWarnings.add(warningKey)) {
      return;
    }
    Log.warning("ComicSource", "Skipped $sourceName: $error");
  }

  void remove(String key) {
    ComicSourceParser.releaseSourceFunctions(key);
    _sources.removeWhere((element) => element.key == key);
    _webdavLibrarySourceKeys.remove(key);
    // Drop cached update state so a reinstalled source with the same key does
    // not inherit a stale version badge, download URL, or switch hint.
    _availableUpdates.remove(key);
    _updateUrls.remove(key);
    _newerElsewhere.remove(key);
    notifyListeners();
  }

  bool get isEmpty => _sources.isEmpty;

  /// Key is the source key, value is the version.
  final _availableUpdates = <String, String>{};

  /// Key is the source key, value is the download URL resolved from the source
  /// list during the last update check. Single-source updates prefer this over
  /// the URL baked into the installed script, so a migrated source list points
  /// downloads at the new address instead of the dead old one.
  final _updateUrls = <String, String>{};

  /// Replaces the entire pending-update set. Used by the multi-library check so
  /// that a source whose update is no longer offered (origin library removed or
  /// disabled, or it was just updated) does not linger as a stale badge.
  void replaceAvailableUpdates(Map<String, String> updates) {
    _availableUpdates
      ..clear()
      ..addAll(updates);
    notifyListeners();
  }

  /// Transient (never persisted) record of sources whose update-governing
  /// library version is beaten by a DIFFERENT library offering the same key.
  /// Drives a "newer version exists in another library" hint and the explicit
  /// switch action; it never triggers an automatic update.
  final _newerElsewhere = <String, ({String libraryId, String version})>{};

  ({String libraryId, String version})? newerElsewhereFor(String key) =>
      _newerElsewhere[key];

  void setNewerElsewhere(
    Map<String, ({String libraryId, String version})> data,
  ) {
    _newerElsewhere
      ..clear()
      ..addAll(data);
  }

  Map<String, String> get availableUpdates => Map.from(_availableUpdates);

  /// Records the download URL for [key] resolved from the source list.
  void setUpdateUrl(String key, String url) {
    _updateUrls[key] = url;
  }

  /// Returns the source-list-derived download URL for [key], if known.
  String? updateUrlFor(String key) => _updateUrls[key];

  void clearAvailableUpdate(String key) {
    final hadUpdate = _availableUpdates.remove(key) != null;
    _updateUrls.remove(key);
    if (hadUpdate) {
      notifyListeners();
    }
  }

  /// Origin/offering libraries for an installed source. Backed by the settings
  /// store, so it survives an update-reload (which removes and re-adds the same
  /// key) and only clears on a genuine uninstall. The offering list and the
  /// resolved winner are device-local; the install origin travels with backups
  /// and sync, see [adoptSyncedProvenance].
  SourceProvenance? provenanceFor(String key) =>
      ComicSourceLibraryManager.provenanceFor(key);

  void updateProvenance(String key, SourceProvenance provenance) {
    ComicSourceLibraryManager.setProvenance(key, provenance);
    notifyListeners();
  }

  /// Adopts the install-origin declarations carried by an imported backup or a
  /// sync download, then drops the cached update state of every source whose
  /// governing library changed: a pending badge or a download URL resolved for
  /// the previous library would otherwise install that library's variant before
  /// the next check recomputes the winner.
  void adoptSyncedProvenance() {
    final changed = ComicSourceLibraryManager.adoptSyncedOrigins();
    if (changed.isEmpty) return;
    for (final key in changed) {
      clearAvailableUpdate(key);
    }
    notifyListeners();
  }

  void notifyStateChange() {
    notifyListeners();
  }
}

class ComicSource {
  static List<ComicSource> all() => ComicSourceManager().all();

  static ComicSource? find(String key) => ComicSourceManager().find(key);

  static ComicSource? fromIntKey(int key) =>
      ComicSourceManager().fromIntKey(key);

  static bool get isEmpty => ComicSourceManager().isEmpty;

  /// Name of this source.
  final String name;

  /// Identifier of this source.
  final String key;

  int get intKey {
    return key.hashCode;
  }

  /// Account config.
  final AccountConfig? account;

  /// Category data used to build a static category tags page.
  final CategoryData? categoryData;

  /// Category comics data used to build a comics page with a category tag.
  final CategoryComicsData? categoryComicsData;

  /// Favorite data used to build favorite page.
  final FavoriteData? favoriteData;

  /// Explore pages.
  final List<ExplorePageData> explorePages;

  /// Search page.
  final SearchPageData? searchPageData;

  /// Load comic info.
  final LoadComicFunc? loadComicInfo;

  /// Optional independent chapter enrichment; never blocks details or reading.
  final Future<Res<Map<String, ChapterMetadata>>> Function(String id, List<String> chapterIds)? loadChapterMetadata;

  final ComicThumbnailLoader? loadComicThumbnail;

  /// Load comic pages.
  final LoadComicPagesFunc? loadComicPages;

  final GetImageLoadingConfigFunc? getImageLoadingConfig;

  final GetThumbnailLoadingConfigFunc? getThumbnailLoadingConfig;

  var data = <String, dynamic>{};

  bool get isLogged => data["account"] != null;

  final String filePath;

  final String url;

  final String version;

  /// Optional source-owned API transport used by the Lizi/Qingman bridges.
  Future<Res<String>> Function(String path, [dynamic body])? apiFetch;

  final ({CommentCapabilities? work, CommentCapabilities? chapter}) _initialCommentCapabilities;
  final CommentCapabilities? Function(bool chapter)? resolveCommentCapabilities;
  CommentCapabilities? get commentCapabilities => resolveCommentCapabilities?.call(false) ?? _initialCommentCapabilities.work;
  CommentCapabilities? get chapterCommentCapabilities => resolveCommentCapabilities?.call(true) ?? _initialCommentCapabilities.chapter;
  /// Resolve actual response capabilities without mutating source settings.
  /// Null/unknown providers preserve source-declared and legacy behavior.
  CommentCapabilities? commentCapabilitiesFor({bool chapter = false, String? provider, String? comicId}) {
    if (commentProviderSetting == 'unifiedComments' && comicId != null) {
      try {
        return CommentCapabilities.fromJson(JsEngine().runCode(
          'UnifiedSourceFacts.capabilitiesFor(${jsonEncode(key)},${jsonEncode(comicId)},$chapter)'));
      } catch (_) { /* Native-only fixtures use their declared capability. */ }
    }
    if (provider == 'qingman') {
      return const CommentCapabilities(sorts: ['new', 'hot'],
        defaultSort: 'new', canLoadReplies: false);
    }
    return chapter ? chapterCommentCapabilities : commentCapabilities;
  }

  bool canInteractWithComments({bool chapter = false, String? provider, String? comicId}) {
    if (provider == 'qingman') return false;
    return commentProviderSetting == null ||
        commentCapabilitiesFor(chapter: chapter, provider: provider, comicId: comicId)?.canLoadReplies != false;
  }

  /// Read-only resolution: never writes defaults during construction/build.
  List<String> availableCommentSorts({bool chapter = false, String? provider, String? comicId}) {
    final capability = commentCapabilitiesFor(chapter: chapter, provider: provider, comicId: comicId);
    final loader = chapter ? chapterCommentsOptionsLoader : commentsOptionsLoader;
    if (loader == null || capability?.enabled == false) return const [];
    return capability?.sorts ?? const [];
  }

  String get _commentSortProvider => commentProviderValue ?? key;

  String? preferredCommentSort({bool chapter = false, String? comicId}) {
    final sorts = availableCommentSorts(chapter: chapter, comicId: comicId);
    if (sorts.isEmpty) return null;
    final preferences = data['commentSortPreferences'];
    final provider = preferences is Map ? preferences[comicId == null ? _commentSortProvider : commentProviderFor(comicId)] : null;
    final value = provider is Map ? provider[chapter ? 'chapter' : 'work'] : null;
    if (value is String && sorts.contains(value)) return value;
    final capability = chapter ? chapterCommentCapabilities : commentCapabilities;
    return sorts.contains(capability?.defaultSort) ? capability!.defaultSort : sorts.first;
  }

  /// Explicit user selection only. saveData emits the existing scope event;
  /// callers must not also refresh the old controller (one network generation).
  Future<void> setPreferredCommentSort(String value, {bool chapter = false, String? comicId}) async {
    if (!availableCommentSorts(chapter: chapter, comicId: comicId).contains(value)) return;
    final providerKey = comicId == null ? _commentSortProvider : commentProviderFor(comicId) ?? key;
    final scope = chapter ? 'chapter' : 'work';
    final raw = data['commentSortPreferences'];
    final preferences = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final previous = preferences[providerKey];
    final provider = previous is Map ? Map<String, dynamic>.from(previous) : <String, dynamic>{};
    final hadValue = provider.containsKey(scope);
    final oldValue = provider[scope];
    if (oldValue == value) return;
    provider[scope] = value;
    preferences[providerKey] = provider;
    data['commentSortPreferences'] = preferences;
    try {
      await saveData();
    } catch (_) {
      if (identical(data['commentSortPreferences'], preferences) && provider[scope] == value) {
        if (hadValue) { provider[scope] = oldValue; }
        else { provider.remove(scope); }
        _lastSavedCommentRevision = commentScopeRevision;
        settingsChanges.changed();
      }
      rethrow;
    }
  }

  /// Source settings and sort preferences, never account/JWT, scope comments.
  int _commentConnectionRevision = 0;
  String get commentScopeRevision {
    final base = '$version:${_commentConnectionRevision == 0 ? '' : '$_commentConnectionRevision:'}${jsonEncode(data['settings'] ?? const {})}';
    final preferences = data['commentSortPreferences'];
    return preferences is Map && preferences.isNotEmpty ? '$base:${jsonEncode(preferences)}' : base;
  }
  /// Profile import can change transport without changing the selected provider.
  void refreshCommentProvider() {
    ++_commentConnectionRevision;
    settingsChanges.changed();
  }
  /// Source-declared select setting; absent means legacy UI is unchanged.
  final String? commentProviderSetting;
  static final settingsChanges = CommentSettingsNotifier();
  String? _lastSavedCommentRevision;
  Map<String, String> get commentProviderOptions {
    final key = commentProviderSetting;
    if (key == null) return const {};
    final definition = _commentProviderDefinition(key);
    if (definition == null || (definition['type'] != 'select' && key != 'unifiedComments') || definition['options'] is! List) return const {};
    return {for (final option in definition['options'] as List)
      if (option is Map && option['value'] is String)
        option['value'] as String: (option['text'] ?? option['value']).toString()};
  }
  /// A book's choice never inherits another book's or the old global default.
  /// The source data file supplies the outer source-key namespace.
  Map<String, dynamic> _bookProviders(String comicId) {
    final all = data['bookProviderPreferences'];
    final row = all is Map ? all[comicId] : null;
    return row is Map ? Map<String, dynamic>.from(row) : const {};
  }

  String? commentProviderFor(String comicId) {
    if (commentProviderSetting != 'unifiedComments') return commentProviderValue;
    final value = _bookProviders(comicId)['comments'];
    return value is String && commentProviderOptions.containsKey(value) ? value : 'tencent';
  }

  String chapterDateSourceFor(String comicId) {
    final value = _bookProviders(comicId)['date'];
    return const ['tencent', 'manjiemao', 'lizi'].contains(value) ? value as String : 'tencent';
  }

  String commentScopeRevisionFor(String comicId) =>
      '$commentScopeRevision:book:${jsonEncode([comicId, commentProviderFor(comicId)])}';

  Future<void> _setBookProvider(String comicId, String field, String value) async {
    if (comicId.isEmpty) throw ArgumentError.value(comicId, 'comicId');
    final raw = data['bookProviderPreferences'];
    final all = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final old = all[comicId];
    final row = old is Map ? Map<String, dynamic>.from(old) : <String, dynamic>{};
    if (row[field] == value) return;
    row[field] = value;
    all[comicId] = row;
    data['bookProviderPreferences'] = all;
    // Emit immediately to retire in-flight old-provider requests, and again on
    // a failed save so the UI can render the rolled-back state.
    settingsChanges.changed();
    try {
      await saveData();
    } catch (_) {
      if (identical(data['bookProviderPreferences'], all) && identical(all[comicId], row)) {
        if (old == null) { all.remove(comicId); } else { all[comicId] = old; }
        settingsChanges.changed();
      }
      rethrow;
    }
  }

  Future<void> setBookDateSource(String comicId, String value) async {
    if (!const ['tencent', 'manjiemao', 'lizi'].contains(value)) return;
    await _setBookProvider(comicId, 'date', value);
  }

  String? get commentProviderValue {
    final key = commentProviderSetting;
    if (key == null) return null;
    return (data['settings']?[key] ?? _commentProviderDefinition(key)?['default'])?.toString();
  }

  /// Reader availability is queried while scrolling. Export only the select
  /// setting's scalar metadata, never the whole settings graph: that graph
  /// contains unrelated callbacks whose native handles live until source removal.
  /// Evaluate each time so source-defined dynamic defaults/options remain live.
  Map<String, dynamic>? _commentProviderDefinition(String settingKey) {
    try {
      final value = JsEngine().runCode('''
(() => {
  const source = ComicSource.sources[${jsonEncode(key)}];
  const settings = source && source.settings;
  if (!settings) return false;
  const definition = settings[${jsonEncode(settingKey)}];
  if (!definition) return null;
  const scalar = value => value === null ||
      ['string', 'number', 'boolean'].includes(typeof value);
  return {
    type: typeof definition.type === 'string' ? definition.type : null,
    default: scalar(definition.default) ? definition.default : null,
    options: Array.isArray(definition.options) ? definition.options
      .filter(option => option && typeof option.value === 'string')
      .map(option => ({value: option.value,
        text: scalar(option.text) ? option.text : option.value})) : null
  };
})()
''');
      if (value is Map) {
        return Map<String, dynamic>.from(value);
      }
      if (value == false) {
        return settings?[settingKey];
      }
      return null;
    } catch (error) {
      Log.error('ComicSource', 'Failed to read comment provider metadata: $error');
    }
    return settings?[settingKey];
  }

  Future<void> setCommentProvider(String value, {String? comicId}) async {
    if (comicId != null && commentProviderSetting == 'unifiedComments') {
      if (commentProviderOptions.containsKey(value)) await _setBookProvider(comicId, 'comments', value);
      return;
    }
    final key = commentProviderSetting;
    if (key == null || !commentProviderOptions.containsKey(value) || commentProviderValue == value) return;
    data.putIfAbsent('settings', () => <String, dynamic>{});
    final hadValue = (data['settings'] as Map).containsKey(key);
    final oldValue = data['settings'][key];
    data['settings'][key] = value;
    try {
      await saveData();
    } catch (_) {
      // Do not undo a newer selection while an earlier save is finishing.
      if (data['settings'][key] == value) {
        if (hadValue) { data['settings'][key] = oldValue; }
        else { (data['settings'] as Map).remove(key); }
        _lastSavedCommentRevision = commentScopeRevision;
        settingsChanges.changed();
      }
      rethrow;
    }
  }
  final CommentsOptionsLoader? commentsOptionsLoader;
  final CommentsOptionsLoader? chapterCommentsOptionsLoader;
  bool get hasComments => commentCapabilities?.enabled != false &&
      (commentsLoader != null || (commentCapabilities != null && commentsOptionsLoader != null));
  bool get hasChapterComments => (commentProviderSetting != null || chapterCommentCapabilities?.enabled != false) &&
      (chapterCommentsLoader != null || (chapterCommentCapabilities != null && chapterCommentsOptionsLoader != null));
  Future<Res<List<Comment>>> loadCommentPage(String id, String? subId, int page,
      String? replyTo, {bool chapter = false, String? sort}) {
    final capability = commentCapabilitiesFor(chapter: chapter, comicId: id);
    final options = chapter ? chapterCommentsOptionsLoader : commentsOptionsLoader;
    if (chapter && (subId == null || subId.trim().isEmpty || subId.trim() == 'null')) {
      return Future.value(const Res.error('Chapter comments require a valid episode id'));
    }
    if (capability?.enabled == false) {
      final label = commentProviderOptions[commentProviderValue] ?? '当前来源';
      return Future.value(Res.error('$label评论已停用，请在源设置中开启评论后重试（comments-disabled）'));
    }
    if (replyTo != null && capability?.canLoadReplies == false) {
      return Future.value(const Res.error('当前评论接口不支持读取回复；请返回章节评论列表（replies-unsupported）'));
    }
    if (capability != null && options != null) {
      return options(id, subId, page, replyTo, {
        if (sort != null && capability.sorts.contains(sort)) 'sort': sort,
      });
    }
    if (chapter) {
      final loader = chapterCommentsLoader;
      if (loader == null) return Future.value(const Res.error('Comments loader unavailable'));
      // The chapter guard above rejects invalid ids before either hook is called.
      return loader(id, subId!, page, replyTo);
    }
    final loader = commentsLoader;
    if (loader == null) return Future.value(const Res.error('Comments loader unavailable'));
    return loader(id, subId, page, replyTo);
  }
  bool canReadReplies(Comment comment, {bool chapter = false, String? provider, String? comicId}) {
    if (comment.id == null || !(chapter ? hasChapterComments : hasComments)) {
      return false;
    }
    final capability = commentCapabilitiesFor(chapter: chapter, provider: provider, comicId: comicId);
    if (provider == 'qingman' || capability?.canLoadReplies == false) return false;
    if (capability?.canLoadReplies == true) return true;
    // Unknown is not disabled: preserve the pre-capability replyCount + id
    // entry only for a legacy loader. Preview alone cannot prove that path.
    final legacy = chapter ? chapterCommentsLoader : commentsLoader;
    return legacy != null && comment.replyCount != null;
  }

  final CommentsLoader? commentsLoader;

  final SendCommentFunc? sendCommentFunc;

  final ChapterCommentsLoader? chapterCommentsLoader;

  final SendChapterCommentFunc? sendChapterCommentFunc;

  final RegExp? idMatcher;

  final LikeOrUnlikeComicFunc? likeOrUnlikeComic;

  final VoteCommentFunc? voteCommentFunc;

  final LikeCommentFunc? likeCommentFunc;

  final Map<String, Map<String, dynamic>>? settings;

  final Map<String, Map<String, String>>? translations;

  final HandleClickTagEvent? handleClickTagEvent;

  /// Optional source-native author works navigation.
  final HandleClickAuthorEvent? handleClickAuthorEvent;

  /// Callback when a tag suggestion is selected in search.
  final TagSuggestionSelectFunc? onTagSuggestionSelected;

  final LinkHandler? linkHandler;

  final bool enableTagsSuggestions;

  final bool enableTagsTranslate;

  final StarRatingFunc? starRatingFunc;

  final ArchiveDownloader? archiveDownloader;

  Future<void> loadData() async {
    var file = File("${App.dataPath}/comic_source/$key.data");
    if (await file.exists()) {
      try {
        data = Map.from(jsonDecode(await file.readAsString()));
      } catch (e) {
        // A corrupt data file must not abort parsing: losing the stored
        // account/settings is recoverable (re-login), losing the whole
        // source at startup is not.
        Log.error("ComicSource", "Failed to load data for $key: $e");
      }
    }
  }

  bool _isSaving = false;
  bool _haveWaitingTask = false;

  Future<void> saveData() async {
    // Shared by the original source settings page and the inline selector.
    // Emit before IO so pending results cannot paint a stale provider.
    final revision = commentScopeRevision;
    if (_lastSavedCommentRevision != revision) {
      _lastSavedCommentRevision = revision;
      settingsChanges.changed();
    }
    if (App.isBackgroundTask) {
      final file = File("${App.dataPath}/comic_source/$key.data");
      file.parent.createSync(recursive: true);
      writeStringAtomicSync(file.path, jsonEncode(data));
      DataSync().requestAutoUpload();
      return;
    }
    if (_haveWaitingTask) return;
    while (_isSaving) {
      _haveWaitingTask = true;
      await Future.delayed(const Duration(milliseconds: 20));
      _haveWaitingTask = false;
    }
    _isSaving = true;
    try {
      var file = File("${App.dataPath}/comic_source/$key.data");
      await file.parent.create(recursive: true);
      // Atomic replace: this file holds the account/login state; a kill
      // mid-write would truncate it and log the user out (or worse, before
      // loadData tolerated corrupt json, break source loading entirely).
      await writeStringAtomic(file.path, jsonEncode(data));
    } finally {
      // Without try/finally a single IO error left _isSaving stuck true and
      // every later saveData (and its sync trigger) spun forever.
      _isSaving = false;
    }
    DataSync().requestAutoUpload();
  }

  Future<bool> reLogin() async {
    if (data["account"] == null) {
      return false;
    }
    final List accountData = data["account"];
    var res = await account!.login!(accountData[0], accountData[1]);
    if (res.error) {
      Log.error("Failed to re-login", res.errorMessage ?? "Error");
    }
    return !res.error;
  }

  /// Get settings dynamically from JavaScript source.
  /// This allows sources to use getters for dynamic settings that can change at runtime.
  Map<String, Map<String, dynamic>>? getSettingsDynamic() {
    try {
      final value = ComicSourceParser.ownSourceValue(
        key, JsEngine().runCode("ComicSource.sources.$key.settings"),
      );
      if (value is Map) {
        var newMap = <String, Map<String, dynamic>>{};
        for (var e in value.entries) {
          if (e.key is! String) {
            continue;
          }
          var v = <String, dynamic>{};
          for (var e2 in e.value.entries) {
            if (e2.key is! String) {
              continue;
            }
            v[e2.key] = e2.value;
          }
          newMap[e.key] = v;
        }
        return newMap;
      }
      return null;
    } catch (e) {
      Log.error("ComicSource", "Failed to get dynamic settings: $e");
      return settings;
    }
  }

  ComicSource(
    this.name,
    this.key,
    this.account,
    this.categoryData,
    this.categoryComicsData,
    this.favoriteData,
    this.explorePages,
    this.searchPageData,
    this.settings,
    this.loadComicInfo,
    this.loadComicThumbnail,
    this.loadComicPages,
    this.getImageLoadingConfig,
    this.getThumbnailLoadingConfig,
    this.filePath,
    this.url,
    this.version,
    this.commentsLoader,
    this.sendCommentFunc,
    this.chapterCommentsLoader,
    this.sendChapterCommentFunc,
    this.likeOrUnlikeComic,
    this.voteCommentFunc,
    this.likeCommentFunc,
    this.idMatcher,
    this.translations,
    this.handleClickTagEvent,
    this.onTagSuggestionSelected,
    this.linkHandler,
    this.enableTagsSuggestions,
    this.enableTagsTranslate,
    this.starRatingFunc,
    this.archiveDownloader, {
    this.handleClickAuthorEvent,
    this.loadChapterMetadata,
    this.commentProviderSetting,
    CommentCapabilities? commentCapabilities,
    CommentCapabilities? chapterCommentCapabilities,
    this.resolveCommentCapabilities,
    this.commentsOptionsLoader,
    this.chapterCommentsOptionsLoader,
  }) : _initialCommentCapabilities = (work: commentCapabilities, chapter: chapterCommentCapabilities);
}

class AccountConfig {
  final LoginFunction? login;

  final String? loginWebsite;

  final String? registerWebsite;

  final void Function() logout;

  final List<AccountInfoItem> infoItems;

  final bool Function(String url, String title)? checkLoginStatus;

  final void Function()? onLoginWithWebviewSuccess;

  final List<String>? cookieFields;

  final Future<bool> Function(List<String>)? validateCookies;

  const AccountConfig(
    this.login,
    this.loginWebsite,
    this.registerWebsite,
    this.logout,
    this.checkLoginStatus,
    this.onLoginWithWebviewSuccess,
    this.cookieFields,
    this.validateCookies,
  ) : infoItems = const [];
}

class AccountInfoItem {
  final String title;
  final String Function()? data;
  final void Function()? onTap;
  final WidgetBuilder? builder;

  AccountInfoItem({required this.title, this.data, this.onTap, this.builder});
}

class LoadImageRequest {
  String url;

  Map<String, String> headers;

  LoadImageRequest(this.url, this.headers);
}

class ExplorePageData {
  final String title;

  final ExplorePageType type;

  final ComicListBuilder? loadPage;

  final ComicListBuilderWithNext? loadNext;

  final Future<Res<List<ExplorePagePart>>> Function()? loadMultiPart;

  /// return a `List` contains `List<Comic>` or `ExplorePagePart`
  final Future<Res<List<Object>>> Function(int index)? loadMixed;

  ExplorePageData(
    this.title,
    this.type,
    this.loadPage,
    this.loadNext,
    this.loadMultiPart,
    this.loadMixed,
  );
}

class ExplorePagePart {
  final String title;

  final List<Comic> comics;

  /// If this is not null, the [ExplorePagePart] will show a button to jump to new page.
  ///
  /// Value of this field should match the following format:
  ///   - search:keyword
  ///   - category:categoryName
  ///
  /// End with `@`+`param` if the category has a parameter.
  final PageJumpTarget? viewMore;

  const ExplorePagePart(this.title, this.comics, this.viewMore);
}

enum ExplorePageType {
  multiPageComicList,
  singlePageWithMultiPart,
  mixed,
  override,
}

typedef SearchFunction =
    Future<Res<List<Comic>>> Function(
      String keyword,
      int page,
      List<String> searchOption,
    );

typedef SearchNextFunction =
    Future<Res<List<Comic>>> Function(
      String keyword,
      String? next,
      List<String> searchOption,
    );

typedef SearchFilterLoader =
    Future<Res<List<Comic>>> Function(SearchFilterRequest request);

typedef SearchAuthorFunction =
    Future<Res<List<Comic>>> Function(
      String author,
      int page,
      List<String> searchOption,
    );

typedef SearchAuthorNextFunction =
    Future<Res<List<Comic>>> Function(
      String author,
      String? next,
      List<String> searchOption,
    );

class SearchPageData {
  /// If this is not null, the default value of search options will be first element.
  final List<SearchOptions>? searchOptions;

  final SearchFunction? loadPage;

  final SearchNextFunction? loadNext;

  /// Optional source-native search + tag filter request.
  final SearchFilterLoader? loadWithFilters;

  /// Optional source-native author works query. This must be a true author
  /// query, not a keyword search over titles/descriptions.
  final SearchAuthorFunction? loadAuthor;
  final SearchAuthorNextFunction? loadAuthorNext;

  const SearchPageData(
    this.searchOptions,
    this.loadPage,
    this.loadNext, {
    this.loadWithFilters,
    this.loadAuthor,
    this.loadAuthorNext,
  });
}

class SearchOptions {
  final LinkedHashMap<String, String> options;

  final String label;

  final String type;

  final String? defaultVal;

  const SearchOptions(this.options, this.label, this.type, this.defaultVal);

  String get defaultValue => defaultVal ?? options.keys.firstOrNull ?? "";
}

typedef CategoryComicsLoader =
    Future<Res<List<Comic>>> Function(
      String category,
      String? param,
      List<String> options,
      int page,
    );

typedef CategoryOptionsLoader =
    Future<Res<List<CategoryComicsOptions>>> Function(
      String category,
      String? param,
    );

typedef CategoryFilterLoader =
    Future<Res<List<Comic>>> Function(CategoryFilterRequest request);

class CategoryComicsData {
  /// options
  final List<CategoryComicsOptions>? options;

  final CategoryOptionsLoader? optionsLoader;

  /// Optional source-native multi-condition category loader.
  final CategoryFilterLoader? loadWithFilters;

  /// [category] is the one clicked by the user on the category page.
  ///
  /// if [BaseCategoryPart.categoryParams] is not null, [param] will be not null.
  ///
  /// [Res.subData] should be maxPage or null if there is no limit.
  final CategoryComicsLoader load;

  final RankingData? rankingData;

  /// Source-declared groups that can be selected together in category filters.
  final Set<String>? multiSelectGroups;

  const CategoryComicsData({
    this.options,
    this.optionsLoader,
    this.loadWithFilters,
    required this.load,
    this.rankingData,
    this.multiSelectGroups,
  });
}

class RankingData {
  final Map<String, String> options;

  final Future<Res<List<Comic>>> Function(String option, int page)? load;

  final Future<Res<List<Comic>>> Function(String option, String? next)?
  loadWithNext;

  const RankingData(this.options, this.load, this.loadWithNext);
}

class CategoryComicsOptions {
  // The label will not be displayed if it is empty.
  final String label;

  /// Use a [LinkedHashMap] to describe an option list.
  /// key is for loading comics, value is the name displayed on screen.
  /// Default value will be the first of the Map.
  final LinkedHashMap<String, String> options;

  /// If [notShowWhen] contains category's name, the option will not be shown.
  final List<String> notShowWhen;

  final List<String>? showWhen;

  const CategoryComicsOptions(
    this.label,
    this.options,
    this.notShowWhen,
    this.showWhen,
  );
}

class LinkHandler {
  final List<String> domains;

  final String? Function(String url) linkToId;

  const LinkHandler(this.domains, this.linkToId);
}

class ArchiveDownloader {
  final Future<Res<List<ArchiveInfo>>> Function(String cid) getArchives;

  final Future<Res<String>> Function(String cid, String aid) getDownloadUrl;

  const ArchiveDownloader(this.getArchives, this.getDownloadUrl);
}
