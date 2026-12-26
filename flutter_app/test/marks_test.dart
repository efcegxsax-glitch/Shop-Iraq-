import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/mods.dart';
import 'package:academy_app/screens/chat_pages.dart';
import 'package:academy_app/screens/leaderboard_page.dart';
import 'package:academy_app/widgets/marks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «باند» and «غشاش» where students see each other.
void main() {
  final m = ModStore.instance;
  final now = DateTime.now().millisecondsSinceEpoch;
  tearDown(() {
    m.apply(null, false);
    Auth.instance.uid = null;
  });

  test('a ban with an end stops showing when it ends', () {
    m.apply(
      null,
      false,
      marks: {
        'a': {'b': 0},
        'b': {'b': now + 60000, 'c': true},
        'c': {'b': now - 1},
        'd': {'c': true},
      },
    );
    expect(
      [for (final u in 'abcde'.split('')) m.isBanned(u)],
      [
        true, true, false, false, false, //
      ],
    );
    expect(
      [for (final u in 'abcde'.split('')) m.isCheat(u)],
      [
        false, true, false, true, false, //
      ],
    );
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('leaderboard at $w', (t) async {
      t.view.physicalSize = Size(w * 2, 1700 * 2);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      m.apply(
        null,
        false,
        marks: {
          'u2': {'b': 0},
          'u3': {'c': true},
          'u5': {'b': 0, 'c': true},
          'u6': {'c': true},
        },
      );
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: LeaderboardPage(
              sample: {
                for (var i = 1; i <= 8; i++)
                  'u$i': {
                    'name': 'محمد علي حسين كاظم $i',
                    'grade': 'scientific',
                    'points': 1000 * (9 - i),
                  },
              },
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull);
      expect(find.byType(BanFace), findsNWidgets(2));
      expect(find.byType(BanTag), findsNWidgets(2));
      expect(find.byType(CheatBadge), findsNWidgets(3));
    });

    testWidgets('a banned friend goes once opened, at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 2, 844 * 2);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      Auth.instance.uid = 'me';
      m.apply(
        null,
        false,
        marks: {
          'a': {'b': 0, 'c': true},
        },
      );
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ChatListPage(
              seed: [
                for (final (u, n) in [
                  ('a', 'علي حسن محمد الطويل جداً جداً'),
                  ('b', 'زينب'),
                ])
                  {
                    'otherUid': u,
                    'otherName': n,
                    'lastMessage': 'هلا شلونك؟',
                    'lastAt': now - 60000,
                  },
              ],
            ),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.byType(BanTag), findsOneWidget);
      await t.tap(find.byType(BanTag));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('هذا الحساب باند'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(t.takeException(), isNull);
      await t.tap(find.byTooltip('رجوع').last);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(BanTag), findsNothing);
      expect(find.text('زينب'), findsOneWidget);
      await t.pump(const Duration(seconds: 30));
    });
  }
}
