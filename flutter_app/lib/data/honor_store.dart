import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'honors.dart';

/// Only the server publishes earned honors. Offline progress is private to this
/// installation and is never used as a source of somebody else's public awards.
class HonorStore {
  HonorStore._();
  static final instance = HonorStore._();
  final _auth = Auth.instance;
  final _scores = <String, ValueNotifier<int?>>{};
  final _seen = <String>{};
  final _serverTotals = <String, int>{};
  final _books = <String, HonorBook>{};
  final _cloud = <String>{};
  final _loading = <String, Future<HonorBook>>{};
  final _changes = StreamController<(String, Honor)>.broadcast();
  Stream<(String, Honor)> get changes => _changes.stream;
  final personal = ValueNotifier<HonorBook?>(null);
  bool _started = false;
  String? _user;
  int _epoch = 0;
  Timer? _poll, _settle;
  SharedPreferences? _prefs;
  String _key(String uid) => 'akadmy:honors:v1:$uid';
  bool _current(int e) => e == _epoch && _auth.uid == _user;

  void start() {
    if (_started) return;
    _started = true;
    _auth.addListener(_account);
    _account();
  }

  void _account() {
    if (_user == _auth.uid) return;
    _user = _auth.uid;
    _epoch++;
    _settle?.cancel();
    _duel = null;
    _poll?.cancel();
    _cloud.clear();
    _books.clear();
    _loading.clear();
    _seen.clear();
    _serverTotals.clear();
    for (final n in _scores.values) {
      n.value = null;
    }
    personal.value = null;
    final uid = _user;
    if (uid == null) return;
    unawaited(_open(uid, _epoch));
    _poll = Timer.periodic(
      const Duration(minutes: 3),
      (_) => unawaited(_refreshIndex(_epoch)),
    );
  }

