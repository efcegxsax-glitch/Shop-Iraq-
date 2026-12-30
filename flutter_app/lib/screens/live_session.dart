import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth.dart';
import '../data/iraq_live.dart';
import '../data/models.dart';
import '../data/one_timer.dart';
import '../data/points.dart';
import '../widgets/common.dart';

/// A study session right on a live map page (غابة العراق, حرب المحافظات),
/// same rules as the website: stay on the page (leaving the app for more
/// than 3 seconds ends it), answer "still studying?" within a minute, and
/// only a finished session counts. One session at a time on an account.

num _n(Object? v) => v is num ? v : 0;

typedef LiveResult = ({bool ok, LiveRun r, String reason, int pts});

mixin LiveSession<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  LiveRun? run;
  LiveResult? result;
  bool starting = false;
  int minutes = 25;
  Map<String, dynamic> user = {};
  Timer? _timer;

  /// prefs key of a running session (website: FOREST_KEY / GW_KEY).
  String get sessionKey;

  /// The timer in جلساتي (study_log.dart).
  String get logKind;
  List<String> get words;

  /// "طلعت من التطبيق أثناء ..." and so on.
  String get awayText;
  String get brokenText;
  String get failToast;

  void onTickRun(LiveRun r, double p) {}
  Future<void> onWin(LiveRun r, int cm);
  void onLose(LiveRun r);

  String get myGov {
    final g = normalizeGov('${user['governorate'] ?? ''}');
    return iraqGovernorates.contains(g) ? g : '';
  }

  void toast(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> initSession() async {
    WidgetsBinding.instance.addObserver(this);
    OneTimer.watch(
      this,
      logKind,
      () => run != null,
      () => lose('الإدارة أنهت الجلسة'),
    );
    final p = await SharedPreferences.getInstance();
    if (p.getString(sessionKey) != null) {
      await p.remove(sessionKey);
      Timer(const Duration(milliseconds: 1200), () => toast(brokenText));
    }
    await loadUser();
  }

  Future<void> loadUser() async {
    final a = Auth.instance;
    if (!a.signedIn) return;
    try {
      final u = await a.getAs('users/${a.uid}');
      if (u is Map && mounted) {
        setState(() => user = Map<String, dynamic>.from(u));
      }
    } catch (_) {}
  }

  void disposeSession() {
    WidgetsBinding.instance.removeObserver(this);
    OneTimer.forget(this);
    _timer?.cancel();
    if (run != null) {
      lose(awayText.replaceFirst('التطبيق', 'الصفحة'), closing: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final s = state;
    final f = run;
    if (f == null) return;
    if (s == AppLifecycleState.resumed) {
      if (f.hiddenAt == null) return;
      final away = math.max(
        f.steady.elapsedMilliseconds - f.hiddenAt!,
        DateTime.now().millisecondsSinceEpoch - (f.hiddenWall ?? 0),
      );
      f.hiddenAt = null;
      if (away > liveGraceMs) {
        lose(awayText, away: true);
      } else {
        _tick();
      }
    } else if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      f.hiddenAt ??= f.steady.elapsedMilliseconds;
      f.hiddenWall ??= DateTime.now().millisecondsSinceEpoch;
    }
  }

  Future<void> startRun() async {
    if (run != null || starting) return;
    if (!Auth.instance.signedIn) return toast('سجّل دخولك أول');
    final gov = myGov;
    if (gov.isEmpty) return toast('حدد محافظتك من حسابك أول');
    if (!OneTimer.ok(logKind)) return;
    setState(() => starting = true);
    final free = await Points.instance.sessionFree();
    if (!mounted) return;
    setState(() => starting = false);
    if (!free) {
      return toast('عندك جلسة شغالة بجهاز ثاني، كمّلها أو وقفها أول');
    }
    if (run != null) return;
    await Points.instance.syncClock();
    final now = Points.instance.now();
    final r = LiveRun(now, minutes, gov, now + liveGap(true, now));
    (await SharedPreferences.getInstance()).setString(
      sessionKey,
      jsonEncode({'start': now, 'dur': r.dur}),
    );
    unawaited(Points.instance.sessionLock(now + r.dur + 60000, gov, logKind));
    if (!mounted) return;
    setState(() {
      run = r;
      result = null;
    });
    HapticFeedback.mediumImpact();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    _tick();
  }

  double get progress {
    final f = run;
    if (f == null) return 0;
    final left =
        f.dur -
        math.min(
          Points.instance.now() - f.start,
          f.steady.elapsedMilliseconds + 2000,
        );
    return (1 - left / f.dur).clamp(0, 1).toDouble();
  }

  int get leftMs {
    final f = run;
    if (f == null) return 0;
    return f.dur -
        math.min(
          Points.instance.now() - f.start,
          f.steady.elapsedMilliseconds + 2000,
        );
  }

  void _tick() {
    final f = run;
    if (f == null || f.hiddenAt != null) return;
    final now = Points.instance.now();
    final c = f.check;
    if (c != null && now > c.until) {
      lose('ما رديت على سؤال "لسه تدرس؟"');
      return;
    }
    // the phone's clock moved (forward to finish early, or back)
    final wall = now - f.start, steady = f.steady.elapsedMilliseconds;
    if ((wall - steady).abs() > 20000) {
      lose('تغيّر وقت الجهاز أثناء الجلسة');
      return;
    }
    final left = leftMs;
    if (left <= 0) {
      _win();
      return;
    }
    if (c == null && now >= f.next && left > 60000) {
      f.ask(words, now);
      SystemSound.play(SystemSoundType.alert);
      HapticFeedback.heavyImpact();
    }
    onTickRun(f, progress);
    setState(() {});
  }

  void answer(String w) {
    final f = run;
    if (f == null || f.check == null) return;
    if (w != f.check!.right) {
      HapticFeedback.vibrate();
      return;
    }
    setState(() {
      f.check = null;
      f.next = Points.instance.now() + liveGap(false, Points.instance.now());
    });
    toast(words == warWords ? 'تمام، الهجوم مستمر' : 'تمام، كمّل دراستك');
  }

  LiveRun? _stop() {
    _timer?.cancel();
    _timer = null;
    SharedPreferences.getInstance().then((p) => p.remove(sessionKey));
    unawaited(Points.instance.sessionUnlock());
    final f = run;
    run = null;
    return f;
  }

  Future<void> _win() async {
    final f = _stop();
    if (f == null) return;
    SystemSound.play(SystemSoundType.alert);
    HapticFeedback.mediumImpact();
    setState(() => result = (ok: true, r: f, reason: '', pts: f.minutes));
    final pts = Points.instance;
    final got = await pts.session(f.minutes), cm = got.paid;
    final note = Points.sessionNote(f.minutes, got);
    if (note != null) toast(note);
    f.golden = cm > 0
        ? (await pts.goldenCredit(f.start, f.dur, f.minutes) * cm / f.minutes)
              .round()
        : 0;
    final total = cm + f.golden;
    if (mounted) {
      setState(() => result = (ok: true, r: f, reason: '', pts: total));
    }
    await onWin(f, got.time);
    if (total > 0 || got.time > 0) {
      // the time first: the points may have to wait for their turn
      await pts.logActivity(
        kind: logKind,
        points: total,
        studySessions: 1,
        minutes: got.time,
      );
      if (total > 0) await pts.add(total);
    }
    if (got.time > 0) await govWarAdd(f.g, got.time);
  }

  void lose(String reason, {bool away = false, bool closing = false}) {
    final f = _stop();
    if (f == null) return;
    HapticFeedback.heavyImpact();
    onLose(f);
    if (closing) return;
    setState(() => result = (ok: false, r: f, reason: reason, pts: 0));
    if (away) toast('$failToast: $reason');
  }

  Future<bool> confirmLeave(
    String title,
    String text,
    String ok,
    String stay,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(stay),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(ok, style: const TextStyle(color: AppColors.red)),
            ),
          ],
        ),
      ) ??
      false;

  /// Counters on the account, added to what is there.
  Future<void> bumpStats(Map<String, num> add) async {
    final up = {for (final e in add.entries) e.key: _n(user[e.key]) + e.value};
    if (mounted) setState(() => user = {...user, ...up});
    await Points.instance.saveStats(up);
  }
}

