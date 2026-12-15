// رحلة الطالب الجوية: the data side (website: js/flights.js, "data" part).
// A flight is written to flightActive/{uid} with the server's clock as its
// start, so a phone with a wrong clock cannot cheat the timer. A shared
// flight is also written, without any name, to the 4-degree cells of
// flightGrid that its route crosses; other phones read the cells they see.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'flight_math.dart';
import 'points.dart';

const _kActive = 'isp_fl_active',
    _kHist = 'isp_fl_hist',
    _kStyle = 'isp_fl_style',
    _kMap = 'isp_fl_map',
    _kPerf = 'isp_fl_perf';

/// A place chosen in the wizard.
typedef FlPlace = ({double lat, double lng, String name, bool my});

/// A search result: a preset city or an online (Photon) place.
typedef FlHit = ({
  String name,
  String sub,
  double lat,
  double lng,
  bool preset,
});

/// Another student's flight as read from the grid.
class FlOther {
  final String id;
  final Set<String> cells = {};
  final Flight f;
  int born = 0;
  FlOther(this.id, this.f);
}

class FlightStore {
  FlightStore._();
  static final instance = FlightStore._();
  final _client = http.Client();

  int now() => Points.instance.now();
  String? get _uid => Auth.instance.uid;

  String newId() {
    const a = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final r = math.Random.secure();
    return String.fromCharCodes(
      List.generate(12, (_) => a.codeUnitAt(r.nextInt(36))),
    );
  }

  // ---------- small settings kept on the phone ----------

  Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  Future<String> style() async {
    final s = (await _p).getString(_kStyle);
    return s == null ? 'modern' : (jsonDecode(s) as String? ?? 'modern');
  }

  Future<void> setStyle(String s) async =>
      (await _p).setString(_kStyle, jsonEncode(s));

  Future<bool> satellite() async =>
      (await _p).getString(_kMap)?.contains('sat') ?? false;
  Future<void> setSatellite(bool on) async =>
      (await _p).setString(_kMap, jsonEncode(on ? 'sat' : 'street'));

  Future<bool> perf() async => (await _p).getString(_kPerf) == 'true';
  Future<void> setPerf(bool on) async =>
      (await _p).setString(_kPerf, jsonEncode(on));

  // ---------- the running flight ----------

  Future<Flight?> loadSaved() async {
    try {
      final j = jsonDecode((await _p).getString(_kActive) ?? 'null');
      if (j is Map && j['uid'] == _uid) return Flight.fromJson(j);
    } catch (_) {}
    return null;
  }

  Future<void> saveActive(Flight f) async =>
      (await _p).setString(_kActive, jsonEncode({'uid': _uid, ...f.toJson()}));
  Future<void> clearActive() async => (await _p).remove(_kActive);

  /// The flight on the server, when the phone has none (another device).
  Future<Flight?> loadRemote() async {
    final uid = _uid;
    if (uid == null) return null;
    try {
      final v = await Auth.instance.getAs('flightActive/$uid');
      if (v is Map && _n(v['s']) + _n(v['du']) > now() - 3600000) {
        return Flight(
          fid: '${v['f']}',
          s: _n(v['s']).toInt(),
          du: _n(v['du']).toInt(),
          o: (_n(v['oa']).toDouble(), _n(v['oo']).toDouble()),
          d: (_n(v['da']).toDouble(), _n(v['do']).toDouble()),
          on: '${v['on'] ?? ''}',
          dn: '${v['dn'] ?? ''}',
          sty: '${v['sty'] ?? 'modern'}',
          sh: v['sh'] == true,
        );
      }
    } catch (_) {}
    return null;
  }

