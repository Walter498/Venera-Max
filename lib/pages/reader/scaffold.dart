part of 'reader.dart';

const _readerChromeAnimationDuration = VeneraDesignTokens.motionBase;

// Native sliders can return values just below an integer page.
@visibleForTesting
int readerPageFromSliderValue(double value) => value.round();

class _ReaderScaffold extends StatefulWidget {
  const _ReaderScaffold({required this.child});

  final Widget child;

  @override
  State<_ReaderScaffold> createState() => _ReaderScaffoldState();
}

class _ReaderScaffoldState extends State<_ReaderScaffold> {
  bool _isOpen = false;

  static const kTopBarHeight = 56.0;

  static const kBottomBarHeight = 105.0;

  bool get isOpen => _isOpen;

  bool get isReversed =>
      context.reader.mode == ReaderMode.galleryRightToLeft ||
      context.reader.mode == ReaderMode.continuousRightToLeft;

  int showFloatingButtonValue = 0;

  var lastValue = 0;

  _ReaderGestureDetectorState? _gestureDetectorState;

  void setFloatingButton(int value) {
    lastValue = showFloatingButtonValue;
    if (value == 0) {
      if (showFloatingButtonValue != 0) {
        showFloatingButtonValue = 0;
        update();
      }
    }
    if (value == 1 && showFloatingButtonValue == 0) {
      showFloatingButtonValue = 1;
      update();
    } else if (value == -1 && showFloatingButtonValue == 0) {
      showFloatingButtonValue = -1;
      update();
    }
  }

  _DragListener? _imageFavoriteDragListener;

  void addDragListener() async {
    if (!mounted) return;

    // 横向阅读的时候, 如果纵向滑就触发收藏, 纵向阅读的时候, 如果横向滑动就触发收藏
    if (context.reader.effectiveSetting('quickCollectImage') == 'Swipe') {
      if (_imageFavoriteDragListener == null) {
        double crossAxisDistance = 0;
        double mainAxisDistance = 0;
        bool startedAtEdge = false;
        bool startedZoomed = false;
        // 系统返回手势（iOS 滑动返回、安卓手势导航）从屏幕左右边缘起始；
        // 该区域起始的拖动不参与滑动收藏判定，否则返回手势会被误认成收藏。
        const edgeExclusion = 44.0;
        _imageFavoriteDragListener = _DragListener(
          onStart: (point) {
            crossAxisDistance = 0;
            mainAxisDistance = 0;
            var width = context.reader.size.width;
            startedAtEdge =
                point.dx < edgeExclusion || point.dx > width - edgeExclusion;
            // 图片放大后单指拖动是平移图片，不应被判成滑动收藏（#143）。
            startedZoomed =
                context.reader._imageViewController?.isImageZoomed ?? false;
          },
          onMove: (offset) {
            // 每次读取当前阅读模式：监听器只注册一次，若捕获创建时的模式，
            // 阅读中途切换方向后收藏手势的轴向判断会一直沿用旧模式。
            switch (context.reader.mode) {
              case ReaderMode.continuousTopToBottom:
              case ReaderMode.galleryTopToBottom:
                crossAxisDistance += offset.dx;
                mainAxisDistance += offset.dy;
              case ReaderMode.continuousLeftToRight:
              case ReaderMode.galleryLeftToRight:
              case ReaderMode.galleryRightToLeft:
              case ReaderMode.continuousRightToLeft:
                crossAxisDistance += offset.dy;
                mainAxisDistance += offset.dx;
            }
          },
          onEnd: () {
            // 除跨轴位移达标外，还要求整段手势明显以跨轴为主：长距离翻页/滚动
            // 里的斜向漂移（主轴位移远大于跨轴）不应触发收藏。放大状态下（拖动=
            // 平移图片）整段手势不参与收藏判定。
            final zoomedNow =
                context.reader._imageViewController?.isImageZoomed ?? false;
            if (!startedAtEdge &&
                !startedZoomed &&
                !zoomedNow &&
                crossAxisDistance.abs() > 150 &&
                crossAxisDistance.abs() > mainAxisDistance.abs() * 2) {
              addImageFavorite();
            }
            crossAxisDistance = 0;
            mainAxisDistance = 0;
          },
        );
      }
      _gestureDetectorState!.addDragListener(_imageFavoriteDragListener!);
    } else if (_imageFavoriteDragListener != null) {
      _gestureDetectorState!.removeDragListener(_imageFavoriteDragListener!);
    }
  }

  @override
  void initState() {
    sliderFocus.canRequestFocus = false;
    sliderFocus.addListener(() {
      if (sliderFocus.hasFocus) {
        sliderFocus.nextFocus();
      }
    });
    super.initState();
    // Refresh the translation status badge as pages start/finish/fail; the
    // top bar lives in an OverlayEntry that a parent setState won't rebuild.
    ImageTranslationService.instance.addListener(_onTranslationStatusChanged);
    PreTranslationTaskManager.instance.addListener(_onPreTranslationChanged);
    Future.delayed(const Duration(milliseconds: 200), addDragListener);
    context.reader._scaffoldState = this;
  }

  void _onTranslationStatusChanged() {
    if (mounted) setState(() {});
  }

  void _onPreTranslationChanged() {
    if (mounted) setState(() {});
  }

  PreTranslationTask? get _chapterTranslationTask =>
      PreTranslationTaskManager.instance.runningTaskFor(
        context.reader.cid,
        context.reader.type.sourceKey,
      );

