part of 'components.dart';

/// Revisions are scoped by source AND book, so retrying one failed cover cannot
/// invalidate another source's same-numbered book or all thumbnails at once.
final _manualCoverRevisions = <String, ValueNotifier<int>>{};
String _coverIdentity(Comic comic) => '${comic.sourceKey}\u0000${comic.id}';
ValueNotifier<int> _coverRevision(Comic comic) => _manualCoverRevisions.putIfAbsent(
  _coverIdentity(comic), () => ValueNotifier(0));
String? _manualCoverUrl(Comic comic) {
  final saved = appdata.implicitData['manualCoverOverrides'];
  final value = saved is Map ? saved[_coverIdentity(comic)] : null;
  return value is String && value.startsWith('http') ? value : null;
}

/// Explicit user action: discard cached bytes, failed decoded image, re-query
/// metadata, then rebuild only this title's images. Never delete source data.
Future<void> refreshComicCover(Comic comic) async {
  final previous = findImageProvider(comic);
  if (previous is CachedImageProvider) {
    await previous.refresh();
  } else {
    await previous?.evict();
  }
  final source = ComicSource.find(comic.sourceKey);
  if (source?.loadComicInfo != null && comic.sourceKey != 'local') {
    final res = await source!.loadComicInfo!(comic.id);
    if (res.error) throw StateError(res.errorMessage ?? '刷新封面失败');
    final cover = res.data.cover;
    if (cover.isNotEmpty && cover.startsWith('http')) {
      final raw = appdata.implicitData['manualCoverOverrides'];
      final updates = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      updates[_coverIdentity(comic)] = cover;
      appdata.implicitData['manualCoverOverrides'] = updates;
      await appdata.writeImplicitData();
      await CachedImageProvider(cover, sourceKey:comic.sourceKey,cid:comic.id).refresh();
    }
  }
  final revision = _coverRevision(comic);
  revision.value++;
}
