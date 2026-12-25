import 'package:academy_app/data/auth.dart';
import 'package:academy_app/screens/home_page.dart';
import 'package:academy_app/screens/leaderboard_page.dart';
import 'package:academy_app/screens/news_pages.dart';
import 'package:academy_app/screens/section_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every page of المزيد opened on a small phone, signed out and signed in
/// (offline: every request fails), with nothing thrown and nothing cut off.
void main() {
  final items = <(String, Widget)>[
    ('الرئيسية', Scaffold(body: HomePage(onShowAllNews: () {}))),
    ('الأخبار', const Scaffold(body: NewsPage())),
    ('العطل', const Scaffold(body: HolidaysPage())),
    ('الأوائل', const Scaffold(body: LeaderboardPage(inTab: true))),
    ('المزيد', const Scaffold(body: MorePage())),
    for (final s in moreSections)
      for (final i in s.$3)
        if (i.page != null) (i.title, i.page!),
  ];
  final sideways = {
    for (final s in moreSections)
      for (final i in s.$3)
        if (i.page != null && i.turns) i.title,
  };
  for (final (signed, wide) in [(false, false), (true, false), (true, true)]) {
    for (final it in items) {
      if (wide && !sideways.contains(it.$1)) continue;
      testWidgets(
        '${wide ? 'sideways ' : ''}${signed ? 'in' : 'out'}: ${it.$1}',
        (t) async {
          SharedPreferences.setMockInitialValues({
            'isp_did': 'abcdefgh12345678xyz',
          });
          Auth.instance.uid = signed ? 'testUid0000000000000001' : null;
          addTearDown(() => Auth.instance.uid = null);
          t.view.physicalSize = wide
              ? const Size(568, 320)
              : const Size(320, 568);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final errs = <String>[];
          final old = FlutterError.onError;
          FlutterError.onError = (d) =>
              errs.add(d.exceptionAsString().split('\n').first);
          addTearDown(() => FlutterError.onError = old);
          await t.pumpWidget(
            MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: it.$2,
              ),
            ),
          );
          for (var k = 0; k < 12; k++) {
            await t.pump(const Duration(milliseconds: 250));
          }
          await t.pumpWidget(const SizedBox());
          for (var k = 0; k < 8; k++) {
            await t.pump(const Duration(seconds: 1));
          }
          FlutterError.onError = old;
          expect(errs.toSet().toList(), isEmpty);
        },
      );
    }
  }
}
