import 'package:academy_app/data/auth.dart';
import 'package:academy_app/screens/tutor_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<Map<String, dynamic>> chat({bool pending = false}) => [
  {'role': 'user', 'content': 'اشرحلي قانون نيوتن الثاني بطريقة سهلة'},
  {
    'role': 'assistant',
    'content': '## قانون نيوتن الثاني\nالقوة = الكتلة × التسارع.\n- كل ما زادت **القوة** زاد التسارع\n- وإذا تريد اختبار گلي',
  },
  {'role': 'user', 'content': 'اختبرني بـالفيزياء'},
  {
    'role': 'assistant',
    'content': 'اختبار مفاجئ بـالفيزياء (2 أسئلة)، بعده ما مخلص.',
    'quiz': {
      's': 'الفيزياء',
      'title': 'اختبار قوانين الحركة',
      'qs': [
        {
          'q': 'وحدة قياس القوة هي؟',
          'choices': ['نيوتن', 'جول', 'واط', 'باسكال'],
          'answer': 0,
          'why': 'القوة تقاس بالنيوتن.',
        },
        {
          'q': 'إذا تضاعفت الكتلة وبقيت القوة ثابتة فإن التسارع؟',
          'choices': ['يتضاعف', 'يقل للنصف', 'يبقى ثابت', 'يصير صفر'],
          'answer': 1,
          'why': 'التسارع = القوة ÷ الكتلة.',
        },
      ],
      'picks': [1, null],
    },
  },
  {'role': 'assistant', 'content': '', 'error': 'ماكو نت، تأكد من الاتصال.'},
  if (pending) {'role': 'assistant', 'content': '', 'pending': true},
];

void main() {
  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('tutor hello fits ${w.toInt()}', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Auth.instance.uid = 'me';
      addTearDown(() => Auth.instance.uid = null);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: TutorPage(seed: []),
          ),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('المعلم الذكي'), findsOneWidget);
      expect(find.text('هلا بيك، شنو نذاكر اليوم؟'), findsOneWidget);
      expect(find.text('شلون دراستي؟'), findsOneWidget);
      expect(find.byTooltip('محادثة جديدة'), findsNothing);
      await t.tap(find.text('اشرحلي درس'));
      await t.pump();
      expect(find.text('اشرحلي '), findsOneWidget);
      expect(find.byTooltip('إرسال'), findsOneWidget);
      await t.tap(find.byTooltip('اختبار مفاجئ'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      await t.drag(find.byType(ListView), const Offset(0, -3000));
      await t.pump();
      expect(find.text('الكيمياء'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('tutor chat and quiz fit ${w.toInt()}', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: TutorPage(seed: chat(pending: true)),
          ),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byTooltip('محادثة جديدة'), findsOneWidget);
      expect(find.text('المعلم يفكر…'), findsOneWidget);
      expect(find.text('ماكو نت، تأكد من الاتصال.'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('اختبار قوانين الحركة'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pump();
      expect(find.text('اختبار قوانين الحركة'), findsOneWidget);
      expect(find.text('الفيزياء · 1/2'), findsOneWidget);
      expect(find.textContaining('غلط.'), findsOneWidget);
      await t.ensureVisible(find.text('يقل للنصف'));
      await t.pump();
      await t.tap(find.text('يقل للنصف'));
      await t.pump();
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('زين، بس راجع اللي غلطت بيهن.'), findsNothing);
      expect(
        find.text('تحتاج مراجعة لهذا الموضوع، لا تأجلها.'),
        findsOneWidget,
      );
      expect(find.text('اشرحلي غلطاتي'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
