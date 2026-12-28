import 'package:academy_app/data/crash_report.dart';
import 'package:academy_app/screens/intro_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('crash report', () {
    test('the key is the website\'s: day and the same hash', () {
      expect(CrashReport.day(DateTime(2026, 3, 7)), '2026-03-07');
      // js: h = (Math.imul(h, 31) + c) | 0, then (h >>> 0).toString(36)
      var h = 0;
      for (final c in 'abc'.codeUnits) {
        h = (h * 31 + c) & 0xFFFFFFFF;
      }
      expect(CrashReport.hash('abc'), h.toRadixString(36));
      expect(CrashReport.hash('abc'), (96354).toRadixString(36));
    });

    test('where: the first line of the app\'s own code', () {
      const st =
          '#0 Foo.bar (package:flutter/src/x.dart:10:5)\n'
          '#1 TimerPage.build (package:academy_app/screens/timer_page.dart:120:7)\n'
          '#2 main (package:academy_app/main.dart:3:1)';
      expect(CrashReport.where(st), ('lib/screens/timer_page.dart', 120, 7));
      expect(CrashReport.where('nothing here'), ('', 0, 0));
    });

    test('a record holds only the allowed fields, cut to the rules\' sizes', () {
      final b = CrashReport.build(
        'x' * 900,
        StackTrace.fromString(
          '#0 A (package:academy_app/screens/timer_page.dart:5:2)\n${'y' * 3000}',
        ),
        DateTime(2026, 1, 2),
      )!;
      expect(b.key, startsWith('2026-01-02_'));
      expect(b.key.length <= 40, isTrue);
      expect(b.rec.keys.toSet(), {
        'msg', 'src', 'line', 'col', 'stack', 'view', 'dev', 'ver', //
      });
      expect((b.rec['msg'] as String).length, 300);
      expect((b.rec['stack'] as String).length, 1200);
      expect(b.rec['view'], 'timer_page');
      expect(b.rec['line'], 5);
    });

    test('no internet is not an app error', () {
      for (final e in [
        'SocketException: Failed host lookup',
        'ClientException: Connection closed',
        'TimeoutException after 0:00:20',
      ]) {
        expect(CrashReport.build(e, null, DateTime(2026)), isNull, reason: e);
      }
      expect(CrashReport.build('   ', null, DateTime(2026)), isNull);
    });
  });

  group('intro', () {
    testWidgets('three pages, then it is done and remembered', (t) async {
      SharedPreferences.setMockInitialValues({});
      var done = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: IntroPage(onDone: () => done++),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(introSlides[0].title), findsOneWidget);
      expect(find.text('التالي'), findsOneWidget);
      await t.tap(find.byKey(const Key('intro-next')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('intro-next')));
      await t.pumpAndSettle();
      expect(find.text('يلا نبدي'), findsOneWidget);
      await t.tap(find.byKey(const Key('intro-next')));
      await t.pumpAndSettle();
      expect(done, 1);
      expect(await IntroSeen.get(), isTrue);
    });

    testWidgets('skip ends it at once', (t) async {
      SharedPreferences.setMockInitialValues({});
      var done = 0;
      await t.pumpWidget(MaterialApp(home: IntroPage(onDone: () => done++)));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('intro-skip')));
      await t.pumpAndSettle();
      expect(done, 1);
      expect(await IntroSeen.get(), isTrue);
    });

    test('seen already: never shown again', () async {
      SharedPreferences.setMockInitialValues({IntroSeen.key: true});
      expect(await IntroSeen.get(), isTrue);
    });
  });
}
