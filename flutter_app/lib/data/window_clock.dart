import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'one_timer.dart';
import 'points.dart';
import 'study_block.dart';

typedef WindowEntry = ({int id, String day, int points, int minutes, bool end});
typedef WindowSession = ({int at, int ms, int points});
typedef WindowSink = Future<bool> Function(String device, WindowEntry entry);

/// An open-ended stopwatch. Monotonic elapsed time is independent of the
/// phone's calendar. A cold start restores the last checkpoint paused.
/// It counts in sessions (25, 50 or 90 minutes, study_block.dart): at a
/// session's end it stops, and only «كمّل» starts the next.
class WindowClock extends ChangeNotifier {
  WindowClock({required this.owner, int Function()? now, this.sink})
    : _now = now ?? _monotonic();

  static int Function() _monotonic() {
    final watch = Stopwatch()..start();
    return () => watch.elapsedMilliseconds;
  }

  static const block = 20 * 60000;
  static const historyLimit = 60;
  static WindowClock? _live;
  static WindowClock get current {
    final uid = Auth.instance.uid;
    if (_live == null || _live!.owner != uid) {
      _live?.dispose();
      _live = WindowClock(owner: uid);
    }
    return _live!;
  }

  static void followAccount() {
    void restore() => unawaited(current.load());
    restore();
    Auth.instance.addListener(restore);
  }

  static bool get studying =>
      _live?.running == true && _live!.owner == Auth.instance.uid;
  final String? owner;
  final int Function() _now;
  final WindowSink? sink;
  String get _key => 'akadmy:storm-window:1:${owner ?? "~guest"}';
  final _outbox = <WindowEntry>[];
  final _history = <WindowSession>[];
  List<WindowSession> get history => List.unmodifiable(_history);
  int _sequence = 0, _sentMinutes = 0, _held = 0, _lastSave = 0;
  int? _from;
  String _device = '';
  bool _closed = false, ready = false, syncing = false;
  Timer? _timer, _retry;
  SharedPreferences? _prefs;
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  Future<void> _drain = Future.value();
  Future<void> load() => _loading ??= _restore();

  bool get running => _from != null;
  bool get active => running || _held > 0;
  int get elapsed =>
      min(goal * 60000, _held + (_from == null ? 0 : max(0, _now() - _from!)));

  /// The chosen session length and the minute this session ends at.
  int len = blockDefault, goal = blockDefault;

  /// This session is over (counted): «كمّل» starts the next.
  bool get ended => !running && _held > 0 && _held >= goal * 60000;
  static const _kind = 'window';
  Timer? _look;
  int get earned => owner == null ? 0 : elapsed ~/ block;
  int get pending => _outbox.fold(0, (sum, e) => sum + e.points);
  bool get needsSync => _outbox.isNotEmpty;
  double get progress => (elapsed % block) / block;
  String get next =>
      format(block - elapsed % block, short: true, roundUp: true);

  static String format(int ms, {bool short = false, bool roundUp = false}) {
    final s = (ms + (roundUp ? 999 : 0)) ~/ 1000;
    String pad(int n) => n.toString().padLeft(2, '0');
    return [
      if (!short) pad(s ~/ 3600),
      pad(s ~/ 60 % 60),
      pad(s % 60),
    ].join(':');
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (_closed) return;
      _prefs = p;
      final d = jsonDecode(p.getString(_key) ?? '{}') as Map;
      final events = <WindowEntry>[
        for (final e in d['out'] ?? [])
          (
            id: e[0] as int,
            day: e[1] as String,
            points: e[2] as int,
            minutes: e[3] as int,
            end: e[4] as bool,
          ),
      ];
      final sessions = <WindowSession>[
        for (final h in d['history'] ?? [])
          (at: h[0] as int, ms: h[1] as int, points: h[2] as int),
      ];
      final saved = d['ms'] as int? ?? 0;
      final seq = d['seq'] as int? ?? 0;
      final cursor = d['minutes'] as int? ?? 0;
      final device = d['device'] as String? ?? '';
      len = blockFix(d['len']);
      final g = d['goal'];
      // a clock saved before sessions came: its next end from where it is
      goal = g is int && g > 0
          ? g
          : ((d['ms'] as int? ?? 0) ~/ 60000 ~/ len + 1) * len;
      if (saved >= 0 &&
          cursor >= 0 &&
          cursor <= saved ~/ 60000 &&
          seq >= 0 &&
          RegExp(r'^[a-f0-9]{24}$').hasMatch(device)) {
        _held = saved;
        _lastSave = saved;
        _sentMinutes = cursor;
        _sequence = seq;
        _device = device;
        _history.addAll(sessions.take(historyLimit));
        if (owner != null) _outbox.addAll(events);
      }
    } catch (_) {
      // Damaged local data should not stop a student starting a new clock.
    }
    if (_closed) return;
    if (_device.isEmpty) {
      final random = Random.secure();
      _device = List.generate(
        12,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
    }
    ready = true;
    await BlockLen.load();
    if (ended) _lookForMore();
    _flush();
    notifyListeners();
  }

  void _save() {
    final ms = elapsed;
    _lastSave = ms;
    final json = jsonEncode({
      'device': _device,
      'seq': _sequence,
      'ms': ms,
      'minutes': _sentMinutes,
      'len': len,
      'goal': goal,
      'out': [
        for (final e in _outbox) [e.id, e.day, e.points, e.minutes, e.end],
      ],
      'history': [
        for (final h in _history) [h.at, h.ms, h.points],
      ],
    });
    _writes = _writes.then((_) async {
      try {
        await _prefs?.setString(_key, json);
      } catch (_) {}
    });
  }

