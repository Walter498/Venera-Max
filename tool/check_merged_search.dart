import '../lib/foundation/merged_search.dart';
typedef Book=({String id,String title,int count});
void main() {
  List<Book> merge(List<List<Book>> pools)=>mergeSearchEditions(pools,
    title:(b)=>b.title,identity:(b)=>b.id,chapters:(b)=>b.count);
  void expect(List<Book> output,List<String> ids) {
    if(output.map((b)=>b.id).join('|')!=ids.join('|'))throw StateError('Expected $ids, got $output');
  }
  expect(merge([[(id:'a',title:'Same Name',count:30),(id:'x',title:'Other',count:0)],
    [(id:'b',title:'same name',count:60),(id:'c',title:'same name',count:40)]]),['b','c','a','x']);
  expect(merge([[(id:'a',title:'A',count:0),(id:'b',title:'B',count:0)],
    [(id:'c',title:'C',count:0),(id:'d',title:'D',count:0)]]),['a','c','b','d']);
  expect(merge([[(id:'a',title:'Name',count:3),(id:'a',title:'Name',count:3)],
    [(id:'b',title:' name ',count:3)]]),['a','b']);
  expect(merge([[],[(id:'a',title:'A',count:0)],[]]),['a']);
  expect(merge([]),[]);
  print('PASS: 2.x rank interleave, same-name editions, real-count ordering, stable ties, duplicate pages, isolated empty sources');
}
