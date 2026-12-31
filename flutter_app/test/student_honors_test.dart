import 'package:academy_app/data/honors.dart';
import 'package:academy_app/data/student_friends.dart';
import 'package:academy_app/screens/honor_gallery.dart';
import 'package:academy_app/screens/student_profile.dart';
import 'package:academy_app/widgets/honor_art.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

HonorBook sample() => HonorBook(
  earned: 1000000,
  awards: {
    for (final h in Honor.values)
      h: DateTime.utc(2026, 10, h.index + 1).millisecondsSinceEpoch,
  },
  minutes: 8700,
  friends: 30,
);

Future<void> display(
  WidgetTester t,
  Widget home, {
  double width = 390,
  bool still = false,
}) async {
  t.view.physicalSize = Size(width, 830);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: still),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: home,
    ),
  );
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  test('each rank and points badge unlocks at its own inclusive boundary', () {
    expect(Honor.rankOf(-1), Honor.bronze);
    expect(Honor.badgeOf(999), isNull);
    for (final h in Honor.group(HonorKind.rank)) {
      expect(Honor.rankOf(h.minimum), h);
      if (h.minimum > 0) {
        expect(Honor.rankOf(h.minimum - 1), isNot(h));
        expect(HonorBook(earned: h.minimum - 1).nextRank, h);
      }
    }
    for (final h in Honor.group(HonorKind.points)) {
      expect(Honor.badgeOf(h.minimum - 1), isNot(h));
      expect(Honor.badgeOf(h.minimum), h);
      expect(HonorBook(earned: h.minimum - 1).nextBadge, h);
    }
    final b = HonorBook(earned: 1300000);
    expect(b.badge, Honor.million);
    expect(b.nextBadge, isNull);
    expect(b.rank, Honor.ambassador);
    expect(b.nextRank, isNull);
    expect(b.dates, hasLength(11));
  });

  test('spending cannot revoke a badge, its date or the pinned order', () {
    final first = HonorBook(earned: 950)
        .afterChange(950, 1000, 10)
        .withPins([Honor.p1k, Honor.silver]);
    final spent = first.afterChange(1000, 0, 11);
    final next = spent.afterChange(0, 200, 12);
    expect(spent.earned, 1000);
    expect(next.earned, 1200);
    expect(next.rank, Honor.gold);
    expect(next.dates[Honor.p1k], 10);
    expect(next.dates[Honor.gold], 12);
    expect(next.pins, first.pins);
    expect(HonorBook.fromJson(next.toJson()).toJson(), next.toJson());
  });

  test('a correction only announces newly earned honors, even when a badge disappears', () {
    final estimate = HonorBook(earned: 1000);
    final corrected = HonorBook(earned: 900, awards: {Honor.week: 5});
    expect(corrected.newestUnlockSince(estimate), Honor.week);
    expect(HonorBook(earned: 900).newestUnlockSince(estimate), isNull);
    expect(estimate.newestUnlockSince(corrected), Honor.p1k);
    expect(HonorBook(earned: 1200).newestUnlockSince(estimate), Honor.gold);
    expect(estimate.withPins([Honor.p1k]).featured, [Honor.p1k]);
  });

  test('locked, unknown and duplicate pins or spoofed ranks are ignored', () {
    final b = HonorBook.fromJson({
      'earned': 1000,
      'awards': {'million': 5, 'session': 3, 'week': -1, '???': 1},
      'pins': [
        'unknown',
        'million',
        'session',
        'p1k',
        'session',
        'bronze',
        'silver',
      ],
    });
    expect(b.pins, [Honor.session, Honor.p1k, Honor.bronze]);
    expect(b.dates.containsKey(Honor.million), isFalse);
    expect(b.dates.containsKey(Honor.week), isFalse);
    expect(b.history.first, Honor.session);
    expect(b.featured, b.pins);
    expect(
      HonorBook.fromJson({'earned': -10, 'pins': 'broken'}).rank,
      Honor.bronze,
    );
  });

  test('study awards require active days and retain the first date', () {
    final days = {
      for (int i = 1; i <= 30; ++i)
        DateTime.utc(2026, 11, i).toIso8601String().substring(0, 10): {
          'minutes': 200,
          'studySessions': 1,
        },
    };
    final b = HonorBook().withStudy(days, weeklyWinner: true);
    expect(b.minutes, 6000);
    expect(honorDate(b.dates[Honor.session]), '1 تشرين الثاني 2026');
    expect(honorDate(b.dates[Honor.week]), '7 تشرين الثاني 2026');
    expect(honorDate(b.dates[Honor.month]), '30 تشرين الثاني 2026');
    expect(b.dates.containsKey(Honor.first), isTrue);
    expect(b.dates.containsKey(Honor.hours), isTrue);
    days['2026-11-05'] = {'minutes': 0, 'studySessions': 0};
    final interrupted = HonorBook().withStudy(days);
    expect(interrupted.dates.containsKey(Honor.month), isFalse);
    expect(interrupted.dates.containsKey(Honor.hours), isFalse);
    expect(honorDate(interrupted.dates[Honor.week]), '12 تشرين الثاني 2026');
    expect(b.withStudy(days).dates, b.dates);
    expect(honorDate(0), 'تاريخ الحصول غير متوفر');
  });

  test('account path and relationship checks fail safely', () {
    for (final bad in ['', '..', 'a/b', 'a.b', null]) {
      expect(validStudent(bad), isFalse);
    }
    expect(validStudent('u-123_4'), isTrue);
    FriendState decide(bool blocked, bool friends, bool incoming, bool sent) =>
        StudentFriends.decide(
          blocked: blocked,
          friends: friends,
          incoming: incoming,
          sent: sent,
        );
    expect(decide(true, true, true, true), FriendState.blocked);
    expect(decide(false, true, true, true), FriendState.friends);
    expect(decide(false, false, true, true), FriendState.incoming);
    expect(decide(false, false, false, true), FriendState.sent);
    expect(decide(false, false, false, false), FriendState.stranger);
  });

  testWidgets('visitor can request and cancel friendship but cannot edit', (
    t,
  ) async {
    await display(
      t,
      StudentProfile(
        uid: 'student',
        name: 'نور علي',
        sample: sample(),
        sampleRelation: FriendState.stranger,
      ),
    );
    expect(find.text('سفير أكاديمي'), findsOneWidget);
    expect(find.text('رتّب شاراتك'), findsNothing);
    await tap(t, find.text('إضافة صديق'));
    await tap(t, find.text('تم إرسال الطلب'));
    await tap(t, find.text('إلغاء الطلب'));
    expect(find.text('إضافة صديق'), findsOneWidget);
    await tap(t, find.text('عرض الكل'));
    expect(find.byType(HonorGallery), findsOneWidget);
    expect(find.byTooltip('رتّب شاراتك'), findsNothing);
    await tap(t, find.byKey(const Key('honor-million')));
    expect(find.text('أقوى شارة نقاط بأكادمي'), findsOneWidget);
    await tap(t, find.text('رجوع'));
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, find.text('كل الإنجازات'));
    expect(find.byType(HonorHistory), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'owner pins in selection order, previews and can return on a narrow screen',
    (t) async {
      await display(
        t,
        StudentProfile(
          uid: 'me',
          name: 'طالب عنده اسم طويل جداً لاختبار عرض الشارات',
          sample: sample(),
        ),
        width: 320,
      );
      await tap(t, find.text('رتّب شاراتك'));
      for (final h in [Honor.week, Honor.session, Honor.month]) {
        await tap(t, find.byKey(Key('honor-${h.name}')));
      }
      await tap(t, find.byKey(const Key('save-pins')));
      expect(find.byKey(const Key('featured-week')), findsOneWidget);
      expect(
        t.getCenter(find.byKey(const Key('featured-week'))).dx,
        greaterThan(t.getCenter(find.byKey(const Key('featured-month'))).dx),
      );
      await tap(t, find.text('عرض كزائر'));
      expect(find.text('رتّب شاراتك'), findsNothing);
      await tap(t, find.text('رجوع لملفي'));
      expect(find.text('رتّب شاراتك'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'locked award shows the requirement and cannot be pinned, reduced motion',
    (t) async {
      await display(
        t,
        HonorGallery(
          book: HonorBook(earned: 999),
          name: 'طالب',
          avatar: '',
          owner: true,
          edit: true,
        ),
        still: true,
        width: 320,
      );
      await tap(t, find.byKey(const Key('honor-p1k')));
      expect(find.text('باقي 1 نقطة'), findsOneWidget);
      await tap(t, find.text('رجوع'));
      expect(find.byKey(const Key('save-pins')), findsNothing);
    },
  );

  testWidgets('incoming request can be accepted', (t) async {
    await display(
      t,
      StudentProfile(
        uid: 'a',
        name: 'علي',
        sample: HonorBook(),
        sampleRelation: FriendState.incoming,
      ),
    );
    await tap(t, find.text('قبول الصداقة'));
    expect(find.text('أصدقاء'), findsOneWidget);
    expect(find.text('إضافة صديق'), findsNothing);
  });

  testWidgets('blocked accounts do not expose the profile or its actions', (
    t,
  ) async {
    await display(
      t,
      StudentProfile(
        uid: 'a',
        name: 'علي',
        sample: sample(),
        sampleRelation: FriendState.blocked,
      ),
    );
    expect(find.text('هذا الملف غير متاح'), findsOneWidget);
    expect(find.byType(HonorArt), findsNothing);
    expect(find.text('مراسلة'), findsNothing);
  });
}
