import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:venera/foundation/cache_manager.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/image_translation/rate_limiter.dart';
import 'package:venera/foundation/js_engine.dart';
import 'package:venera/foundation/consts.dart';
import 'package:venera/utils/translations.dart';
import 'package:venera/utils/file_type.dart';
import 'package:venera/utils/image.dart';
import 'package:venera/foundation/image_provider/avif_fallback.dart';

import 'app_dio.dart';

const _imageStreamIdleTimeout = Duration(seconds: 30);

bool isValidDownloadedImage(Uint8List data) =>
    data.length >= 100 && isValidThumbnail(data);

/// Fast container-level validation also rejects truncation with a valid header.
/// Full decoding still occurs in the reader. Never trust the URL extension.
bool isValidThumbnail(Uint8List data) {
  if (data.isEmpty) return false;
  final mime = detectFileType(data).mime;
  if (!mime.startsWith('image/')) return false;
  if (mime == 'image/jpeg') {
    if (data.length < 4) return false;
    // Some encoders append metadata/padding after EOI.
    for (var i = data.length - 2; i >= 2; i--) {
      if (data[i] == 0xff && data[i + 1] == 0xd9) return true;
    }
    return false;
  }
  int u32(int offset, [bool little = false]) => ByteData.sublistView(data)
      .getUint32(offset, little ? Endian.little : Endian.big);
  if (mime == 'image/webp') {
    return data.length >= 12 && u32(4, true) + 8 == data.length;
  }
  if (mime == 'image/png') {
    if (data.length < 33) return false;
    var cursor = 8;
    var imageData = false;
    while (cursor + 12 <= data.length) {
      final size = u32(cursor);
      if (size > data.length - cursor - 12) return false;
      final type = String.fromCharCodes(data.sublist(cursor + 4, cursor + 8));
      if (cursor == 8 && (type != 'IHDR' || size != 13)) return false;
      if (type == 'IDAT') imageData = true;
      if (type == 'IEND') return imageData && size == 0;
      cursor += size + 12;
    }
    return false;
  }
  if (mime == 'image/gif') return data.length >= 14 && data.last == 0x3b;
  return true;
}

Future<String?> _refreshComicPageUrl(
  String sourceKey, String cid, String eid, String imageKey) async => null;

// Dynamic runCode results own native references, independently of the source.
// Collect before freeing: aliases/cycles and wrappers reused by the next config
// must not cause a double free or invalidate a still-live replacement.
class _ImageConfigOwner {
  Set<JSInvokable> _handles = HashSet<JSInvokable>.identity();

  void replace(Object? value) {
    final next = HashSet<JSInvokable>.identity();
    final visited = HashSet<Object>.identity();
    void visit(Object? node) {
      if (node == null || !visited.add(node)) return;
      if (node is JSInvokable) {
        next.add(node);
      } else if (node is Map) {
        for (final entry in node.entries) {
          visit(entry.key);
          visit(entry.value);
        }
      } else if (node is List) {
        for (final item in node) {
          visit(item);
        }
      }
    }
    visit(value);
    final previous = _handles;
    _handles = next;
    for (final handle in previous) {
      // Config exports are exclusively owned by this task. The bridge may
      // add nested Promise reference counts, so end ownership explicitly.
      if (!next.contains(handle)) handle.destroy();
    }
  }

  void retain(Object? value) => replace([value, ..._handles]);

  void dispose() => replace(null);
}

// Per-call seam, never global: tests run the real downloader/retry/finally with
// real QJS handles, replacing only disk, transport and retry sleeps.
class _ImageTaskHooks {
  final Future<Map<String, dynamic>> Function() config;
  final Future<Response<ResponseBody>> Function(Map<String, dynamic>) request;
  final Future<void> Function(List<int>) write;
  final Future<Uint8List> Function(Uint8List, dynamic)? modify;

  const _ImageTaskHooks(this.config, this.request, this.write, this.modify);
}

abstract class ImageDownloader {
  static const thumbnailCacheDuration = Duration(days: 90);

