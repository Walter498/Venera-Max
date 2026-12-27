import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/comic_type.dart';
import 'package:venera/foundation/favorites.dart';
import 'package:venera/foundation/log.dart';
import 'package:venera/pages/random_comic_draw_dialog.dart';
import 'package:venera/pages/rank_updates_page.dart';
import 'package:venera/utils/translations.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppTranslation.init();
    tempDir = Directory.systemTemp.createTempSync('venera-native-glass-');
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
    'preserves full native iOS 26/27 Liquid Glass platform views and native modals including tag filter',
    (tester) async {
      SystemGlass.debugOverrideEnabled = true;
      expect(SystemGlass.enabled, isTrue);
      expect(SystemGlass.platformViewsEnabled, isTrue);

      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemGlass.bridge, (call) async {
            calls.add(call.method);
            return switch (call.method) {
              'glassChoice' => 1,
              'glassForm' => <String, dynamic>{'order': 1},
              'glassTagFilter' => <String>['校园', '完结'],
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

      final tags = await SystemGlass.tagFilter(
        outerContext,
        title: 'Filter by tag',
        subtitle: 'Source categories',
        groups: const [
          {
            'title': 'Genre',
            'tags': ['校园', '热血'],
            'multi': true,
          },
          {
            'title': 'Status',
            'tags': ['连载', '完结'],
            'multi': false,
          },
        ],
        selected: const {'校园'},
        emptyText: 'No tags',
      );
      expect(tags, ['校园', '完结']);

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
        'glassTagFilter',
        'glassSheet',
        'confirmAction',
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'iOS NaviPane bleeds content beneath floating native UITabBarController with fade scrim and theme sync',
    (tester) async {
      SystemGlass.debugOverrideEnabled = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      double? reportedBottomPadding;
      const contentKey = ValueKey('bleed-content');

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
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
      // Smooth fade scrim sits behind the floating native tab bar.
      expect(find.byKey(const ValueKey('liquid-tab-bar-scrim')), findsOneWidget);

      final views = tester.widgetList<UiKitView>(find.byType(UiKitView)).toList();
      final tabBarViews = views
          .where((v) => v.viewType == 'venera/native_tab_bar')
          .toList();
      expect(tabBarViews, hasLength(1));
      final tabParams = tabBarViews.single.creationParams as Map<Object?, Object?>;
      expect(tabParams['dark'], isTrue);

      final topToolViews = views
          .where((v) => v.viewType == 'venera/glass')
          .toList();
      expect(topToolViews, hasLength(1));
      final toolParams = topToolViews.single.creationParams as Map<Object?, Object?>;
      expect(toolParams['kind'], 'tools');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'native glass controls forward Badge/symbol params to UIKit and respect PlainUiScope fallback',
    (tester) async {
      SystemGlass.debugOverrideEnabled = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var plainIconTaps = 0;
      var plainFilledTaps = 0;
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
                      key: const ValueKey('native-badged-icon'),
                      icon: const Badge(
                        isLabelVisible: true,
                        label: Text('3'),
                        child: Icon(Icons.filter_alt_outlined),
                      ),
                      onPressed: () {},
                    ),
                    LiquidFilledButton(
                      key: const ValueKey('native-filled-btn'),
                      onPressed: () {},
                      child: const Text('Apply'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LiquidTextField(
                  key: const ValueKey('native-input'),
                  controller: textController,
                  decoration: const InputDecoration(hintText: 'Search'),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 54,
                  child: LiquidChapterButton(
                    key: const ValueKey('native-chapter'),
                    title: 'Chapter 1',
                    date: '2026-12-27',
                    likes: '42',
                    onTap: () {},
                  ),
                ),
                const SizedBox(height: 8),
                SystemGlass.strip(
                  const ['One', 'Two'],
                  0,
                  (_) {},
                  stretch: true,
                ),
                const SizedBox(height: 8),
                PlainUiScope(
                  child: Row(
                    children: [
                      LiquidIconButton(
                        key: const ValueKey('plain-icon'),
                        icon: const Icon(Icons.checklist),
                        onPressed: () => plainIconTaps++,
                      ),
                      LiquidFilledButton(
                        key: const ValueKey('plain-filled'),
                        onPressed: () => plainFilledTaps++,
                        child: const Text('Fallback'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final badgedView = tester.widget<UiKitView>(
        find.descendant(
          of: find.byKey(const ValueKey('native-badged-icon')),
          matching: find.byType(UiKitView),
        ),
      );
      final badgedParams = badgedView.creationParams as Map<Object?, Object?>;
      expect(badgedView.viewType, 'venera/glass');
      expect(badgedParams['kind'], 'button');
      expect(badgedParams['symbol'], 'line.3.horizontal.decrease.circle');
      expect(badgedParams['badge'], '3');

      final chapterView = tester.widget<UiKitView>(
        find.descendant(
          of: find.byKey(const ValueKey('native-chapter')),
          matching: find.byType(UiKitView),
        ),
      );
      expect(
        (chapterView.creationParams as Map<Object?, Object?>)['kind'],
        'chapter',
      );

      expect(
        find.descendant(
          of: find.byType(PlainUiScope),
          matching: find.byType(UiKitView),
        ),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('plain-icon')));
      await tester.tap(find.byKey(const ValueKey('plain-filled')));
      expect(plainIconTaps, 1);
      expect(plainFilledTaps, 1);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'SliverSearchBar skips duplicate Flutter clear button under SystemGlass and fits compact native action strip on 360px screen',
    (tester) async {
      SystemGlass.debugOverrideEnabled = true;
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final searchController = SearchBarController(currentText: 'naruto');
      const stripKey = ValueKey('compact-search-tools');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SmoothCustomScrollView(
              slivers: [
                SliverSearchBar(
                  controller: searchController,
                  action: SizedBox(
                    key: stripKey,
                    width: 4.0 + 3 * 38.0 + 2 * 4.0,
                    height: 44,
                    child: GlassNode(
                      const {
                        'kind': 'tools',
                        'compact': true,
                        'labels': ['Multi-Select', 'Filter by tag', 'Settings'],
                        'symbols': [
                          'checklist',
                          'line.3.horizontal.decrease.circle',
                          'slider.horizontal.3',
                        ],
                        'badges': ['', '2', ''],
                      },
                      pick: (_) {},
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 600)),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      // Native UITextField owns clearButtonMode = .whileEditing; no duplicate Flutter clear icon.
      expect(find.byIcon(Icons.clear), findsNothing);

      final views = tester.widgetList<UiKitView>(find.byType(UiKitView)).toList();
      expect(views, hasLength(3));

      final backRect = tester.getRect(find.byType(LiquidIconButton));
      final inputRect = tester.getRect(find.byType(LiquidTextField));
      final stripRect = tester.getRect(find.byKey(stripKey));

      expect(backRect.right, lessThanOrEqualTo(inputRect.left));
      expect(inputRect.width, greaterThanOrEqualTo(150.0));
      expect(inputRect.right, lessThanOrEqualTo(stripRect.left));
      expect(stripRect.right, lessThanOrEqualTo(360.0));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'RandomComicDrawDialog disables Dialog clipping and keeps zero UiKitViews inside SingleChildScrollView under SystemGlass',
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

      final dialog = tester.widget<Dialog>(find.byType(Dialog));
      expect(dialog.clipBehavior, Clip.none);

      // Zero hybrid UiKitViews inside SingleChildScrollView prevents clipping black holes over cards.
      expect(
        find.descendant(
          of: find.byType(SingleChildScrollView),
          matching: find.byType(UiKitView),
        ),
        findsNothing,
      );

      // Native mode strip and pool selector remain real native UIKit Liquid Glass controls.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('draw-mode-strip')),
          matching: find.byType(UiKitView),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('draw-scope-toggle')),
          matching: find.byType(UiKitView),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'HomeRankView renders inside a single vertical Scrollable with native ActionStrip and zero TabBarView traps',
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

      expect(find.byType(TabBarView), findsNothing);

      // Native ActionStrip renders the rank group switcher.
      final stripViews = tester
          .widgetList<UiKitView>(find.byType(UiKitView))
          .where((v) {
            final params = v.creationParams as Map<Object?, Object?>?;
            return v.viewType == 'venera/glass' && params?['kind'] == 'strip';
          })
          .toList();
      expect(stripViews, hasLength(1));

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
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  test(
    'native iOS 26/27 Liquid Glass Swift sources stay intact without fake shader glass',
    () {
      expect(File('shaders/liquid_glass.frag').existsSync(), isFalse);
      expect(File('lib/components/liquid_glass.dart').existsSync(), isFalse);

      final appDelegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
      final nativeGlass = File('ios/Runner/NativeGlass.swift').readAsStringSync();
      final nativeChoices = File('ios/Runner/NativeChoices.swift').readAsStringSync();
      final nativeCatalog = File('ios/Runner/NativeCatalog.swift').readAsStringSync();

      expect(appDelegate, contains('call.method == "glassTagFilter"'));
      expect(appDelegate, contains('GlassTagFilterHost.show'));
      expect(appDelegate, contains('case "setDark":'));

      expect(nativeChoices, contains('final class GlassTagFilterHost'));
      expect(nativeChoices, contains('NativeTagFilterSheet'));

      expect(nativeGlass, contains('node.clipsToBounds = (kind == "input" || kind == "setting")'));
      expect(nativeGlass, contains('GlassBadge'));
      expect(nativeGlass, contains('compact = data["compact"] as? Bool == true'));

      expect(nativeCatalog, contains('import ImageIO'));
      expect(nativeCatalog, contains('CGImageSourceCreateThumbnailAtIndex'));
      expect(nativeCatalog, contains('decodeQueue'));
    },
  );
}
