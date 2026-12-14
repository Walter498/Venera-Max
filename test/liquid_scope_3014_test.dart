import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/utils/translations.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(()async{await AppTranslation.init();});
  setUp((){appdata.settings['language']='en-US';});
  void ios(String name,Future<void> Function(WidgetTester) test){
    testWidgets(name,(tester)async{
      debugDefaultTargetPlatformOverride=TargetPlatform.iOS;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemGlass.bridge,
        (call)async=>call.method=='supportsGlass'?true:null);
      await SystemGlass.initialize();
      try {await test(tester);}finally{
        await tester.pumpWidget(const SizedBox());debugDefaultTargetPlatformOverride=null;
      }
    },timeout:const Timeout(Duration(minutes:1)));
  }
  ios('home/detail/search controls remain liquid; plain mode is not global',(tester)async{
    await tester.pumpWidget(MaterialApp(theme:ThemeData.dark(),home:Scaffold(body:Builder(builder:(context)=>Column(children:[
      SystemGlass.button(context,'Continue',(){}),const SizedBox(height:8),
      LiquidIconButton(icon:const Icon(Icons.search),onPressed:(){}),
      const SizedBox(height:8),const LiquidListTile(title:Text('Reader menu row')),
    ])))));
    await tester.pumpAndSettle();
    expect(find.byType(CompositedGlassButton),findsNWidgets(2));
    expect(find.byType(ControlGlassSurface),findsNWidgets(2));
    expect(find.byType(VeneraGlass),findsOneWidget);
    expect(find.byType(PlainUiScope),findsNothing);expect(find.byType(UiKitView),findsNothing);
    expect(tester.takeException(),isNull);
  });
  ios('top-right settings including narrow detail destinations stay ordinary',(tester)async{
    tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home:const SettingsPage()));await tester.pumpAndSettle();
    expect(find.byType(CompositedGlassButton),findsNothing);
    await tester.tap(find.byKey(const ValueKey('settings-category-0')));await tester.pumpAndSettle();
    expect(find.text('Theme Color'),findsOneWidget);
    expect(find.byType(CompositedGlassButton),findsNothing);
    expect(find.byType(ControlGlassSurface),findsNothing);
    expect(tester.takeException(),isNull);
  });
  ios('reusable reader rows become liquid only outside the settings scope',(tester)async{
    Widget content()=>const Column(children:[LiquidListTile(title:Text('Tap target')),
      LiquidTextButton(onPressed:null,child:Text('Action'))]);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:PlainUiScope(child:content()))));await tester.pumpAndSettle();
    expect(find.byType(VeneraGlass),findsNothing);expect(find.byType(CompositedGlassButton),findsNothing);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:GlassControlScope(enabled:false,child:content()))));
    await tester.pumpAndSettle();expect(find.byType(VeneraGlass),findsOneWidget);
    expect(find.byType(CompositedGlassButton),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  ios('3012 home arrangement restores source actions and collapsed local sections',(tester)async{
    tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;addTearDown(tester.view.reset);
    final actions=<String>[];final boundary=GlobalKey();
    await tester.pumpWidget(MaterialApp(theme:ThemeData.dark(),home:Scaffold(body:RepaintBoundary(key:boundary,
      child:NativeCatalog(data:const {'screen':'home','sources':['First','Second'],'source':0,'showSources':true,
        'searchLabel':'Search','sections':[{'id':'local','title':'Local','launch':true,'indices':[]},
          {'id':'source:0','title':'Recommended','indices':[],'actions':true} ]},books:const [],
        command:(op,row,index,key)=>actions.add('$op:$key'))))));
    await tester.pumpAndSettle();
    expect(find.byType(CompositedGlassButton),findsWidgets);
    expect(find.byType(UiKitView),findsNothing);
    await tester.tap(find.text('Local'));await tester.pump();expect(actions,contains('launch:local'));
    await tester.tap(find.text('Second'));await tester.pump();expect(actions,contains('source:Second'));
    expect(tester.takeException(),isNull);
    final render=boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(()async{
      final image=await render.toImage(pixelRatio:2);
      final png=await image.toByteData(format:ui.ImageByteFormat.png);image.dispose();
      final out=Directory('build/liquid-scope-3014');out.createSync(recursive:true);
      File('${out.path}/home-dark.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  });
}