  /// Disk cache key for a thumbnail/cover. Callers that may need to evict a
  /// corrupted entry must build the key through this, not by hand: a key that
  /// differs from the one used to write makes eviction a no-op, and bad bytes
  /// then survive forever because [loadThumbnail] serves the cache first.
  static String thumbnailCacheKey(
    String url,
    String? sourceKey, [
    String? cid,
  ]) => "$url@$sourceKey${cid != null ? '@$cid' : ''}";

  /// Disk cache key for a comic page. Same contract as [thumbnailCacheKey].
  /// Deliberately excludes resize/translation state: those change the provider
  /// identity, not the bytes stored on disk.
  static String imageCacheKey(
    String imageKey,
    String? sourceKey,
    String cid,
    String eid,
  ) => "$imageKey@$sourceKey@$cid@$eid";

  static Stream<ImageDownloadProgress> loadThumbnail(
    String url,
    String? sourceKey, [
    String? cid,
  ]) => _loadThumbnail(url, sourceKey, cid);

  static Stream<ImageDownloadProgress> _loadThumbnail(
    String url,
    String? sourceKey,
    String? cid, [
    _ImageTaskHooks? hooks,
  ]) async* {
    // Apply AVIF fallback if this URL previously failed to decode.
    url = AvifFallbackRegistry.instance.applyFallback(url);

    // A locally stored cover (a collection's custom cover, or one borrowed from
    // a downloaded member) can't go through the HTTP client: it rejects the
    // file scheme, which failed the whole download task (#206).
    if (url.startsWith('file://')) {
      var file = File(url.substring(7));
      if (!await file.exists()) {
        throw "Cover file not found".tl;
      }
      var data = await file.readAsBytes();
      if (!isValidThumbnail(data)) throw 'Invalid cover image'.tl;
      yield ImageDownloadProgress(
        currentBytes: data.length,
        totalBytes: data.length,
        imageBytes: data,
      );
      return;
    }

    final cacheKey = thumbnailCacheKey(url, sourceKey, cid);
    final cache = hooks == null
        ? await CacheManager().findCache(cacheKey)
        : null;

    if (cache != null) {
      var data = await cache.readAsBytes();
      if (isValidThumbnail(data)) {
        yield ImageDownloadProgress(currentBytes: data.length,
          totalBytes: data.length, imageBytes: data);
        return;
      }
      await CacheManager().delete(cacheKey);
    }

    final owner = _ImageConfigOwner();
    try {
      var configs = <String, dynamic>{};
      if (hooks != null) {
        configs = await hooks.config();
      } else if (sourceKey != null) {
        var comicSource = ComicSource.find(sourceKey);
        configs =
            (await comicSource?.getThumbnailLoadingConfig?.call(url, cid)) ?? {};
      }
      owner.replace(configs);
      configs['headers'] ??= {};
      if (configs['headers']['user-agent'] == null &&
          configs['headers']['User-Agent'] == null) {
        configs['headers']['user-agent'] = webUA;
      }

      if (((configs['url'] as String?) ?? url).startsWith('cover.') &&
          sourceKey != null) {
        var comicSource = ComicSource.find(sourceKey);
        if (comicSource != null) {
          var comicInfo = await comicSource.loadComicInfo!(cid!);
          yield* loadThumbnail(comicInfo.data.cover, sourceKey);
          return;
        }
      }

      final dio = hooks == null
          ? AppDio(
              BaseOptions(
                headers: Map<String, dynamic>.from(configs['headers']),
                method: configs['method'] ?? 'GET',
                responseType: ResponseType.stream,
              ),
            )
          : null;

      String requestUrl = configs['url'] ?? url;
      if (requestUrl.startsWith('//')) {
        requestUrl = 'https:$requestUrl';
      }
      var req = hooks != null
          ? await hooks.request(configs)
          : await dio!.request<ResponseBody>(requestUrl, data: configs['data']);
      var stream = req.data?.stream ?? (throw "Error: Empty response body.");
      int? expectedBytes = req.data!.contentLength;
      if (expectedBytes == -1) {
        expectedBytes = null;
      }
      var buffer = <int>[];
      await for (var data in stream.timeout(_imageStreamIdleTimeout)) {
        buffer.addAll(data);
        if (expectedBytes != null) {
          yield ImageDownloadProgress(
            currentBytes: buffer.length,
            totalBytes: expectedBytes,
          );
        }
      }

      // Matches the comic-image path below: an async hook must be awaited, and an
      // unchecked return would cache a Future/JS object as if it were image bytes.
      if (expectedBytes != null && buffer.length != expectedBytes) {
        throw 'Incomplete image response';
      }
      if (configs['onResponse'] is JSInvokable) {
        dynamic result = (configs['onResponse'] as JSInvokable)([
          Uint8List.fromList(buffer),
        ]);
        if (result is Future) {
          result = await result;
        }
        if (result is List<int>) {
          buffer = result;
        } else {
          owner.retain(result);
          throw "Error: Invalid onResponse result.";
        }
      }

      if (!isValidThumbnail(Uint8List.fromList(buffer))) {
        throw 'Invalid cover image'.tl;
      }
      if (hooks != null) {
        await hooks.write(buffer);
      } else {
        await CacheManager().writeCache(cacheKey, buffer);
      }
      yield ImageDownloadProgress(
        currentBytes: buffer.length,
        totalBytes: buffer.length,
        imageBytes: Uint8List.fromList(buffer),
      );
    } catch (error) {
      // JavaScript can throw an object containing exported native callbacks.
      // Such exception graphs have the same ownership as returned configs.
      owner.retain(error);
      rethrow;
    } finally {
      owner.dispose();
    }
  }

