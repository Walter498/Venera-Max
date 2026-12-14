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
dest('ios/Runner/AppDelegate.swift',read('ios/Runner/NativeGlass.swift')+'\n'+core+`
@main @objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var probeRegistrar: FlutterPluginRegistrar?
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let messenger = engineBridge.applicationRegistrar.messenger()
    ${reg}
    probeRegistrar = engineBridge.pluginRegistry.registrar(forPlugin: "Evidence")
    FlutterMethodChannel(name:"venera/method_channel",binaryMessenger:messenger).setMethodCallHandler { [weak self] call, result in
      if call.method == "supportsGlass" { result(true); return }
      if call.method == "glassSheet", #available(iOS 26.0,*), let parent = self?.probeRegistrar?.viewController {
        GlassSheetHost.show(call.arguments as! [String:Any], on:parent, result:result); return
      }
      result(FlutterMethodNotImplemented)
    }
  }
}
`);
const parts=['navigation_bar','native_tab_bar','native_glass','ios_design','effects'];
for (const p of parts) dest('lib/'+p+'.dart',read('lib/components/'+p+'.dart'));
const route=read('lib/foundation/app_page_route.dart').replace(/^import 'package:venera\/foundation\/app.*$/gm,'');
dest('lib/route.dart',"import 'components.dart' show App, appdata;\n"+route);
dest('lib/components.dart',read('lib/components/components.dart').split("import 'package:flutter_slidable")[0]+`
import 'route.dart';
${parts.map(p=>`part '${p}.dart';`).join('\n')}
const changePoint=600.0, changePoint2=1000.0;
const _fastAnimationDuration=Duration(milliseconds:180);
class App {
  static const isIOS=true, isAndroid=false, isMobile=true;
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
    return ListView(padding:const EdgeInsets.all(18),children:[
      VeneraSegmentedControl(labels:const ['首页','更新','排行'],selectedIndex:0,onChanged:(i)=>mark('segment:$i')),
      const SizedBox(height:16),Text('页面 $i',style:Theme.of(context).textTheme.headlineMedium),const SizedBox(height:16),
      SystemGlass.button(context,'收藏',()=>mark('favorite'),symbol:'bookmark',hold:()async{
        mark('hold');
        final v=await SystemGlass.bridge.invokeMethod<int>('glassSheet',{'title':'漫画操作','close':'关闭','entries':[{'text':'阅读','primary':true},{'text':'收藏'},{'text':'下载'},{'text':'移除','destructive':true}]});
        mark('result:$v');
      }),const SizedBox(height:16),
      SystemGlass.layer(TextButton(onPressed:()=>mark('through'),child:const Text('详情'))),
      SystemGlass.slider(min:0,max:10,value:5,divisions:10,onChanged:(v)=>mark('slide:$v')),
      for(int n=0;n<14;n++) ListTile(title:Text('第 \${n+1} 话')),
    ]);
  }
}`);
run('flutter',['build','ios','--simulator','--debug'],root);
