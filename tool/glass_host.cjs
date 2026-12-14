// Build a simulator-only Flutter host with the production navigation, route,
// UI controls and platform views. No data services, accounts or network feeds.
const fs = require('fs'), cp = require('child_process'), path = require('path');
const read = p => fs.readFileSync(p, 'utf8');
const out = path.resolve('build/native-tab-evidence');
fs.mkdirSync(out, {recursive:true});
const root = path.resolve('build/glassprobe');
function run(cmd,args,cwd=process.cwd()) {
  return cp.execFileSync(cmd,args,{cwd,stdio:'inherit'});
}
run('flutter',['create','--platforms=ios','--org','local.venera','--project-name','glassprobe',root]);
const dest = (name, text) => fs.writeFileSync(path.join(root,name),text);
const project = 'ios/Runner.xcodeproj/project.pbxproj';
dest(project, read(path.join(root,project)).replace(/IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;/g,
  'IPHONEOS_DEPLOYMENT_TARGET = 15.1;'));
const delegate = read('ios/Runner/AppDelegate.swift');
const core = delegate.slice(delegate.indexOf('final class NativeTabBarFactory'), delegate.indexOf('/// Home-screen quick actions.'));
const reg = delegate.slice(delegate.indexOf('    NativeTabBarFactory.register'),delegate.indexOf('    ReadingWidgetBridge.register'));
dest('ios/Runner/AppDelegate.swift',read('ios/Runner/NativeChoices.swift')+'\n'+read('ios/Runner/NativeCatalog.swift')+'\n'+read('ios/Runner/NativeGlass.swift')+'\n'+core+`
@main @objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var probeRegistrar: FlutterPluginRegistrar?
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let messenger = engineBridge.applicationRegistrar.messenger()
    ${reg}
    probeRegistrar = engineBridge.pluginRegistry.registrar(forPlugin: "Evidence")
    FlutterMethodChannel(name:"venera/method_channel",binaryMessenger:messenger).setMethodCallHandler { [weak self] call, result in
      if call.method == "supportsGlass" { result(true); return }
      if call.method == "glassForm", #available(iOS 26.0,*), let parent = self?.probeRegistrar?.viewController {
        GlassFormHost.show(call.arguments as! [String:Any],on:parent,result:result);return
      }
      if call.method == "glassChoice", #available(iOS 26.0,*), let parent = self?.probeRegistrar?.viewController {
        GlassChoiceHost.show(call.arguments as! [String:Any],on:parent,result:result);return
      }
      if call.method == "glassSheet", #available(iOS 26.0,*), let parent = self?.probeRegistrar?.viewController {
        GlassSheetHost.show(call.arguments as! [String:Any], on:parent, result:result); return
      }
      result(FlutterMethodNotImplemented)
    }
  }
}
`);
const parts=['navigation_bar','native_tab_bar','native_glass','ios_design','effects'];
for (const p of parts) {
  let text=read('lib/components/'+p+'.dart');
  if(p==='native_glass')text=text.replace(/@immutable[\s\S]*?(?=abstract final class SystemGlass)/,'');
  dest('lib/'+p+'.dart',text);
}
const route=read('lib/foundation/app_page_route.dart').replace(/^import 'package:venera\/foundation\/app.*$/gm,'');
dest('lib/route.dart',"import 'components.dart' show App, appdata;\n"+route);
dest('lib/components.dart',read('lib/components/components.dart').split("import 'package:flutter_slidable")[0]+`
import 'route.dart';
${parts.map(p=>`part '${p}.dart';`).join('\n')}
const changePoint=600.0, changePoint2=1000.0;
const _fastAnimationDuration=Duration(milliseconds:180);
class App {
  static const isIOS=true, isAndroid=false, isMobile=true;
  static bool systemGlassAvailable=false;
  static GlobalKey<NavigatorState>? mainNavigatorKey;
}
class _Data { final settings=<String,dynamic>{}; }
final appdata=_Data();
class LauncherIconService { static final current=LauncherIconService(); String get inAppLogoAsset=>'probe.png'; }
extension Metrics on BuildContext {
  double get width=>MediaQuery.sizeOf(this).width;
  EdgeInsets get padding=>MediaQuery.paddingOf(this);
}
extension Spacing on Widget {
  Widget paddingTop(double n)=>Padding(padding:EdgeInsets.only(top:n),child:this);
  Widget paddingBottom(double n)=>Padding(padding:EdgeInsets.only(bottom:n),child:this);
  Widget paddingVertical(double n)=>Padding(padding:EdgeInsets.symmetric(vertical:n),child:this);
}
`);
const png = fs.readdirSync(path.join(root,'ios/Runner/Assets.xcassets/AppIcon.appiconset')).find(f=>f.endsWith('.png'));
fs.copyFileSync(path.join(root,'ios/Runner/Assets.xcassets/AppIcon.appiconset',png),path.join(root,'probe.png'));
dest('pubspec.yaml',read(path.join(root,'pubspec.yaml')).replace('  uses-material-design: true','  uses-material-design: true\n  assets: [probe.png]'));
dest('lib/main.dart',`import 'dart:io';
import 'package:flutter/material.dart';
import 'components.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart';
void mark(String s) => File('\${Directory.systemTemp.path}/events').writeAsStringSync('$s\\n',mode: FileMode.append);
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError=(e){mark('error:'+e.exceptionAsString()); FlutterError.presentError(e);};
  await SystemGlass.initialize();
  if (!SystemGlass.enabled) throw StateError('UIKit unavailable');
  final nav=GlobalKey<NavigatorState>(); App.mainNavigatorKey=nav;
  runApp(MaterialApp(debugShowCheckedModeBanner:false,theme:ThemeData.light(),darkTheme:ThemeData.dark(),home:Scaffold(body:NaviPane(
    navigatorKey:nav,observer:NaviObserver(),paneActions:[for(final i in [Icons.style_outlined,Icons.assignment_outlined,Icons.settings]) PaneActionEntry(label:'Tool',icon:i,onTap:()=>mark('tool'))],
    paneItems:[for(final l in ['首页','收藏','社区','分类']) PaneItemEntry(label:l,icon:Icons.home,activeIcon:Icons.home)],
    onPageChanged:(i)=>mark('selected:$i'),pageBuilder:(i)=>Page(i,key:ValueKey(i)),
  ))));
}
class Page extends StatelessWidget {
  const Page(this.i,{super.key}); final int i;
  @override Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_){if(context.mounted) mark('shown:$i');});
    if(i==3 || i==1) return CatalogFixture(libraries:i==1);
    return ListView(padding:const EdgeInsets.all(18),children:[
      VeneraSegmentedControl(labels:const ['首页','更新','排行'],selectedIndex:0,onChanged:(i)=>mark('segment:$i')),
      const SizedBox(height:16),Text('页面 $i',style:Theme.of(context).textTheme.headlineMedium),const SizedBox(height:16),
      SystemGlass.button(context,'收藏',()=>mark('favorite'),symbol:'bookmark',hold:()async{
        mark('hold');
        final v=await SystemGlass.bridge.invokeMethod<int>('glassSheet',{'title':'漫画操作','close':'关闭','entries':[{'text':'阅读','primary':true},{'text':'收藏'},{'text':'下载'},{'text':'移除','destructive':true}]});
        mark('result:$v');
      }),const SizedBox(height:16),
      TextButton(onPressed:()=>mark('through'),child:const Text('详情')),
      SystemGlass.slider(min:0,max:10,value:5,divisions:10,onChanged:(v)=>mark('slide:$v')),
      SystemGlass.strip(['换一换','查看更多'], -1,(i)=>mark('group:$i'),symbols:['shuffle','chevron.right'],stretch:true),
      for(int n=0;n<14;n++) ListTile(title:Text('第 \${n+1} 话')),
    ]);
  }
 }
class CatalogFixture extends StatefulWidget {
  const CatalogFixture({required this.libraries});
  final bool libraries;
  @override State<CatalogFixture> createState()=>FixtureState();
}
class FixtureState extends State<CatalogFixture> {
  MethodChannel? channel;
  int source = 0, choice = 0;
  bool expanded = false;
  void publish(){
    final data = widget.libraries ? {
      'screen':'libraries','title':'来源库','back':'返回','refresh':'刷新','add':'添加','edit':'编辑','delete':'删除',
      'rows':[for(int n=0;n<14;n++){'name':'我的漫画库 $n','host':'example.org','detail':'已安装 3 个来源','enabled':true,'id':'lib$n'}],
    } : {
      'sources':['栗子漫画','漫界猫','漫画人'],'source':source,'epoch':1,
      'rows':[{'title':'题材','labels':['全部','冒险','热血','格斗','武侠','魔幻','魔法','爱情','搞笑','生活','校园','悬疑'],'selected':[choice],'expanded':expanded},
        {'title':'地区','labels':['全部','国漫','日漫','韩漫'],'selected':[0]},
        {'title':'状态','labels':['全部','连载','完结'],'selected':[0]}],
      'books':[for(int n=0;n<40;n++){'key':'$source-$choice-$n','title':'分卷 $n','note':'第 $n 话'}],
      'summary':'已加载 40 本','inset':110.0,
    };
    channel?.invokeMethod<void>('snapshot',{...data,'dark':Theme.of(context).brightness==Brightness.dark});
  }
  void created(int id){
    channel = MethodChannel('venera/catalog/$id');
    channel!.setMethodCallHandler((call)async{
      if(!mounted)return null;
      if(call.method=='cover')return (await rootBundle.load('probe.png')).buffer.asUint8List();
      final i=call.arguments['i'] as int;
      mark(call.method+':$i');
      if(call.method=='filter')choice=i;
      if(call.method=='source')source=i;
      if(call.method=='expand')expanded=!expanded;
      publish();return null;
    });
    publish();
  }
  @override void dispose(){channel?.setMethodCallHandler(null);super.dispose();}
  @override Widget build(BuildContext context) => UiKitView(viewType:'venera/glass',
    creationParams:const {'kind':'catalog'},creationParamsCodec:const StandardMessageCodec(),
    gestureRecognizers:{Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new)},onPlatformViewCreated:created);
}
`);
run('flutter',['build' ,'ios','--simulator','--debug'],root);
