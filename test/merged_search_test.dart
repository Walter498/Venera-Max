import 'package:flutter_test/flutter_test.dart';
import 'package:venera/foundation/merged_search.dart';

typedef Book=({String id,String name,int count});
void main() {
  List<Book> merge(List<List<Book>> pools)=>mergeSearchEditions(pools,
    title:(book)=>book.name,identity:(book)=>book.id,chapters:(book)=>book.count);
  test('all sources become one rank-interleaved list',(){
    final out=merge([[ (id:'a1',name:'Alpha',count:0),(id:'a2',name:'Beta',count:0)],
      [(id:'b1',name:'Gamma',count:0),(id:'b2',name:'Delta',count:0)]]);
    expect(out.map((b)=>b.id),['a1','b1','a2','b2']);
  });
  test('same name keeps all source editions, sorted by real chapter counts',(){
    final out=merge([[(id:'a',name:'同 名',count:100),(id:'x',name:'Other',count:0)],
      [(id:'b',name:'同名',count:300),(id:'c',name:'同名',count:200)]]);
    expect(out.map((b)=>b.id),['b','c','a','x']);
  });
  test('stable ties and pagination repeat identity do not delete other editions',(){
    final out=merge([[(id:'a',name:'Title',count:9),(id:'a',name:'Title',count:9)],
      [(id:'b',name:' title ',count:9)]]);
    expect(out.map((b)=>b.id),['a','b']);
  });
  test('a failed/empty source cannot block another source',(){
    expect(merge([[],[(id:'b',name:'Found',count:1)],[]]).single.id,'b');
    expect(merge([]),isEmpty);
  });
}
