part of 'settings_page.dart';

/// Source visibility is independent from the order of Home's feature cards.
/// Unsupported sources remain visible here with an explanation.
class SourceDisplaySettings extends StatefulWidget {
  const SourceDisplaySettings({this.categories = false, super.key});
  final bool categories;
  @override
  State<SourceDisplaySettings> createState() => _SourceDisplaySettingsState();
}

class _SourceDisplaySettingsState extends State<SourceDisplaySettings> {
  String get prefix => widget.categories ? 'category' : 'home';
  String get storageKey => '${prefix}DisplaySources';
  String get configuredKey => '${prefix}DisplaySourcesConfigured';
  bool get configured => appdata.settings[configuredKey] == true ||
      ((appdata.settings[storageKey] as List?)?.isNotEmpty ?? false);
  List<ComicSource> get sources {
    final all = ComicSource.all().toList();
    final raw = appdata.settings[storageKey];
    final order = raw is List ? raw.whereType<String>().toList() : <String>[];
    all.sort((a, b) {
      final ai = order.indexOf(a.key), bi = order.indexOf(b.key);
      if (ai < 0 && bi < 0) return a.name.compareTo(b.name);
      return (ai < 0 ? 100000 : ai).compareTo(bi < 0 ? 100000 : bi);
    });
    return all;
  }
  bool supports(ComicSource source) => widget.categories
      ? source.categoryData != null && source.categoryComicsData != null
      : source.explorePages.isNotEmpty;
  List<String> get selected {
    if (!configured) return [for (final source in sources) if (supports(source)) source.key];
    final raw = appdata.settings[storageKey];
    return raw is List ? raw.whereType<String>().toList() : [];
  }
  @override
  void initState() {
    super.initState();
    ComicSourceManager().addListener(_changed);
  }
  @override
  void dispose() {
    ComicSourceManager().removeListener(_changed);
    super.dispose();
  }
  void _changed() { if (mounted) setState(() {}); }
  void save(List<String> keys, {bool explicit = true}) {
    appdata.settings[storageKey] = keys;
    appdata.settings[configuredKey] = explicit;
    appdata.saveData();
    setState(() {});
  }
  @override
  Widget build(BuildContext context) {
    final list = sources;
    final enabled = selected;
    return Scaffold(
      appBar: Appbar(title: Text((widget.categories ? 'Category sources' : 'Home sources').tl)),
      body: Column(children: [
        SwitchListTile(
          title: Text('Use all supported sources'.tl),
          subtitle: Text('Newly imported supported sources appear automatically'.tl),
          value: !configured,
          onChanged: (value) => save(value ? [] : enabled, explicit: !value),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text('Select sources and drag to change their order'.tl)),
        Expanded(child: list.isEmpty
          ? Center(child: Text('No sources installed'.tl))
          : ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: list.length,
            onReorder: (from, to) {
              if (to > from) to--;
              final reordered = List<ComicSource>.from(list);
              reordered.insert(to, reordered.removeAt(from));
              save([for (final source in reordered) if (enabled.contains(source.key)) source.key]);
            },
            itemBuilder: (context, index) {
              final source = list[index], supported = supports(source);
              return CheckboxListTile(
                key: ValueKey('source-display-${source.key}'),
                title: Text(source.name),
                subtitle: supported ? null : Text((widget.categories
                  ? 'This source does not provide category queries'
                  : 'This source does not provide a home feed').tl),
                value: supported && enabled.contains(source.key),
                onChanged: supported ? (value) {
                  final next = List<String>.from(enabled)..remove(source.key);
                  if (value == true) next.add(source.key);
                  save(next);
                } : null,
                secondary: ReorderableDragStartListener(index: index,
                  child: const Padding(padding: EdgeInsets.all(10), child: Icon(Icons.drag_handle))),
              );
            },
          )),
      ]),
    );
  }
}
