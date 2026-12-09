import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/home_layout.dart';
import 'package:venera/foundation/js_engine.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/utils/translations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;

  Future<void> add(String key, {bool home = false, bool category = false}) async {
    final script = '''
class Fixture extends ComicSource {
  name = '$key'; key = '$key'; version = '1.0.0'; minAppVersion = '1.0.0'; url = '';
  comic = {
    loadInfo: async id => new ComicDetails({title: id, cover: '', chapters: {}}),
    loadEp: async (comic, ep) => ({images: []}),
  };
  ${home ? "explore = [{title: 'Home', type: 'multiPageComicList', load: async page => ({comics: [], maxPage: 1})}];" : ''}
  ${category ? "category = {title: 'Browse', parts: [{name: 'Browse', type: 'fixed', categories: ['All'], categoryParams: ['all'], itemType: 'category'}]}; categoryComics = {load: async (c, p, o, page) => ({comics: [], maxPage: 1})};" : ''}
}
''';
    final source = await ComicSourceParser().parse(script, '${root.path}/$key.js');
    ComicSourceManager().add(source);
  }

  setUpAll(() async {
    root = Directory.systemTemp.createTempSync('source-display-');
    App.dataPath = root.path;
    App.cachePath = '${root.path}/cache';
    PackageInfo.setMockInitialValues(
      appName: 'venera', packageName: 'io.github.kyosee.venera',
      version: '3.0.0', buildNumber: '3003', buildSignature: '',
    );
    await App.initPackageVersion();
    await AppTranslation.init();
    await appdata.init();
    await JsEngine().init();
    await ComicSourceManager().init();
    await add('homeonly', home: true);
    await add('both', home: true, category: true);
    await add('categoryonly', category: true);
    await add('neither');
  });

  setUp(() {
    appdata.settings['language'] = 'en-US';
    appdata.settings['homeDisplaySources'] = <String>[];
    appdata.settings['homeDisplaySourcesConfigured'] = false;
    appdata.settings['categoryDisplaySources'] = <String>[];
    appdata.settings['categoryDisplaySourcesConfigured'] = false;
  });

  tearDownAll(() async {
    await appdata.saveData(false);
    JsEngine().dispose();
    root.deleteSync(recursive: true);
  });

  test('capability filters do not fabricate category queries', () {
    expect(effectiveHomeDisplaySourceKeys(), unorderedEquals(['homeonly', 'both']));
    expect(effectiveCategoryDisplaySourceKeys(), unorderedEquals(['both', 'categoryonly']));
  });

  test('homepage and category selections are independent and ordered', () {
    appdata.settings['homeDisplaySources'] = ['homeonly'];
    appdata.settings['categoryDisplaySources'] = ['categoryonly', 'both'];
    expect(effectiveHomeDisplaySourceKeys(), ['homeonly']);
    expect(effectiveCategoryDisplaySourceKeys(), ['categoryonly', 'both']);
  });

  test('explicit empty selection hides all rather than restoring default', () {
    appdata.settings['homeDisplaySourcesConfigured'] = true;
    appdata.settings['categoryDisplaySourcesConfigured'] = true;
    expect(effectiveHomeDisplaySourceKeys(), isEmpty);
    expect(effectiveCategoryDisplaySourceKeys(), isEmpty);
  });

  test('stale keys and unsupported sources do not crash source selection', () {
    appdata.settings['homeDisplaySources'] = ['deleted', 'neither', 'homeonly'];
    appdata.settings['categoryDisplaySources'] = ['deleted', 'homeonly', 'both'];
    expect(effectiveHomeDisplaySourceKeys(), ['homeonly']);
    expect(effectiveCategoryDisplaySourceKeys(), ['both']);
  });

  testWidgets('selector explains unsupported capability and persists choice', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SourceDisplaySettings(categories: true)));
    await tester.pumpAndSettle();
    final unsupported = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('source-display-homeonly')),
    );
    expect(unsupported.onChanged, isNull);
    expect(find.text('This source does not provide category queries'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('source-display-both')));
    await tester.pumpAndSettle();
    expect(appdata.settings['categoryDisplaySourcesConfigured'], true);
    expect(effectiveCategoryDisplaySourceKeys(), ['categoryonly']);
    expect(effectiveHomeDisplaySourceKeys(), unorderedEquals(['homeonly', 'both']));
    await tester.runAsync(() => appdata.saveData(false));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
