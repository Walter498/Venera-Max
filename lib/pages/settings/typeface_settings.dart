import 'package:flutter/material.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app_typeface.dart';
import 'package:venera/utils/io.dart';

class TypefaceSettingsPage extends StatefulWidget {
  const TypefaceSettingsPage({super.key});
  @override
  State<TypefaceSettingsPage> createState()=>_TypefaceSettingsPageState();
}
class _TypefaceSettingsPageState extends State<TypefaceSettingsPage> {
  bool _busy=false;
  double? _scalePreview;
  String? _error;
  Future<void> _run(Future<void> Function() action) async {
    if(_busy)return;
    setState((){_busy=true;_error=null;});
    try {await action();}catch(error){if(mounted)setState(()=>_error=error.toString());}
    finally {if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _import() async {
    final file=await selectFile(ext:['ttf','otf','ttc']);
    if(file==null)return;
    final length=await File(file.path).length();
    if(length<12||length>64*1024*1024)throw const FormatException('请选择不超过64 MB的字体文件');
    await AppTypeface.importBytes(await file.readAsBytes(),file.name);
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:Appbar(title:const Text('字体与字号')),
    body:ListenableBuilder(listenable:AppTypeface.changes,builder:(context,_)=>ListView(
      padding:const EdgeInsets.all(16),children:[
        VeneraGlass(borderRadius:BorderRadius.circular(16),child:Padding(padding:const EdgeInsets.all(16),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('清风徐来，水波不兴',style:Theme.of(context).textTheme.titleLarge),
            const SizedBox(height:10),const Text('漫画 · 阅读 · 评论 · 收藏'),
            const SizedBox(height:6),const Text('Venera 0123456789 — Aa Bb Cc'),
          ]))),
        const SizedBox(height:12),
        LiquidListTile(title:const Text('导入字体'),subtitle:const Text('TTF、OTF、TTC · 最大64 MB'),
          trailing:_busy?const CircularProgressIndicator():const Icon(Icons.file_open_outlined),
          onTap:_busy?null:()=>_run(_import)),
        LiquidListTile(title:const Text('系统字体'),trailing:Icon(AppTypeface.selected.isEmpty?Icons.check:Icons.chevron_right),
          onTap:_busy?null:()=>_run(()=>AppTypeface.select(''))),
        for(final font in AppTypeface.inventory)LiquidListTile(
          title:Text(font['name']!),subtitle:Text(AppTypeface.selected==font['id']?'正在使用':'已导入此设备'),
          trailing:Icon(AppTypeface.selected==font['id']?Icons.check:Icons.chevron_right),
          onTap:_busy?null:()=>_run(()=>AppTypeface.select(font['id']!))),
        const SizedBox(height:16),
        Text('字号 ${((_scalePreview??AppTypeface.scale)*100).round()}%',style:Theme.of(context).textTheme.titleMedium),
        Slider(value:_scalePreview??AppTypeface.scale,min:.85,max:1.3,divisions:9,
          label:'${((_scalePreview??AppTypeface.scale)*100).round()}%',
          onChanged:_busy?null:(value)=>setState(()=>_scalePreview=value),
          onChangeEnd:(value)=>_run(()async{await AppTypeface.setScale(value);_scalePreview=null;})),
        const Text('导入字体保存在此设备，重新启动后自动恢复。恢复系统字体会保留已导入的文件。'),
        if(_error!=null)Padding(padding:const EdgeInsets.only(top:12),child:Text(_error!,style:TextStyle(color:Theme.of(context).colorScheme.error))),
      ])),
  );
}