  /// Uses production hook ownership, retries and stream cancellation; no IO.
  @visibleForTesting
  static Stream<ImageDownloadProgress> debugLoadImageTask({
    required Future<Map<String, dynamic>> Function() config,
    required Future<Response<ResponseBody>> Function(Map<String, dynamic>) request,
    required Future<void> Function(List<int>) write,
    Future<Uint8List> Function(Uint8List, dynamic)? modify,
    bool thumbnail = false,
  }) {
    final hooks = _ImageTaskHooks(config, request, write, modify);
    return thumbnail
        ? _loadThumbnail('https://fixture.invalid/image', null, null, hooks)
        : _loadComicImage('https://fixture.invalid/image', null, 'c', 'e',
            false, null, hooks);
  }

  static final _loadingImages =
      <String, _StreamWrapper<ImageDownloadProgress>>{};

  /// Cancel all loading images.
  static void cancelAllLoadingImages() {
    for (var wrapper in _loadingImages.values.toList()) {
      wrapper.cancel();
    }
    _loadingImages.clear();
  }

  /// Load a comic image from the network or cache.
  /// The function will prevent multiple requests for the same image.
  static Stream<ImageDownloadProgress> loadComicImage(
    String imageKey,
    String? sourceKey,
    String cid,
    String eid, {
    void Function(Duration? retryAfter)? onRateLimited,
  }) {
    final cacheKey = imageCacheKey(imageKey, sourceKey, cid, eid);
    return _shareComicImage(
      cacheKey,
      () => _loadComicImage(
        imageKey, sourceKey, cid, eid, false, onRateLimited,
      ),
    );
  }

  // Eager by contract: even a discarded stream prefetches into the disk cache.
  // Only actual listeners receive/buffer events; losing the last listener does
  // not abort work another reader may join. Explicit cancelAll is the stop API.
  static Stream<ImageDownloadProgress> _shareComicImage(
    String cacheKey,
    Stream<ImageDownloadProgress> Function() create,
  ) {
    final existing = _loadingImages[cacheKey];
    if (existing != null) return existing.stream;
    final wrapper = _StreamWrapper<ImageDownloadProgress>(
      create(),
      (closed) {
        if (identical(_loadingImages[cacheKey], closed)) {
          _loadingImages.remove(cacheKey);
        }
      },
      isReplayable: (progress) => progress.imageBytes != null,
    );
    _loadingImages[cacheKey] = wrapper;
    return wrapper.stream;
  }

