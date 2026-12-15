import 'dart:ui' as ui;

import 'package:academy_app/data/flight_math.dart';
import 'package:academy_app/data/flight_store.dart';
import 'package:academy_app/widgets/flight_scene.dart';
import 'package:academy_app/widgets/tile_map.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the scene draws a flight at every stage, with others and clusters', () {
    final map = TileMapController()
      ..w = 400
      ..h = 800;
    final sc = FlightScene(map);
    final now = sc.now();
    // other students: a crowd near Baghdad (clusters) and a few alone
    final st = FlightStore.instance;
    for (var i = 0; i < 40; i++) {
      final id = 'o$i';
      st.others[id] = FlOther(
        id,
        Flight(
          fid: id,
          s: now - 600000,
          du: 3600000,
          o: (33.3 + i * .01, 44.3),
          d: (30.5, 47.7 + i * .02),
          n: 100 + i,
        ),
      );
    }
    sc.showOthers = true;
    for (final el in [-5000, 2000, 1800000, 3560000, 3700000]) {
      sc.hero = Flight(
        fid: 'abc123xyz789',
        s: now - el,
        du: 3600000,
        o: (33.3152, 44.3661),
        d: (30.5085, 47.7835),
        on: 'بغداد',
        dn: 'البصرة',
        sty: 'classic',
        sh: true,
      );
      for (final cam in ['follow', 'overview', 'free']) {
        sc.setCam(cam);
        for (final z in [4.0, 7.0, 9.5]) {
          map.setView(32, 46, z);
          sc.frame();
          final r = ui.PictureRecorder();
          sc.paint(ui.Canvas(r), const ui.Size(400, 800));
          r.endRecording().dispose();
          expect(sc.hits.where((h) => h.hero), hasLength(1));
        }
      }
    }
    // a stunt, a replay and a tap
    expect(sc.stunt('spin'), isTrue);
    sc.replay = FlReplay(sc.hero!)..base = 1000;
    sc.frame();
    final r = ui.PictureRecorder();
    sc.paint(ui.Canvas(r), const ui.Size(400, 800));
    r.endRecording().dispose();
    String? ev;
    sc.onEvent = (n, [d]) => ev = n;
    final h = sc.hits.first;
    sc.tap(ui.Offset(h.x, h.y));
    expect(ev, 'tap-hero');
    st.others.clear();
  });

  test('night colour matrices are 5x4', () {
    expect(nightStreet, hasLength(20));
    expect(nightSat, hasLength(20));
  });
}