  /// Starts (a fresh clock: a session of [minutes], the last chosen if none),
  /// goes on after a pause, or after a session's end starts the next ([ago]:
  /// «كمّل» was pressed on the notification that long ago).
  void start({int? minutes, int ago = 0}) {
    if (!ready || running || _closed || !OneTimer.ok(_kind)) return;
    if (!active) {
      len = blockFix(minutes ?? BlockLen.last);
      goal = len;
      unawaited(BlockLen.pick(len));
      unawaited(BlockAlarm.drop(_kind));
    } else if (ended) {
      goal += len;
    }
    _look?.cancel();
    _look = null;
    _from = _now() - ago;
    _alarm();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    _save();
    _flush();
    notifyListeners();
  }

  void tick({bool checkpoint = false}) {
    if (_closed || !ready) return;
    if (running && elapsed >= goal * 60000) {
      // the session's end: it stops there
      _freeze();
      _accrue(_held, end: false);
      _save();
      _flush();
      unawaited(BlockAlarm.clear(_kind));
      _lookForMore();
      notifyListeners();
      return;
    }
    if (running) {
      final ms = elapsed;
      if (_accrue(ms, end: false) || checkpoint || ms - _lastSave >= 10000) {
        _save();
      }
    }
    if (checkpoint || _retry == null) _flush();
    notifyListeners();
  }

  void _freeze() {
    _held = elapsed;
    _from = null;
    _timer?.cancel();
  }

  void _alarm() {
    if (!running) {
      unawaited(BlockAlarm.clear(_kind));
      return;
    }
    unawaited(
      BlockAlarm.set(
        _kind,
        goal * 60000 - elapsed,
        title: 'شباك العاصفة',
        mins: goal,
      ),
    );
  }

  /// After a session's end: «كمّل» pressed on the notification.
  void _lookForMore() {
    _look?.cancel();
    _look = Timer.periodic(const Duration(seconds: 5), (_) => takeMore());
  }

  Future<void> takeMore() async {
    if (!ended) return;
    final ago = await BlockAlarm.take(_kind);
    if (ago != null && ended && !_closed) start(ago: ago);
  }

  void pause() {
    if (!running || _closed) return;
    _freeze();
    unawaited(BlockAlarm.clear(_kind));
    _accrue(_held, end: false);
    _save();
    _flush();
    notifyListeners();
  }

  void finish() {
    if (!ready || !active || _closed) return;
    _freeze();
    if (_held > 0) {
      _accrue(_held, end: true);
      _history.insert(0, (
        at: DateTime.now().millisecondsSinceEpoch,
        ms: _held,
        points: earned,
      ));
      if (_history.length > historyLimit) _history.removeLast();
    }
    _sentMinutes = _held = 0;
    goal = len;
    _look?.cancel();
    _look = null;
    unawaited(BlockAlarm.clear(_kind));
    unawaited(BlockAlarm.drop(_kind));
    _save();
    _flush();
    notifyListeners();
  }

  // Only completed blocks pay. At finish, log remaining whole minutes and
  // the session exactly once, including sessions ending on a block boundary.
  bool _accrue(int ms, {required bool end}) {
    if (owner == null) return false;
    final counted = end ? ms ~/ 60000 : ms ~/ block * 20;
    if (!end && counted <= _sentMinutes) return false;
    if (end && counted == 0) return false;
    final day = dayKey(Points.instance.today());
    if (end && counted == _sentMinutes) {
      _outbox.add((
        id: ++_sequence,
        day: day,
        points: 0,
        minutes: 0,
        end: true,
      ));
    }
    while (_sentMinutes < counted) {
      final stop = min(counted, _sentMinutes + 200);
      _outbox.add((
        id: ++_sequence,
        day: day,
        points: stop ~/ 20 - _sentMinutes ~/ 20,
        minutes: stop - _sentMinutes,
        end: end && stop == counted,
      ));
      _sentMinutes = stop;
    }
    return true;
  }

  void retry() {
    if (!ready || _closed) return;
    _retry?.cancel();
    _retry = null;
    _flush();
    notifyListeners();
  }

  void _flush() {
    if (_closed || !ready || syncing || !needsSync || owner == null) return;
    syncing = true;
    _retry?.cancel();
    _retry = null;
    _drain = _send();
  }

  Future<void> _send() async {
    while (!_closed && _outbox.isNotEmpty) {
      await _writes;
      if (_closed) break;
      final e = _outbox.first;
      var ok = false;
      try {
        ok = sink != null
            ? await sink!(_device, e)
            : await Points.instance.recordWindow(
                uid: owner!,
                device: _device,
                sequence: e.id,
                day: e.day,
                points: e.points,
                minutes: e.minutes,
                end: e.end,
              );
      } catch (_) {}
      if (_closed) break;
      if (!ok) {
        _retry = Timer(const Duration(minutes: 1), retry);
        break;
      }
      _outbox.removeAt(0);
      _save();
    }
    syncing = false;
    if (!_closed) notifyListeners();
  }

  @visibleForTesting
  Future<void> get settled async {
    await _drain;
    await _writes;
  }

  @override
  void dispose() {
    if (running) {
      _freeze();
      _accrue(_held, end: false);
      _save();
    }
    _closed = true;
    _timer?.cancel();
    _look?.cancel();
    _retry?.cancel();
    super.dispose();
  }
}
