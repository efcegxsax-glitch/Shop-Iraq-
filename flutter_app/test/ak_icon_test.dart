import 'package:academy_app/screens/home_page.dart';
import 'package:academy_app/screens/section_pages.dart';
import 'package:academy_app/widgets/ak_icon.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every illustration is bundled and every More destination has its own icon',
    () async {
      expect(AkArt.values, hasLength(105));
      final assets = await AssetManifest.loadFromAssetBundle(rootBundle);
      final included = assets.listAssets().toSet();
      for (final art in AkArt.values) {
        expect(included, contains(art.asset), reason: art.name);
      }
      // جزيرتي الدراسية keeps the forest's picture, as its design was approved
      final items = [
        for (final group in moreSections)
          for (final it in group.$3)
            if (it.title != 'جزيرتي الدراسية') it,
      ];
      expect(items.map((it) => it.artwork).toSet(), hasLength(items.length));
      expect(
        items.singleWhere((it) => it.title == 'تحدي الأصدقاء').artwork,
        AkArt.teamDuel,
      );
      expect(
        items.singleWhere((it) => it.title == 'شباك العاصفة').artwork,
        AkArt.stormWindow,
      );
      expect(
        items.singleWhere((it) => it.title == 'مطر بغداد').artwork,
        AkArt.baghdadRain,
      );
    },
  );

  testWidgets('state changes swap artwork without changing size or label', (
    t,
  ) async {
    for (final art in [
      AkArt.play,
      AkArt.pause,
      AkArt.stop,
      AkArt.sound,
      AkArt.mute,
    ]) {
      await t.pumpWidget(
        MaterialApp(
          home: Center(
            child: AkIcon(art.fallback, size: 28, semanticLabel: art.name),
          ),
        ),
      );
      final icon = find.byType(AkIcon);
      expect(t.getSize(icon), const Size.square(28));
      final image = t.widget<Image>(
        find.descendant(of: icon, matching: find.byType(Image)),
      );
      expect((image.image as AssetImage).assetName, art.asset);
      expect(find.bySemanticsLabel(art.name), findsOneWidget);
    }
  });

  testWidgets('news bookmarks distinguish the outline from saved artwork', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(home: Center(child: AkIcon(Icons.bookmark_border))),
    );
    expect(find.byType(Image), findsNothing);
    await t.pumpWidget(
      const MaterialApp(home: Center(child: AkIcon(Icons.bookmark))),
    );
    final image = t.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, AkArt.bookmark.asset);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('Arabic news shortcut and More search work at $width', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(width, 812);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var opened = 0;
      Widget page(Widget body) => MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: body),
        ),
      );
      await t.pumpWidget(page(HomePage(onShowAllNews: () => opened++)));
      // nothing the bottom bar already has
      for (final dup in ['الأخبار', 'العطل', 'الأوائل']) {
        expect(find.text(dup), findsNothing);
      }
      for (final chip in ['الامتحانات', 'النتائج', 'القبول', 'المدارس']) {
        expect(find.text(chip), findsOneWidget);
      }
      expect(opened, 0);
      await t.pumpWidget(page(const MorePage()));
      await t.enterText(find.byType(TextField).first, 'شباك العاصفة');
      await t.pump();
      expect(
        find.byWidgetPredicate((w) => w is Text && w.data == 'شباك العاصفة'),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is AkIcon && w.artwork == AkArt.stormWindow,
        ),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox());
    });
  }
}
