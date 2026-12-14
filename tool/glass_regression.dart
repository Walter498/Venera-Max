// Isolated runtime host for production components; never included in release main.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:venera/components/components.dart';
import 'package:venera/components/comment_presentation.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/app_page_route.dart';
import 'package:venera/foundation/app_typeface.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/local.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/pages/reader/reader_chrome.dart';
import 'package:venera/utils/translations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await App.init();await appdata.init();await AppTranslation.init();
  appdata.settings['language']='zh-CN';
  appdata.settings['searchSources']=['a','b','c'];
  LocalManager().path='${App.dataPath}/comics';
  await SystemGlass.initialize();
  FlutterError.onError=(details){
    File('${App.dataPath}/regression-errors.txt').writeAsStringSync('${details.exceptionAsString()}\n',mode:FileMode.append);
    FlutterError.presentError(details);
  };
  runApp(const RegressionHost());
}
class RegressionHost extends StatefulWidget {
  const RegressionHost({super.key});
  @override
  State<RegressionHost> createState()=>_RegressionHostState();
}
class _RegressionHostState extends State<RegressionHost> {
  @override
  void initState(){super.initState();App.registerForceRebuild((){if(mounted)setState((){});});}
  @override
  Widget build(BuildContext context)=>MaterialApp(
    navigatorKey:App.rootNavigatorKey,debugShowCheckedModeBanner:false,
    theme:ThemeData(brightness:Brightness.dark,fontFamily:AppTypeface.family,
      scaffoldBackgroundColor:const Color(0xff111318),useMaterial3:true),
    home:const RegressionPage(),
  );
}
class RegressionPage extends StatefulWidget {
  const RegressionPage({super.key});
  @override
  State<RegressionPage> createState()=>_RegressionPageState();
}
class _RegressionPageState extends State<RegressionPage> {
  final input=TextEditingController();
  final focus=FocusNode();
  String text='';String result='';bool toggle=false;
  @override
  void dispose(){input.dispose();focus.dispose();super.dispose();}
  Future<void> font() async {
    try {
      final file=File('${App.dataPath}/fixture.ttf');
      await AppTypeface.importBytes(await file.readAsBytes(),'Fixture.ttf');
      if(mounted)setState(()=>result='FONT OK ${AppTypeface.selected}');
    }catch(error){if(mounted)setState(()=>result='FONT ERROR $error');}
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:Appbar(title:const Text('3012交互回归')),
    body:ListView(padding:const EdgeInsets.all(12),children:[
      LiquidTextField(controller:input,focusNode:focus,
        decoration:const InputDecoration(hintText:'搜索回归'),
        textInputAction:TextInputAction.search,onChanged:(value)=>setState(()=>text=value),
        onSubmitted:(value)=>setState(()=>result='SUBMIT $value')),
      Text('输入结果 $text'),Text(result),
      SystemGlass.button(context,'详情回归',(){focus.unfocus();Navigator.of(context).push(AppPageRoute(builder:(_)=>const RegressionDetails()));}),
      const SizedBox(height:6),
      SystemGlass.button(context,'来源管理',(){focus.unfocus();Navigator.of(context).push(AppPageRoute(builder:(_)=>const SourceOrderSettings(
        title:'搜索源',settingsIndex:'searchSources',pages:{'a':'栗子漫画','b':'漫界猫（游客版）','c':'腾讯动漫','d':'漫画人'})));}),
      LiquidListTile(title:const Text('开关回归'),trailing:Switch(value:toggle,onChanged:(v)=>setState(()=>toggle=v))),
      SystemGlass.button(context,'外观回归',()=>Navigator.of(context).push(AppPageRoute(builder:(_)=>const AppSettings()))),
      SystemGlass.button(context,'导入测试字体',font),
      SystemGlass.button(context,'系统字体',()async{await AppTypeface.select('');if(mounted)setState(()=>result='SYSTEM OK');}),
      CommentPresentation(comment:Comment.fromJson({'id':'one','userName':'读者','content':'评论玻璃卡片','score':54,'replyCount':2,
        'replyPreview':{'userName':'回复者','content':'回复内容','time':'2026-12-14'}}),onReply:(){}),
    ]));
}
class RegressionDetails extends StatelessWidget {
  const RegressionDetails({super.key});
  @override
  Widget build(BuildContext context)=>Scaffold(appBar:Appbar(title:const Text('详情回归页')),
    body:Column(children:[
      SystemGlass.button(context,'保持可见',(){},symbol:'bookmark'),
      NativeGlassTools(showAll:true,actions:[for(var i=0;i<7;i++)NativeGlassAction('tool$i','工具$i','calendar',(){})]),
      Expanded(child:GlassControlScope(child:Stack(children:[
        ListView(children:[for(var i=0;i<4;i++)CommentPresentation(comment:Comment.fromJson({'userName':'评论$i','content':'章节正文与工具栏叠层回归','score':2}))]),
        Positioned(left:12,right:12,top:20,child:ReaderTopGlass(borderRadius:BorderRadius.circular(22),borderColor:Colors.white24,blurSigma:20,
          child:Row(children:[const Expanded(child:Text('阅读器工具栏')) ,MenuButton(entries:[MenuEntry(text:'关闭',onClick:(){})])]))),
        Positioned(left:12,right:12,bottom:20,child:ReaderBottomGlass(borderRadius:BorderRadius.circular(22),surfaceColor:Colors.black38,borderColor:Colors.white24,blurSigma:20,
          child:const SizedBox(height:86,child:Center(child:Text('系统  自动  章节  上一话  下一话'))))),
      ]))),
    ]));
}
