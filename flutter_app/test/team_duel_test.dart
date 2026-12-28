import 'package:academy_app/data/team_duel.dart';
import 'package:academy_app/screens/team_duel_page.dart';
import 'package:academy_app/screens/section_pages.dart';
import 'package:academy_app/widgets/team_duel_art.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

DuelSnapshot matchSample(
  String phase, {
  int side = 0,
  int winner = 0,
  bool host = true,
}) {
  const now = 1800000000000;
  return DuelSnapshot({
    'now': now,
    'room': phase == 'home'
        ? null
        : {
            'id': 'D1234ABCD',
            'host': host,
            'names': duelDefaults,
            'counts': [2, 1],
            'side': side,
            'phase': phase,
            'end': now + 12 * 86400000,
            'winner': phase == 'done' ? winner : -1,
            'reward': phase == 'done' && winner == side ? 2000 : 0,
            'players': [
              {'name': 'علي حسين', 'side': 0, 'minutes': 2100, 'me': side == 0},
              {'name': 'مريم أحمد', 'side': 0, 'minutes': 1740, 'me': false},
              {'name': 'حسين سعد', 'side': 1, 'minutes': 1680, 'me': side == 1},
            ],
          },
  });
}

void main() {
  test(
    'More has one searchable duel and the scoreboard uses study averages',
    () {
      expect(
        moreSections
            .expand((s) => s.$3)
            .where((i) => i.title == 'تحدي الأصدقاء')
            .length,
        1,
      );
      final r = matchSample('live').room!;
      expect(r.greenShare, closeTo(32 / 60, 1e-7));
      expect(r.mean(1), 1680);
      expect(duelTime(1920), '32 ساعة');
      expect(duelTime(85), '1 س و25 د');
    },
  );

  for (final phase in ['home', 'open', 'live', 'settling', 'done']) {
    testWidgets('Small RTL screen $phase', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 690);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: TeamDuelPage(request: (_) async => matchSample(phase)),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 740));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      if (phase != 'done') expect(find.byType(DuelArt), findsOneWidget);
      if (phase == 'live') {
        expect(find.text('ابدأ الدراسة'), findsOneWidget);
        await tester.ensureVisible(find.text('الفريق المنافس'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('الفريق المنافس'));
        await tester.pumpAndSettle();
        expect(find.text('حسين سعد'), findsOneWidget);
      }
      if (phase == 'done') expect(find.text('مبروك الفوز!'), findsOneWidget);
      if (phase == 'open') expect(find.text('ابدأ التحدّي'), findsOneWidget);
      if (phase == 'home') {
        await tester.tap(find.text('الأسود'));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -360));
        await tester.pumpAndSettle();
        await tester.tap(find.text('أنشئ تحدّي'));
        await tester.pumpAndSettle();
        expect(find.text('أنشئ الدعوة'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
