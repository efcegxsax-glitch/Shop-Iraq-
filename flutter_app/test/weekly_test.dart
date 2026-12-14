import 'dart:convert';

import 'package:academy_app/data/points.dart';
import 'package:academy_app/screens/invite_page.dart';
import 'package:academy_app/screens/weekly_page.dart';
import 'package:flutter_test/flutter_test.dart';

// expected messages produced by node from js/weekly.js (app._wkText)
const _expected =
    r'''["السلام عليكم\nهذا ملخص دراستي بالأسبوع (من 8 كانون الأول إلى 14 كانون الأول) من تطبيق أكـادمي السادس:\n\n- درست 0 يوم من 7","السلام عليكم\nهذا ملخص دراستي بالأسبوع (من 8 كانون الأول إلى 14 كانون الأول) من تطبيق أكـادمي السادس:\n\n- درست 4 أيام من 7\n- وكت الدراسة: 4 ساعات و5 دقيقة (7 جلسات)\n- خلصت 3 مهام\n- دخلت التطبيق 4 أيام ورا بعض\n- أكثر من الأسبوع اللي قبله بـ 3 ساعات و45 دقيقة\n- حليت 4 اختبارات بالمعلم: الفيزياء 5/5، العربي 2/5، الأحياء 4/5\n- درجاتي: الفيزياء 88، العربي 71.5\n- امتحاناتي القريبة: الكيمياء اليوم، الأحياء بعد 5 يوم\n\nراح أركز على الفيزياء","السلام عليكم\nهذا ملخص دراستي بالأسبوع (من 8 كانون الأول إلى 14 كانون الأول) من تطبيق أكـادمي السادس:\n\n- درست 2 يوم من 7\n- جلسات الدراسة: 3\n- خلصت 12 مهمة"]''';

Map _act(DateTime now, List<List<num>> mins, List<List<num>> prev) => {
  for (var i = 0; i < 7; i++) ...{
    dayKey(DateTime(now.year, now.month, now.day - 6 + i)): {
      'minutes': mins[i][0],
      'studySessions': mins[i][1],
      'tasksDone': mins[i][2],
    },
    dayKey(DateTime(now.year, now.month, now.day - 13 + i)): {
      'minutes': prev[i][0],
      'studySessions': prev[i][1],
      'tasksDone': prev[i][2],
    },
  },
};

void main() {
  final now = DateTime(2026, 12, 14, 12);
  final want = (jsonDecode(_expected) as List).cast<String>();
  const z = [0, 0, 0];
  WkData data(
    List<List<num>> a,
    List<List<num>> b, {
    Map user = const {},
    Map grades = const {},
    List<({String subject, DateTime date})> exams = const [],
    List quiz = const [],
  }) => weeklyData(
    act: _act(now, a, b),
    user: user,
    grades: grades,
    exams: exams,
    quizLog: quiz,
    now: now,
  );

  test('the message matches the website', () {
    expect(
      weeklyText(data(List.filled(7, z), List.filled(7, z)), WkPrefs()),
      want[0],
    );
    final t = now.millisecondsSinceEpoch;
    final r = data(
      [
        [30, 1, 2],
        z,
        [90, 2, 0],
        z,
        [125, 3, 1],
        z,
        [0, 1, 0],
      ],
      [
        [20, 1, 0],
        z,
        z,
        z,
        z,
        z,
        z,
      ],
      user: {'loginStreak': 4},
      grades: {
        'subjects': ['العربي', 'الفيزياء', 'الكيمياء'],
        'marks': {
          'الفيزياء': {'p0': 80, 'p1': 88},
          'العربي': {'p0': '71.5'},
          'الكيمياء': {'p0': ''},
        },
      },
      exams: [
        (subject: 'الأحياء', date: now.add(const Duration(hours: 108))),
        (subject: 'الكيمياء', date: now.subtract(const Duration(hours: 1))),
        (subject: 'بعيد', date: now.add(const Duration(days: 30))),
      ],
      quiz: [
        {'s': 'قديم', 'r': 1, 'n': 5, 't': t - 8 * 86400000},
        {'s': 'الرياضيات', 'r': 3, 'n': 5, 't': t - 1000},
        {'s': 'الفيزياء', 'r': 5, 'n': 5, 't': t - 1000},
        {'s': 'العربي', 'r': 2, 'n': 5, 't': t - 1000},
        {'s': 'الأحياء', 'r': 4, 'n': 5, 't': t - 1000},
      ],
    );
    expect(r.marks.first.diff, 8);
    expect(weeklyText(r, WkPrefs(note: '  راح أركز على الفيزياء ')), want[1]);
    expect(
      weeklyText(
        data(
          [
            z,
            [0, 3, 0],
            z,
            z,
            z,
            z,
            [0, 0, 12],
          ],
          List.filled(7, [300, 1, 0]),
          grades: {
            'subjects': ['X'],
            'marks': {
              'X': {'p0': 50},
            },
          },
        ),
        WkPrefs(grades: false),
      ),
      want[2],
    );
  });

  test('hours and minutes as the website writes them', () {
    expect(
      [0, 45, 60, 75, 120, 130, 185, 600].map(wkHm).join('|'),
      '0 دقيقة|45 دقيقة|ساعة|ساعة و15 دقيقة|ساعتين|ساعتين و10 دقيقة|3 ساعات و5 دقيقة|10 ساعات',
    );
  });

  test('invite: link, progress and share links', () {
    expect(inviteLink('abc'), endsWith('?ref=abc'));
    expect(inviteLink(null), isNot(contains('ref=')));
    expect(inviteProgress(0).$1!.$1, 1);
    expect(inviteProgress(4), (inviteMiles[2], 50));
    expect(inviteProgress(60).$1, isNull);
    expect(inviteFull('hi', 'L'), 'hi\nL');
    expect(inviteFull('hi L', 'L'), 'hi L');
    expect(
      inviteShareUri('x', 'hi\nL', 'L').toString(),
      'https://twitter.com/intent/tweet?text=hi&url=L',
    );
    expect(inviteShareUri('sh', 'a', 'L'), isNull);
  });
}
