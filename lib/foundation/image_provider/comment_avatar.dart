import 'dart:ui' show ImmutableBuffer,ImageDescriptor;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:venera/foundation/cache_manager.dart';
import 'package:venera/foundation/image_provider/base_image_provider.dart';
import 'package:venera/network/app_dio.dart';

/// An avatar is not a comic cover. In particular a Tencent avatar embedded in
/// another source's comments must never be passed through that source's
/// thumbnail URL rewriting, image decryption or client-certificate hooks.
String? normalizeCommentAvatar(String? value){
  if(value==null||value.trim().isEmpty)return null;
  var text=value.trim().replaceAll('&amp;','&');
  if(text.startsWith('//'))text='https:$text';
  text=text.replaceFirst(RegExp(r'^https?:///+'),'https://');
  final uri=Uri.tryParse(text);
  if(uri==null||!['http','https'].contains(uri.scheme)||uri.host.isEmpty||uri.userInfo.isNotEmpty)return null;
  if(uri.scheme=='http'&&(uri.host.endsWith('.qlogo.cn')||uri.host.endsWith('.acimg.cn'))){
    text=uri.replace(scheme:'https').toString();
  }
  return text;
}

class CommentAvatarProvider extends BaseImageProvider<CommentAvatarProvider> {
  const CommentAvatarProvider(this.url);
  final String url;
  @override
  Future<CommentAvatarProvider> obtainKey(ImageConfiguration configuration)=>SynchronousFuture(this);
  @override
  String get key=>'comment-avatar-v2:$url';
  @override
  String get diskCacheKey=>key;
  @override
  Future<Uint8List> load(chunkEvents,checkStop) async {
    checkStop();
    final cache=await CacheManager().findCache(diskCacheKey);
    if(cache!=null){final data=await cache.readAsBytes();if(data.isNotEmpty)return data;}
    final uri=Uri.parse(url);
    final headers=<String,dynamic>{'User-Agent':'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148',
      'Accept':'image/avif,image/webp,image/*,*/*;q=0.8'};
    if(uri.host.endsWith('.qlogo.cn')||uri.host.endsWith('.acimg.cn'))headers['Referer']='https://ac.qq.com/';
    final client=AppDio(BaseOptions(responseType:ResponseType.bytes,headers:headers,
      connectTimeout:const Duration(seconds:15),receiveTimeout:const Duration(seconds:20)));
    try {
      final response=await client.get<List<int>>(url);
      checkStop();
      final body=response.data;
      if(body==null||body.isEmpty||body.length>4*1024*1024)throw StateError('Invalid avatar response');
      final data=Uint8List.fromList(body);
      // Decode before persisting so an HTML error page cannot become an avatar cache.
      final buffer=await ImmutableBuffer.fromUint8List(data);
      try {final descriptor=await ImageDescriptor.encoded(buffer);descriptor.dispose();}
      finally {buffer.dispose();}
      await CacheManager().writeCache(diskCacheKey,data);
      return data;
    } finally {client.close(force:true);}
  }
}
