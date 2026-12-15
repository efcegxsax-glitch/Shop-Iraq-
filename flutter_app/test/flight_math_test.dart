import 'package:academy_app/data/flight_math.dart';
import 'package:flutter_test/flutter_test.dart';

// Reference values come from the website's js/flightmath.js run in node.
void main() {
  const b = (33.3152, 44.3661), s = (30.5085, 47.7835);
  const l = (51.5074, -0.1278), t = (35.6762, 139.6503);
  void near(double a, double e, [double tol = 1e-6]) =>
      expect(a, closeTo(e, tol));

  test('sphere', () {
    near(haversine(b, s), 448.7718344212919);
    near(haversine(b, l), 4090.1091145277537);
    near(haversine(l, t), 9558.574573653925);
    final p = gcPoint(b, l, .3), q = gcPoint(l, t, .5);
    near(p.$1, 40.44114046660371);
    near(p.$2, 33.80919609368785);
    near(q.$1, 68.99098553950425);
    near(q.$2, 89.63597171767762);
    near(gcHeading(b, l, 0), 313.2405095657491);
    near(gcHeading(b, l, .7), 294.54376124245516);
    near(gcHeading(l, t, .5), 113.67404081180729);
  });

  test('stateAt + sim', () {
    const f = Flight(fid: 'x', s: 1000000, du: 3600000, o: b, d: l);
    final ref = [
      (
        500000,
        0.0,
        0.0,
        33.3152,
        44.3661,
        313.2405095657491,
        'prepare',
        4090.1091145277537,
      ),
      (
        1002000,
        0.0005555555555555556,
        0.00025000062051658815,
        33.32149945170555,
        44.358083005343914,
        313.2405095657428,
        'boarding',
        4089.0865847111413,
      ),
      (
        2800000,
        .5,
        .5,
        44.57268683350847,
        25.542770275062207,
        301.3489202355656,
        'flying',
        2045.0545572638769,
      ),
      (
        4550000,
        0.9861111111111112,
        0.9937403081135356,
        51.45889259427679,
        0.23363876127329194,
        282.3932400658223,
        'landing',
        25.6028228389633,
      ),
      (9000000000, 1.0, 1.0, 51.5074, -0.1278, 282.11069483120974, 'done', 0.0),
    ];
    for (final r in ref) {
      final st = stateAt(f, r.$1);
      near(st.x, r.$2);
      near(st.p, r.$3);
      near(st.pos.$1, r.$4);
      near(st.pos.$2, r.$5);
      near(st.head, r.$6, 1e-4);
      expect(st.status, r.$7);
      near(st.distLeft, r.$8, 1e-4);
    }
    final m = flightSim(stateAt(f, 2800000)),
        u = flightSim(stateAt(f, 1200000));
    expect((m.alt, m.spd), (10500, 820));
    expect((u.alt, u.spd), (4650, 430));
  });

  test('cells', () {
    expect(cellsForPath(b, l, 12), [
      '30_56',
      '30_55',
      '31_55',
      '31_54',
      '32_54',
      '32_53',
      '32_52',
      '33_52',
      '33_51',
      '33_50',
      '34_50',
      '34_49',
    ]);
    expect(cellsForPath(b, s), ['30_56']);
    expect(cellsForBounds(20, 45, 30, 60, 10), [
      '30_56',
      '29_56',
      '30_55',
      '30_57',
      '31_56',
      '29_55',
      '29_57',
      '31_55',
      '31_57',
      '28_56',
    ]);
    expect(cellsForBounds(-80, 80, -200, 200), [
      '22_44',
      '22_45',
      '21_44',
      '21_45',
      '23_44',
      '23_45',
      '22_43',
      '22_46',
      '21_43',
      '21_46',
      '23_43',
      '23_46',
      '20_44',
      '20_45',
      '24_44',
      '24_45',
    ]);
  });

  test('mercator', () {
    const v = (lat: 33.0, lng: 44.0, z: 6.5, w: 400.0, h: 800.0);
    final p = project(v, 30.5, 47.78), u = unproject(v, 10, 700);
    near(p.$1, 443.2899875621679);
    near(p.$2, 589.2493694135337);
    near(u.$1, 29.00617666502693);
    near(u.$2, 41.04796729533939);
    final f = fitView([b, l], 400, 800, (t: 100, b: 300, l: 20, r: 20), 11);
    near(f.lat, 32.63493038197278);
    near(f.lng, 22.11914999999999);
    near(f.z, 3.5081705379397103);
  });

  test('names and formats', () {
    expect(flightNo('abc123xyz789'), 'IRQ-3046');
    expect(anonNo('abc123xyz789'), 398);
    expect(fmHash('hello'), 1335831723);
    expect(fmtHMS(3723400), '01:02:04');
    expect(fmtDur(5400000), '1 س 30 د');
    expect(fmtDur(7200000), '2 س ');
    expect(fmtDur(1500000), '25 د');
    expect(fmtKm(1234.56), '1235 كم');
    expect(fmtKm(12.345), '12.3 كم');
    expect(
      [coarse(33.31523, false), coarse(44.36616, true), coarse(-.1278, false)],
      [33.32, 44.4, -.13],
    );
    expect(
      [suggestMinutes(450), suggestMinutes(3900), suggestMinutes(10)],
      [60, 320, 25],
    );
    final n = nearestPlace(30.6, 47.7)!;
    expect(n.place.name, 'البصرة');
    near(n.km, 12.940118160755159);
    expect(searchPresets('اربيل').first.name, 'أربيل');
  });

  test('badges', () {
    FlRec r(String on, String dn, int dist, int du, [String st = 'done']) => (
      id: on,
      on: on,
      dn: dn,
      s: DateTime(2026, 1, 1, 12).millisecondsSinceEpoch,
      du: du,
      dist: dist,
      st: st,
    );
    final bs = flBadges([
      r('بغداد', 'البصرة', 450, 7200000),
      r('أربيل', 'لندن', 4000, 60000, 'cancel'),
    ]);
    final m = {for (final x in bs) x.id: x};
    expect(m['first']!.ok, isTrue);
    expect(m['far']!.ok, isFalse);
    expect(m['marathon']!.ok, isTrue);
    expect(m['explorer']!.v, closeTo(2 / 6, 1e-9));
    expect(m['night']!.ok, isFalse);
  });
}
