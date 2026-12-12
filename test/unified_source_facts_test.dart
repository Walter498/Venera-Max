import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/chapter_metadata.dart';
import 'package:venera/foundation/js_engine.dart';
import 'package:venera/components/chapter_date_source_button.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('three date stores merge without losing other providers and never persist likes', () {
    final a=ChapterMetadata.fromJson({'manjiemaoUpdateTime':'2026-12-01','liziUpdateTime':'2026-11-30'});
    final b=a.merge(const ChapterMetadata(tencentUpdateTime:'2026-12-02',likesCount:31,likesSource:'tencent'));
    expect(b.manjiemaoUpdateTime,'2026-12-01');expect(b.liziUpdateTime,'2026-11-30');
    expect(b.tencentUpdateTime,'2026-12-02');expect(b.likesCount,31);
    final stored=b.toJson(includeLikes:false);
    expect(stored.containsKey('likesCount'),false);expect(stored.containsKey('likesSource'),false);
    final round=ChapterMetadata.fromJson(stored);expect(round.tencentUpdateTime,'2026-12-02');
    expect(round.manjiemaoUpdateTime,'2026-12-01');expect(round.liziUpdateTime,'2026-11-30');
  });
  testWidgets('date chooser has exactly three providers and changes only on selection',(tester) async {
    var selected='tencent';late StateSetter change;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(builder:(context,setState){
      change=setState;return ChapterDateSourceButton(value:selected,onChanged:(value)=>change(()=>selected=value));
    }))));
    await tester.tap(find.byKey(const ValueKey('chapter-date-source')));await tester.pumpAndSettle();
    expect(find.byType(CheckedPopupMenuItem<String>),findsNWidgets(3));
    expect(find.text('漫界猫日期'),findsOneWidget);
    await tester.tap(find.text('漫界猫日期'));await tester.pumpAndSettle();expect(selected,'manjiemao');
    change((){});await tester.pumpAndSettle();expect(selected,'manjiemao');
  });
  test('production QuickJS loads shared providers and does not reset explicit settings',() async {
    final root=Directory.systemTemp.createTempSync('unified-source-facts-');
    App.dataPath=root.path;App.cachePath='${root.path}/cache';
    await appdata.init();await JsEngine().init();
    try {
      expect(JsEngine().runCode('typeof UnifiedSourceFacts.install'),'function');
      expect(JsEngine().runCode("UnifiedSourceFacts.chapterIdentity('五十六：交锋 下').identity"),
          JsEngine().runCode("UnifiedSourceFacts.chapterIdentity('第56话 交锋（下）').identity"));
      expect(JsEngine().runCode("UnifiedSourceFacts.chapterIdentity('六十六话：命筹（中）').identity"),
          JsEngine().runCode("UnifiedSourceFacts.chapterIdentity('第66话 命筹 中').identity"));
      expect(JsEngine().runCode("UnifiedSourceFacts.chapterIdentity('第56话 交锋（上）').identity"),
          isNot(JsEngine().runCode("UnifiedSourceFacts.chapterIdentity('第56话 交锋（下）').identity")));
      JsEngine().runCode('''
        globalThis.__settings={unifiedComments:'manjiemao'};
        globalThis.__bookChoices={A:{comments:'manjiemao'},B:{comments:'tencent'}};
        ComicSource.sources.unified_fixture={key:'unified_fixture',settings:{},
          loadSetting:key=>__settings[key],loadData:key=>__bookChoices,
          comic:{loadInfo:async()=>({title:'Fixture',chapters:{x:'第一话'}})}};
        void UnifiedSourceFacts.install('unified_fixture');
      ''');
      expect(JsEngine().runCode('ComicSource.sources.unified_fixture.comic.commentProviderSetting'),'unifiedComments');
      expect(JsEngine().runCode('JSON.stringify(ComicSource.sources.unified_fixture.settings.unifiedComments.options.map(x=>x.value))'),'["tencent","manjiemao"]');
      expect(JsEngine().runCode('ComicSource.sources.unified_fixture.settings.unifiedComments.default'),'tencent');
      expect(JsEngine().runCode("UnifiedSourceFacts.capabilitiesFor('unified_fixture','A',true).enabled"),false);
      expect(JsEngine().runCode("UnifiedSourceFacts.capabilitiesFor('unified_fixture','B',true).enabled"),true);
      JsEngine().runCode("void UnifiedSourceFacts.install('unified_fixture');");
      expect(JsEngine().runCode('__settings.unifiedComments'),'manjiemao');
      JsEngine().runCode("__settings.unifiedComments='tencent';");
      expect(JsEngine().runCode("UnifiedSourceFacts.capabilitiesFor('unified_fixture','A',true).enabled"),false);
      expect(JsEngine().runCode("UnifiedSourceFacts.capabilitiesFor('unified_fixture','NEW',true).enabled"),true);
    } finally {JsEngine().dispose();await appdata.saveData(false);root.deleteSync(recursive:true);}
  });
}
