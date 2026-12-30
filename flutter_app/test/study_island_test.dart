import 'package:academy_app/data/study_island.dart';
import 'package:academy_app/screens/study_island_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class FakeIslandService implements IslandService {
  int minutes, level, points;
  bool shared = false, offline = false;
  final Set<String> owned, visible;
  FakeIslandService({
    this.minutes = 365,
    this.level = 3,
    this.points = 240,
    Set<String> initial = const {'lights', 'palm', 'desk'},
  }) : owned = {...initial},
       visible = {...initial};
  @override
  Future<List<IslandFriend>> friends() async => [
    (id: 'a', name: 'مريم علي'),
    (id: 'b', name: 'حسين كريم'),
    (id: 'c', name: 'نور أحمد'),
  ];
  @override
  Future<IslandView> act(
    String action, [
    Map<String, Object> args = const {},
  ]) async {
    if (offline) {
      throw const IslandIssue('تعذّر الاتصال');
    }
    const prices = {
      'palm': 20,
      'bench': 25,
      'cherry': 45,
      'desk': 35,
      'shade': 40,
      'lights': 30,
    };
    switch (action) {
      case 'visit':
        return const IslandView(
          level: 5,
          placed: {'shade', 'lights', 'cherry', 'bench', 'palm', 'desk'},
        );
      case 'load':
        break;
      case 'build':
        if (args['level'] == level + 1 &&
            minutes >= islandLevels[level + 1].minutes) {
          level++;
        }
      case 'buy':
        final id = args['item'] as String;
        if (prices[id] != args['price'] || prices[id]! > points) {
          throw const IslandIssue('الرصيد');
        }
        if (owned.add(id)) {
          visible.add(id);
          points -= prices[id]!;
        }
      case 'place':
        final id = args['item'] as String;
        if (args['show'] == true) {
          visible.add(id);
        } else {
          visible.remove(id);
        }
      case 'share':
        shared = args['allow'] == true;
      default:
        throw ArgumentError(action);
    }
    return IslandView(
      level: level,
      minutes: minutes,
      shared: shared,
      points: points,
      owned: {...owned},
      placed: {...visible},
      prices: prices,
    );
  }
}

void main() {
  test('Baghdad time and privacy of a public island', () {
    expect(islandTime(DateTime.utc(2026, 2, 1, 3)), IslandSky.day);
    expect(islandTime(DateTime.utc(2026, 2, 1, 15)), IslandSky.night);
    final v = IslandView.fromJson({
      'level': 5,
      'minutes': 378,
      'points': 233,
      'shared': true,
      'owned': ['palm'],
      'placed': ['bench', 'bogus'],
    }, visitor: true);
    expect(v.owned, isEmpty);
    expect(v.minutes, 0);
    expect(v.points, 0);
    expect(v.shared, isFalse);
    expect(v.placed, {'bench'});
  });
  test('the server\'s answers, and what each refusal says', () {
    final v = islandAnswer(200, {
      'level': 2,
      'minutes': 95,
      'points': 80,
      'shared': true,
      'owned': ['palm'],
      'placed': ['palm'],
      'prices': {'palm': 20},
    });
    expect((v.level, v.minutes, v.points, v.shared), (2, 95, 80, true));
    expect(v.owned, {'palm'});
    expect(v.placed, {'palm'});
    expect(v.prices, {'palm': 20});
    final guest = islandAnswer(200, {
      'level': 3,
      'placed': ['desk'],
      'points': 9,
    }, visitor: true);
    expect((guest.level, guest.points), (3, 0));
    expect(guest.placed, {'desk'});
    String says(int code, [String? e]) {
      try {
        islandAnswer(code, {'error': ?e});
      } on IslandIssue catch (x) {
        return x.message;
      }
      return '';
    }

    expect(says(400, 'balance'), 'رصيدك ما يكفي');
    expect(says(403, 'private'), 'الجزيرة مو مفتوحة للزيارة هسه');
    expect(says(400, 'empty'), 'خدمة الجزيرة بعد ما تفعّلت');
    expect(says(401, 'signin'), 'سجّل دخولك من جديد');
    expect(says(503, 'db'), startsWith('ما تم الطلب'));
  });
  Future<void> start(
    WidgetTester t,
    FakeIslandService service, [
    Size size = const Size(396, 858),
  ]) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: StudyIslandPage(service: service)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
  }

  Future<void> press(WidgetTester t, String key) async {
    await t.tap(find.byKey(Key(key)));
    await t.pump();
    for (int i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 155));
    }
    expect(t.takeException(), isNull);
  }

  testWidgets('build, confirm purchase, hide and place for free', (t) async {
    final f = FakeIslandService();
    await start(t, f);
    await press(t, 'study');
    expect(f.level, 4);
    await press(t, 'shop');
    await press(t, 'item-cherry');
    expect(f.points, 240);
    await press(t, 'buy');
    expect(f.points, 195);
    expect(f.visible, contains('cherry'));
    await press(t, 'shop');
    await press(t, 'item-cherry');
    expect(f.visible, isNot(contains('cherry')));
    await press(t, 'shop');
    await press(t, 'item-cherry');
    expect(f.points, 195);
    expect(f.visible, contains('cherry'));
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('sharing is optional, visits have no controls or balance', (
    t,
  ) async {
    final f = FakeIslandService();
    await start(t, f);
    await press(t, 'friends');
    await press(t, 'sharing');
    expect(f.shared, isTrue);
    await press(t, 'friends');
    await press(t, 'friend-a');
    expect(find.byKey(const Key('shop')), findsNothing);
    expect(find.byKey(const Key('study')), findsNothing);
    expect(find.text('240'), findsNothing);
    await press(t, 'return');
    expect(find.text('240'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('recover and avoid accidental or unaffordable purchases', (
    t,
  ) async {
    final f = FakeIslandService(points: 4, minutes: 14, level: 0)
      ..offline = true;
    await start(t, f);
    f.offline = false;
    await press(t, 'retry');
    expect(find.text('ابدأ الدراسة'), findsOneWidget);
    await press(t, 'shop');
    await press(t, 'item-cherry');
    await press(t, 'buy');
    expect(f.points, 4);
    expect(f.owned, isNot(contains('cherry')));
    await t.pumpWidget(const SizedBox());
  });
  for (final size in [
    const Size(320, 568),
    const Size(800, 1090),
    const Size(800, 390),
  ]) {
    testWidgets('orbit, weather and stages on $size', (t) async {
      await start(t, FakeIslandService(level: 1, minutes: 63), size);
      await press(t, 'sky-night');
      await t.dragFrom(
        t.getCenter(find.byKey(const Key('orbit'))),
        const Offset(-89, -55),
      );
      await t.pump();
      await press(t, 'sky-rain');
      await press(t, 'areas');
      await press(t, 'close-sheet');
      await t.pumpWidget(const SizedBox());
    });
  }
}
