import 'package:venera/components/components.dart' show SystemGlass;
import 'package:flutter/material.dart';

class ChapterDateSourceButton extends StatelessWidget {
  const ChapterDateSourceButton({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    if (SystemGlass.enabled) {
      const keys = ['tencent','manjiemao','lizi'];
      const labels = ['腾讯发布日期及点赞','漫界猫日期','栗子日期'];
      final i = keys.indexOf(value);
      return SystemGlass.button(context,'',null,hint:'日期来源：'+labels[i < 0 ? 0 : i],
        symbol:'calendar',labels:labels,index:i,pick:(n)=>onChanged(keys[n]));
    }
    return PopupMenuButton<String>(
    key: const ValueKey('chapter-date-source'),
    tooltip: '日期来源：${switch (value) { 'manjiemao' => '漫界猫', 'lizi' => '栗子', _ => '腾讯发布日期及点赞' }}',
    initialValue: value,
    icon: const Icon(Icons.calendar_month_outlined),
    onSelected: onChanged,
    itemBuilder: (context) => [
      CheckedPopupMenuItem(value: 'tencent', checked: value == 'tencent', child: const Text('腾讯发布日期及点赞')),
      CheckedPopupMenuItem(value: 'manjiemao', checked: value == 'manjiemao', child: const Text('漫界猫日期')),
      CheckedPopupMenuItem(value: 'lizi', checked: value == 'lizi', child: const Text('栗子日期')),
    ],
  );
  }
}
