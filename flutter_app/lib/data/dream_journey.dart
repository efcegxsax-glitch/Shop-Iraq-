import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'grades.dart';
import 'study_log.dart';
import 'uni.dart';

/// The student sets a personal target. No admission cut-offs or financial
/// rewards are inferred from self-reported marks.
class DreamGoal {
  final UniCollege course;
  final UniUni campus;
  final int target;
  const DreamGoal(this.course, this.campus, this.target);
  String get id => '${course.id}.${campus.id}.$target';
  static Iterable<UniUni> campusesFor(UniCollege subject) =>
      uniUnis.where((u) => u.only == null || u.only!.contains(subject.id));
  static DreamGoal? parse(String? key) {
    final parts = key?.split('.');
    if (parts == null || parts.length != 3) return null;
    final course = uniColleges.where((c) => c.id == parts[0]).firstOrNull;
    final target = int.tryParse(parts[2]);
    if (course == null || target == null || target < 50 || target > 100) {
      return null;
    }
    final campus = campusesFor(course)
        .where((u) => u.id == parts[1])
        .firstOrNull;
    if (campus == null) return null;
    return DreamGoal(course, campus, target);
  }

  static DreamGoal suggested(SharedPreferences p) {
    String? favourite;
    try {
      final saved = jsonDecode(p.getString('isp_uni') ?? '{}');
      if (saved is Map && saved['dream'] is String) favourite = saved['dream'];
    } catch (_) {}
    final course =
        uniColleges.where((c) => c.id == favourite).firstOrNull ??
        uniColleges.first;
    return DreamGoal(course, campusesFor(course).first, 95);
  }
}

const dreamStops = <({String label, String badge, int minutes, int? gap})>[
  (label: 'الانطلاقة', badge: 'جناح البداية', minutes: 30, gap: null),
  (label: 'المثابرة', badge: 'نجمة المثابرة', minutes: 120, gap: 20),
  (label: 'التقدّم', badge: 'شعلة التقدّم', minutes: 300, gap: 12),
  (label: 'التفوّق', badge: 'تاج التفوّق', minutes: 600, gap: 5),
  (label: 'قمّة الحلم', badge: 'سفير الحلم', minutes: 1200, gap: 0),
];

int? dreamMark(int index, int target) {
  final gap = dreamStops[index].gap;
  return gap == null ? null : math.max(0, target - gap);
}

class DreamStats {
  final int minutes;
  final double? average;
  final bool offline;
  const DreamStats(this.minutes, this.average, {this.offline = false});
  static double? latestAverage(GradeBook book) {
    final scores = [
      for (final subject in book.subjects.toSet()) ?book.last(subject)?.v,
    ];
    if (scores.isEmpty) return null;
    final total = scores.fold<double>(0, (sum, v) => sum + v);
    return (total * 10 / scores.length).round() / 10;
  }

  bool ready(int index, int target) {
    if (index < 0 || index >= dreamStops.length) return false;
    final mark = dreamMark(index, target);
    return minutes >= dreamStops[index].minutes &&
        (mark == null || (average ?? -1) >= mark);
  }
}

/// A collection of cosmetic medals per account, destination and target on
/// this device. Changing a destination never overwrites the previous route.
class DreamJournal {
  final SharedPreferences prefs;
  final String uid;
  DreamJournal(this.prefs, this.uid);
  String get _prefix => 'akadmy_journey_v1.$uid.';
  DreamGoal? get chosen => DreamGoal.parse(prefs.getString('${_prefix}goal'));
  DreamGoal get suggestion => chosen ?? DreamGoal.suggested(prefs);
  Future<bool> select(DreamGoal goal) =>
      prefs.setString('${_prefix}goal', goal.id);
  String _key(DreamGoal goal) => '${_prefix}badges.${goal.id}';
  int earned(DreamGoal goal) =>
      (prefs.getInt(_key(goal)) ?? 0).clamp(0, dreamStops.length);
  Future<bool> collect(DreamGoal goal, DreamStats stats, int index) async {
    if (index != earned(goal) || !stats.ready(index, goal.target)) return false;
    return prefs.setInt(_key(goal), index + 1);
  }

  DreamStats get cached => DreamStats(
    prefs.getInt('${_prefix}minutes') ?? 0,
    prefs.getDouble('${_prefix}average'),
    offline: true,
  );

  /// Use the same session history (300 most recent plus open sessions)
  /// and the same mark per subject as the existing student screens.
  Future<DreamStats> refresh() async {
    if (Auth.instance.uid != uid) return cached;
    final grades = await Grades.instance.load();
    final avg = DreamStats.latestAverage(grades);
    var minutes = cached.minutes;
    bool offline = false;
    try {
      final sessions = [
        ...await StudyLog.instance.mine(),
        ...await StudyLog.instance.openNow(),
      ];
      minutes = sessions.fold<int>(0, (n, s) => n + s.minutes);
    } catch (_) {
      offline = true;
    }
    if (Auth.instance.uid != uid) return cached;
    if (!offline) await prefs.setInt('${_prefix}minutes', minutes);
    if (avg == null) {
      await prefs.remove('${_prefix}average');
    } else {
      await prefs.setDouble('${_prefix}average', avg);
    }
    return DreamStats(minutes, avg, offline: offline);
  }
}
