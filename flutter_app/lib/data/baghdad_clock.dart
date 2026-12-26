import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'my_room.dart' show roomBlock, roomDayCap;
import 'one_timer.dart';
import 'points.dart';
import 'study_block.dart';

enum RainPhase { ready, running, paused, finished }

typedef RainAward = Future<bool> Function(int points, int minutes, bool end);

/// One clock per signed-in student. The page can be popped without ending it.
/// The clock and reward cursor are stored together, before making any requests.
class BaghdadClock extends ChangeNotifier {
  BaghdadClock({required this.owner, int Function()? now, this.award})
    : _now = now ?? Points.instance.now;

  final String? owner;
  final int Function() _now;
  final RainAward? award;
  static const block = roomBlock, dailyLimit = roomDayCap;
  static const minute = 60000;
  static BaghdadClock? _live;

  static BaghdadClock get current {
    final uid = Auth.instance.uid;
    if (_live == null || _live!.owner != uid) {
      _live?.dispose();
      _live = BaghdadClock(owner: uid);
    }
    return _live!;
  }

  static void followAccount() {
    void restore() => unawaited(current.load());
    restore();
    Auth.instance.addListener(restore);
  }

  static bool get studying =>
      _live != null &&
      _live!.owner == Auth.instance.uid &&
      _live!.running &&
      !_live!.rest &&
      _live!.left > 0;

  String get _key => 'akadmy:baghdad:v1:${owner ?? "~guest"}';
  Timer? _ticker;
  SharedPreferences? _prefs;
  Future<void>? _loading;
  Future<void> _queue = Future.value();
  bool _closed = false;
  bool ready = false;
  int focus = 25, breakTime = 5;
  bool rest = false;
  RainPhase phase = RainPhase.ready;
  int _held = 0, _from = 0, _logged = 0;
  int _day = 0, _today = 0;
  int earned = 0, pending = 0;
  bool sending = false;

