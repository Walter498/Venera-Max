import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';

/// The font file stays on this device. Settings only store an opaque hash and
/// display name; imported bytes are registered by Flutter and CoreText alike.
class AppTypeface {
  static final changes=ValueNotifier<int>(0);
  static final _loaded=<String>{};
  static const _bridge=MethodChannel('venera/method_channel');
  static String? family;
  static String nativeName='';
  static String get selected=>appdata.implicitData['uiFontSelected'] as String? ?? '';
  static double get scale{final n=(appdata.settings['uiFontScale'] as num?)?.toDouble();return n!=null&&n.isFinite?n.clamp(.85,1.3).toDouble():1;}
  static List<Map<String,String>> get inventory=>[
    for(final item in appdata.implicitData['uiFontInventory'] as List? ?? const [])
      if(item is Map && item['id'] is String && item['name'] is String)
        {'id':item['id'] as String,'name':item['name'] as String},
  ];
  static String get displayName{for(final font in inventory){if(font['id']==selected)return font['name']!;}return '系统字体';}
  static Directory get directory=>Directory('${App.dataPath}/Fonts');
  static bool validId(String value)=>RegExp(r'^[0-9a-f]{64}\.(ttf|otf|ttc)$').hasMatch(value);
  static bool validBytes(Uint8List bytes){
    if(bytes.length<12||bytes.length>64*1024*1024)return false;
    final magic=ByteData.sublistView(bytes).getUint32(0);
    return magic==0x00010000||magic==0x4F54544F||magic==0x74746366||magic==0x74727565;
  }
  static Future<void> initialize() async {
    final id=selected;
    if(id.isEmpty){if(App.isIOS)await _bridge.invokeMethod<void>('setTypeface',{'name':'','scale':scale});return;}
    try {await _load(id);if(App.isIOS)await _bridge.invokeMethod<void>('setTypeface',{'name':nativeName,'scale':scale});}catch(_){family=null;nativeName='';}
  }
  static Future<void> _load(String id) async {
    if(!validId(id))throw const FormatException('无效的字体标识');
    final file=File('${directory.path}/$id');
    final bytes=await file.readAsBytes();
    if(!validBytes(bytes))throw const FormatException('文件不是可用的 TTF、OTF 或 TTC 字体');
    var name='';
    if(App.isIOS){
      final names=await _bridge.invokeListMethod<String>('registerFont',{'path':file.path});
      if(names==null||names.isEmpty)throw const FormatException('字体不包含可用的字形');
      name=names.first;
    }
    final alias='Imported_${id.split('.').first}';
    if(!_loaded.contains(id)){
      final loader=FontLoader(alias)..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();_loaded.add(id);
    }
    family=alias;nativeName=name;
  }
  static Future<void> importBytes(Uint8List bytes,String filename) async {
    final ext=filename.split('.').last.toLowerCase();
    if(!['ttf','otf','ttc'].contains(ext)||!validBytes(bytes)){
      throw const FormatException('请选择不超过64 MB的有效 TTF、OTF 或 TTC 字体');
    }
    final id='${sha256.convert(bytes)}.$ext';
    await directory.create(recursive:true);
    final target=File('${directory.path}/$id');
    if(!await target.exists())await target.writeAsBytes(bytes,flush:true);
    await _load(id);
    final fonts=inventory.where((font)=>font['id']!=id).toList()
      ..add({'id':id,'name':filename.split(RegExp(r'[/\\]')).last});
    appdata.implicitData['uiFontInventory']=fonts;
    appdata.implicitData['uiFontSelected']=id;
    await appdata.writeImplicitData();await _publish();
  }
  static Future<void> select(String id) async {
    if(id.isEmpty){family=null;nativeName='';}
    else {await _load(id);}
    appdata.implicitData['uiFontSelected']=id;
    await appdata.writeImplicitData();await _publish();
  }
  static Future<void> setScale(double value) async {
    appdata.settings['uiFontScale']=value.clamp(.85,1.3);
    await appdata.saveData();await _publish();
  }
  static Future<void> _publish() async {
    if(App.isIOS)await _bridge.invokeMethod<void>('setTypeface',{'name':nativeName,'scale':scale});
    changes.value++;App.forceRebuild();
  }
  static Map<String,Object> get native=>{'fontName':nativeName,'fontScale':scale};
}