// ---------- shared pieces of the panel ----------

/// "Still studying?": tap the right one of three words before the minute ends.
class LiveCheck extends StatelessWidget {
  final LiveRun r;
  final String what;
  final ValueChanged<String> onPick;
  const LiveCheck({
    super.key,
    required this.r,
    required this.what,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final c = r.check!;
    final s = ((c.until - Points.instance.now()) / 1000).ceil().clamp(
      0,
      liveCheckSec,
    );
    final words = c.flip ? c.words.reversed.toList() : c.words;
    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 70,
              height: 70,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: s / liveCheckSec,
                      strokeWidth: 6,
                      color: s <= 15 ? AppColors.red : AppColors.green,
                      backgroundColor: Colors.black12,
                    ),
                  ),
                  Text(
                    '$s',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'لسه تدرس؟',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'اضغط على كلمة '),
                  TextSpan(
                    text: c.right,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: AppColors.green,
                    ),
                  ),
                  TextSpan(text: ' $what'),
                ],
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, w) in words.indexed)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        4,
                        const [0.0, 18.0, 8.0][i],
                        4,
                        0,
                      ),
                      child: OutlinedButton(
                        onPressed: () => onPick(w),
                        child: Text(w),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The four session lengths.
class LiveDurs extends StatelessWidget {
  final int value;
  final ValueChanged<int> onPick;
  final Color color;
  const LiveDurs({
    super.key,
    required this.value,
    required this.onPick,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final m in liveDurs)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onPick(m),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: m == value ? color : color.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: color.withValues(alpha: .4)),
                ),
                child: Column(
                  children: [
                    Text(
                      '$m',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: m == value ? Colors.white : color,
                      ),
                    ),
                    Text(
                      'دقيقة',
                      style: TextStyle(
                        fontSize: 11,
                        color: m == value ? Colors.white : AppColors.muted,
                      ),
                    ),
                    Text(
                      '+$m نقطة',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: m == value ? Colors.white : color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// The clock ring of a running session.
class LiveRing extends StatelessWidget {
  final double p;
  final String clock, stage;
  final Color color;
  final bool gold;
  const LiveRing({
    super.key,
    required this.p,
    required this.clock,
    required this.stage,
    required this.color,
    this.gold = false,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 104,
    height: 104,
    child: Stack(
      alignment: Alignment.center,
      children: [
        SizedBox.expand(
          child: CircularProgressIndicator(
            value: p,
            strokeWidth: 9,
            color: color,
            backgroundColor: color.withValues(alpha: .15),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              clock,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            Text(
              stage,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            if (gold)
              const Text(
                '×2',
                style: TextStyle(
                  color: Color(0xFFD97706),
                  fontWeight: FontWeight.w900,
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