  bool get running => phase == RainPhase.running;
  bool get paused => phase == RainPhase.paused;
  bool get finished => phase == RainPhase.finished;
  bool get active => running || paused;
  int get duration => (rest ? breakTime : focus) * minute;
  int _elapsed(int t) =>
      math.min(duration, _held + (running ? math.max(0, t - _from) : 0));
  int get left => duration - _elapsed(_now());
  double get progress => 1 - left / duration;
  static int _baghdadDay(int t) => (t + 10800000) ~/ 86400000;
  int get today => _baghdadDay(_now()) == _day ? _today : 0;
  int get possible =>
      math.min(focus ~/ block - _logged ~/ block, dailyLimit - today);
  String get text {
    final seconds = (left / 1000).ceil();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(seconds ~/ 60)}:${two(seconds % 60)}';
  }

  Future<void> load() => _loading ??= _restore();

  Future<void> _restore() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      if (_closed) return;
      final raw = p.getString(_key);
      if (raw != null) {
        final d = jsonDecode(raw) as Map;
        int read(String k, int fallback, int max) {
          final x = d[k];
          return x is int && x >= 0 && x <= max ? x : fallback;
        }

        // a study session is at most [blockMax] (study_block.dart)
        focus = math.min(blockMax, math.max(1, read('focus', 25, 180)));
        breakTime = math.max(1, read('break', 5, 180));
        rest = d['rest'] == true;
        _day = read('day', 0, 1000000);
        _today = read('today', 0, dailyLimit);
        pending = read('pending', 0, 1000000);
        phase = RainPhase.values[read('phase', 0, RainPhase.values.length - 1)];
        _from = read('from', 0, 9007199254740991);
        _held = read('held', 0, duration);
        _logged = read('logged', 0, duration ~/ minute);
        earned = read('earned', 0, focus ~/ block);
        if (running && _from <= 0) phase = RainPhase.ready;
      }
    } catch (_) {
      phase = RainPhase.ready;
    }
    if (_closed) return;
    ready = true;
    if (pending > 0) retry();
    if (running) _arm();
    tick();
  }

  Future<void> _save() async {
    try {
      await _prefs?.setString(
        _key,
        jsonEncode({
          'phase': phase.index,
          'focus': focus,
          'break': breakTime,
          'rest': rest,
          'from': _from,
          'held': _held,
          'logged': _logged,
          'earned': earned,
          'day': _day,
          'today': _today,
          'pending': pending,
        }),
      );
    } catch (_) {}
  }

  void _changed() {
    unawaited(_save());
    if (!_closed) notifyListeners();
  }

  void _arm() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void choose(int minutes, {required bool isRest}) {
    if (!ready || active || minutes < 1 || minutes > 180) return;
    // a study session is at most [blockMax]; a break can be longer
    if (!isRest && minutes > blockMax) minutes = blockMax;
    rest = isRest;
    if (rest) {
      breakTime = minutes;
    } else {
      focus = minutes;
    }
    reset();
  }

  void start() {
    if (!ready || running || _closed) return;
    // a break beside another timer is fine: it counts nothing
    if (!rest && !OneTimer.ok('baghdad')) return;
    if (finished) reset();
    _from = _now();
    phase = RainPhase.running;
    _arm();
    _changed();
  }

  void pause() {
    if (!running) return;
    tick();
    if (!running) return;
    _held = _elapsed(_now());
    phase = RainPhase.paused;
    _ticker?.cancel();
    _changed();
  }

  void reset() {
    if (!ready) return;
    if (active) _settle(_now(), end: true);
    _ticker?.cancel();
    _held = _from = _logged = earned = 0;
    phase = RainPhase.ready;
    _changed();
  }

  void tick() {
    if (_closed) return;
    if (running) {
      final t = _now();
      final end = _elapsed(t) >= duration;
      _settle(t, end: end);
      if (end) {
        _held = duration;
        phase = RainPhase.finished;
        _ticker?.cancel();
        _changed();
        return;
      }
    }
    notifyListeners();
  }

  void _settle(int now, {required bool end}) {
    if (rest || owner == null) return;
    // A correction to the server clock must never subtract study minutes.
    final elapsed = math.max(_logged, _elapsed(now) ~/ minute);
    final total = end ? elapsed : elapsed ~/ block * block;
    final minutes = total - _logged;
    if (minutes <= 0 && (!end || elapsed == 0)) return;

    // When returning from sleep, use the actual end of each complete block.
    // A pause shifts only the blocks that haven't yet been credited.
    int pts = 0;
    for (var m = (_logged ~/ block + 1) * block; m <= total; m += block) {
      final day = _baghdadDay(_from + m * minute - _held);
      if (day > _day) {
        _today = 0;
        _day = day;
      }
      if (day == _day && _today < dailyLimit) {
        _today++;
        pts++;
      }
    }
    _logged = total;
    earned += pts;
    _send(pts, minutes, end);
  }

  Future<bool> _post(int pts, int minutes, bool end) async {
    if (award != null) return award!(pts, minutes, end);
    if (owner == null || Auth.instance.uid != owner) return false;
    final ledger = Points.instance;
    final ok = pts == 0 || await ledger.add(pts) != null;
    if (Auth.instance.uid == owner) {
      try {
        await ledger.logActivity(
          kind: 'baghdad',
          points: ok ? pts : 0,
          minutes: minutes,
          studySessions: end ? 1 : 0,
        );
      } catch (_) {
        // A history write must never replay a successful wallet deposit.
      }
    }
    return ok;
  }

  void _send(int pts, int minutes, bool end) {
    final saved = _save();
    _queue = _queue.then((_) async {
      await saved;
      var ok = false;
      try {
        ok = await _post(pts, minutes, end);
      } catch (_) {}
      if (!ok && pts > 0) {
        pending += pts;
        await _save();
      }
    });
    _markBusy(_queue);
  }

  void _markBusy(Future<void> work) {
    sending = true;
    unawaited(
      work.then((_) {
        if (work != _queue) return;
        sending = false;
        if (!_closed) notifyListeners();
      }),
    );
  }

  /// A failed wallet deposit can be retried without resending minutes.
  void retry() {
    if (owner == null || pending == 0 || sending) return;
    final n = math.min(200, pending);
    pending -= n;
    _send(n, 0, false);
    notifyListeners();
  }

  @visibleForTesting
  Future<void> get settled => _queue;

  @override
  void dispose() {
    _closed = true;
    _ticker?.cancel();
    super.dispose();
  }
}
