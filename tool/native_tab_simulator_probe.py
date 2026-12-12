"""Build the exact production UIKit container in a tiny simulator evidence host.
No Flutter/HTML imitation: source is extracted verbatim from AppDelegate.swift.
"""
import json,os,platform,plistlib,re,subprocess,time
from pathlib import Path
out=Path('build/native-tab-evidence');out.mkdir(parents=True,exist_ok=True)
s=Path('ios/Runner/AppDelegate.swift').read_text();a=s.index('@available(iOS 26.0, *)\nfinal class SystemNativeTabBarContainer');b=s.index('@available(iOS 26.0, *)\nfinal class SystemNativeTabBarView',a)
container=s[a:b]
HARNESS='''
import UIKit
@main final class ProbeApp: UIResponder, UIApplicationDelegate {
  var window: UIWindow?
  func application(_ app: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    let w=UIWindow(frame:UIScreen.main.bounds)
    let host=ProbeHost()
    w.rootViewController=host;w.makeKeyAndVisible();window=w
    return true
  }
}
final class ProbeHost: UIViewController {
  var shell: SystemNativeTabBarContainer!
  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemGroupedBackground
    let background=UIView();background.translatesAutoresizingMaskIntoConstraints=false
    background.backgroundColor = .systemTeal.withAlphaComponent(0.35)
    view.addSubview(background)
    NSLayoutConstraint.activate([background.leadingAnchor.constraint(equalTo:view.leadingAnchor),background.trailingAnchor.constraint(equalTo:view.trailingAnchor),background.bottomAnchor.constraint(equalTo:view.bottomAnchor),background.heightAnchor.constraint(equalToConstant:180)])
    let names=["首页","收藏","社区","分类"]
    let icons=["house","books.vertical","person.2","rectangle.grid.2x2"]
    let items=names.enumerated().map { i,title -> UITabBarItem in
      let item=UITabBarItem(title:title,image:UIImage(systemName:icons[i]),selectedImage:UIImage(systemName:icons[i]+".fill"));item.tag=i;return item
    }
    shell=SystemNativeTabBarContainer(frame:.zero,items:items,selected:1)
    shell.translatesAutoresizingMaskIntoConstraints=false;view.addSubview(shell)
    NSLayoutConstraint.activate([shell.leadingAnchor.constraint(equalTo:view.leadingAnchor),shell.trailingAnchor.constraint(equalTo:view.trailingAnchor),shell.bottomAnchor.constraint(equalTo:view.bottomAnchor),shell.heightAnchor.constraint(equalToConstant:98)])
  }
  override func viewDidAppear(_ animated:Bool) {
    super.viewDidAppear(animated)
    DispatchQueue.main.asyncAfter(deadline:.now()+1) {
      precondition(self.shell.controller.parent === self)
      precondition(self.shell.controller.viewControllers?.count == 4)
      precondition(self.shell.controller.selectedIndex == 1)
      self.shell.setSelected(3)
      precondition(self.shell.controller.selectedIndex == 3)
      var selected = -1
      self.shell.onSelect={selected=$0}
      self.shell.tabBarController(self.shell.controller,didSelect:self.shell.controller.viewControllers![3])
      precondition(selected == 3)
      let result = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("probe-passed.txt")
      try! "NATIVE_TAB_PROBE_PASS".write(to:result,atomically:true,encoding:.utf8)
      print("NATIVE_TAB_PROBE_PASS controller containment, four real tab items, selected index and callback")
    }
  }
}
'''
(out/'Probe.swift').write_text('import UIKit\n'+container+HARNESS)
runtimes=json.loads(subprocess.check_output(['xcrun','simctl','list','runtimes','-j']))['runtimes']
available=[r for r in runtimes if r.get('isAvailable') and 'iOS' in r.get('name','') and int(r['version'].split('.')[0])>=26]
assert available,'No available iOS26+ simulator runtime'
runtime=max(available,key=lambda r:tuple(map(int,r['version'].split('.'))))
types=json.loads(subprocess.check_output(['xcrun','simctl','list','devicetypes','-j']))['devicetypes']
phones=[d for d in types if d['name'].startswith('iPhone') and 'Pro' in d['name']]
assert phones
phone=next((d for d in phones if d['name']=='iPhone 16 Pro'),phones[0])
udid=subprocess.check_output(['xcrun','simctl','create','Venera Native Tabs Probe',phone['identifier'],runtime['identifier']],text=True).strip()
app=out/'NativeTabProbe.app';app.mkdir(exist_ok=True)
arch='arm64' if platform.machine()=='arm64' else 'x86_64'
sdk=subprocess.check_output(['xcrun','--sdk','iphonesimulator','--show-sdk-path'],text=True).strip()
subprocess.run(['xcrun','swiftc','-sdk',sdk,'-target',f'{arch}-apple-ios26.0-simulator','-parse-as-library',str(out/'Probe.swift'),'-o',str(app/'NativeTabProbe')],check=True)
info={'CFBundleIdentifier':'local.venera.NativeTabProbe','CFBundleExecutable':'NativeTabProbe','CFBundleName':'NativeTabProbe','CFBundlePackageType':'APPL','CFBundleVersion':'1','CFBundleShortVersionString':'1.0','MinimumOSVersion':'26.0','UIDeviceFamily':[1],'UILaunchScreen':{}}
(app/'Info.plist').write_bytes(plistlib.dumps(info))
subprocess.run(['codesign','--force','--sign','-',str(app)],check=True)
try:
 subprocess.run(['xcrun','simctl','boot',udid],check=True)
 subprocess.run(['xcrun','simctl','bootstatus',udid,'-b'],check=True,timeout=240)
 subprocess.run(['xcrun','simctl','install',udid,str(app)],check=True)
 for mode in ['light','dark']:
  subprocess.run(['xcrun','simctl','ui',udid,'appearance',mode],check=True)
  subprocess.run(['xcrun','simctl','launch',udid,'local.venera.NativeTabProbe'],check=True)
  data=Path(subprocess.check_output(['xcrun','simctl','get_app_container',udid,'local.venera.NativeTabProbe','data'],text=True).strip())
  marker=data/'Documents/probe-passed.txt'
  for attempt in range(40):
   if marker.exists(): break
   time.sleep(.5)
  assert marker.read_text()=='NATIVE_TAB_PROBE_PASS'
  marker.unlink()
  subprocess.run(['xcrun','simctl','io',udid,'screenshot',str(out/f'native-tabs-{runtime["version"]}-{mode}.png')],check=True)
  subprocess.run(['xcrun','simctl','terminate',udid,'local.venera.NativeTabProbe'],check=True)
 (out/'result.json').write_text(json.dumps({'runtime':runtime['version'],'device':phone['name'],'arch':arch,'productionContainerUsed':True,'source': 'ios/Runner/AppDelegate.swift','tests':'containment, selection, callbacks, light/dark raster'},indent=2))
finally:
 subprocess.run(['xcrun','simctl','shutdown',udid],check=False)
 subprocess.run(['xcrun','simctl','delete',udid],check=False)
