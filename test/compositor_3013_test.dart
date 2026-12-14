import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/comment_presentation.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/app_page_route.dart';
import 'package:venera/foundation/image_provider/comment_avatar.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/utils/translations.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(()async{await AppTranslation.init();});
  tearDown((){debugDefaultTargetPlatformOverride=null;});
  setUp(()async{
    appdata.settings['language']='en-US';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemGlass.bridge,(call)async=>call.method=='supportsGlass'?true:null);
    await SystemGlass.initialize();
  });
  test('production widgets contain no embedded UIKit compositor overlay',(){
    for(final file in ['native_glass.dart','native_catalog.dart','native_tab_bar.dart']){
      final source=File('lib/components/$file').readAsStringSync();
      expect(source, isNot(contains('UiKitView(')),reason:file);
      expect(source,isNot(contains('Offstage(offstage:moving')),reason:file);
    }
    expect(SystemGlass.platformViewsEnabled,isFalse);
  });
  test('external avatars are normalized without invoking comic thumbnail hooks',(){
    expect(normalizeCommentAvatar('//thirdqq.qlogo.cn/g?b=oidb&amp;k=abc'),'https://thirdqq.qlogo.cn/g?b=oidb&k=abc');
    expect(normalizeCommentAvatar('https:///thirdqq.qlogo.cn/a'),'https://thirdqq.qlogo.cn/a');
    expect(normalizeCommentAvatar('http://manhua.acimg.cn/a'),'https://manhua.acimg.cn/a');
    expect(normalizeCommentAvatar('file:///private/file'),isNull);
    expect(normalizeCommentAvatar('https://u:p@host/a'),isNull);
    final source=File('lib/foundation/image_provider/comment_avatar.dart').readAsStringSync();
    expect(source,isNot(contains('getThumbnailLoadingConfig')));
  });
  iosTestWidgets('one editable input keeps focus through change, keyboard inset, scroll and resume',(tester)async{
    final controller=TextEditingController();final focus=FocusNode();var value='';late StateSetter update;
    await tester.pumpWidget(MaterialApp(home:StatefulBuilder(builder:(context,set){update=set;return Scaffold(
      body:ListView(children:[LiquidTextField(controller:controller,focusNode:focus,
        decoration:const InputDecoration(hintText:'Search regression'),onChanged:(text){set(()=>value=text);}),
        Text(value),const SizedBox(height:1200)]));})));
    await tester.tap(find.byType(TextField));await tester.pump();
    await tester.enterText(find.byType(TextField),'Venera3013');await tester.pump();
    expect(focus.hasFocus,isTrue);expect(controller.text,'Venera3013');
    final state=tester.state<EditableTextState>(find.byType(EditableText));
    update((){});tester.view.viewInsets=const FakeViewPadding(bottom:300);await tester.pump();
    expect(tester.state<EditableTextState>(find.byType(EditableText)),same(state));
    expect(focus.hasFocus,isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);await tester.pump();
    await tester.drag(find.byType(ListView),const Offset(0,-80));await tester.pumpAndSettle();
    expect(controller.text,'Venera3013');expect(tester.takeException(),isNull);
    expect(find.byType(UiKitView),findsNothing);
    tester.view.resetViewInsets();await tester.pumpWidget(const SizedBox());controller.dispose();focus.dispose();
  });
  iosTestWidgets('source manager is opaque plain bounded rows; delete and reorder persist',(tester)async{
    final temp=Directory.systemTemp.createTempSync('source3013-');App.dataPath=temp.path;
    // Use the production synchronous atomic-write variant to keep real file
    // callbacks outside WidgetTest's fake async zone; row UI is unchanged.
    App.isBackgroundTask=true;
    appdata.settings['searchSources']=['a','b','c'];
    await tester.pumpWidget(const MaterialApp(home:SourceOrderSettings(title:'Sources',settingsIndex:'searchSources',
      pages:{'a':'First source','b':'Second source','c':'Third source','d':'Fourth source'})));
    await tester.pumpAndSettle();
    expect(find.byType(CompositedGlassButton),findsNothing);
    final first=find.byKey(const ValueKey('source-row:a'));final second=find.byKey(const ValueKey('source-row:b'));
    expect(tester.getRect(first).bottom,lessThanOrEqualTo(tester.getRect(second).top));
    final row=find.ancestor(of:find.text('First source'),matching:find.byKey(const ValueKey('source-row:a')));
    await tester.tap(find.descendant(of:row,matching:find.byIcon(Icons.delete_outline)));await tester.pumpAndSettle();
    expect(appdata.settings['searchSources'],['b','c']);
    final reorder=tester.widget<ReorderableListView>(find.byType(ReorderableListView));reorder.onReorder!(0,2);await tester.pumpAndSettle();
    expect(appdata.settings['searchSources'],['c','b']);expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox());await tester.pump();
    await appdata.saveData(false);
    final stored=jsonDecode(File('${temp.path}/appdata.json').readAsStringSync());
    expect(stored['settings']['searchSources'],['c','b']);
    temp.deleteSync(recursive:true);App.isBackgroundTask=false;
  });
  iosTestWidgets('glass-looking controls remain painted during real back drag without platform views',(tester)async{
    debugDefaultTargetPlatformOverride=TargetPlatform.iOS;await SystemGlass.initialize();
    final nav=GlobalKey<NavigatorState>();final boundary=GlobalKey();
    await tester.pumpWidget(MaterialApp(navigatorKey:nav,home:const Scaffold(body:Text('base'))));
    nav.currentState!.push(AppPageRoute(builder:(context)=>Scaffold(body:RepaintBoundary(key:boundary,
      child:ListView(children:[SystemGlass.button(context,'Retained control',(){}),
        const SizedBox(height:20),SystemGlass.button(context,'Second control',(){}),const SizedBox(height:1000)])))));
    await tester.pumpAndSettle();
    final gesture=await tester.startGesture(const Offset(2,200));await gesture.moveBy(const Offset(180,0));await tester.pump(const Duration(milliseconds:80));
    expect(find.text('Retained control'),findsOneWidget);expect(find.byType(UiKitView),findsNothing);
    final render=boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(()async{
      final image=await render.toImage(pixelRatio:1);final bytes=await image.toByteData(format:ui.ImageByteFormat.rawRgba);
      expect(bytes!.lengthInBytes,greaterThan(100));image.dispose();
    });
    await gesture.cancel();await tester.pumpAndSettle();expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox());debugDefaultTargetPlatformOverride=null;
  });
  iosTestWidgets('comment cards and reply targets are ordinary material',(tester)async{
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:CommentPresentation(comment:
      Comment.fromJson({'userName':'Reader','content':'Body','score':54,'replyCount':2,
        'replyPreview':{'userName':'Reply','content':'Reply body'}}),onReply:(){}))));await tester.pumpAndSettle();
    expect(find.byType(VeneraGlass),findsNothing);expect(find.byType(CompositedGlassButton),findsNothing);
    expect(find.text('Reply body'),findsOneWidget);expect(tester.takeException(),isNull);
  });
}

void iosTestWidgets(String description,Future<void> Function(WidgetTester) body){
  testWidgets(description,(tester)async{
    debugDefaultTargetPlatformOverride=TargetPlatform.iOS;
    await SystemGlass.initialize();
    try {await body(tester);}
    finally {
      await tester.pumpWidget(const SizedBox());
      tester.view.resetViewInsets();
      debugDefaultTargetPlatformOverride=null;App.isBackgroundTask=false;
    }
  },timeout:const Timeout(Duration(minutes:1)));
}
