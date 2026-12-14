import 'package:venera/components/components.dart' show SystemGlass, LiquidTextButton, PlainUiScope;
import 'package:flutter/material.dart';

/// Only source-advertised values are offered. Persistence belongs to the page;
/// legacy callers may instead refresh their local controller.
class CommentSortSelector extends StatelessWidget {
  const CommentSortSelector({super.key, required this.sorts,
    required this.value, required this.onSelected});
  final List<String> sorts;
  final String? value;
  final ValueChanged<String> onSelected;
  static String label(String sort) => const {
    'new': '最新', 'hot': '最热', 'wonderful': '精彩',
  }[sort] ?? sort;

  @override
  Widget build(BuildContext context)=>PlainUiScope(child:Builder(builder:_buildPlain));
  Widget _buildPlain(BuildContext context) {
    if (sorts.length < 2) return const SizedBox.shrink();
    final current = sorts.contains(value) ? value! : sorts.first;
    if(false) {
      return TextButton.icon(icon:const Icon(Icons.sort_rounded,size:18),label:Text(label(current)),
        onPressed:()async {
          final available=List<String>.of(sorts);
          final i=await SystemGlass.choose(context,'评论排序',available.map(label).toList(),selected:available.indexOf(current));
          if(i!=null && context.mounted && sorts.contains(available[i])) onSelected(available[i]);
        });
    }
    return PopupMenuButton<String>(
      tooltip: '评论排序',
      initialValue: current,
      onSelected: (sort) { if (sorts.contains(sort)) onSelected(sort); },
      itemBuilder: (_) => [for (final sort in sorts)
        CheckedPopupMenuItem<String>(value: sort, checked: sort == current,
          child: Text(label(sort)))],
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label(current)),
          const Icon(Icons.arrow_drop_down, size: 18),
        ])),
    );
  }
}
