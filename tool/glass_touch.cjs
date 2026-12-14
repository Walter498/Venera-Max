// Run after glass_host.cjs on an Apple Silicon runner. AXe sends HID events to
// the simulator. Only the Dart page builder can emit a shown: event.
const fs = require('node:fs');
const cp = require('node:child_process');
const path = require('node:path');
const assert = require('node:assert/strict');
const out = path.resolve('build/native-tab-evidence');
const app = path.resolve('build/glassprobe/build/ios/iphonesimulator/Runner.app');
const exec = (tool,...args) => cp.execFileSync(tool,args.map(String),{encoding:'utf8',timeout:args.includes('bootstatus') ? 650000 : 90000}).trim();
const sim = (...args) => exec('xcrun','simctl',...args);
const wait = ms => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)),0,0,ms);
const runtime = JSON.parse(sim('list','runtimes','-j')).runtimes.filter(r=>r.isAvailable && r.name.startsWith('iOS ') && parseInt(r.version)>=26).sort((a,b)=>b.version.localeCompare(a.version,'en',{numeric:true}))[0];
assert(runtime);
const bundle = exec('/usr/libexec/PlistBuddy','-c','Print :CFBundleIdentifier',app+'/Info.plist');
const device = sim('create','Venera glass input','com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro',runtime.identifier);
const axe = (...args)=>exec(process.env.AXE || 'axe',...args,'--udid',device);
const shot = name=>sim('io',device,'screenshot',path.join(out,name+'.png'));
let file;
const events=()=>file && fs.existsSync(file)?fs.readFileSync(file,'utf8').trim().split('\n'):[];
function expectEvent(name, start=0, n=80) {
  for(let i=0;i<n;i++) {
    const lines=events();
    if(lines.some(l=>l.startsWith('error:'))) throw Error(lines.join('\n'));
    if(lines.slice(start).includes(name)) return;
    wait(125);
  }
  throw Error(`Expected ${name} after ${start}: ${events().join(',')}`);
}
function input(expected,...args) {
  const start=events().length;
  axe(...args);
  expectEvent(expected,start);
  wait(550);
  const diff=events().slice(start);
  assert(!diff.some(l=>l.startsWith('error:')),diff.join(','));
  if(expected.startsWith('shown:')) {
    const page=expected.split(':')[1];
    assert.equal(diff.filter(l=>l.startsWith('selected:')).at(-1),'selected:'+page);
    assert.equal(diff.filter(l=>l.startsWith('shown:')).at(-1),expected);
  }
  console.log('HID',args.join(' '),diff.join(' '));
}
try {
  sim('boot',device);
  console.log('Booting',runtime.version,device);
  sim('bootstatus',device,'-b');
  sim('install',device,app);
  sim('launch',device,bundle);
  const container=sim('get_app_container',device,bundle,'data');
  file=path.join(container,'tmp/events');
  for(let i=0;i<160 && !events().length;i++) {
    const choices=[path.join(container,'tmp/events'),path.join(container,'Library/Caches/events')];
    file=choices.find(f=>fs.existsSync(f)) || choices[0];
    wait(200);
  }
  expectEvent('shown:0',0,80);
  wait(2500);
  shot('home');
  const xs=[65,155,247,337];
  for(const [idx,y] of [[1,810],[2,832],[3,810],[0,832]]) {
    input('shown:'+idx,'tap','-x',xs[idx],'-y',y);
    wait(800);
    shot('tab-'+idx);
    if(idx===1 || idx===3){
      if(idx===3){
        input('source:1','tap','--id','source-1','--wait-timeout',6);
        input('filter:1','tap','--id','filter-0-1','--wait-timeout',6);
        shot('filtered');
      }
      axe('swipe','--start-x',210,'--start-y',680,'--end-x',210,'--end-y',240,'--duration',0.6);
      wait(950); shot('scrolled-'+idx);
    }
  }
  input('shown:3','swipe','--start-x',xs[0],'--start-y',816,'--end-x',xs[3],'--end-y',816,'--duration',0.65);
  input('shown:0','tap','-x',xs[0],'-y',816);
  sim('ui',device,'appearance','dark');
  wait(1000);
  shot('dark');
  input('segment:1','tap','-x',201,'-y',150);
  input('through','tap','-x',201,'-y',298);
  input('group:1','tap','-x',288,'-y',390);
  input('favorite','tap','-x',201,'-y',245);
  input('hold','tap','-x',201,'-y',245,'--hold',1.2);
  shot('sheet');
  input('result:null','tap','-x',201,'-y',210);
  assert.equal(events().filter(e=>e==='favorite').length,1);
  input('hold','tap','-x',201,'-y',245,'--hold',1.2);
  input('result:0','tap','--label','阅读','--wait-timeout',5);
  assert.equal(events().filter(e=>e==='favorite').length,1);
  shot('dismissed');
  assert(!events().some(e=>e.startsWith('error:')));
  fs.writeFileSync(out+'/touch-pass.json',JSON.stringify({runtime:runtime.version,device:'iPhone 16 Pro',events:events()},null,2));
} catch(err) {
  try { shot('failed'); } catch {}
  throw err;
} finally {
  fs.writeFileSync(out+'/touch-events.json',JSON.stringify(events(),null,2));
  try { sim('shutdown',device); } finally { sim('delete',device); }
}
