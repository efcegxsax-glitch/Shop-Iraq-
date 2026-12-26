import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/live_study.dart';
import 'package:academy_app/data/study_clock.dart';
import 'package:academy_app/widgets/live_study_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const now = 1000000;

  test('counts whoever is still studying, once each', () {
    final r = liveNow({
      'a': {'gov': 'بغداد', 'until': now + 1},
      'b': {'gov': 'بغداد', 'until': now + 9, 't': 'glow'},
      'c': {'gov': 'البصرة', 'until': now - 1}, // over
      'd': {'gov': '', 'until': now + 9, 't': liveTag}, // no governorate
      'e': 'junk',
      'f': {'gov': 'نينوى', 'until': 'x'},
    }, now);
    expect(r.total, 3);
    expect(r.govs, {'بغداد'});
    expect(liveNow(null, now).total, 0);
    expect(liveNow(null, now).govs, isEmpty);
  });

  test("another timer's entry is left alone", () {
    expect(liveTaken({'until': now + 1}, now), isTrue);
    expect(liveTaken({'until': now + 1, 't': 'glow'}, now), isTrue);
    expect(liveTaken({'until': now + 1, 't': liveTag}, now), isFalse);
    expect(liveTaken({'until': now - 1}, now), isFalse);
    expect(liveTaken(null, now), isFalse);
  });

  group('the mark', () {
    final l = LiveStudy.instance;
    Object? node;
    var puts = 0;
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'isp_did': 'abcdefgh12345678xyz',
      });
      l.debugReset();
      node = null;
      puts = 0;
      Auth.instance.uid = 'testUid0000000000000001';
      l.debugGet = (_) async => node;
      l.debugPut = (p, v) async {
        expect(p, 'focusLive/testUid0000000000000001');
        node = v;
        puts++;
        return true;
      };
    });
    tearDown(() {
      l.debugReset();
      Auth.instance.uid = null;
      StudyClock.ytStudying = false;
    });

    test('is written while a timer runs and cleared when it stops', () async {
      var on = false;
      LiveStudy.watch(l, () => on);
      await l.beat();
      expect(puts, 0);
      on = true;
      await l.beat();
      expect((node as Map)['t'], liveTag);
      await l.beat(); // within the same minute
      expect(puts, 1);
      on = false;
      await l.beat();
      expect(node, isNull);
      await l.beat();
      expect(puts, 2);
    });

    test('is not written over a forest session, nor signed out', () async {
      StudyClock.ytStudying = true;
      final forest = {'gov': 'بغداد', 'until': 9e15.toInt(), 'dev': 'x'};
      node = forest;
      await l.beat();
      expect(puts, 0);
      StudyClock.ytStudying = false;
      await l.beat();
      expect(node, forest);
      node = null;
      StudyClock.ytStudying = true;
      Auth.instance.uid = null;
      await l.beat();
      expect(puts, 0);
    });
  });

  for (final w in [320.0, 390.0]) {
    for (final (n, text) in [
      (0, 'كون أول واحد يدرس هسه'),
      (1, '1  يدرس هسه'),
      (12345, '12345  يدرسون هسه'),
    ]) {
      testWidgets('the card at $w with $n', (t) async {
        t.view.physicalSize = Size(w, 600);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        var taps = 0;
        await t.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    LiveStudyCard(
                      onStudy: () => taps++,
                      sample: (total: n, govs: n == 0 ? {} : {'بغداد'}),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await t.pump();
        expect(find.text(text, findRichText: true), findsOneWidget);
        expect(t.getSize(find.byKey(const Key('live-study'))).height, 76);
        await t.tap(find.byKey(const Key('live-study')));
        expect(taps, 1);
        expect(t.takeException(), isNull);
      });
    }
  }
}
