import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';

/// تطور درجاتي (website: _gradesLoad / _gradesSave / _gradeSeries).
/// Kept on the phone under isp_grades, and in the account under
/// users/{uid}/grades, so a fresh device picks them up.

const gradePeriods = [
  ('ش1', 'الشهر الأول'),
  ('ش2', 'الشهر الثاني'),
  ('نصف', 'نصف السنة'),
  ('ش3', 'الشهر الأول ف2'),
  ('ش4', 'الشهر الثاني ف2'),
  ('السعي', 'السعي السنوي'),
  ('النهائي', 'الامتحان النهائي'),
];

const gradeDefaultSubjects = [
  'الإسلامية',
  'العربي',
  'الإنكليزي',
  'الرياضيات',
  'الفيزياء',
  'الكيمياء',
  'الأحياء',
];

class GradeBook {
  final List<String> subjects;
  final Map<String, Map<String, num>> marks;
  GradeBook(this.subjects, this.marks);

  static GradeBook fresh() => GradeBook([...gradeDefaultSubjects], {});

  /// Reads the website's shape; null when it isn't one.
  static GradeBook? fromJson(Object? g) {
    if (g is! Map || g['subjects'] is! List) return null;
    final m = g['marks'] ?? {};
    if (m is! Map) return null;
    final marks = <String, Map<String, num>>{};
    m.forEach((k, v) {
      if (v is Map) {
        final row = <String, num>{};
        v.forEach((p, x) {
          final n = x is num ? x : num.tryParse('$x');
          if (n != null && !n.isNaN) row['$p'] = n;
        });
        marks['$k'] = row;
      }
    });
    return GradeBook([for (final s in g['subjects'] as List) '$s'], marks);
  }

  Map<String, dynamic> toJson() => {'subjects': subjects, 'marks': marks};

  /// One mark (0–100) or null for each period.
  List<num?> series(String subj) => [
    for (var i = 0; i < gradePeriods.length; i++)
      marks[subj]?['p$i']?.clamp(0, 100),
  ];

  /// The latest mark and its period, or null.
  ({num v, int i})? last(String subj) {
    final s = series(subj);
    for (var i = s.length - 1; i >= 0; i--) {
      if (s[i] != null) return (v: s[i]!, i: i);
    }
    return null;
  }

  /// Sets or clears one mark; returns the value kept (rounded to 0.1).
  num? set(String subj, int i, String raw) {
    final row = marks.putIfAbsent(subj, () => {});
    final v = num.tryParse(raw.trim());
    if (raw.trim().isEmpty || v == null || v.isNaN) {
      row.remove('p$i');
      return null;
    }
    final kept = (v.clamp(0, 100) * 10).round() / 10;
    row['p$i'] = kept == kept.roundToDouble() ? kept.toInt() : kept;
    return row['p$i'];
  }

  /// Adds a subject; returns an error message, or null when added.
  String? add(String raw) {
    final name = cleanSubject(raw);
    if (name.isEmpty) return 'اكتب اسم المادة';
    if (subjects.contains(name)) return 'المادة موجودة';
    if (subjects.length >= 15) return 'الحد الأعلى 15 مادة';
    subjects.add(name);
    return null;
  }

  void remove(String s) {
    subjects.remove(s);
    marks.remove(s);
  }
}

/// The website's clean-up: no . # $ [ ] / (they can't be database keys),
/// single spaces, at most 24 characters.
String cleanSubject(String raw) {
  final s = raw
      .replaceAll(RegExp(r'[.#$\[\]/]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return s.length > 24 ? s.substring(0, 24) : s;
}

String fmtMark(num v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

class Grades {
  Grades._();
  static final instance = Grades._();
  static const _key = 'isp_grades';
  Timer? _t;

  /// The marks on this phone; a phone with none adopts the account's.
  Future<GradeBook> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final g = GradeBook.fromJson(jsonDecode(p.getString(_key) ?? 'null'));
      if (g != null) return g;
    } catch (_) {}
    final a = Auth.instance;
    if (a.signedIn) {
      try {
        final g = GradeBook.fromJson(await a.getAs('users/${a.uid}/grades'));
        if (g != null) {
          await p.setString(_key, jsonEncode(g.toJson()));
          return g;
        }
      } catch (_) {}
    }
    return GradeBook.fresh();
  }

  /// Saves on the phone now, and in the account a moment later.
  Future<void> save(GradeBook g) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(g.toJson()));
    final a = Auth.instance;
    if (!a.signedIn) return;
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 800), () {
      a.patchAs('users/${a.uid}', {'grades': g.toJson()});
    });
  }
}