  Widget _buildChapterTranslationChip() {
    final task = _chapterTranslationTask;
    if (task == null) return const SizedBox.shrink();
    final activity = PreTranslationTaskManager.instance.activityOf(task.id);
    final progress = activity?.liveProgress(task) ?? task.progress;
    final processed = activity?.liveProcessed(task) ?? task.done + task.failed;
    final total = task.total;
    final label = total > 0 ? '$processed/$total' : '…';
    final elapsed = DateTime.now().difference(task.createdAt).inSeconds;
    final remaining = processed > 0 && total > processed
        ? (elapsed * (total - processed) / processed).round()
        : null;
    final eta = remaining == null ? '估算中' : '约 ${remaining}s';
    final tokens = VeneraDesignTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.glassStrongSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.separator, width: VeneraDesignTokens.hairline),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                value: progress <= 0 ? null : progress,
                strokeWidth: 2.4,
              ),
            ),
            const SizedBox(width: 7),
            Text('翻译本章 $label · $eta', style: ts.s12),
            if (task.failed > 0) ...[
              const SizedBox(width: 5),
              Text(
                '失败 ${task.failed}',
                style: TextStyle(color: tokens.destructive, fontSize: 11),
              ),
            ],
          ],
        ),
      ),
    );
  }

  final _repairListeners = Map<ImagesDownloadTask, VoidCallback>.identity();

  @override
  void dispose() {
    for (final entry in _repairListeners.entries) {
      entry.key.removeListener(entry.value);
    }
    ImageTranslationService.instance.removeListener(
      _onTranslationStatusChanged,
    );
    PreTranslationTaskManager.instance.removeListener(_onPreTranslationChanged);
    // The orientation lock belongs to the reader only: hand the device back to
    // the platform default so other pages stay unaffected.
    if (rotation != null) {
      SystemChrome.setPreferredOrientations(resolveReadingOrientations(null));
    }
    sliderFocus.dispose();
    super.dispose();
  }

  void openOrClose() {
    // Toggling the reader chrome is independent from the auto-turn state. The
    // reader keeps scrolling when the bars are hidden; only the reader's
    // explicit stop action or a double tap stops auto turning.
    // Keep the platform chrome stable for the whole reading session. Changing
    // it here changes Android's viewport while an image stream may still be
    // resolving, which can strand the rebuilt page in its loading state (#210).
    setState(() {
      _isOpen = !_isOpen;
    });
    context.reader._onMenuToggled(_isOpen);
  }

  /// Reader-only orientation lock: null follows the device, false locks
  /// portrait, true locks landscape. Reverted in [dispose].
  bool? rotation;

  void update() {
    setState(() {});
  }

  /// Phones in landscape have little height to spare, so the bars collapse to a
  /// single compact row there.
  bool get compactBars =>
      App.isMobile && MediaQuery.orientationOf(context) == Orientation.landscape;

  /// Compact top bar height. The title area stacks a 16sp and a 12sp line
  /// when a chapter name is present, so a fixed 48 overflows once the system
  /// font is enlarged.
  double get topBarHeight => math.max(
        compactBars ? 48.0 : kTopBarHeight,
        MediaQuery.textScalerOf(context).scale(44) + 12,
      );

  double get bottomBarHeight => compactBars ? 56.0 : kBottomBarHeight;

  void toggleReadingOrientation() {
    setState(() {
      rotation = nextReadingOrientation(rotation);
    });
    SystemChrome.setPreferredOrientations(
      resolveReadingOrientations(rotation),
    );
  }

  /// Night mode overlay tint, selected by `readerNightModeColor` setting.
  Color _nightModeColor() {
    switch (context.reader.effectiveSetting('readerNightModeColor')) {
      case 'black':
        return const Color(0xFF000000);
      case 'red':
        return const Color(0xFF3A0000);
      case 'warm':
      default:
        return const Color(0xFF2A1800);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOnChapterCommentsPage = context.reader.isOnChapterCommentsPage;
    return Stack(
      children: [
        Positioned.fill(
          // Keep horizontal turns and zoomed pans protected during animations,
          // when the content below may be absent from pointer hit tests.
          child: SwipeRegionMarker(
            active: () {
              final reader = context.reader;
              return (reader.mode != ReaderMode.galleryTopToBottom &&
                      reader.mode != ReaderMode.continuousTopToBottom) ||
                  (reader._imageViewController?.isImageZoomed ?? false);
            },
            child: AbsorbPointer(
              absorbing: context.reader.isPageAnimating,
              child: widget.child,
            ),
          ),
        ),
        if (context.reader.effectiveSetting('readerNightMode') == true)
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(
                color: _nightModeColor().toOpacity(
                  ((context.reader.effectiveSetting('readerNightModeIntensity')
                              as num?)
                          ?.toDouble() ??
                      0.45)
                      .clamp(0.1, 0.85),
                ),
              ),
            ),
          ),
        // One resting HUD row retains the 2.x bottom/side insets. The left
        // label receives the remaining width, so enlarged text cannot overlap
        // the clock and battery. It never consumes reader gestures.
        if (!isOnChapterCommentsPage)
          Positioned(
            key: const ValueKey('reader-info-bar'),
            bottom: 13,
            left: 25,
            right: 25,
            child: IgnorePointer(
              child: Row(
                children: [
                  Expanded(
                    child: context.reader.effectiveSetting('showPageNumberInReader') == true
                        ? buildPageInfoText()
                        : const SizedBox.shrink(),
                  ),
                  const SizedBox(width: 10),
                  buildStatusInfo(),
                ],
              ),
            ),
          ),
        if (context.reader.autoScrollIgnoresGestures &&
            !isOnChapterCommentsPage &&
            !_isOpen)
          buildAutoScrollHint(),
        if (_chapterTranslationTask != null)
          Positioned(
            right: VeneraDesignTokens.space16,
            bottom:
                context.padding.bottom + bottomBarHeight + VeneraDesignTokens.space24,
            child: IgnorePointer(child: _buildChapterTranslationChip()),
          ),
        Positioned(
          right: VeneraDesignTokens.space16,
          bottom: context.padding.bottom + bottomBarHeight + VeneraDesignTokens.space12,
          child: ReaderChromeVisibility(
            key: const ValueKey('reader-chapter-change-chrome'),
            visible: _isOpen && showFloatingButtonValue != 0,
            fromTop: false,
            duration: _readerChromeAnimationDuration,
            child: IgnorePointer(
              ignoring: showFloatingButtonValue == 0,
              child: buildEpChangeButton(),
            ),
          ),
        ),
        Positioned(
          top: context.padding.top + VeneraDesignTokens.space12,
          left: context.padding.left + VeneraDesignTokens.space12,
          right: context.padding.right + VeneraDesignTokens.space12,
          // The chrome is a card inside the safe area, not an edge-to-edge
          // scrim. Keeping the inset outside the card also prevents the
          // backdrop blur from turning into a solid black block at the notch.
          height: topBarHeight,
          child: ReaderChromeVisibility(
            key: const ValueKey('reader-top-chrome'),
            visible: _isOpen,
            fromTop: true,
            duration: _readerChromeAnimationDuration,
            child: RepaintBoundary(child: buildTop()),
          ),
        ),
        Positioned(
          bottom: context.padding.bottom + VeneraDesignTokens.space12,
          left: context.padding.left + VeneraDesignTokens.space12,
          right: context.padding.right + VeneraDesignTokens.space12,
          child: ReaderChromeVisibility(
            key: const ValueKey('reader-bottom-chrome'),
            visible: _isOpen,
            fromTop: false,
            duration: _readerChromeAnimationDuration,
            child: RepaintBoundary(child: buildBottom()),
          ),
        ),
        // Topmost: an e-ink refresh must cover the bars and page info as well.
        Positioned.fill(
          child: IgnorePointer(
            child: ValueListenableBuilder<Color?>(
              valueListenable: context.reader._einkRefresher.overlay,
              builder: (context, color, _) => color == null
                  ? const SizedBox.shrink()
                  : ColoredBox(color: color),
            ),
          ),
        ),
      ],
    );
  }

  Widget buildTop() {
    final epName = context.reader.widget.chapters?.titles.elementAtOrNull(
      context.reader.chapter - 1,
    );
    final tokens = VeneraDesignTokens.of(context);

    return ReaderTopGlass(
      borderRadius: BorderRadius.circular(tokens.sectionRadius),
      borderColor: tokens.borderSubtle,
      blurSigma: App.isIOS ? tokens.blurSigma : 15,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(tokens.sectionRadius),
        ),
        child: Padding(
          padding: EdgeInsets.zero,
          child: Row(
            children: [
              const SizedBox(width: 8),
              const BackButton(),
              const SizedBox(width: 8),
              Expanded(
                child: epName == null
                    ? Text(
                        context.reader.widget.name,
                        style: ts.s16.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            context.reader.widget.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            epName,
                            style: ts.s12.withColor(Colors.white70),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
              ),
              const SizedBox(width: 8),
              if (shouldShowChapterComments())
                Tooltip(
                  message: "Chapter Comments".tl,
                  child: IconButton(
                    icon: const Icon(Icons.comment),
                    onPressed: openChapterComments,
                  ),
                ),
              if (canDownloadFromReader())
                Tooltip(
                  message: "Download".tl,
                  child: IconButton(
                    icon: const Icon(Icons.download_outlined),
                    onPressed: pickChaptersAndDownload,
                  ),
                ),
              Tooltip(
                message: "Translate current chapter".tl,
                child: IconButton(
                  icon: const Icon(Icons.translate_rounded),
                  onPressed: context.reader.startTranslationFromReader,
                ),
              ),
              ...buildTranslationControls(),
              MenuButton(entries: buildMoreMenuEntries()),
              Tooltip(
                message: "Settings".tl,
                child: IconButton(
                  icon: const Icon(Icons.settings),
                  onPressed: openSetting,
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }

  /// Cache keys of the translated variants of the images on screen plus the
  /// comic's own render mode, or null when translation is not enabled for this
  /// comic or no image is on screen. The mode travels with the keys because
  /// the status/error markers are per rendered image, and the mode is a
  /// per-comic setting.
  ({List<String> cacheKeys, InpaintMode mode})? _currentTranslationTargets() {
    final reader = context.reader;
    if (!ImageTranslationService.enabledFor(reader.cid, reader.type.sourceKey)) {
      return null;
    }
    final (start, end) = reader.pageImageRange;
    if (start >= end) return null;
    return (
      cacheKeys: [
        for (var i = start; i < end; i++)
          ImageTranslationService.cacheKeyFor(
            reader.type.comicSource?.key,
            reader.cid,
            reader.eid,
            i + 1,
          ),
      ],
      mode: TranslationConfig.of(reader.cid, reader.type.sourceKey).mode,
    );
  }

  /// The top-bar translation affordances: a status badge (translating / failed
  /// with retry) and a toggle to peek at the original art. Empty when
  /// translation is off for this comic.
  List<Widget> buildTranslationControls() {
    final reader = context.reader;
    if (!ImageTranslationService.enabledFor(reader.cid, reader.type.sourceKey)) {
      return const [];
    }
    final service = ImageTranslationService.instance;
    final targets = _currentTranslationTargets();
    final widgets = <Widget>[];

    // Show-original toggle: lets the reader compare against the source art
    // without disabling translation in settings.
    widgets.add(
      Tooltip(
        message: reader.showOriginalPages
            ? "Show translated".tl
            : "Show original".tl,
        child: IconButton(
          icon: Icon(
            reader.showOriginalPages
                ? Icons.translate
                : Icons.image_outlined,
          ),
          onPressed: reader.toggleShowOriginalPages,
        ),
      ),
    );

    if (targets != null && !reader.showOriginalPages) {
      PageTranslationStatus statusOf(String key) =>
          service.statusOf(key, targets.mode);
      final failed = [
        for (final key in targets.cacheKeys)
          if (statusOf(key) == PageTranslationStatus.failed) key,
      ];
      // With several images on screen, a failure, which wants a tap, is shown
      // before work still running on another.
      if (failed.isNotEmpty) {
        widgets.add(
          Tooltip(
            message:
                service.errorOf(failed.first, targets.mode) ??
                "Translation failed".tl,
            child: IconButton(
              icon: Icon(
                Icons.error_outline,
                color: context.colorScheme.error,
              ),
              onPressed: () => _retryTranslation(failed, targets.mode),
            ),
          ),
        );
      } else if (targets.cacheKeys.any(
        (key) => statusOf(key) == PageTranslationStatus.translating,
      )) {
        widgets.add(
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      }
    }
    return widgets;
  }

  void _retryTranslation(List<String> cacheKeys, InpaintMode mode) {
    final service = ImageTranslationService.instance;
    var error = service.errorOf(cacheKeys.first, mode);
    for (final key in cacheKeys) {
      service.clearFailure(key, mode);
    }
    // Dropping the cached image entries makes the providers reload and
    // re-schedule the pages; the failure back-off was just cleared so they run
    // immediately.
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    if (mounted) setState(() {});
    if (error != null) {
      context.showMessage(message: error);
    }
  }

  bool _isImageLiked(int imageNumber) => ImageFavoriteManager().has(
    context.reader.cid,
    context.reader.type.sourceKey,
    context.reader.eid,
    imageNumber,
    context.reader.chapter,
  );

  /// Whether an image on screen is collected. Several can share the screen;
  /// collecting asks which one.
  bool isLiked() {
    final (start, end) = context.reader.pageImageRange;
    for (var i = start; i < end; i++) {
      if (_isImageLiked(i + 1)) return true;
    }
    return false;
  }

  /// Whether the whole comic is in the user's local shelf.
  bool isComicFavorited() {
    final reader = context.reader;
    if (reader.type == ComicType.local) return false;
    return LocalFavoritesManager().find(reader.cid, reader.type).isNotEmpty;
  }

  /// Toggle the whole comic in the shelf. Image collection remains a separate
  /// action (`addImageFavorite`); the reader's heart button is the comic-level
  /// action used by the old customized reader.
  void favoriteComicFromReader() {
    final reader = context.reader;
    if (reader.type == ComicType.local) {
      showToast(
        message: "Local comic collection is not supported at present".tl,
        context: context,
      );
      return;
    }
    final manager = LocalFavoritesManager();
    final folders = manager.folderNames;
    if (folders.isEmpty) {
      showToast(message: "No favorite folder".tl, context: context);
      return;
    }
    if (manager.find(reader.cid, reader.type).isNotEmpty) {
      manager.batchDeleteComicsInAllFolders([ComicID(reader.type, reader.cid)]);
      showToast(message: "Removed from favorites".tl, context: context);
      update();
      return;
    }
    var folder = appdata.settings['quickFavorite'];
    if (folder is! String || !folders.contains(folder)) folder = folders.first;
    manager.addComic(
      folder,
      FavoriteItem(
        id: reader.cid,
        name: reader.widget.name,
        coverPath: reader.widget.history.cover,
        author: reader.widget.author,
        type: reader.type,
        tags: reader.widget.tags,
      ),
      null,
      null,
    );
    showToast(message: "Added to favorites".tl, context: context);
    update();
  }

  /// Old customized reader entry: multi-chapter downloads open the chapter
  /// picker and preselect the current chapter. Single-chapter comics keep the
  /// direct download path.
  Future<void> pickChaptersAndDownload() async {
    final reader = context.reader;
    final chapters = reader.widget.chapters;
    if (chapters == null) {
      downloadFromReader();
      return;
    }
    final source = ComicSource.find(reader.type.sourceKey);
    if (source == null) return;
    if (LocalManager().isDownloading(reader.cid, reader.type)) {
      showToast(message: "The comic is downloading".tl, context: context);
      return;
    }
    if (!await ensureDownloadStorageWritable()) return;
    final titles = chapters.titles.toList();
    final ids = chapters.ids.toList();
    if (titles.isEmpty || ids.isEmpty) {
      downloadFromReader();
      return;
    }
    final local = LocalManager().find(reader.cid, reader.type);
    final downloaded = <int>[];
    if (local != null) {
      for (var i = 0; i < ids.length && i < titles.length; i++) {
        if (local.downloadedChapters.contains(ids[i])) downloaded.add(i);
      }
    }
    final current = reader.chapter - 1;
    final selected = await showDownloadChapterSelect(
      App.rootContext,
      titles: titles,
      downloadedEps: downloaded,
      preselected: current >= 0 && current < titles.length ? {current} : const {},
      hiddenEps: {for (final c in reader._hiddenChapters) c - 1},
    );
    if (selected == null || selected.isEmpty || !mounted) return;
    LocalManager().addTask(
      ImagesDownloadTask(
        source: source,
        comicId: reader.cid,
        comicTitle: reader.widget.name,
        chapters: [for (final i in selected) if (i >= 0 && i < ids.length) ids[i]],
      ),
    );
    showToast(message: "Download started".tl, context: context);
    update();
  }

  /// fully downloaded, and whose source can actually download (#16).
  bool canDownloadFromReader() {
    final reader = context.reader;
    if (reader.type == ComicType.local) return false;
    final source = ComicSource.find(reader.type.sourceKey);
    if (source == null || source.loadComicPages == null) return false;
    final images = reader.images;
    if (images != null && images.isNotEmpty && images[0].contains('file://')) {
      return false;
    }
    return true;
  }

  /// Queue a download from inside the reader. For a multi-chapter comic this
  /// downloads the chapter currently open; for a single-chapter comic it
  /// downloads the whole thing. Mirrors the dedup checks the detail page uses
  /// so tapping it twice is harmless (#16).
  /// Re-download a chapter that exists but cannot be read. It uses the normal
  /// downloader (which replaces this chapter's folder) and then rebuilds the
  /// reader at the same page, so a failed repair leaves the old files alone
  /// until the download itself reports success.
  void redownloadChapter(String chapterId) async {
    final reader = context.reader;
    final manager = LocalManager();
    final source = reader.type.comicSource;
    if (source == null || reader.type == ComicType.local) return;
    if (!await ensureDownloadStorageWritable() || !mounted) return;
    if (manager.isDownloading(reader.cid, reader.type)) {
      showToast(message: 'The comic is downloading'.tl, context: context);
      return;
    }
    final local = manager.find(reader.cid, reader.type);
    if (local == null) return;
    final task = ImagesDownloadTask(
      source: source,
      comicId: reader.cid,
      comicTitle: reader.widget.name,
      chapters: local.hasChapters ? [chapterId] : null,
    );
    void onDone() {
      final running = manager.downloadingTasks.any((item) => identical(item, task));
      if (running && !task.isError) return;
      task.removeListener(onDone);
      _repairListeners.remove(task);
      if (task.isError || !mounted || !reader.mounted) return;
      final page = reader.images == null ? reader.page : reader.pageImageRange.$1 + 1;
      reader._openingImage = page;
      reader.images = null;
      reader.isLoading = true;
      reader.chapterJumpNonce++;
      reader.update();
    }

    task.addListener(onDone);
    _repairListeners[task] = onDone;
    manager.addTask(task);
    showToast(message: 'Download started'.tl, context: context);
  }

  void downloadFromReader() async {
    final reader = context.reader;
    final source = ComicSource.find(reader.type.sourceKey);
    if (source == null) return;
    final chapters = reader.widget.chapters;

    if (chapters == null) {
      // Single-chapter comic: download the whole comic if not already done.
      if (LocalManager().isDownloading(reader.cid, reader.type) ||
          LocalManager().isDownloaded(reader.cid, reader.type, 0)) {
        showToast(message: "Already downloaded".tl, context: context);
        return;
      }
      if (!await ensureDownloadStorageWritable()) return;
      LocalManager().addTask(
        ImagesDownloadTask(
          source: source,
          comicId: reader.cid,
          comicTitle: reader.widget.name,
        ),
      );
      if (!mounted) return;
      showToast(message: "Download started".tl, context: context);
      return;
    }

    // Multi-chapter: download just the chapter currently being read.
    final eid = reader.eid;
    final local = LocalManager().find(reader.cid, reader.type);
    if (local != null && local.downloadedChapters.contains(eid)) {
      showToast(message: "Already downloaded".tl, context: context);
      return;
    }
    if (LocalManager().isDownloading(reader.cid, reader.type)) {
      // A task already exists; appending a single chapter to a running task is
      // out of scope here, so point the user at the queue instead of silently
      // doing nothing.
      showToast(message: "The comic is downloading".tl, context: context);
      return;
    }
    if (!await ensureDownloadStorageWritable()) return;
    LocalManager().addTask(
      ImagesDownloadTask(
        source: source,
        comicId: reader.cid,
        comicTitle: reader.widget.name,
        chapters: [eid],
      ),
    );
    if (!mounted) return;
    showToast(message: "Download started".tl, context: context);
  }

  void addImageFavorite() async {
    // 章节评论页不是图片页：滑动收藏 / 双击收藏手势在此会被误触发，
    // 既没有可收藏的图片，按页码换算出的索引还会越过图片列表导致崩溃，直接忽略。
    if (context.reader.isOnChapterCommentsPage) {
      return;
    }
    try {
      if (context.reader.images![0].contains('file://')) {
        showToast(
          message: "Local comic collection is not supported at present".tl,
          context: context,
        );
        return;
      }
      String id = context.reader.cid;
      int ep = context.reader.chapter;
      String eid = context.reader.eid;
      String title = context.reader.history!.title;
      String subTitle = context.reader.history!.subtitle;
      int maxPage = context.reader.images!.length;
      int? page = await selectImage();
      if (page == null) return;
      page += 1;
      String sourceKey = context.reader.type.sourceKey;
      String imageKey = context.reader.images![page - 1];
      List<String> tags = context.reader.widget.tags;
      String author = context.reader.widget.author;

      var epName =
          context.reader.widget.chapters?.titles.elementAtOrNull(
            context.reader.chapter - 1,
          ) ??
          "E${context.reader.chapter}";
      var translatedTags = tags.map((e) => e.translateTagsToCN).toList();

      if (_isImageLiked(page)) {
        ImageFavoriteManager().deleteImageFavorite([
          ImageFavorite(page, imageKey, null, eid, id, ep, sourceKey, epName),
        ]);
        showToast(
          message: "Uncollected the image".tl,
          context: context,
          seconds: 1,
        );
      } else {
        var imageFavoritesComic =
            ImageFavoriteManager().find(id, sourceKey) ??
            ImageFavoritesComic(
              id,
              [],
              title,
              sourceKey,
              tags,
              translatedTags,
              DateTime.now(),
              author,
              {},
              subTitle,
              maxPage,
            );
        ImageFavorite imageFavorite = ImageFavorite(
          page,
          imageKey,
          null,
          eid,
          id,
          ep,
          sourceKey,
          epName,
        );
        ImageFavoritesEp? imageFavoritesEp = imageFavoritesComic
            .imageFavoritesEp
            .firstWhereOrNull((e) {
              return e.ep == ep;
            });
        if (imageFavoritesEp == null) {
          if (page != firstPage &&
              context.reader.effectiveSetting('autoFavoriteCover') == true) {
            var copy = imageFavorite.copyWith(
              page: firstPage,
              isAutoFavorite: true,
              imageKey: context.reader.images![0],
            );
            // 不是第一页且开启了自动收藏封面, 自动塞一个封面进去
            imageFavoritesEp = ImageFavoritesEp(
              eid,
              ep,
              [copy, imageFavorite],
              epName,
              maxPage,
            );
          } else {
            imageFavoritesEp = ImageFavoritesEp(
              eid,
              ep,
              [imageFavorite],
              epName,
              maxPage,
            );
          }
          imageFavoritesComic.imageFavoritesEp.add(imageFavoritesEp);
        } else {
          if (imageFavoritesEp.eid != eid) {
            // 空字符串说明是从pica导入的, 那我们就手动刷一遍保证一致
            if (imageFavoritesEp.eid == "") {
              imageFavoritesEp.eid == eid;
            } else {
              // 避免多章节漫画源的章节顺序发生变化, 如果情况比较多, 做一个以eid为准更新ep的功能
              showToast(
                message:
                    "The chapter order of the comic may have changed, temporarily not supported for collection"
                        .tl,
                context: context,
              );
              return;
            }
          }
          imageFavoritesEp.imageFavorites.add(imageFavorite);
        }

        ImageFavoriteManager().addOrUpdateOrDelete(imageFavoritesComic);
        showToast(
          message: "Successfully collected".tl,
          context: context,
          seconds: 1,
        );
      }
      update();
    } catch (e, stackTrace) {
      Log.error("Image Favorite", e, stackTrace);
      showToast(message: e.toString(), context: context, seconds: 1);
    }
  }

  /// Low-frequency actions, folded into the top bar's menu to keep both bars
  /// short: chapter download, desktop fullscreen and share.
  List<MenuEntry> buildMoreMenuEntries() {
    return [
      if (canDownloadFromReader())
        MenuEntry(
          icon: Icons.download_outlined,
          text: "Download".tl,
          onClick: downloadFromReader,
        ),
      if (App.isDesktop)
        MenuEntry(
          icon: Icons.fullscreen,
          text: AppShortcuts.hint(
            "Full Screen".tl,
            ShortcutAction.toggleFullscreen,
          ),
          onClick: () => context.reader.fullscreen(),
        ),
      MenuEntry(icon: Icons.share, text: "Share".tl, onClick: share),
    ];
  }

  Widget buildBottom() {
    final tokens = VeneraDesignTokens.of(context);
    // Use maxPage for display (excluding chapter comments page)
    final displayPage = context.reader.page.clamp(1, context.reader.maxPage);
    var text = "E${context.reader.chapter} : P$displayPage";
    if (context.reader.widget.chapters == null) {
      text = "P$displayPage";
    }
    final showPercent =
        context.reader.effectiveSetting('showReadingProgressPercent') != false;
    final percentText = context.reader.maxPage <= 1
        ? '--'
        : '${(displayPage / context.reader.maxPage * 100).clamp(1, 100).toStringAsFixed(0)}%';
    final indicatorText = showPercent ? percentText : text;

    final items = <_ReaderBottomItem>[
      _ReaderBottomItem(
        icon: context.reader.effectiveSetting('readerNightMode') == true
            ? Icons.nightlight_round
            : Icons.nightlight_outlined,
        label: "Night".tl,
        onTap: toggleNightMode,
      ),
      _ReaderBottomItem(
        icon: isComicFavorited() ? Icons.favorite : Icons.favorite_border,
        label: "Favorite".tl,
        onTap: favoriteComicFromReader,
      ),
      if (App.isDesktop)
        _ReaderBottomItem(
          icon: Icons.fullscreen,
          label: "Full Screen".tl,
          onTap: () => context.reader.fullscreen(),
        ),
      if (App.isMobile)
        _ReaderBottomItem(
          icon: rotation == null
              ? Icons.screen_rotation
              : rotation == false
              ? Icons.screen_lock_portrait
              : Icons.screen_lock_landscape,
          label: rotation == null
              ? "Follow system".tl
              : rotation == false
              ? "Portrait".tl
              : "Landscape".tl,
          onTap: toggleReadingOrientation,
        ),
      _ReaderBottomItem(
        icon: context.reader.autoPageTurning ? Icons.timer : Icons.timer_sharp,
        label: "Auto".tl,
        onTap: toggleAutoPageTurning,
      ),
      if (context.reader.widget.chapters != null)
        _ReaderBottomItem(
          icon: Icons.library_books,
          label: "Chapters".tl,
          onTap: openChapterDrawer,
        ),
      _ReaderBottomItem(
        icon: Icons.skip_previous_rounded,
        label: "Previous chapter".tl,
        onTap: () => context.reader.toPrevChapter(),
      ),
      _ReaderBottomItem(
        icon: Icons.skip_next_rounded,
        label: "Next chapter".tl,
        onTap: () => context.reader.toNextChapter(),
      ),
    ];

    var buttonHeight = 48.0;
    for (final item in items) {
      final label = TextPainter(
        text: TextSpan(
          text: item.label,
          style: DefaultTextStyle.of(context).style.merge(
            const TextStyle(fontSize: 11),
          ),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      buttonHeight = math.max(buttonHeight, 22 + 4 + label.height + 8);
      label.dispose();
    }

    Widget child = SizedBox(
      height: math.max(
        bottomBarHeight,
        (56 + buttonHeight + 1).ceilToDouble(),
      ),
      child: Column(
        children: [
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(width: 8),
              Expanded(child: buildSlider()),
              if (showPercent)
                GestureDetector(
                  onTap: showPageJumpDialog,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    alignment: Alignment.center,
                    constraints: const BoxConstraints(minWidth: 52),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      percentText,
                      style: const TextStyle(fontSize: 13, color: Colors.white),
                    ),
                  ),
                )
              else
                GestureDetector(
                  onTap: showPageJumpDialog,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    alignment: Alignment.center,
                    constraints: const BoxConstraints(minWidth: 52),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      indicatorText,
                      style: const TextStyle(fontSize: 13, color: Colors.white),
                    ),
                  ),
                ),
              const SizedBox(width: 8),
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (final item in items)
                    Expanded(child: _ReaderBottomLabeledButton(item: item)),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (context.reader.autoPageTurning) {
      child = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [buildAutoTurnBar(), child],
      );
    }

    return ReaderBottomGlass(
      borderRadius: BorderRadius.circular(tokens.sectionRadius),
      surfaceColor: tokens.glassSurface,
      borderColor: tokens.borderSubtle,
      blurSigma: tokens.blurSigma,
      child: Padding(
        padding: const EdgeInsets.only(bottom: VeneraDesignTokens.space12),
        child: child,
      ),
    );
  }

  void toggleNightMode() {
    // Manual toggle takes over: stop following the system theme so the
    // user's explicit choice isn't immediately overridden.
    if (context.reader.effectiveSetting('readerNightModeFollowSystem') == true) {
      appdata.settings.setEffectiveReaderSetting(
        context.reader.cid,
        context.reader.type.sourceKey,
        'readerNightModeFollowSystem',
        false,
      );
    }
    appdata.settings.setEffectiveReaderSetting(
      context.reader.cid,
      context.reader.type.sourceKey,
      'readerNightMode',
      !(context.reader.effectiveSetting('readerNightMode') == true),
    );
    appdata.saveData();
    context.reader.update();
    update();
  }

  void toggleAutoPageTurning() {
    final reader = context.reader;
    reader.toggleAutoPageTurning();
    // Keep the chrome open while auto turning is active: the interval/speed
    // controls are part of the bottom bar and must remain adjustable.
    if (reader.autoPageTurning && !_isOpen) {
      openOrClose();
    } else {
      update();
    }
  }

  /// Speed (scroll) or interval (page) controls, shown above the bottom bar
  /// while auto turning is on, so it can be tuned without leaving the page.
  Widget buildAutoTurnBar() {
    final reader = context.reader;
    final scrolls = reader._autoTurnScrolls;
    final key = scrolls ? 'autoScrollSpeed' : 'autoPageTurningInterval';
    final value = scrolls
        ? autoScrollSpeedOf(reader.effectiveSetting(key))
        : autoTurnIntervalOf(reader.effectiveSetting(key));
    final min = scrolls ? autoScrollSpeedMin : autoTurnIntervalMin;
    final max = scrolls ? autoScrollSpeedMax : autoTurnIntervalMax;

    void set(int next) {
      appdata.settings.setEffectiveReaderSetting(
        reader.cid,
        reader.type.sourceKey,
        key,
        next,
      );
      appdata.saveData();
      // Page mode uses a timer; changing its interval must restart the old
      // countdown immediately. Continuous mode reads its speed on the native
      // scroll driver's next frame, but syncing here also cancels stale work.
      reader._syncAutoTurn(restartCountdown: true);
      update();
    }

    return SizedBox(
      height: 48,
      child: IconTheme.merge(
        data: const IconThemeData(color: Colors.white),
        child: Row(
          children: [
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                (scrolls ? "Auto scroll speed" : "Auto page turning interval").tl,
                style: ts.s14.copyWith(color: Colors.white),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: "Decrease".tl,
              style: IconButton.styleFrom(
                foregroundColor: Colors.white,
                disabledForegroundColor: Colors.white54,
              ),
              icon: const Icon(Icons.remove),
              onPressed: value > min ? () => set(value - 1) : null,
            ),
            SizedBox(
              width: 40,
              child: Text(
                scrolls ? '$value' : '${value}s',
                textAlign: TextAlign.center,
                style: ts.s14.copyWith(color: Colors.white),
              ),
            ),
            IconButton(
              tooltip: "Increase".tl,
              style: IconButton.styleFrom(
                foregroundColor: Colors.white,
                disabledForegroundColor: Colors.white54,
              ),
              icon: const Icon(Icons.add),
              onPressed: value < max ? () => set(value + 1) : null,
            ),
            const SizedBox(width: 4),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: () => reader.stopAutoPageTurning(),
              child: Text("Stop".tl),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }

  var sliderFocus = FocusNode();

  Widget buildSlider() {
    // Clamp page to maxPage (excluding chapter comments page)
    final displayPage = context.reader.page.clamp(1, context.reader.maxPage);
    return CustomSlider(
      focusNode: sliderFocus,
      value: displayPage.toDouble(),
      min: 1,
      max: context.reader.maxPage.clamp(displayPage, 1 << 16).toDouble(),
      reversed: isReversed,
      divisions: (context.reader.maxPage - 1).clamp(2, 1 << 16),
      onChanged: (i) {
        context.reader.toPage(readerPageFromSliderValue(i));
      },
    );
  }

  Widget buildPageInfoText() {
    var epName =
        context.reader.widget.chapters?.titles.elementAtOrNull(
          context.reader.chapter - 1,
        ) ??
        "E${context.reader.chapter}";
    if (epName.length > 8) {
      epName = "${epName.substring(0, 8)}...";
    }
    var pageText = "${context.reader.page}/${context.reader.maxPage}";
    var text = context.reader.widget.chapters != null
        ? "$epName : $pageText"
        : pageText;

    return ReaderHudText(text, key: const ValueKey('reader-page-info'));
  }

  Widget buildAutoScrollHint() {
    final tokens = VeneraDesignTokens.of(context);
    final radius = BorderRadius.circular(18);
    return Positioned(
      left: 24,
      right: 24,
      bottom: context.padding.bottom + 68,
      child: IgnorePointer(
        child: Center(
          child: ReaderHudPill(
            borderRadius: radius,
            surfaceColor: tokens.glassSurface,
            borderColor: tokens.borderSubtle,
            blurSigma: tokens.blurSigma,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Text(
                "Double-tap to pause auto scrolling".tl,
                style: const TextStyle(fontSize: 12, color: Colors.white),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget buildStatusInfo() {
    if (appdata.settings['enableClockAndBatteryInfoInReader']) {
      return Row(
        key: const ValueKey('reader-status-info'),
        mainAxisSize: MainAxisSize.min,
        children: [
          _ClockWidget(),
          const SizedBox(width: 10),
          _BatteryWidget(),
        ],
      );
    } else {
      return const SizedBox.shrink();
    }
  }

  void openChapterDrawer() {
    _openSideBar(
      context.reader.widget.chapters!.isGrouped
          ? _GroupedChaptersView(context.reader)
          : _ChaptersView(context.reader),
      width: 400,
    );
  }

  void share() async {
    var result = await selectImageToData();
    if (result == null) {
      return;
    }
    var (imageIndex, data) = result;
    var fileType = detectFileType(data);
    var filename =
        "${context.reader.widget.name}_EP${context.reader.chapter}_P${imageIndex + 1}${fileType.ext}";
    Share.shareFile(data: data, filename: filename, mime: fileType.mime);
  }

  void openSetting() {
    _openSideBar(
      ReaderSettingsPanel(
        child: ReaderSettings(
          showSearch: true,
          comicId: context.reader.cid,
          comicSource: context.reader.type.sourceKey,
          currentPageImage: _snapshotCurrentPageImage,
          currentReadingMode: () => context.reader.mode.key,
          onChanged: (key) {
            final scopeChanged = key == 'enabled';
            if (key == "readerMode" ||
                key == 'adaptiveReading' ||
                key == 'adaptivePagedMode' ||
                key == 'enableContinuousChapterReading' ||
                scopeChanged) {
              context.reader._refreshReadingMode();
            }
            if (key == "enableTurnPageByVolumeKey" || scopeChanged) {
              if (appdata.settings.getReaderSetting(
                context.reader.cid,
                context.reader.type.sourceKey,
                'enableTurnPageByVolumeKey',
              )) {
                context.reader.handleVolumeEvent();
              } else {
                context.reader.stopVolumeEvent();
              }
            }
            if (key == "quickCollectImage" || scopeChanged) {
              addDragListener();
            }
            if (key == "readerKeepScreenOn" || scopeChanged) {
              context.reader._syncScreenOn();
            }
            if (key == "showSystemStatusBar" || scopeChanged) {
              final showSystemStatusBar =
                  appdata.settings.getReaderSetting(
                    context.reader.cid,
                    context.reader.type.sourceKey,
                    'showSystemStatusBar',
                  ) ==
                  true;
              applyReaderSystemUiMode(showSystemStatusBar);
            }
            if (key == "showChapterComments" ||
                key == "showChapterCommentsAtEnd" ||
                scopeChanged) {
              update();
            }
            // Changing this comic's language pair or text-removal mode addresses a
            // different translation cache generation, but the image providers are
            // keyed on the page identity alone — without dropping them the reader
            // would keep showing the render made with the previous settings.
            if (key == "imageTranslationSource" ||
                key == "imageTranslationTarget" ||
                key == "imageTranslationInpaintMode" ||
                key == "enableImageTranslation" ||
                scopeChanged) {
              PaintingBinding.instance.imageCache.clear();
              PaintingBinding.instance.imageCache.clearLiveImages();
            }
            if (key == "autoPageTurningInterval" ||
                key == "autoPageTurningMode" ||
                key == "readerMode" ||
                scopeChanged) {
              context.reader._syncAutoTurn(restartCountdown: true);
            }
            context.reader.update();
          },
        ),
      ),
      width: 400,
    );
  }

  /// A caller-owned copy of the decoded page nearest the reader's centre, for
  /// the enhancement preview. Null when no page has been decoded yet.
  ImageInfo? _snapshotCurrentPageImage() {
    if (!mounted) return null;
    final readerBox = context.findRenderObject();
    if (readerBox is! RenderBox || !readerBox.hasSize) return null;
    final center = readerBox.localToGlobal(readerBox.size.center(Offset.zero));
    final Iterable<State<ComicImage>> states =
        switch (context.reader._imageViewController) {
          final _GalleryModeState s => s.imageStates,
          final _ContinuousModeState s => s.imageStates,
          _ => const [],
        };
    ImageInfo? best;
    var bestDistance = double.infinity;
    for (final state in states.whereType<_ComicImageState>()) {
      final info = state._imageInfo;
      if (info == null || !state.mounted) continue;
      final box = state.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      // Kept-alive pages that aren't painted get a zero transform; their rect
      // comes out empty or NaN and must not win.
      final rect = MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      );
      if (!rect.isFinite || rect.isEmpty) continue;
      final distance = rect.contains(center)
          ? 0.0
          : (rect.center - center).distance;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = info;
      }
    }
    return best?.clone();
  }

  void _openSideBar(Widget widget, {double width = 400}) {
    _gestureDetectorState?.ignoreNextTap();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showSideBar(
        context,
        widget,
        width: width,
        dismissible: true,
      ).whenComplete(() {
        _gestureDetectorState?.clearIgnoreNextTap();
      });
    });
  }

  bool shouldShowChapterComments() {
    // Check if chapters exist
    if (context.reader.widget.chapters == null) return false;

    // Check if setting is enabled
    var showChapterComments = appdata.settings.getReaderSetting(
      context.reader.cid,
      context.reader.type.sourceKey,
      'showChapterComments',
    );
    if (showChapterComments != true) return false;

    // Check if comic source supports chapter comments
    var source = ComicSource.find(context.reader.type.sourceKey);
    if (source?.hasChapterComments != true || !context.reader.chapterCommentsAvailable(context.reader.eid)) return false;

    return true;
  }

  void openChapterComments() {
    var source = ComicSource.find(context.reader.type.sourceKey);
    if (source == null) return;

    var chapters = context.reader.widget.chapters;
    if (chapters == null) return;

    var chapterIndex = context.reader.chapter - 1;
    var epId = chapters.ids.elementAt(chapterIndex);
    var chapterTitle = chapters.titles.elementAt(chapterIndex);

    showSideBar(
      context,
      ChapterCommentsPage(
        comicId: context.reader.cid,
        epId: epId,
        source: source,
        comicTitle: context.reader.widget.name,
        chapterTitle: chapterTitle,
      ),
    );
  }

  void showPageJumpDialog() {
    final maxPage = context.reader.maxPage;
    final controller = TextEditingController(
      text: context.reader.page.toString(),
    );
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text("Jump to page".tl),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "${"Total pages".tl}: $maxPage",
                style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: "Page number".tl,
                  hintText: "1-$maxPage",
                ),
                onSubmitted: (value) {
                  var page = int.tryParse(value);
                  if (page != null) {
                    page = page.clamp(1, maxPage);
                    this.context.reader.toPage(page);
                    Navigator.of(context).pop();
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text("Cancel".tl),
            ),
            TextButton(
              onPressed: () {
                var page = int.tryParse(controller.text);
                if (page != null) {
                  page = page.clamp(1, maxPage);
                  this.context.reader.toPage(page);
                  Navigator.of(context).pop();
                } else {
                  showToast(
                    message: "Invalid page number".tl,
                    context: this.context,
                  );
                }
              },
              child: Text("Jump".tl),
            ),
          ],
        );
      },
    );
  }

  Widget buildEpChangeButton() {
    final extraWidth = context.padding.left + context.padding.right;
    final tokens = VeneraDesignTokens.of(context);
    if (context.reader.widget.chapters == null) return const SizedBox();
    final radius = BorderRadius.circular(tokens.controlRadius);
    final icon = Icon(
      lastValue == 1
          ? Icons.arrow_forward_ios
          : Icons.arrow_back_ios_outlined,
      size: 24,
      color: context.colorScheme.onSurface,
    );
    switch (showFloatingButtonValue) {
      case 0:
        return SizedBox(
          width: 58 + extraWidth,
          height: 58,
          child: VeneraGlass(
            borderRadius: radius,
            strong: true,
            child: Center(child: icon),
          ),
        );
      case -1:
      case 1:
        return SizedBox(
          width: 58 + extraWidth,
          height: 58,
          child: VeneraGlass(
            borderRadius: radius,
            strong: true,
            child: InkWell(
              onTap: () {
                if (showFloatingButtonValue == 1) {
                  context.reader.toNextChapter();
                } else if (showFloatingButtonValue == -1) {
                  context.reader.toPrevChapter();
                }
                setFloatingButton(0);
              },
              borderRadius: radius,
              child: Center(
                child: Icon(
                  _getArrowIcon(isReversed, showFloatingButtonValue),
                  size: 24,
                  color: context.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        );
    }
    return const SizedBox();
  }

  IconData _getArrowIcon(bool reversed, int value) {
    if (reversed) {
      return value == 1
          ? Icons.arrow_back_ios_outlined
          : Icons.arrow_forward_ios;
    } else {
      return value == 1
          ? Icons.arrow_forward_ios
          : Icons.arrow_back_ios_outlined;
    }
  }

  /// If there is only one image on screen, return it.
  ///
  /// If there are multiple images on screen,
  /// show an overlay to let the user select an image.
  ///
  /// The return value is the index of the selected image.
  Future<int?> selectImage() async {
    var reader = context.reader;
    var imageViewController = context.reader._imageViewController;

    bool needsSelection = false;
    int? singleImageIndex;

    if (imageViewController is _GalleryModeState) {
      var range = imageViewController.getCurrentPageImageRange();
      if (range != null) {
        var (startIndex, endIndex) = range;
        int actualImageCount = endIndex - startIndex;
        if (actualImageCount == 1) {
          needsSelection = false;
          singleImageIndex = startIndex;
        } else {
          needsSelection = true;
        }
      }
    } else if (imageViewController is _ContinuousModeState) {
      needsSelection = false;
      singleImageIndex = reader.page - 1;
    }

    if (!needsSelection && singleImageIndex != null) {
      return singleImageIndex;
    } else {
      var location = await _showSelectImageOverlay();
      if (location == null) {
        return null;
      }
      var imageKey = imageViewController!.getImageKeyByOffset(location);
      if (imageKey == null) {
        return null;
      }
      return reader.images!.indexOf(imageKey);
    }
  }

  /// Same as [selectImage], but return the image data with its index.
  /// Returns (imageIndex, imageData) or null if cancelled.
  Future<(int, Uint8List)?> selectImageToData() async {
    var i = await selectImage();
    if (i == null) {
      return null;
    }
    var imageKey = context.reader.images![i];
    Uint8List data;
    if (imageKey.startsWith("file://")) {
      data = await File(imageKey.substring(7)).readAsBytes();
    } else {
      final cache = await CacheManager().findCache(
        "$imageKey@${context.reader.type.sourceKey}@${context.reader.cid}@${context.reader.eid}",
      );
      if (cache == null) {
        return null;
      }
      data = await cache.readAsBytes();
    }
    return (i, data);
  }

  Future<Offset?> _showSelectImageOverlay() {
    final reader = context.reader;
    // Closing the menu would resume auto turning under the picker.
    reader._autoTurnHeld = true;
    if (_isOpen) {
      openOrClose();
    }

    var completer = Completer<Offset?>();
    completer.future.whenComplete(() => reader._autoTurnHeld = false);

    var overlay = Overlay.of(context);
    OverlayEntry? entry;
    entry = OverlayEntry(
      builder: (context) {
        return Positioned.fill(
          child: _SelectImageOverlayContent(
            onTap: (offset) {
              completer.complete(offset);
              entry!.remove();
            },
            onDispose: () {
              if (!completer.isCompleted) {
                completer.complete(null);
              }
            },
          ),
        );
      },
    );
    overlay.insert(entry);

    return completer.future;
  }
}

/// Reader bottom action with the legacy icon + text presentation.
class _ReaderBottomItem {
  const _ReaderBottomItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _ReaderBottomLabeledButton extends StatelessWidget {
  const _ReaderBottomLabeledButton({required this.item});

  final _ReaderBottomItem item;

  @override
  Widget build(BuildContext context) {
    final tokens = VeneraDesignTokens.of(context);
    return VeneraPressable(
      onTap: item.onTap,
      borderRadius: BorderRadius.circular(tokens.controlRadius),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(item.icon, size: 22, color: Colors.white),
              const SizedBox(height: 4),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BatteryWidget extends StatefulWidget {
  @override
  _BatteryWidgetState createState() => _BatteryWidgetState();
}

class _BatteryWidgetState extends State<_BatteryWidget> {
  late Battery _battery;
  late int _batteryLevel = 100;
  Timer? _timer;
  bool _hasBattery = false;
  BatteryState state = BatteryState.unknown;

  @override
  void initState() {
    super.initState();
    _battery = Battery();
    _checkBatteryAvailability();
  }

  void _checkBatteryAvailability() async {
    try {
      _batteryLevel = await _battery.batteryLevel;
      if (!mounted) return;
      state = await _battery.batteryState;
      if (!mounted) return;
      if (_batteryLevel > 0 && state != BatteryState.unknown) {
        setState(() {
          _hasBattery = true;
        });
        _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
          _battery.batteryLevel.then((level) {
            if (!mounted) return;
            if (_batteryLevel != level) {
              setState(() {
                _batteryLevel = level;
              });
            }
          });
        });
      }
    } catch (_) {
      // ignore
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasBattery) {
      return const SizedBox.shrink(); //Empty Widget
    }
    return _batteryInfo(_batteryLevel);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Widget _batteryInfo(int batteryLevel) {
    IconData batteryIcon;
    Color batteryColor = context.colorScheme.onSurface;

    if (state == BatteryState.charging) {
      batteryIcon = Icons.battery_charging_full;
    } else if (batteryLevel >= 96) {
      batteryIcon = Icons.battery_full_sharp;
    } else if (batteryLevel >= 84) {
      batteryIcon = Icons.battery_6_bar_sharp;
    } else if (batteryLevel >= 72) {
      batteryIcon = Icons.battery_5_bar_sharp;
    } else if (batteryLevel >= 60) {
      batteryIcon = Icons.battery_4_bar_sharp;
    } else if (batteryLevel >= 48) {
      batteryIcon = Icons.battery_3_bar_sharp;
    } else if (batteryLevel >= 36) {
      batteryIcon = Icons.battery_2_bar_sharp;
    } else if (batteryLevel >= 24) {
      batteryIcon = Icons.battery_1_bar_sharp;
    } else if (batteryLevel >= 12) {
      batteryIcon = Icons.battery_0_bar_sharp;
    } else {
      batteryIcon = Icons.battery_alert_sharp;
      batteryColor = Colors.red;
    }

    return ReaderHudBattery(
      icon: batteryIcon,
      level: batteryLevel,
      color: batteryColor,
    );
  }
}

class _ClockWidget extends StatefulWidget {
  @override
  _ClockWidgetState createState() => _ClockWidgetState();
}

class _ClockWidgetState extends State<_ClockWidget> {
  late String _currentTime;
  late Timer _timer;

  @override
  void initState() {
    super.initState();
    _currentTime = _getCurrentTime();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final time = _getCurrentTime();
      if (!mounted) return;
      if (_currentTime != time) {
        setState(() {
          _currentTime = time;
        });
      }
    });
  }

  String _getCurrentTime() {
    final now = DateTime.now();
    return "${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}";
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ReaderHudText(_currentTime, key: const ValueKey('reader-clock'));
  }
}

class _SelectImageOverlayContent extends StatefulWidget {
  const _SelectImageOverlayContent({
    required this.onTap,
    required this.onDispose,
  });

  final void Function(Offset) onTap;

  final void Function() onDispose;

  @override
  State<_SelectImageOverlayContent> createState() =>
      _SelectImageOverlayContentState();
}

class _SelectImageOverlayContentState
    extends State<_SelectImageOverlayContent> {
  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        widget.onTap(details.globalPosition);
      },
      child: Container(
        color: context.colorScheme.scrim.withValues(alpha: .2),
        child: Align(
          alignment: Alignment(0, -0.8),
          child: Container(
            width: 232,
            height: 42,
            decoration: BoxDecoration(
              color: context.colorScheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: context.colorScheme.outlineVariant),
            ),
            child: Row(
              children: [
                const SizedBox(width: 8),
                const Icon(Icons.info_outline),
                const SizedBox(width: 16),
                Text(
                  "Click to select an image".tl,
                  style: TextStyle(
                    fontSize: 16,
                    color: context.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
