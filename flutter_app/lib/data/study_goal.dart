import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_data.dart';
import 'auth.dart';
import 'study_log.dart';

// The home page's «دراستي اليوم»: today's minutes from جلساتي (and the
// sessions still open on this phone), the daily goal the student picked,
// the streak of days the goal was reached, and the days left to the
// ministerial exams (siteConfig/examCountdown, set from the panel).

String _hours(int h) => h == 1
    ? 'ساعة'
    : h == 2
    ? 'ساعتين'
    : '$h ساعات';

/// 45 -> "45 دقيقة", 120 -> "ساعتين", 95 -> "1 س و35 د"
String minutesText(int m) => m < 60
    ? '$m دقيقة'
    : m % 60 == 0
    ? _hours(m ~/ 60)
    : '${m ~/ 60} س و${m % 60} د';

/// The goals a student can pick, in minutes.
const goalChoices = [30, 50, 60, 90, 120, 180, 240, 300, 360];

/// The day a time falls on (local midnight).
DateTime dayOf(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return DateTime(d.year, d.month, d.day);
}

/// Minutes studied on each day.
Map<DateTime, int> dayMinutes(Iterable<StudyLine> lines) {
  final out = <DateTime, int>{};
  for (final l in lines) {
    final d = dayOf(l.end);
    out[d] = (out[d] ?? 0) + l.minutes;
  }
  return out;
}

/// Days in a row the goal was reached: up to today when today is done,
/// otherwise up to yesterday (today is still going).
int streakDays(Map<DateTime, int> days, int goal, DateTime today) {
  var d = DateTime(today.year, today.month, today.day);
  if ((days[d] ?? 0) < goal) d = DateTime(d.year, d.month, d.day - 1);
  var n = 0;
  while ((days[d] ?? 0) >= goal) {
    n++;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return n;
}

/// The countdown that fits a year (sixth prep, third intermediate, sixth
/// primary); null when the panel set none for it or it has passed.
({String name, int days})? examCountdown(Map cd, String grade, DateTime today) {
  final key = switch (grade) {
    'g3m' => 'g3m',
    'g6p' => 'g6p',
    'scientific' || 'literary' || '' => 'g6',
    _ => null,
  };
  if (key == null) return null;
  final d = DateTime.tryParse('${cd[key] ?? ''}');
  if (d == null) return null;
  final t = DateTime(today.year, today.month, today.day);
  final left = DateTime(d.year, d.month, d.day).difference(t).inDays;
  if (left < 0) return null;
  const names = {
    'g6': 'السادس الإعدادي',
    'g3m': 'الثالث المتوسط',
    'g6p': 'السادس الابتدائي',
  };
  return (name: names[key]!, days: left);
}

/// a.b.c newer than x.y.z?
bool newerVersion(String latest, String mine) {
  List<int> p(String v) => [
    for (final x in v.split('.')) int.tryParse(x.trim()) ?? 0,
  ];
  final a = p(latest), b = p(mine);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

class StudyToday extends ChangeNotifier {
  StudyToday._();
  static final instance = StudyToday._();

  static const _kGoal = 'isp_goal_min', _kGrade = 'isp_my_grade';

  int goal = 120;
  int today = 0;
  int streak = 0;
  String grade = '';
  bool loaded = false;
  DateTime Function() clock = DateTime.now;

  Future<void> setGoal(int m) async {
    goal = m;
    (await SharedPreferences.getInstance()).setInt(_kGoal, m);
    _recount();
    notifyListeners();
  }

  Map<DateTime, int> _days = {};

  void _recount() {
    final t = clock();
    today = _days[DateTime(t.year, t.month, t.day)] ?? 0;
    streak = streakDays(_days, goal, t);
    _toWidget();
  }

  /// The home-screen widget (Android, StudyWidget.kt) shows the same.
  void _toWidget() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final cd = countdown;
    final signed = Auth.instance.signedIn;
    final data = <String, Object>{
      'w_today': !signed
          ? 'سجّل دخول حتى نحسب دراستك'
          : today >= goal
          ? 'خلّصت هدف اليوم (${minutesText(today)})'
          : '${minutesText(today)} من ${minutesText(goal)}',
      'w_pct': goal == 0 ? 0 : (today * 100 ~/ goal).clamp(0, 100),
      'w_streak': signed && streak > 0
          ? 'سلسلة $streak ${streak == 1 ? 'يوم' : 'أيام'}'
          : '',
      'w_count': cd == null
          ? ''
          : cd.days == 0
          ? 'اليوم امتحانات ${cd.name}'
          : 'باقي ${cd.days} يوم على امتحانات ${cd.name}',
    };
    () async {
      try {
        for (final e in data.entries) {
          await HomeWidget.saveWidgetData(e.key, e.value);
        }
        await HomeWidget.updateWidget(
          qualifiedAndroidName: 'iq.academy.academy_app.StudyWidget',
        );
      } catch (_) {}
    }();
  }

  /// Reads the goal, the grade and the sessions again (home page opened,
  /// the app back on screen).
  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    goal = p.getInt(_kGoal) ?? 120;
    grade = p.getString(_kGrade) ?? '';
    final a = Auth.instance;
    if (a.signedIn) {
      try {
        final g = await a.getAs('users/${a.uid}/grade');
        if (g is String) {
          grade = g;
          await p.setString(_kGrade, g);
        }
      } catch (_) {}
      try {
        _days = dayMinutes([
          ...await StudyLog.instance.mine(),
          ...await StudyLog.instance.openNow(),
        ]);
      } catch (_) {}
    } else {
      _days = {};
    }
    _recount();
    loaded = true;
    notifyListeners();
  }

  ({String name, int days})? get countdown =>
      examCountdown(AppData.instance.examCountdown, grade, clock());
}
