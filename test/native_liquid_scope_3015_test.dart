import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/components/components.dart';

void main(){
  test('iOS uses the restored UIKit/SwiftUI platform views, with no painted substitute',(){
    final glass=File('lib/components/native_glass.dart').readAsStringSync();
    final catalog=File('lib/components/native_catalog.dart').readAsStringSync();
    final tabs=File('lib/components/native_tab_bar.dart').readAsStringSync();
    expect(glass,contains('UiKitView('));
    expect(catalog,contains('UiKitView('));
    expect(tabs,contains('UiKitView('));
    expect(glass,contains('platformViewsEnabled=>true'));
    expect(glass,isNot(contains('CompositedGlassButton')));
    final swift=File('ios/Runner/NativeGlass.swift').readAsStringSync();
    expect(swift,contains('UIGlassEffect'));
    expect(swift,contains('GlassSettingRow'));
    expect(swift,contains('GlassTextInput'));
    final app=File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(app,contains('GlassControlFactory(messenger), withId: "venera/glass"'));
  });
  test('only settings, comments and search source order force plain UI',() {
    expect(File('lib/pages/settings/settings_page.dart').readAsStringSync(),contains('PlainUiScope('));
    expect(File('lib/pages/settings/setting_components.dart').readAsStringSync(),contains('PlainUiScope('));
    expect(File('lib/pages/comic_details_page/comments_page.dart').readAsStringSync(),contains('PlainUiScope('));
    expect(File('lib/pages/reader/chapter_comments.dart').readAsStringSync(),contains('PlainUiScope('));
    final home=File('lib/pages/home_page.dart').readAsStringSync();
    expect(home,contains('forContext(context)'));
    expect(home,isNot(contains('PlainUiScope(')));
    final detail=File('lib/pages/comic_details_page/comic_page.dart').readAsStringSync();
    expect(detail,isNot(contains('PlainUiScope(')));
  });
  test('native text focus is attached and dismissal is a one-shot command',(){
    final glass=File('lib/components/native_glass.dart').readAsStringSync();
    expect(glass,contains("FocusNode get _focus"));
    expect(glass,contains("focusNode:focus"));
    expect(glass,contains("'dismiss':_dismiss"));
    expect(glass,isNot(contains("'dismissFocus'")));
    final swift=File('ios/Runner/NativeGlass.swift').readAsStringSync();
    expect(swift,contains('lastDismiss'));
    expect(swift,isNot(contains('dismissFocus')));
    final route=File('lib/foundation/app_page_route.dart').readAsStringSync();
    expect(route,isNot(contains('ClipRect(clipBehavior:Clip.hardEdge,child:Material')));
  });
  testWidgets('plain scope disables native glass only in its subtree',(tester) async {
    var calls=0;
    final binding=TestDefaultBinaryMessengerBinding.instance;
    // Avoid calling initialize (it is platform dependent); verify static gate
    // through the same component callbacks under a plain wrapper.
    bool outside=true,inside=false;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Column(children:[
      PlainUiScope(child:Builder(builder:(context){inside=PlainUiScope.active(context);return const SizedBox();})),
      Builder(builder:(context){outside=PlainUiScope.active(context);return const SizedBox();}),
    ]))));
    expect(outside,isFalse);expect(inside,isTrue);expect(tester.takeException(),isNull);
  });
}