  Future<void> _open(String uid, int epoch) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!_current(epoch)) return;
      _prefs = p;
      final cached = p.getString(_key(uid));
      if (cached != null && _books[uid] == null) {
        final saved = HonorBook.fromJson(jsonDecode(cached) as Map);
        _apply(uid, saved, announce: false);
      }
    } catch (_) {
      /* A broken or absent cache must not prevent a fresh read. */
    }
    if (!_current(epoch)) return;
    unawaited(_refreshIndex(epoch));
    await load(uid);
    if (_current(epoch) && await _ask() && _current(epoch)) await load(uid);
  }

  /// Asks the server to bring this account's own record up to date now (it
  /// does so by itself every few minutes too). Only the request is sent: the
  /// server reads every number from the database. [duel] is the room just won.
  Future<bool> _ask([String? duel]) async {
    try {
      final (code, r) = await _auth.workerPost({
        'mode': 'honors',
        'duel': ?duel,
      });
      return code == 200 && r['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  ValueNotifier<int?> _score(String uid) =>
      _scores.putIfAbsent(uid, () => ValueNotifier<int?>(_serverTotals[uid]));
  ValueListenable<int?> score(String uid) {
    final result = _score(uid);
    if (validStudent(uid) &&
        result.value == null &&
        _started &&
        _user != null &&
        _seen.add(uid)) {
      final epoch = _epoch;
      scheduleMicrotask(() async {
        if (!_current(epoch) || result.value != null) return;
        final n = await _read('leaderboard/$uid/points');
        if (_current(epoch) && n is num && result.value == null) {
          result.value = honorNumber(n);
        }
        if (_current(epoch) && n == null) _seen.remove(uid);
      });
    }
    return result;
  }

  /// Reuse the leaderboard response. Never issue a second request per row.
  void observe(String uid, int points) {
    if (!validStudent(uid)) return;
    final v = _score(uid);
    v.value = _serverTotals[uid] ?? math.max(v.value ?? 0, points);
  }

  Future<dynamic> _read(String path) async {
    try {
      return await _auth.getAs(path);
    } catch (_) {
      return null;
    }
  }

  Future<void> _refreshIndex(int epoch) async {
    final map = await _read('honorIndex');
    if (!_current(epoch) || map is! Map) return;
    for (final entry in map.entries) {
      final key = entry.key;
      if (key is! String || !validStudent(key) || entry.value is! num) continue;
      final n = honorNumber(entry.value);
      _serverTotals[key] = n;
      if (key == _user && _books[key]?.earned != n) {
        unawaited(load(key));
      } else {
        _scores[key]?.value = n;
      }
    }
  }

  void _apply(String uid, HonorBook book, {bool announce = true}) {
    final prev = _books[uid];
    _books[uid] = book;
    _score(uid).value = book.earned;
    if (uid != _user) return;
    personal.value = book;
    final p = _prefs;
    if (p != null) {
      unawaited(
        p
            .setString(_key(uid), jsonEncode(book.toJson()))
            .catchError((_) => false),
      );
    }
    if (!announce || prev == null) return;
    final gained = book.newestUnlockSince(prev);
    if (gained != null) _changes.add((uid, gained));
  }

  Future<HonorBook> load(String uid) {
    if (!validStudent(uid)) return Future.value(HonorBook());
    final existing = _loading[uid];
    if (existing != null) return existing;
    final e = _epoch;
    final task = _fetch(uid, e).whenComplete(() {
      if (e == _epoch) _loading.remove(uid);
    });
    _loading[uid] = task;
    return task;
  }

  Future<HonorBook> _fetch(String uid, int e) async {
    final me = uid == _user && _auth.uid == uid;
    final old = _books[uid] ?? HonorBook(earned: _score(uid).value ?? 0);
    if (_auth.uid == null) return old;
    final data = await _read('studentHonors/$uid');
    if (!_current(e)) return old;
    if (data is Map && data['v'] == 1 && data['earned'] is num) {
      final b = HonorBook.fromJson(data);
      _cloud.add(uid);
      _serverTotals[uid] = b.earned;
      _apply(uid, b);
      return b;
    }
    if (_cloud.contains(uid)) return old;
    final values = await Future.wait([
      _read(me ? 'users/$uid/points' : 'leaderboard/$uid/points'),
      if (me) _read('userActivity/$uid'),
      if (me) _read('prizeClaims/$uid'),
    ]);
    if (!_current(e)) return old;
    final current = _books[uid] ?? old;
    final score = _score(uid).value ?? 0;
    var b = current.advance(
      total: _serverTotals[uid] ?? math.max(score, honorNumber(values[0])),
    );
    if (me) {
      final activity = values[1], prizes = values[2];
      if (activity is Map || prizes is Map) {
        b = b.withStudy(
          activity is Map ? activity : const {},
          weeklyWinner:
              prizes is Map &&
              prizes.values.whereType<Map>().any((p) => p['rank'] == 1),
        );
      }
    }
    _apply(uid, b);
    return b;
  }

  void updatedBalance(String uid, int before, int after) {
    if (uid != _user || uid != _auth.uid) return;
    if (_cloud.contains(uid)) {
      studyUpdated(uid);
      return;
    }
    final book = _books[uid] ?? HonorBook(earned: before);
    _apply(
      uid,
      book.afterChange(before, after, DateTime.now().millisecondsSinceEpoch),
    );
  }

  /// A won room waiting to be shown to the server (kept if another update
  /// comes before the timer runs).
  String? _duel;

  void studyUpdated(String uid) {
    if (uid != _user) return;
    _settle?.cancel();
    final epoch = _epoch;
    _settle = Timer(const Duration(seconds: 2), () async {
      if (!_current(epoch)) return;
      final duel = _duel;
      _duel = null;
      await _ask(duel);
      if (_current(epoch)) unawaited(load(uid));
    });
  }

  void wonDuel(String uid, [String? room]) {
    if (uid != _user) return;
    _duel = room;
    studyUpdated(uid);
    if (_cloud.contains(uid)) return;
    final b = _books[uid] ?? HonorBook(earned: _scores[uid]?.value ?? 0);
    _apply(
      uid,
      b.advance(study: {Honor.duel: DateTime.now().millisecondsSinceEpoch}),
    );
  }

  bool published(String uid) => _cloud.contains(uid);
  Future<HonorBook> pin(String uid, List<Honor> pins) async {
    final book = _books[uid];
    if (book == null ||
        uid != _auth.uid ||
        _user != uid ||
        pins.length > 3 ||
        pins.toSet().length != pins.length ||
        !pins.every(book.dates.containsKey)) {
      throw StateError('Invalid selection');
    }
    final e = _epoch;
    if (_cloud.contains(uid)) {
      final ok = await _auth.putAs('studentHonors/$uid/pins', [
        for (final h in pins) h.name,
      ]);
      if (!ok) throw StateError('Save failed');
    } else {
      final p = await SharedPreferences.getInstance();
      if (!_current(e) ||
          !await p.setString(
            _key(uid),
            jsonEncode(book.withPins(pins).toJson()),
          )) {
        throw StateError('Save failed');
      }
    }
    if (!_current(e)) throw StateError('Account changed');
    final updated = (_books[uid] ?? book).withPins(pins);
    _apply(uid, updated, announce: false);
    return updated;
  }
}
