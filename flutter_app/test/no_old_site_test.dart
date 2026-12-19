import 'dart:convert';
import 'dart:io';

import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/gather.dart';
import 'package:academy_app/screens/gather_page.dart';
import 'package:academy_app/screens/legal_page.dart';
import 'package:academy_app/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the old website is never a link the app opens', () {
    expect(isOldSite('https://efcegxsax-glitch.github.io/Shop-Iraq-/'), isTrue);
    expect(
      isOldSite('https://efcegxsax-glitch.github.io/Shop-Iraq-/terms.html'),
      isTrue,
    );
    expect(
      isOldSite('https://EFCEGXSAX-glitch.github.io/shop-iraq-/?x=1'),
      isTrue,
    );
    expect(isOldSite(appSiteUrl), isFalse);
    expect(isOldSite('https://www.youtube.com/'), isFalse);
    // nothing in the app reads, shares or opens the old site any more
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('common.dart')) continue;
      final s = f.readAsStringSync();
      expect(
        RegExp(r'oldSiteUrl|Shop-Iraq-', caseSensitive: false).hasMatch(s),
        isFalse,
        reason: f.path,
      );
    }
    // nor do the 3D pages: their code and models are served with the app
    for (final f in [
      'g3d_room.html',
      'garden3d.html',
      'forest3d.html',
      'forest3d/scene.js',
      'compass3d.html',
      'compass3d/scene.js',
      'x3d_shell.js',
      'bio3d.html',
      'phys3d.html',
    ]) {
      final s = File('web/$f').readAsStringSync();
      expect(s.contains('Shop-Iraq-'), isFalse, reason: f);
    }
    for (final f in [
      'js/gather3d.js',
      'tree3d/scene.js',
      'tree3d/lib/tree.js',
      'tree3d/assets/bark/oak_color_1k.jpg',
      'tree3d/assets/leaves/ash_color.png',
      'tree3d/assets/grass.glb',
      'tree3d/assets/leaves/pine_color.png',
      'forest3d.html',
      'forest3d/scene.js',
      'compass3d.html',
      'compass3d/scene.js',
      'forest3d/assets/iraq_geo.json',
      'forest3d/assets/iraq-dem.png',
      'forest3d/assets/iraq-mask.png',
      'forest3d/assets/iraq-sat-4k.jpg',
      'forest3d/assets/iraq-sat-2k.jpg',
      'forest3d/assets/clouds.png',
      'js/phys.js',
      'js/bio/cell.js',
      'js/phys/ch1.js',
      'js/vendor/three.module.min.js',
      'js/vendor/pp/postprocessing/EffectComposer.js',
      'css/app.css',
      'g3d/c/Vita.vrm',
      'g3d/f/book_set.gltf',
    ]) {
      expect(File('web/$f').existsSync(), isTrue, reason: f);
    }
  });

  test('every 3D character has its picture in the app', () {
    for (final c in gtChars) {
      expect(gtPic(c.$1), startsWith('assets/g3d/'));
      expect(File(gtPic(c.$1)).existsSync(), isTrue, reason: c.$1);
      expect(File('web/g3d/c/${c.$1}.vrm').existsSync(), isTrue, reason: c.$1);
    }
  });

  test('an invite link is kept until the sign-up, once', () async {
    SharedPreferences.setMockInitialValues({});
    const friend = 'abcdefghijklmnopqrstuvwx12';
    await Auth.rememberInviteRef(Uri.parse('$appSiteUrl?ref=$friend'));
    await Auth.rememberInviteRef(
      Uri.parse('$appSiteUrl?ref=zzzzzzzzzzzzzzzzzzzzzzzz'),
    );
    expect(await Auth.takeInviteRef('newuser'), friend);
    expect(await Auth.takeInviteRef('newuser'), isNull);
    // not yourself, not a bad id, not older than 30 days
    await Auth.rememberInviteRef(Uri.parse('$appSiteUrl?ref=$friend'));
    expect(await Auth.takeInviteRef(friend), isNull);
    await Auth.rememberInviteRef(Uri.parse('$appSiteUrl?ref=bad/../x'));
    expect(await Auth.takeInviteRef('u'), isNull);
    SharedPreferences.setMockInitialValues({
      'isp_ref': jsonEncode({'c': friend, 't': 1000}),
    });
    expect(await Auth.takeInviteRef('u'), isNull);
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('terms and privacy show inside the app at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      for (final p in [false, true]) {
        await t.pumpWidget(
          MaterialApp(
            key: ValueKey(p),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: LegalPage(privacy: p),
            ),
          ),
        );
        expect(t.takeException(), isNull);
        expect(
          find.text(p ? 'سياسة الخصوصية' : 'شروط الاستخدام'),
          findsOneWidget,
        );
        expect(
          find.text(p ? 'خصوصيتك تهمنا' : 'مجتمع طلابي محترم'),
          findsOneWidget,
        );
        await t.drag(find.byType(ListView), const Offset(0, -3000));
        await t.pump();
        expect(t.takeException(), isNull);
      }
    });
  }
}
