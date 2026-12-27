import 'package:academy_app/data/gather.dart';
import 'package:academy_app/screens/gather_page.dart';
import 'package:academy_app/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map _m(String n, String c, int s, int at, {String? k}) => {
  'n': n,
  'c': c,
  's': s,
  'at': at,
  'k': ?k,
};

Future<void> _pumps(WidgetTester t, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('numbers, clock, share text', () {
    expect(gtNum('١٢٣ 456'), '123456');
    expect(gtSpaced('123456'), '123 456');
    expect(gtSpaced('12345'), '12345');
    expect(gtClock(61000), '01:01');
    expect(gtClock(-5), '00:00');
    expect(gtDigits(6), matches(RegExp(r'^\d{6}$')));
    expect(
      gtShareText('123456', '654321', 'شلة'),
      contains('الرمز السري: 654321'),
    );
    expect(gtCharName('Vita'), 'فيتا');
    expect(gtCharName('x'), 'شينو');
  });

  test('who is inside and where they sit', () {
    const now = 1000000;
    final m = {
      'me': _m('أنا', 'Vita', 3, 0),
      'a': _m('علي حسن', 'Vivi', 3, now - 1000),
      'b': _m('بنين', 'Vivi', 3, now - 2000),
      'gone': _m('راح', 'Vivi', 1, now - 80000),
    };
    expect(gtPresent(m, 'me', now).toSet(), {'me', 'a', 'b'});
    // seat 3 is taken by others: mine is the first free one
    expect(gtMySeat(m, 'me', now), 0);
    final s = gtSeats(m, 'me', 'Vivi', now);
    expect(s.first.me, isTrue);
    expect(s.first.char, 'Vivi');
    expect({for (final x in s) x.seat}.length, 3);
    expect(s.map((x) => x.uid), isNot(contains('gone')));
    // my own seat is kept while it is free and I am here
    final m2 = {'me': _m('أنا', 'Vita', 4, now - 10)};
    expect(gtMySeat(m2, 'me', now), 4);
  });

  test('the shared timer on the wall', () {
    const now = 100000;
    expect(gtTimerOn(null, now), isFalse);
    expect(gtClockText(null, now).$1, '--:--');
    final on = {'end': now + 90000, 'run': true};
    expect(gtTimerOn(on, now), isTrue);
    expect(gtClockText(on, now), ('01:30', 'تركيز سوية'));
    final over = {'end': now - 3000, 'run': true};
    expect(gtClockText(over, now), ('00:00', 'خلص الوكت!'));
    expect(gtClockText({'end': now - 9000, 'run': true}, now).$1, '--:--');
  });

  testWidgets('lobby: my gatherings, the join sheet checks the numbers', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(430, 900);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: appMessengerKey,
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: GatherPage(sample: [('123456', 'شلة الفيزياء')]),
        ),
      ),
    );
    await _pumps(t);
    expect(find.text('شلة الفيزياء'), findsOneWidget);
    expect(find.text('# 123 456'), findsOneWidget);
    await t.tap(find.text('ادخل برمز'));
    await _pumps(t);
    expect(find.text('ادخل تجمع'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '١٢٣');
    await t.ensureVisible(find.text('ادخل').last);
    await t.tap(find.text('ادخل').last);
    await _pumps(t);
    expect(find.text('رقم التجمع 6 أرقام'), findsOneWidget);
  });

  testWidgets('room drawn flat: people, chat bubble, reaction, timer', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(430, 900);
    addTearDown(t.view.reset);
    final now = DateTime.now().millisecondsSinceEpoch;
    await t.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: appMessengerKey,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: GatherRoomPage(
            id: '123456',
            use3d: false,
            sample: (
              me: 'me',
              meta: {'n': 'شلة الفيزياء', 'o': 'me', 'at': 1},
              members: {
                'me': _m('زهراء علي', 'Vita', 0, now, k: '654321'),
                'a': _m('حسين كريم', 'HairSample_Male', 2, now),
              },
              tm: null,
            ),
          ),
        ),
      ),
    );
    await _pumps(t);
    expect(find.text('شلة الفيزياء'), findsOneWidget);
    expect(find.text('# 123 456 · 2 داخلين'), findsOneWidget);
    expect(find.text('زهراء'), findsOneWidget);
    expect(find.text('حسين'), findsOneWidget);
    expect(find.text('--:--'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'يلا نبدي');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await _pumps(t);
    expect(find.text('يلا نبدي'), findsOneWidget);

    await t.tap(find.byIcon(Icons.local_fire_department_rounded));
    await _pumps(t, 4);
    expect(find.byIcon(Icons.local_fire_department_rounded), findsNWidgets(2));

    await t.tap(find.byTooltip('المؤقت'));
    await _pumps(t);
    await t.tap(find.text('25'));
    await _pumps(t);
    expect(find.text('تركيز سوية'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^2[45]:')), findsOneWidget);

    await t.tap(find.text('شارك'));
    await _pumps(t);
    expect(find.text('6'), findsWidgets);
    expect(find.text('123 456'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  });
}