  /// Writes the flight. Returns it with the server's start time and a note
  /// when it had to fall back to a solo flight saved on the phone.
  Future<(Flight, String?)> create(Flight f) async {
    final uid = _uid;
    if (uid == null) {
      return (
        f.withStart(now()).solo(),
        'ما اتصلنا بالسيرفر، بدأت رحلتك كفردية وتنحفظ بالهاتف',
      );
    }
    const ts = {'.sv': 'timestamp'};
    final rec = {
      'f': f.fid, 's': ts, 'du': f.du, 'oa': f.o.$1, 'oo': f.o.$2, //
      'da': f.d.$1, 'do': f.d.$2, 'on': f.on, 'dn': f.dn, 'sty': f.sty,
      'sh': f.sh,
    };
    final up = <String, dynamic>{
      'flightActive/$uid': rec,
      'flightLast/$uid': ts,
    };
    if (f.sh) {
      up['flightOwners/${f.fid}'] = uid;
      final pub = {
        'oa': f.o.$1, 'oo': f.o.$2, 'da': f.d.$1, 'do': f.d.$2, //
        'on': f.on, 'dn': f.dn, 's': ts, 'du': f.du, 'sty': f.sty,
        'n': anonNo(f.fid),
      };
      for (final c in cellsForPath(f.o, f.d, 12)) {
        up['flightGrid/$c/${f.fid}'] = pub;
      }
    }
    final code = await Auth.instance.patchCode('', up);
    if (code != 200) {
      return (
        f.withStart(now()).solo(),
        code == 401 || code == 403
            ? 'الرحلات المشتركة تحتاج تحديث قواعد قاعدة البيانات من الإدارة، بدأت رحلتك كفردية'
            : 'ما اتصلنا بالسيرفر، بدأت رحلتك كفردية وتنحفظ بالهاتف',
      );
    }
    // read back the real start time
    var s = now();
    try {
      final v = await Auth.instance.getAs('flightActive/$uid/s');
      if (v is num) s = v.toInt();
    } catch (_) {}
    return (f.withStart(s), null);
  }

  /// The flight is over or cancelled: into the history, off the map.
  Future<Map<String, dynamic>> end(Flight f, String status) async {
    final uid = _uid, t = now();
    final el = math.max(0, math.min(f.du, t - f.s));
    final rec = <String, dynamic>{
      'oa': f.o.$1, 'oo': f.o.$2, 'da': f.d.$1, 'do': f.d.$2, //
      'on': f.on, 'dn': f.dn, 's': f.s,
      'du': status == 'done' ? f.du : el, 'dist': haversine(f.o, f.d).round(),
      'st': status, 'sty': f.sty, 'sh': f.sh, 'el': el,
    };
    final hist = (await history()).where((x) => x['id'] != f.fid).toList()
      ..insert(0, {'id': f.fid, ...rec});
    await _saveHistory(hist);
    await clearActive();
    if (uid == null) return rec;
    final up = <String, dynamic>{
      'flightActive/$uid': null,
      'flightHistory/$uid/${f.fid}': rec,
    };
    if (status == 'cancel' && f.sh) {
      up['flightOwners/${f.fid}'] = null;
      for (final c in cellsForPath(f.o, f.d, 12)) {
        up['flightGrid/$c/${f.fid}'] = null;
      }
    }
    await Auth.instance.patchAs('', up);
    return rec;
  }

  // ---------- my flights ----------

  String get _hk => '$_kHist:${_uid ?? 'x'}';

  Future<List<Map<String, dynamic>>> history() async {
    try {
      final j = jsonDecode((await _p).getString(_hk) ?? '[]');
      if (j is List) {
        return [
          for (final x in j)
            if (x is Map) Map<String, dynamic>.from(x),
        ];
      }
    } catch (_) {}
    return [];
  }

  Future<void> _saveHistory(List<Map<String, dynamic>> h) async =>
      (await _p).setString(_hk, jsonEncode(h.take(200).toList()));

