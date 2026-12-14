/// The 2.x aggregate search contract: interleave source ranks, keep every
/// source's edition, then gather same-title editions at their first position.
/// Counts only reorder editions inside that group. Stable ties never jump.
List<T> mergeSearchEditions<T>(Iterable<List<T>> sources, {
  required String Function(T) title,
  required String Function(T) identity,
  required int Function(T) chapters,
}) {
  final pools=sources.toList(growable:false);
  final flat=<T>[];
  final seen=<String>{};
  for(var rank=0; pools.any((pool)=>rank<pool.length);rank++) {
    for(final pool in pools) {
      if(rank<pool.length && seen.add(identity(pool[rank])))flat.add(pool[rank]);
    }
  }
  String normalize(T item)=>title(item).trim().toLowerCase().replaceAll(RegExp(r'[\s　]+'),'');
  final groups=<String,List<(int,T)>>{};
  for(var i=0;i<flat.length;i++)groups.putIfAbsent(normalize(flat[i]),()=>[]).add((i,flat[i]));
  final output=<T>[];
  for(final group in groups.values) {
    group.sort((a,b){final delta=chapters(b.$2).compareTo(chapters(a.$2));return delta!=0?delta:a.$1.compareTo(b.$1);});
    output.addAll(group.map((entry)=>entry.$2));
  }
  return output;
}
