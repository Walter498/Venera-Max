import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/comic_type.dart';
import 'package:venera/foundation/favorites.dart';
import 'package:venera/foundation/home_layout.dart';
import 'package:venera/foundation/log.dart';
import 'package:venera/pages/home_page.dart';
import 'package:venera/pages/random_comic_draw_dialog.dart';
import 'package:venera/pages/rank_updates_page.dart';
import 'package:venera/utils/translations.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
    tempDir = Directory.systemTemp.createTempSync('venera-liquid-arch-');
    App.dataPath = tempDir.path;
  });

  tearDown(() {
    SystemGlass.debugOverrideEnabled = null;
    Log.flush();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemGlass.bridge, null);
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets(
    'disables inline/catalog platform views while preserving native iOS 26 modals',
    (tester) async {
      SystemGlass.debugOverrideEnabled = true;
      expect(SystemGlass.enabled, isTrue);
      expect(SystemGlass.platformViewsEnabled, isFalse);

      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemGlass.bridge, (call) async {
            calls.add(call.method);
            return switch (call.method) {
              'glassChoice' => 1,
              'glassForm' => <String, dynamic>{'order': 1},
              'glassSheet' => 0,
              'confirmAction' => true,
              _ => null,
            };
          });

      late BuildContext outerContext;
      late BuildContext plainContext;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                outerContext = context;
                return PlainUiScope(
                  child: Builder(
                    builder: (inner) {
                      plainContext = inner;
                      return const SizedBox.shrink();
                    },
                  ),
                );
              },
            ),
          ),
        ),
      );

      expect(SystemGlass.forContext(outerContext), isTrue);
      expect(SystemGlass.forContext(plainContext), isFalse);

      final picked = await SystemGlass.choose(
        outerContext,
        'Sort',
        const ['Newest', 'Popular'],
        selected: 0,
      );
      expect(picked, 1);

      final form = await SystemGlass.form(outerContext, 'Filter', const [
        {
          'id': 'order',
          'title': 'Order',
          'options': ['Asc', 'Desc'],
        },
      ]);
      expect(form, {'order': 1});

      var menuClicked = false;
      await showMenuX(outerContext, Offset.zero, [
        MenuEntry(text: 'Read', onClick: () => menuClicked = true),
      ]);
      expect(menuClicked, isTrue);

      var confirmed = false;
      await showConfirmDialog(
        context: outerContext,
        title: 'Confirm',
        content: 'Proceed?',
        onConfirm: () => confirmed = true,
      );
      expect(confirmed, isTrue);

      expect(calls, [
        'glassChoice',
        'glassForm',
        'glassSheet',
        'confirmAction',
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'iOS NaviPane bleeds content under floating Liquid Glass tab bar with scrim and no top-bar UiKitView',
    (tester) async {
      SystemGlass.debugOverrideEnabled = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      double? reportedBottomPadding;
      const contentKey = ValueKey('bleed-content');

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: const EdgeInsets.only(top: 47, bottom: 34),
              viewPadding: const EdgeInsets.only(top: 47, bottom: 34),
            ),
            child: child!,
          ),
          home: NaviPane(
            paneItems: [
              PaneItemEntry(
                label: 'Home',
                icon: Icons.home_outlined,
                activeIcon: Icons.home,
              ),
              PaneItemEntry(
                label: 'Shelf',
                icon: Icons.bookmark_outline,
                activeIcon: Icons.bookmark,
              ),
              PaneItemEntry(
                label: 'Community',
                icon: Icons.forum_outlined,
                activeIcon: Icons.forum,
              ),
              PaneItemEntry(
                label: 'Categories',
                icon: Icons.category_outlined,
                activeIcon: Icons.category,
              ),
            ],
            paneActions: [
              PaneActionEntry(
                label: 'Draw',
                icon: Icons.style_outlined,
                onTap: () {},
              ),
              PaneActionEntry(
                label: 'Tasks',
                icon: Icons.assignment_outlined,
                onTap: () {},
              ),
              PaneActionEntry(
                label: 'Settings',
                icon: Icons.settings,
                onTap: () {},
              ),
            ],
            pageBuilder: (_) => Builder(
              builder: (context) {
                reportedBottomPadding = MediaQuery.paddingOf(context).bottom;
                return const SizedBox.expand(key: contentKey);
              },
            ),
            observer: NaviObserver(),
            navigatorKey: GlobalKey<NavigatorState>(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Content extends all the way to the bottom edge behind UITabBarController.
      final rect = tester.getRect(find.byKey(contentKey));
      expect(rect.bottom, closeTo(844.0, 0.5));
      // Bottom tab bar height (64) + home indicator (34) propagates via MediaQuery.
      expect(reportedBottomPadding, closeTo(98.0, 0.5));
      // Smooth fade scrim sits behind the native floating tab bar.
      expect(find.byKey(const ValueKey('liquid-tab-bar-scrim')), findsOneWidget);
      // Top navigation bar renders its action cluster inside a LiquidGlassSurface.
      expect(find.byType(LiquidGlassSurface), findsAtLeastNWidgets(1));

      // Exactly one platform view on screen: the real native UITabBarController.
      final views = find.byType(UiKitView);
      expect(views, findsOneWidget);
      expect(tester.widget<UiKitView>(views).viewType, 'venera/native_tab_bar');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'inline liquid controls render without UiKitView and handle Badge + interactions',
    (tester) async {
      SystemGlass.debugOverrideEnabled = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var iconTaps = 0;
      var badgedTaps = 0;
      var filledTaps = 0;
      var chapterTaps = 0;
      var segment = 0;
      var typed = '';
      final textController = TextEditingController();
      addTearDown(textController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    LiquidIconButton(
                      key: const ValueKey('plain-icon'),
                      icon: const Icon(Icons.checklist),
                      onPressed: () => iconTaps++,
                    ),
                    LiquidIconButton(
                      key: const ValueKey('badged-icon'),
                      icon: const Badge(
                        label: Text('3'),
                        child: Icon(Icons.filter_alt_outlined),
                      ),
                      onPressed: () => badgedTaps++,
                    ),
                  ],
                ),
                LiquidFilledButton(
                  key: const ValueKey('filled-btn'),
                  onPressed: () => filledTaps++,
                  child: const Text('Apply'),
                ),
                const SizedBox(height: 8),
                LiquidTextField(
                  key: const ValueKey('liquid-input'),
                  controller: textController,
                  onChanged: (v) => typed = v,
                  decoration: const InputDecoration(hintText: 'Search'),
                ),
                const SizedBox(height: 8),
                LiquidListTile(
                  title: const Text('Setting'),
                  subtitle: const Text('Detail'),
                  onTap: () {},
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 54,
                  child: LiquidChapterButton(
                    key: const ValueKey('chapter-1'),
                    title: 'Chapter 1',
                    date: '2026-12-27',
                    likes: '42',
                    onTap: () => chapterTaps++,
                  ),
                ),
                const SizedBox(height: 8),
                StatefulBuilder(
                  builder: (context, setLocal) => VeneraSegmentedControl(
                    labels: const ['首页', '更新', '排行'],
                    selectedIndex: segment,
                    onChanged: (i) => setLocal(() => segment = i),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    VeneraChip(label: 'Source A', selected: true, onTap: () {}),
                    Select(
                      current: 'Option A',
                      values: const ['Option A', 'Option B'],
                      onTap: (_) {},
                    ),
                    Builder(
                      builder: (context) => SystemGlass.button(
                        context,
                        'Glass Action',
                        () {},
                        symbol: 'bookmark',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SystemGlass.strip(
                  const ['One', 'Two'],
                  0,
                  (_) {},
                  stretch: true,
                ),
                SystemGlass.slider(
                  min: 0,
                  max: 10,
                  value: 4,
                  divisions: 10,
                  onChanged: (_) {},
                ),
                NativeGlassTools(
                  showAll: true,
                  actions: [
                    NativeGlassAction('a', 'Sort', 'line.3.horizontal.decrease', () {}),
                    NativeGlassAction('b', 'Calendar', 'calendar', () {}),
                  ],
                ),
                AppSearchField(onTap: () {}),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(UiKitView), findsNothing);
      expect(find.byType(LiquidGlassSurface), findsAtLeastNWidgets(8));

      await tester.tap(find.byKey(const ValueKey('plain-icon')));
      await tester.tap(find.byKey(const ValueKey('badged-icon')));
      await tester.tap(find.byKey(const ValueKey('filled-btn')));
      await tester.tap(find.byKey(const ValueKey('chapter-1')));
      await tester.tap(find.text('排行'));
      await tester.enterText(find.byType(TextField), 'venera');
      await tester.pump();

      expect(iconTaps, 1);
      expect(badgedTaps, 1);
      expect(filledTaps, 1);
      expect(chapterTaps, 1);
      expect(segment, 2);
      expect(typed, 'venera');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'SliverSearchBar fits narrow screens with inline clear and 3 action buttons including Badge without overlap',
    (tester) async {
      SystemGlass.debugOverrideEnabled = true;
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var filterTapped = false;
      final searchController = SearchBarController(currentText: 'naruto');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SmoothCustomScrollView(
              slivers: [
                SliverSearchBar(
                  controller: searchController,
                  action: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LiquidIconButton(
                        key: const ValueKey('act-select'),
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 44,
                        ),
                        padding: EdgeInsets.zero,
                        iconSize: 22,
                        icon: const Icon(Icons.checklist),
                        onPressed: () {},
                      ),
                      LiquidIconButton(
                        key: const ValueKey('act-filter'),
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 44,
                        ),
                        padding: EdgeInsets.zero,
                        iconSize: 22,
                        icon: const Badge(
                          isLabelVisible: true,
                          offset: Offset(4, -4),
                          label: Text('2'),
                          child: Icon(Icons.filter_alt_outlined),
                        ),
                        onPressed: () => filterTapped = true,
                      ),
                      LiquidIconButton(
                        key: const ValueKey('act-settings'),
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 44,
                        ),
                        padding: EdgeInsets.zero,
                        iconSize: 22,
                        icon: const Icon(Icons.tune_outlined),
                        onPressed: () {},
                      ),
                    ],
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 600)),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(UiKitView), findsNothing);
      expect(find.byType(LiquidGlassSurface), findsAtLeastNWidgets(4));
      expect(tester.takeException(), isNull);

      final clearRect = tester.getRect(find.byIcon(Icons.clear_rounded));
      final selectRect = tester.getRect(find.byKey(const ValueKey('act-select')));
      final filterRect = tester.getRect(find.byKey(const ValueKey('act-filter')));
      final settingsRect = tester.getRect(
        find.byKey(const ValueKey('act-settings')),
      );

      expect(clearRect.right, lessThanOrEqualTo(selectRect.left));
      expect(selectRect.right, lessThanOrEqualTo(filterRect.left));
      expect(filterRect.right, lessThanOrEqualTo(settingsRect.left));
      expect(settingsRect.right, lessThanOrEqualTo(360.0));

      await tester.tap(find.byKey(const ValueKey('act-filter')));
      await tester.pump();
      expect(filterTapped, isTrue);

      await tester.tap(find.byIcon(Icons.clear_rounded));
      await tester.pump();
      expect(searchController.text, isEmpty);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'RandomComicDrawDialog mounts zero UiKitViews under SystemGlass (no card occlusion black hole)',
    (tester) async {
      SystemGlass.debugOverrideEnabled = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final sample = FavoriteItem(
        id: 'c1',
        name: 'Sample Draw Comic',
        coverPath: '',
        author: 'Tester',
        type: const ComicType(1),
        tags: const ['Action', 'Comedy'],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RandomComicDrawDialog(
              loader: (_) async => (folders: const ['Default'], comics: [sample]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(UiKitView), findsNothing);
      expect(find.byType(LiquidGlassSurface), findsAtLeastNWidgets(3));
      expect(find.byKey(const ValueKey('draw-mode-single')), findsOneWidget);
      expect(find.byKey(const ValueKey('draw-mode-three')), findsOneWidget);
      expect(find.byKey(const ValueKey('draw-scope-toggle')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('draw-scope-toggle')));
      await tester.pump();
      expect(find.byKey(const ValueKey('draw-folder')), findsOneWidget);
      expect(find.byKey(const ValueKey('draw-reading-scope')), findsOneWidget);
      expect(find.byType(UiKitView), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'HomeRankView renders inside a single vertical Scrollable with zero nested vertical scroll traps',
    (tester) async {
      SystemGlass.debugOverrideEnabled = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      List<Comic> makeComics(String prefix) => [
        for (var i = 1; i <= 15; i++)
          Comic(
            '$prefix Comic $i',
            '',
            '$prefix-$i',
            'Author $i',
            const [],
            'nums@${i * 10}',
            'test-source',
            null,
            null,
          ),
      ];

      final groups = <(String, List<Comic>)>[
        ('国漫榜', makeComics('CN')),
        ('日漫榜', makeComics('JP')),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SmoothCustomScrollView(
              slivers: [
                HomeRankView(initialGroups: groups),
                const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(UiKitView), findsNothing);
      expect(find.byType(TabBarView), findsNothing);

      final verticalScrollables = tester
          .widgetList<Scrollable>(find.byType(Scrollable))
          .where(
            (s) =>
                s.axisDirection == AxisDirection.down ||
                s.axisDirection == AxisDirection.up,
          )
          .toList();
      expect(verticalScrollables, hasLength(1));

      expect(find.text('CN Comic 1'), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('CN Comic 12'), findsOneWidget);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('日漫榜'));
      await tester.pumpAndSettle();
      expect(find.text('JP Comic 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'HomePage renders bottom sections as default-collapsed Liquid Glass accordions that expand on tap with zero UiKitViews',
    (tester) async {
      SystemGlass.debugOverrideEnabled = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final prevSections = appdata.settings['homeSections'];
      addTearDown(() => appdata.settings['homeSections'] = prevSections);
      appdata.settings['homeSections'] = [
        for (final section in kHomeSections)
          {
            'id': section.id,
            'visible':
                section.id == 'comicSource' ||
                section.id == 'history' ||
                section.id == 'local',
          },
      ];

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: HomePage())),
      );
      await tester.pump();

      expect(find.byType(UiKitView), findsNothing);
      expect(find.byKey(const ValueKey('liquid-accordion-comicSource')), findsOneWidget);
      expect(find.byKey(const ValueKey('liquid-accordion-history')), findsOneWidget);
      expect(find.byKey(const ValueKey('liquid-accordion-local')), findsOneWidget);

      // History starts collapsed by default: its inner "View more" and reading stats are hidden.
      expect(find.byKey(const ValueKey('liquid-accordion-more-history')), findsNothing);
      expect(find.byKey(const Key('home-reading-statistics-entry')), findsNothing);

      // Tap once to expand history accordion.
      await tester.tap(find.byKey(const ValueKey('liquid-accordion-history')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('liquid-accordion-more-history')), findsOneWidget);
      expect(find.byKey(const Key('home-reading-statistics-entry')), findsOneWidget);

      // Tap again to collapse.
      await tester.tap(find.byKey(const ValueKey('liquid-accordion-history')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('liquid-accordion-more-history')), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