  /// Exercises the production singleflight + wrapper without network or JS.
  @visibleForTesting
  static Stream<ImageDownloadProgress> debugShareComicImage(
    String cacheKey,
    Stream<ImageDownloadProgress> Function() create,
  ) => _shareComicImage(cacheKey, create);

  @visibleForTesting
  static int get debugLoadingImageCount => _loadingImages.length;

  @visibleForTesting
  static int get debugImageListenerCount => _loadingImages.values.fold(
    0, (count, wrapper) => count + wrapper.controllers.length,
  );

  static Stream<ImageDownloadProgress> loadComicImageUnwrapped(
    String imageKey,
    String? sourceKey,
    String cid,
    String eid, {
    bool forDownload = false,
  }) {
    return _loadComicImage(imageKey, sourceKey, cid, eid, forDownload);
  }

  static Stream<ImageDownloadProgress> _loadComicImage(
    String imageKey,
    String? sourceKey,
    String cid,
    String eid, [
    bool forDownload = false,
    void Function(Duration? retryAfter)? onRateLimited,
    _ImageTaskHooks? hooks,
  ]) async* {
    // Apply AVIF fallback if this URL previously failed to decode.
    imageKey = AvifFallbackRegistry.instance.applyFallback(imageKey);

    final cacheKey = imageCacheKey(imageKey, sourceKey, cid, eid);
    final cache = hooks == null
        ? await CacheManager().findCache(cacheKey)
        : null;

    if (cache != null) {
      var data = await cache.readAsBytes();
      yield ImageDownloadProgress(
        currentBytes: data.length,
        totalBytes: data.length,
        imageBytes: data,
      );
      // Page cache keys identify immutable source/chapter/page bytes. A cache
      // hit completes both reader and download requests; otherwise the eager
      // shared upstream would refresh after the decoder cancels at this yield.
      // Corrupt bytes are explicitly evicted by the image provider before retry.
      return;
    }

    Future<dynamic> Function()? onLoadFailed;

    final owner = _ImageConfigOwner();
    try {
      var configs = <String, dynamic>{};
      if (hooks != null) {
        configs = await hooks.config();
      } else if (sourceKey != null) {
        var comicSource = ComicSource.find(sourceKey);
        configs =
            (await comicSource!.getImageLoadingConfig?.call(
              imageKey,
              cid,
              eid,
            )) ??
            {};
      }
      owner.replace(configs);
      var retryLimit = 5;
      var netRetries = 3;
      // 泛用修復（栗子方案的推廣）：這次載入是否已經重新向源要過頁面清單。
      var refreshedPageList = false;
      while (true) {
        try {
          // 統一帶 UA：原本用 ??= ，只要源回傳的 headers 不是 null（例如回空 map
          // 或只帶自己的 header），UA 就補不上 → 下載內頁變成裸請求 → CDN 回
          // 403/404（閱讀走源 headers 所以正常）。這裡改成「缺 UA 就補」，
          // 讓閱讀與下載走完全相同的請求形狀。
          configs['headers'] ??= <String, dynamic>{};
          var headers = Map<String, dynamic>.from(configs['headers'] as Map);
          var hasUA = false;
          for (var key in headers.keys) {
            if (key.toString().toLowerCase() == 'user-agent') {
              hasUA = true;
              break;
            }
          }
          if (!hasUA) {
            headers['user-agent'] = webUA;
          }
          configs['headers'] = headers;

          if (configs['onLoadFailed'] is JSInvokable) {
            onLoadFailed = () async {
              dynamic result = (configs['onLoadFailed'] as JSInvokable)([]);
              if (result is Future) {
                result = await result;
              }
              return result;
            };
          }

          final dio = hooks == null
              ? AppDio(
                  BaseOptions(
                    headers: configs['headers'],
                    method: configs['method'] ?? 'GET',
                    responseType: ResponseType.stream,
                  ),
                )
              : null;

          var req = hooks != null
              ? await hooks.request(configs)
              : await dio!.request<ResponseBody>(
                  configs['url'] ?? imageKey, data: configs['data']);
          var stream = req.data?.stream ?? (throw "Error: Empty response body.");
          int? expectedBytes = req.data!.contentLength;
          if (expectedBytes == -1) {
            expectedBytes = null;
          }
          var buffer = <int>[];
          await for (var data in stream.timeout(_imageStreamIdleTimeout)) {
            buffer.addAll(data);
            yield ImageDownloadProgress(
              currentBytes: buffer.length,
              totalBytes: expectedBytes,
            );
          }

          if (expectedBytes != null && buffer.length != expectedBytes) {
            throw 'Incomplete image response';
          }
          if (configs['onResponse'] is JSInvokable) {
            dynamic result = (configs['onResponse'] as JSInvokable)([
              Uint8List.fromList(buffer),
            ]);
            if (result is Future) {
              result = await result;
            }
            if (result is List<int>) {
              buffer = result;
            } else {
              owner.retain(result);
              throw "Error: Invalid onResponse result.";
            }
          }

          Uint8List data;
          if (buffer is Uint8List) {
            data = buffer;
          } else {
            data = Uint8List.fromList(buffer);
            buffer.clear();
          }

          if (configs['modifyImage'] != null) {
            var newData = hooks?.modify != null
                ? await hooks!.modify!(data, configs['modifyImage'])
                : await modifyImageWithScript(data, configs['modifyImage']);
            data = newData;
          }

          if (!forDownload) {
            if (hooks != null) {
              await hooks.write(data);
            } else {
              await CacheManager().writeCache(cacheKey, data);
            }
          }
          yield ImageDownloadProgress(
            currentBytes: data.length,
            totalBytes: data.length,
            imageBytes: data,
          );
          return;
        } catch (e) {
          // Retain exports from every failed attempt, including intermediate
          // sync throws and Promise rejections that a retry would otherwise lose.
          owner.retain(e);
          // The source's own recovery hook takes priority over the generic
          // net-retry below: onLoadFailed is how a source re-signs / refreshes an
          // expired image URL, which typically surfaces as a 403/401 (a
          // clientError). Letting the classifier fast-fail those before the hook
          // ran would silently break every source that relies on URL refresh, so
          // the hook gets first crack at ANY error — the original behavior.
          if (retryLimit >= 0 && onLoadFailed != null) {
            var newConfig = await onLoadFailed();
            onLoadFailed = null;
            // Adopt even invalid results before validation so nested ignored
            // callbacks returned by recovery are also released on exit.
            owner.replace(newConfig);
            if (newConfig is! Map<String, dynamic>) {
              rethrow;
            }
            configs = newConfig;
            retryLimit--;
            continue;
          }
          // A hook exists but its retry budget is spent: rethrow.
          if (onLoadFailed != null) {
            rethrow;
          }
          // No source-provided recovery: retry transient/rate-limited errors a
          // bounded number of times with backoff (429/503/网络抖动/5xx). This is
          // the only retry chance for sources without an onLoadFailed hook.
          var status = e is DioException ? e.response?.statusCode : null;
          var cls = status != null
              ? classifyStatus(status)
              : HttpErrorClass.transient;
          if ((cls == HttpErrorClass.rateLimited ||
                  cls == HttpErrorClass.transient) &&
              netRetries > 0) {
            netRetries--;
            Duration? ra;
            if (cls == HttpErrorClass.rateLimited) {
              ra = e is DioException
                  ? parseRetryAfter(e.response?.headers.value('retry-after'))
                  : null;
              onRateLimited?.call(ra);
            }
            if (hooks == null) {
              await Future.delayed(backoff(2 - netRetries, retryAfter: ra));
            }
            continue;
          }
          // 403/404 這類客戶端錯誤，多半是「源給的頁面清單過期」——例如舊版
          // 探測把 CDN 占位圖當真圖而高估頁數（栗子下載 404 的根因）。
          // 這裡給一次機會：重新向源要一次本章頁面清單，用新清單裡的同位置
          // URL 再試一次。只做一次，避免無限重試；不影響其他錯誤的快速失敗。
          if ((status == 403 || status == 404) &&
              !refreshedPageList &&
              sourceKey != null &&
              cid != null &&
              eid != null) {
            refreshedPageList = true;
            final refreshed = await _refreshComicPageUrl(
              sourceKey!,
              cid!,
              eid!,
              imageKey,
            );
            if (refreshed != null && refreshed != imageKey) {
              // 只換 URL，保留源原本的 headers / hooks
              configs = Map<String, dynamic>.from(configs)
                ..['url'] = refreshed;
              continue;
            }
          }
          // 4xx（非 429）或重试次数耗尽：重试无益，快速失败。
          rethrow;
        }
      }
    } catch (error) {
      // JavaScript can throw an object containing exported native callbacks.
      // Such exception graphs have the same ownership as returned configs.
      owner.retain(error);
      rethrow;
    } finally {
      owner.dispose();
    }
  }
}

