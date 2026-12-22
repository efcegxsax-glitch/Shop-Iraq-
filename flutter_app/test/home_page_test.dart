import 'package:academy_app/data/app_data.dart';
import 'package:academy_app/data/models.dart';
import 'package:academy_app/main.dart' show FitText, HomeShell, appTheme;
import 'package:academy_app/screens/extra_pages.dart' show PollStore;
import 'package:academy_app/screens/home_page.dart';
import 'package:academy_app/screens/news_pages.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

News story(String title, {bool urgent = false, bool pinned = false}) =>
    News.fromJson(title, {
      'title': title,
      'publishedAt': DateTime.now().millisecondsSinceEpoch,
      'isUrgent': urgent,
      'isPinned': pinned,
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late final data = AppData.instance;

  setUpAll(() async {
    final fonts = FontLoader('Tajawal');
    for (final weight in ['Regular', 'Medium', 'Bold', 'ExtraBold']) {
      fonts.addFont(rootBundle.load('assets/fonts/Tajawal-$weight.ttf'));
    }
    await fonts.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PollStore.instance.loaded = true;
    data
      ..news = []
      ..exams = []
      ..loading = false
      ..offline = false
      ..announcement = const Announcement(false, '', 'info');
  });

  Future<void> home(
    WidgetTester t, {
    Size size = const Size(390, 900),
    bool withTabs = false,
    double scale = 1,
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: FitText(child: child!),
          ),
        ),
        home: withTabs
            ? const HomeShell()
            : Scaffold(body: HomePage(onShowAllNews: () {})),
      ),
    );
    await t.pump();
    expect(t.takeException(), isNull);
  }

  testWidgets(
    'Home news shortcut opens all news, even after filtering the tab',
    (t) async {
      data.news = [story('خبر اليوم')];
      await home(t, withTabs: true);
      final chip = find.descendant(
        of: find.byType(HomePage),
        matching: find.text('الأخبار'),
      );
      await t.tap(chip);
      await t.pumpAndSettle();
      expect(find.byType(NewsPage), findsOneWidget);
      await t.enterText(find.byType(TextField), 'غير موجود');
      await t.tap(find.byTooltip('المحفوظة'));
      await t.pumpAndSettle();
      expect(find.text('خبر اليوم'), findsNothing);
      await t.tap(find.text('الرئيسية'));
      await t.pumpAndSettle();
      await t.tap(chip);
      await t.pumpAndSettle();
      expect(find.byType(NewsPage), findsOneWidget);
      expect(find.text('خبر اليوم'), findsOneWidget);
    },
  );

  for (final keyboard in [false, true]) {
    testWidgets(
      'Narrow home search submits a trimmed query via ${keyboard ? "keyboard" : "button"}',
      (t) async {
        data.news = [story('موعد القبول'), story('دوام المدارس')];
        await home(t, size: const Size(320, 640));
        expect(t.getSize(find.byType(TextField)).width, greaterThan(160));
        await t.enterText(find.byType(TextField), '  القبول  ');
        if (keyboard) {
          await t.testTextInput.receiveAction(TextInputAction.search);
        } else {
          await t.tap(find.byTooltip('بحث عن خبر'));
        }
        await t.pumpAndSettle();
        expect(
          t.widget<NewsPage>(find.byType(NewsPage)).initialQuery,
          'القبول',
        );
        expect(find.text('موعد القبول'), findsOneWidget);
        expect(find.text('دوام المدارس'), findsNothing);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'Urgent, featured, and latest rows are distinct and remain accessible',
    (t) async {
      data.news = [
        story('التنبيه', urgent: true),
        story('مثبّت', pinned: true),
        story('التفاصيل'),
        story('خبر آخر'),
      ];
      await home(t, size: const Size(390, 1500));
      expect(find.text('التنبيه'), findsOneWidget);
      expect(find.text('مثبّت'), findsOneWidget);
      expect(
        t.widgetList<NewsTile>(find.byType(NewsTile)).map((w) => w.item.title),
        ['خبر آخر'],
      );
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      expect(find.text('التفاصيل'), findsOneWidget);
      data.news = [story('الوحيد', urgent: true)];
      await t.pumpWidget(const SizedBox());
      await home(t);
      expect(find.text('الوحيد'), findsOneWidget);
      expect(find.text('عاجل'), findsOneWidget);
      expect(find.text('آخر الأخبار'), findsNothing);
    },
  );

  testWidgets(
    'An admin message survives an empty feed; idle and offline can retry',
    (t) async {
      data.announcement = const Announcement(true, 'إشعار الإدارة', 'info');
      data.loading = true;
      await home(t);
      expect(find.text('جاري تحميل الأخبار...'), findsOneWidget);
      expect(find.text('إشعار الإدارة'), findsOneWidget);
      data.loading = false;
      await home(t);
      expect(find.text('جاري تحميل الأخبار...'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.textContaining('ماكو أخبار حالياً'), findsOneWidget);
      expect(
        t.widget<ListView>(find.byType(ListView)).physics,
        isA<AlwaysScrollableScrollPhysics>(),
      );
      data.offline = true;
      await home(t);
      expect(find.textContaining('ماكو أخبار محفوظة'), findsOneWidget);
      expect(find.textContaining('تشوف آخر نسخة'), findsNothing);
      data.news = [story('خبر محفوظ')];
      await home(t);
      expect(find.text('خبر محفوظ'), findsOneWidget);
      expect(find.textContaining('تشوف آخر نسخة'), findsOneWidget);
    },
  );

  for (final width in [320.0, 390.0, 500.0]) {
    testWidgets(
      'Headlines keep a readable font and reset after a refresh at $width',
      (t) async {
        final title = List.filled(
          8,
          'تفاصيل جدول الامتحانات الوزارية لجميع المراحل',
        ).join(' ');
        data.news = [story(title), story('الثاني'), story('الثالث')];
        final size = Size(width, 640);
        await home(t, size: size, scale: 1.15);
        final text = t.widget<Text>(find.text(title));
        expect(text.style!.fontSize, greaterThanOrEqualTo(14));
        expect(text.maxLines, 4);
        expect(text.overflow, TextOverflow.ellipsis);
        expect(t.getSize(find.byType(PageView)).height, greaterThan(145));
        await t.pump(const Duration(seconds: 6));
        await t.pumpAndSettle();
        expect(find.text('الثاني'), findsOneWidget);
        data.news = [story('خبر واحد')];
        await home(t, size: size, scale: 1.15);
        expect(find.text('خبر واحد'), findsOneWidget);
        expect(find.text('الثاني'), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Changing week selects the same weekday and updates exam details',
    (t) async {
      final today = DateTime.now();
      data.exams = [
        ExamItem('الأحياء', today),
        ExamItem('الكيمياء', DateTime(today.year, today.month, today.day + 7)),
        ExamItem('الفيزياء', DateTime(today.year, today.month, today.day - 7)),
      ];
      await home(t, size: const Size(320, 1100));
      expect(find.textContaining('امتحان الأحياء'), findsOneWidget);
      Future<void> move(String tip, String subject) async {
        await t.tap(find.byTooltip(tip));
        await t.pumpAndSettle();
        expect(find.textContaining('امتحان $subject'), findsOneWidget);
        expect(find.textContaining('امتحان '), findsOneWidget);
        expect(t.takeException(), isNull);
      }

      await move('الأسبوع الجاي', 'الكيمياء');
      // A live update must refresh the details without moving back to today.
      data.exams[1] = ExamItem('التاريخ', data.exams[1].date);
      await data.setGovernorate('بغداد');
      await t.pumpAndSettle();
      expect(find.textContaining('امتحان التاريخ'), findsOneWidget);
      expect(find.textContaining('امتحان الكيمياء'), findsNothing);
      await move('الأسبوع اللي فات', 'الأحياء');
      await move('الأسبوع اللي فات', 'الفيزياء');
      await t.tap(find.text('اليوم'));
      await t.pumpAndSettle();
      expect(find.textContaining('امتحان الأحياء'), findsOneWidget);
      expect(find.text('اليوم'), findsNothing);
    },
  );
}
