import 'dart:convert';
import 'dart:io';

import 'package:academy_app/data/auth.dart';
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
    // no page shares or opens the old site any more (only the 3D room's
    // pictures are still read from it)
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final s = f.readAsStringSync();
      final uses = RegExp(
        r'oldSiteUrl|Shop-Iraq-',
        caseSensitive: false,
      ).allMatches(s).length;
      if (f.path.endsWith('common.dart')) continue;
      if (f.path.endsWith('gather_page.dart')) {
        expect(uses, 1, reason: f.path); // gtPic
        continue;
      }
      expect(uses, 0, reason: f.path);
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