  /// The phone's list merged with the server's.
  Future<List<Map<String, dynamic>>> loadHistory() async {
    var local = await history();
    final uid = _uid;
    if (uid == null) return local;
    try {
      final v = await Auth.instance.getAs('flightHistory/$uid');
      final map = {for (final x in local) '${x['id']}': x};
      if (v is Map) {
        for (final e in v.entries) {
          if (e.value is Map) {
            map['${e.key}'] = {
              'id': '${e.key}',
              ...Map<String, dynamic>.from(e.value as Map),
            };
          }
        }
      }
      local = map.values.toList()
        ..sort((a, b) => _n(b['s']).compareTo(_n(a['s'])));
      await _saveHistory(local);
    } catch (_) {}
    return local;
  }

  Future<void> deleteHistory(String id) async {
    await _saveHistory((await history()).where((x) => x['id'] != id).toList());
    final uid = _uid;
    if (uid != null) await Auth.instance.putAs('flightHistory/$uid/$id', null);
  }

  static FlRec rec(Map x) => (
    id: '${x['id']}',
    on: '${x['on'] ?? ''}',
    dn: '${x['dn'] ?? ''}',
    s: _n(x['s']).toInt(),
    du: _n(x['du']).toInt(),
    dist: _n(x['dist']).toInt(),
    st: '${x['st'] ?? ''}',
  );

  static Flight? flightOf(Map x) {
    if (x['oa'] is! num || x['da'] is! num) return null;
    return Flight(
      fid: '${x['id']}',
      s: _n(x['s']).toInt(),
      du: math.max(1, _n(x['du']).toInt()),
      o: (_n(x['oa']).toDouble(), _n(x['oo']).toDouble()),
      d: (_n(x['da']).toDouble(), _n(x['do']).toDouble()),
      on: '${x['on'] ?? ''}',
      dn: '${x['dn'] ?? ''}',
      sty: '${x['sty'] ?? 'modern'}',
    );
  }

  // ---------- other students' flights ----------

  final others = <String, FlOther>{};
  final _cells = <String>{};
  Timer? _poll;
  int _sweeps = 0;
  bool _busy = false;

  /// Reads the cells a view covers (and again every 20 s while shown).
  void watchCells(List<String> want, {String? heroId, bool perf = false}) {
    _cells
      ..clear()
      ..addAll(want);
    for (final o in others.values) {
      o.cells.removeWhere((c) => !_cells.contains(c));
    }
    others.removeWhere((_, o) => o.cells.isEmpty);
    _poll ??= Timer.periodic(
      const Duration(seconds: 20),
      (_) => _read(heroId, perf),
    );
    _read(heroId, perf);
  }

  void stopCells() {
    _poll?.cancel();
    _poll = null;
    _cells.clear();
    others.clear();
  }

  Future<void> _read(String? heroId, bool perf) async {
    if (_busy || !Auth.instance.signedIn) return;
    _busy = true;
    _sweeps = 0;
    try {
      await Future.wait([
        for (final c in _cells.toList()) _readCell(c, heroId, perf),
      ]);
    } finally {
      _busy = false;
    }
  }

  Future<void> _readCell(String c, String? heroId, bool perf) async {
    dynamic v;
    try {
      v = await Auth.instance.getAs(
        'flightGrid/$c',
        query: {
          'orderBy': '"s"',
          'startAt': '${now() - 12 * 3600000}',
          'limitToLast': '${perf ? 60 : 150}',
        },
      );
    } catch (_) {
      return;
    }
    if (!_cells.contains(c)) return;
    final seen = <String>{};
    if (v is Map) {
      for (final e in v.entries) {
        final r = e.value, id = '${e.key}';
        if (r is! Map || r['s'] is! num || r['du'] is! num) continue;
        seen.add(id);
        if (id == heroId) continue;
        final o = others.putIfAbsent(
          id,
          () => FlOther(
            id,
            Flight(
              fid: id,
              s: _n(r['s']).toInt(),
              du: _n(r['du']).toInt(),
              o: (_n(r['oa']).toDouble(), _n(r['oo']).toDouble()),
              d: (_n(r['da']).toDouble(), _n(r['do']).toDouble()),
              on: '${r['on'] ?? ''}',
              dn: '${r['dn'] ?? ''}',
              sty: '${r['sty'] ?? 'modern'}',
              n: _n(r['n']).toInt(),
            ),
          ),
        );
        o.cells.add(c);
        // long-finished flights are swept away by whoever sees them (the rules allow it)
        if (_n(r['s']) + _n(r['du']) < now() - 3600000 && _sweeps < 6) {
          _sweeps++;
          unawaited(Auth.instance.putAs('flightGrid/$c/$id', null));
        }
      }
    }
    for (final o in others.values) {
      if (o.cells.contains(c) && !seen.contains(o.id)) o.cells.remove(c);
    }
    others.removeWhere((_, o) => o.cells.isEmpty);
  }

