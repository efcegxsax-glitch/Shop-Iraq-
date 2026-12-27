import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/study_log.dart';
import 'package:academy_app/screens/section_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every timer of جلساتي has the subject button, and it picks the subject.
void main() {
  final items = {
    for (final s in moreSections)
      for (final i in s.$3)
        if (subjectTimers.contains(i.title)) i.title: i,
  };

  test('every timer in the list is in المزيد', () {
    expect(items.keys.toSet(), subjectTimers);
  });

  for (final (w, h) in [(320.0, 568.0), (568.0, 320.0)]) {
    for (final it in items.values) {
      // only the timers that turn sideways are opened sideways
      if (w > h && !it.turns) continue;
      testWidgets('${it.title} at ${w.toInt()}x${h.toInt()}', (t) async {
        SharedPreferences.setMockInitialValues({
          'isp_did': 'abcdefgh12345678xyz',
        });
        Auth.instance.uid = 'testUid0000000000000001';
        addTearDown(() => Auth.instance.uid = null);
        t.view.physicalSize = Size(w, h);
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
              child: Builder(
                builder: (c) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () => it.go(c),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('open'));
        for (var k = 0; k < 8; k++) {
          await t.pump(const Duration(milliseconds: 250));
        }
        expect(find.byKey(const Key('subject-float')), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        for (var k = 0; k < 8; k++) {
          await t.pump(const Duration(seconds: 1));
        }
        FlutterError.onError = old;
        expect(errs.toSet().toList(), isEmpty);
      });
    }
  }

  testWidgets('tap picks the subject, drag moves it and is kept', (t) async {
    StudyLog.instance.debugResetQueue();
    SharedPreferences.setMockInitialValues({'isp_did': 'abcdefgh12345678xyz'});
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final it = items['شناشيل']!;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) =>
              TextButton(onPressed: () => it.go(c), child: const Text('open')),
        ),
      ),
    );
    await t.tap(find.text('open'));
    for (var k = 0; k < 6; k++) {
      await t.pump(const Duration(milliseconds: 250));
    }
    final f = find.byKey(const Key('subject-float'));
    final before = t.getTopLeft(f);
    await t.drag(f, const Offset(120, 200));
    await t.pump();
    final after = t.getTopLeft(f);
    expect(after.dy, greaterThan(before.dy + 100));
    expect(
      (await SharedPreferences.getInstance()).getString('isp_subject_pos'),
      isNotNull,
    );
    await t.tap(f);
    for (var k = 0; k < 6; k++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    await t.tap(find.byKey(const Key('sub-الكيمياء')));
    for (var k = 0; k < 6; k++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(StudyLog.instance.subject, 'الكيمياء');
    expect(find.byKey(const Key('subject-float-dot')), findsOneWidget);
    await StudyLog.instance.setSubject('');
    await t.pumpWidget(const SizedBox());
    for (var k = 0; k < 8; k++) {
      await t.pump(const Duration(seconds: 1));
    }
  });
}
