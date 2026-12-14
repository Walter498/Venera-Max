import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/js_engine.dart';
import 'package:venera/foundation/res.dart';
import 'package:venera/foundation/comments_controller.dart';
import 'package:venera/utils/translations.dart';

ComicSource bookSource(String key) => ComicSource(
  'Native fixture', key, null, null, null, null, const [], null,
  {'unifiedComments': {'type':'internal','default':'tencent','options':[
    {'value':'tencent','text':'腾讯'}, {'value':'manjiemao','text':'漫界猫'},
    {'value':'native','text':'本站原接口'}]}},
  null, null, null, null, null, '', '', '1.0.0', null, null, null, null,
  null, null, null, null, null, null, null, null, false, false, null, null,
  commentProviderSetting: 'unifiedComments',
  commentCapabilities: const CommentCapabilities(enabled:true),
  chapterCommentCapabilities: const CommentCapabilities(enabled:true),
  commentsOptionsLoader: (id, sub, page, reply, options) async {
    final raw = await JsEngine().runCode('ComicSource.sources[${jsonEncode(key)}].comic.loadCommentsWithOptions('
      '${jsonEncode(id)},${jsonEncode(sub)},$page,${jsonEncode(reply)},${jsonEncode(options)})');
    return Res((raw['comments'] as List).map((row)=>Comment.fromJson(row)).toList(),
      subData:raw['maxPage'],effectiveProvider:raw['effectiveProvider']);
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late ComicSource source;
  setUpAll(() async {
    root=Directory.systemTemp.createTempSync('book-providers-');
    App.dataPath=root.path;App.cachePath='${root.path}/cache';
    await appdata.init();await AppTranslation.init();await JsEngine().init();
    source=bookSource('native_fixture');ComicSourceManager().add(source);
    JsEngine().runCode('''
      ComicSource.sources.native_fixture={key:'native_fixture',name:'Native fixture',settings:{},
        loadData:data_key=>sendMessage({method:'load_data',key:'native_fixture',data_key}),
        comic:{loadInfo:async()=>({title:'Example',chapters:{x:'第一话'}}),
          commentCapabilities:{enabled:true,sorts:[],canLoadReplies:true},
          loadComments:async(id,sub,page,reply)=>({comments:[{id:'native-'+id,content:reply||'original body',userName:'Original author'}],maxPage:1})}};
      void UnifiedSourceFacts.install('native_fixture');
    ''');
  });
  setUp(() {source.data.clear();});
  tearDownAll(() {JsEngine().dispose();root.deleteSync(recursive:true);});
  test('new books ignore the former source/global preference and default to Tencent',() {
    source.data['settings']={'unifiedComments':'manjiemao'};
    appdata.settings['chapterDateSourceV2']='lizi';
    expect(source.commentProviderFor('A'),'tencent');expect(source.chapterDateSourceFor('A'),'tencent');
    expect(source.commentProviderFor('B'),'tencent');expect(source.chapterDateSourceFor('B'),'tencent');
  });
  test('two comics retain different comment/date choices after source reload',() async {
    await source.setCommentProvider('manjiemao',comicId:'A');
    await source.setBookDateSource('A','lizi');
    await source.setBookDateSource('B','manjiemao');
    await source.setCommentProvider('native',comicId:'B');
    final restarted=bookSource('native_fixture');await restarted.loadData();
    expect(restarted.commentProviderFor('A'),'manjiemao');expect(restarted.chapterDateSourceFor('A'),'lizi');
    expect(restarted.commentProviderFor('B'),'native');expect(restarted.chapterDateSourceFor('B'),'manjiemao');
    expect(restarted.commentProviderFor('C'),'tencent');expect(restarted.chapterDateSourceFor('C'),'tencent');
    final other=bookSource('another_source');await other.loadData();
    expect(other.commentProviderFor('A'),'tencent');expect(other.chapterDateSourceFor('A'),'tencent');
  });
  test('A selection does not invalidate B comment session',() async {
    final beforeB=source.commentScopeRevisionFor('B');
    await source.setCommentProvider('manjiemao',comicId:'A');
    expect(source.commentScopeRevisionFor('B'),beforeB);
    expect(source.commentScopeRevisionFor('A'),isNot(source.commentScopeRevisionFor('B')));
  });
  test('native source comments and observed replies reach original callback',() async {
    await source.setCommentProvider('native',comicId:'A');
    final page=await source.loadCommentPage('A',null,1,null);
    expect(page.error,false,reason:page.errorMessage);expect(page.effectiveProvider,'native');
    expect(page.data.single.id,'native-A');expect(page.data.single.content,'original body');
    final reply=await source.loadCommentPage('A',null,2,'observed-native-reply');
    expect(reply.data.single.content,'observed-native-reply');
    expect(source.commentProviderFor('B'),'tencent');
  });
  test('failed persistence rolls back only this book',() async {
    await source.setCommentProvider('native',comicId:'B');
    final old=App.dataPath;
    final blocked=File('${root.path}/blocked')..writeAsStringSync('not a directory');
    App.dataPath=blocked.path;
    try {await expectLater(source.setBookDateSource('A','lizi'),throwsA(isA<FileSystemException>()));}
    finally {App.dataPath=old;}
    expect(source.chapterDateSourceFor('A'),'tencent');expect(source.commentProviderFor('B'),'native');
  });
  testWidgets('book selector changes only its supplied comicId',(tester) async {
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:CommentProviderSelector(source:source,comicId:'A'))));
    await tester.pumpAndSettle();await tester.tap(find.byType(PopupMenuButton<String>));await tester.pumpAndSettle();
    await tester.tap(find.textContaining('本站原接口'));await tester.pumpAndSettle();
    // Pump the binding's fake queue between real file operations, then
    // verify the same record from a fresh source before disposing the fixture.
    final disk = bookSource('native_fixture');
    for (var i = 0; i < 60; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 25));
        await disk.loadData();
      });
      await tester.pump(const Duration(milliseconds: 25));
      if (disk.commentProviderFor('A') == 'native') break;
    }
    await tester.pumpAndSettle();
    expect(disk.commentProviderFor('A'), 'native');
    expect(source.commentProviderFor('A'),'native');expect(source.commentProviderFor('B'),'tencent');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