  // ---------- places ----------

  int _seq = 0;

  /// The free Photon search (OpenStreetMap data). Null when a newer search
  /// started meanwhile.
  Future<List<FlHit>?> searchOnline(String q) async {
    q = q.trim();
    if (q.length < 2) return [];
    final my = ++_seq;
    final r = await _client
        .get(
          Uri.parse(
            'https://photon.komoot.io/api/?limit=6&q=${Uri.encodeQueryComponent(q)}',
          ),
        )
        .timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) throw Exception('search ${r.statusCode}');
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    if (my != _seq) return null;
    final out = <FlHit>[];
    for (final f in (j is Map ? j['features'] as List? : null) ?? const []) {
      final p = f['properties'] as Map? ?? const {}, g = f['geometry'] as Map?;
      final c = g?['coordinates'] as List?;
      final name = '${p['name'] ?? p['city'] ?? ''}';
      if (name.isEmpty || c == null || c.length < 2) continue;
      final sub = <String>[];
      for (final k in ['city', 'state', 'country']) {
        final x = p[k];
        if (x is String && x.isNotEmpty && x != name && !sub.contains(x)) {
          sub.add(x);
        }
      }
      out.add((
        name: name,
        sub: sub.join('، '),
        lat: (c[1] as num).toDouble(),
        lng: (c[0] as num).toDouble(),
        preset: false,
      ));
    }
    return out;
  }

  /// The phone's location (used only to pick a place; never saved as is).
  /// Throws 'denied' when the permission was refused.
  Future<LatLng> locate() async {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      throw Exception('denied');
    }
    final last = await Geolocator.getLastKnownPosition().catchError(
      (_) => null,
    );
    if (last != null &&
        DateTime.now().difference(last.timestamp).inMinutes < 2) {
      return (last.latitude, last.longitude);
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: 9),
      ),
    );
    return (p.latitude, p.longitude);
  }

  // ---------- the weather where the plane is (Open-Meteo, no key) ----------

  ({String text, int t})? weather;
  int _wxAt = 0;
  Future<void> loadWeather(LatLng pos) async {
    if (DateTime.now().millisecondsSinceEpoch - _wxAt < 8 * 60000) return;
    _wxAt = DateTime.now().millisecondsSinceEpoch;
    try {
      final r = await _client
          .get(
            Uri.parse(
              'https://api.open-meteo.com/v1/forecast?current=weather_code,temperature_2m'
              '&latitude=${pos.$1.toStringAsFixed(2)}&longitude=${pos.$2.toStringAsFixed(2)}',
            ),
          )
          .timeout(const Duration(seconds: 10));
      final c = jsonDecode(r.body)['current'] as Map;
      weather = (
        text: weatherText(_n(c['weather_code']).toInt()),
        t: _n(c['temperature_2m']).round(),
      );
    } catch (_) {
      // the weather is only a decoration
    }
  }
}

num _n(Object? v) => v is num ? v : (num.tryParse('$v') ?? 0);

extension on Flight {
  Flight solo() =>
      Flight(fid: fid, s: s, du: du, o: o, d: d, on: on, dn: dn, sty: sty);
}