/// A wrapper class for a stream that
/// allows multiple listeners to listen to the same stream.
class _StreamWrapper<T> {
  final Stream<T> _stream;
  final List<StreamController<T>> controllers = [];
  final void Function(_StreamWrapper<T> wrapper) onClosed;
  final bool Function(T data)? isReplayable;

  StreamSubscription<T>? _subscription;
  bool isClosed = false;
  bool _hasReplayableData = false;
  late T _replayableData;
  Object? _terminalError;
  StackTrace? _terminalStack;

  _StreamWrapper(this._stream, this.onClosed, {this.isReplayable}) {
    // Register in the singleflight map before even a synchronous source ends.
    // Still eager: discarding the returned stream starts disk prefetch.
    scheduleMicrotask(_listen);
  }

  void _listen() {
    if (isClosed) return;
    _subscription = _stream.listen(
      (data) {
        if (isClosed) return;
        if (isReplayable?.call(data) ?? false) {
          _replayableData = data;
          _hasReplayableData = true;
        }
        for (final controller in controllers) {
          controller.add(data);
        }
      },
      onError: (Object error, StackTrace stack) {
        if (isClosed) return;
        // One terminal error, never an unbounded progress/error history.
        _terminalError = error;
        _terminalStack = stack;
        for (final controller in controllers) {
          controller.addError(error, stack);
        }
        _finish();
      },
      onDone: _finish,
      cancelOnError: true,
    );
  }

