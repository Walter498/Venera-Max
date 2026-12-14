part of 'components.dart';

/// The controller and storage remain in Dart. One native host owns the entire
/// scrolling viewport, including all gestures and the cover grid.
class NativeCatalog extends StatefulWidget {
  const NativeCatalog({super.key, required this.data, required this.books,
    required this.command,this.inset=0,this.fitContent=false});
  final bool fitContent;
  final double inset;
  final Map<String, Object?> data;
  final List<Comic> books;
  final void Function(String operation, int row, int index, String key) command;

  @override
  State<NativeCatalog> createState() => _NativeCatalogState();
}

class _NativeCatalogState extends State<NativeCatalog> {
  MethodChannel? _bridge;
  double _contentHeight = 64;
  Uint8List? _routeImage;
  bool _pending = false;
  final _covers = <ValueNotifier<int>>{};
  final _changes = <Listenable>[HistoryManager(), LocalFavoritesManager(),
    ReadLaterManager(), ComicCollectionStore.changes, appdata.settings];
  List<int> _visibleIndices = const [];
  List<Comic> _visible = const [];
  List<String> _keys = const [];

  @override
  void initState() {
    super.initState();
    for (final state in _changes) { state.addListener(_update); }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(NativeCatalog oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  @override
  void dispose() {
    _bridge?.setMethodCallHandler(null);
    _bridge = null;
    for (final state in [..._changes, ..._covers]) { state.removeListener(_update); }
    super.dispose();
  }

  void _update() {
    if (_pending || !mounted || _bridge == null) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      if (mounted && _bridge != null) _publish();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  String _key(Comic book) => jsonEncode([book.sourceKey, book.id, book.cover,
      _coverRevision(book).value]);

  Map<String,Object?> _item(Comic book, String key, int sourceIndex) {
    final type = ComicType.fromKey(book.sourceKey);
    final settings = appdata.settings;
    final history = settings['showHistoryStatusOnTile'] == true
        ? HistoryManager().find(book.id, type) : null;
    final count = settings['showPageCountOnTile'] == true
        ? const ComicStateRepository().quickPageCountFor(book) : null;
    final text = book.description.isNotEmpty ? book.description : book.subtitle ?? '';
    return {
      'title':book.title, 'key':key,
      'sourceIndex':sourceIndex,
      'favorite':settings['showFavoriteStatusOnTile'] == true && LocalFavoritesManager().isExist(book.id,type),
      'later':settings['showReadLaterStatusOnTile'] == true && ReadLaterManager().isExist(book.id,type),
      'collection':settings['showCollectionStatusOnTile'] == true && ComicCollectionStore.isMember(book.sourceKey,book.id),
      'note':[
        if (history != null) '${history.ep} · ${math.max(1,history.page)}/${history.maxPage}',
        if (count != null) '${count}P',
        if (text.isNotEmpty) text.replaceAll('|','\n'),
      ].join('\n'),
    };
  }

  Future<void> _publish() async {
    final channel = _bridge;
    if (channel == null || !mounted) return;
    final rows=widget.books.indexed.where((row)=>isBlocked(row.$2)==null).toList();
    _visible=[for(final row in rows)row.$2];
    _visibleIndices=[for(final row in rows)row.$1];
    final revisions = _visible.map(_coverRevision).toSet();
    for (final item in _covers.difference(revisions)) { item.removeListener(_update); }
    for (final item in revisions.difference(_covers)) { item.addListener(_update); }
    _covers..clear()..addAll(revisions);
    _keys = _visible.map(_key).toList();
    final payload = <String,Object?>{
      ...widget.data,
      'paper':Theme.of(context).scaffoldBackgroundColor.toARGB32(),
      'accent':Theme.of(context).colorScheme.primary.toARGB32(),
      'dark':Theme.of(context).brightness == Brightness.dark,
      'maxControlHeight':MediaQuery.sizeOf(context).height * .34,
      'inset':MediaQuery.viewPaddingOf(context).bottom + widget.inset,
      'books':[for (var i=0;i<_visible.length;i++) _item(_visible[i],_keys[i],_visibleIndices[i])],
    };
    try {
      final image=await channel.invokeMethod<Uint8List>('snapshot',payload);
      if(mounted&&channel==_bridge&&image!=null)setState(()=>_routeImage=image);
    } on MissingPluginException {
      if (mounted && _bridge == channel) rethrow;
    }
  }

  void _created(int id) {
    if (!mounted) return;
    _bridge?.setMethodCallHandler(null);
    final channel = MethodChannel('venera/catalog/$id');
    _bridge = channel;
    channel.setMethodCallHandler((call) async {
      if (!mounted || channel != _bridge || call.arguments is! Map) return null;
      final args = call.arguments as Map;
      if (args['epoch'] != widget.data['epoch']) return null;
      if(call.method=='height' && widget.fitContent) {
        final raw=args['height'];
        if(raw is num && raw.isFinite && raw>0) {
          final next=raw.toDouble().clamp(44.0,MediaQuery.sizeOf(context).height * .34).ceilToDouble();
          if((next-_contentHeight).abs() > .5) setState(()=>_contentHeight=next);
        }
        return null;
      }
      final i = args['i'] as int? ?? -1;
      final key = args['key'] as String? ?? '';
      if (i < 0) return null;
      if (const ['cover','menu','open'].contains(call.method)) {
        if (i >= _visible.length || _keys[i] != key) return null;
        final book = _visible[i];
        if (_key(book) != key) return null;
        if (call.method == 'cover') {
          final provider = findImageProvider(book);
          if (provider == null) return null;
          return _sheetPreview(context,provider,timeout:const Duration(seconds:25));
        }
        if (ModalRoute.of(context)?.isCurrent == false) return null;
        final tile = ComicTile(comic:book,forceBriefMode:true);
        if (call.method == 'open') { tile._onTap(); } else { tile.onLongPress(context); }
      } else {
        if(ModalRoute.of(context)?.isCurrent == false) return null;
        widget.command(call.method,args['row'] as int? ?? -1,i,key);
      }
      return null;
    });
    _update();
  }

  @override
  Widget build(BuildContext context) {
    final view = UiKitView(
    viewType:'venera/glass',creationParams:const {'kind':'catalog'},
    creationParamsCodec:const StandardMessageCodec(),onPlatformViewCreated:_created,
    gestureRecognizers:<Factory<OneSequenceGestureRecognizer>>{
      Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
    },
    );
    final content=GlassRouteSnapshot(image:_routeImage,child:view);
    return widget.fitContent ? SizedBox(height:_contentHeight,child:content) : content;
  }
}