  void _finish() {
    if (isClosed) return;
    isClosed = true;
    _subscription = null;
    for (final controller in controllers) {
      unawaited(controller.close());
    }
    controllers.clear();
    onClosed(this);
  }

  Stream<T> get stream {
    late final StreamController<T> controller;
    controller = StreamController<T>(
      onListen: () {
        // A getter call is NOT a consumer. In particular, prefetch must never
        // create a permanently unlistened controller buffering every chunk.
        if (!isClosed) controllers.add(controller);
        if (_hasReplayableData) controller.add(_replayableData);
        if (isClosed) {
          if (_terminalError != null) {
            controller.addError(_terminalError!, _terminalStack);
          }
          unawaited(controller.close());
        }
      },
      onCancel: () {
        controllers.remove(controller);
        // Intentionally keep the eager upstream alive to finish disk prefetch.
      },
    );
    return controller.stream;
  }

  void cancel() {
    if (isClosed) return;
    final subscription = _subscription;
    _finish();
    if (subscription != null) unawaited(subscription.cancel());
  }
}

class ImageDownloadProgress {
  final int currentBytes;

  final int? totalBytes;

  final Uint8List? imageBytes;

  const ImageDownloadProgress({
    required this.currentBytes,
    required this.totalBytes,
    this.imageBytes,
  });
}
