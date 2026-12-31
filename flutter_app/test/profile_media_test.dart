import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:academy_app/data/honors.dart';
import 'package:academy_app/data/mods.dart';
import 'package:academy_app/data/profile_media.dart';
import 'package:academy_app/data/profile_photo.dart';
import 'package:academy_app/data/student_friends.dart';
import 'package:academy_app/screens/profile_editor.dart';
import 'package:academy_app/screens/profile_viewer.dart';
import 'package:academy_app/screens/student_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:material_ui/material_ui.dart';

const _public = {'url': 'https://media.example.org/v3.webp', 'animated': true};
const _card = {'revision': 3, 'avatar': _public, 'cover': _public};
const _deny = {
  'status': 'rejected',
  'slot': 'cover',
  'warningRecorded': true,
  'reason': 'sexual_content',
};

Future<ProfilePhoto> _photo({bool animated = false}) async {
  final img = im.Image(width: 64, height: 32);
  im.fill(img, color: im.ColorRgb8(140, 200, 160));
  if (!animated) return ProfilePhoto.decode(im.encodePng(img));
  final second = img.addFrame();
  im.fill(second, color: im.ColorRgb8(40, 75, 160));
  return ProfilePhoto.decode(im.encodeGif(img));
}

ProfileMediaStore _repo(ProfilePost post) =>
    ProfileMediaStore.test(post, () => 'a')..accountChanged();

Future<MediaReview> _send(
  ProfileMediaStore store,
  ProfilePhoto photo, {
  ProfileSlot slot = ProfileSlot.avatar,
  bool paid = false,
}) => store.submit(
  uid: 'a',
  requestId: 'abc',
  picks: {slot: ProfileCrop(photo, slot)},
  premium: paid,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProfilePhoto still, motion;
  setUpAll(() async {
    still = await _photo();
    motion = await _photo(animated: true);
  });

  test(
    'actual decoded frame count controls the paywall, not file suffix',
    () async {
      expect(motion.frames, 2);
      expect(motion.needsPremium(ProfileSlot.avatar), false);
      expect(motion.needsPremium(ProfileSlot.cover), true);
      expect(still.needsPremium(ProfileSlot.cover), false);
      expect(still.needsPremium(ProfileSlot.avatar), false);
      await expectLater(
        ProfilePhoto.decode(Uint8List(0)),
        throwsFormatException,
      );
      await expectLater(
        ProfilePhoto.decode(Uint8List.fromList([1, 2, 3])),
        throwsA(anything),
      );
      await expectLater(
        ProfilePhoto.decode(Uint8List(ProfilePhoto.maxBytes + 1)),
        throwsFormatException,
      );
    },
  );

  test('crop remains in bounds with exact output ratio after extreme pinch and drag', () {
    for (final slot in ProfileSlot.values) {
      var c = ProfileCrop(still, slot);
      expect(c.rect.center, const Offset(.5, .5));
      for (final point in [const Offset(-80, 200), const Offset(50, -90)]) {
        c = c.transform(const Offset(.5, .5), point, 20);
        expect(c.zoom, 4);
        expect(c.rect.top, greaterThanOrEqualTo(0));
        expect(c.rect.left, greaterThanOrEqualTo(0));
        expect(c.rect.right, lessThanOrEqualTo(1));
        expect(c.rect.bottom, lessThanOrEqualTo(1));
        expect(
          c.rect.width * still.width / (c.rect.height * still.height),
          closeTo(slot.aspect, .00001),
        );
      }
    }
  });

  test('free animated avatar and free still cover pass intact, animated cover requires active subscription', () async {
    final sent = <Map>[];
    final store = _repo((actor, req) async {
      sent.add(req);
      return (
        200,
        {
          'media': 1,
          'requestId': req['requestId'],
          'status': req['act'] == 'prepare' ? 'ready' : 'approved',
          'profile': _card,
        },
      );
    });
    expect(
      (await _send(store, motion, slot: ProfileSlot.cover)).decision,
      MediaDecision.premium,
    );
    expect(sent, isEmpty);
    for (final (slot, photo, paid) in [
      (ProfileSlot.avatar, motion, false),
      (ProfileSlot.cover, still, false),
      (ProfileSlot.cover, motion, true),
    ]) {
      sent.clear();
      expect(
        (await _send(store, photo, slot: slot, paid: paid)).decision,
        MediaDecision.approved,
      );
      expect(sent.first.containsKey('images'), false);
      expect(sent.first['items'][slot.name]['animated'], photo.animated);
      expect(base64Decode(sent.last['images'][slot.name]), photo.bytes);
      expect(sent.last['requestId'], sent.first['requestId']);
    }
  });

  test(
    'no upload to an unknown service, stale account or expired premium',
    () async {
      var uid = 'a';
      int count = 0;
      final store = ProfileMediaStore.test((_, req) async {
        count++;
        if (count == 1) return (200, {'ok': true});
        if (count == 2) {
          return (
            403,
            {'media': 1, 'status': 'premium_required', 'requestId': 'abc'},
          );
        }
        uid = 'b';
        return (200, {'media': 1, 'status': 'ready', 'requestId': 'abc'});
      }, () => uid)..accountChanged();
      expect((await _send(store, still)).decision, MediaDecision.unavailable);
      expect(
        (await _send(
          store,
          motion,
          slot: ProfileSlot.cover,
          paid: true,
        )).decision,
        MediaDecision.premium,
      );
      expect((await _send(store, still)).decision, MediaDecision.unavailable);
      expect(count, 3);
    },
  );

  test('only matching server-confirmed strikes show a warning, old photo survives all other results', () async {
    Map result = {'status': 'approved', 'profile': _card};
    final store = _repo((_, req) async {
      if (req['act'] == 'profiles') return (200, {'media': 1, 'profiles': {}});
      return (200, {'media': 1, 'requestId': 'abc', ...result});
    });
    expect((await _send(store, still)).decision, MediaDecision.approved);
    final current = store.watch('a');
    expect(current.value!.revision, 3);
    for (final (reply, decision, warn) in [
      (_deny, MediaDecision.rejected, true),
      ({..._deny, 'warningRecorded': false}, MediaDecision.rejected, false),
      ({..._deny, 'reason': 'unsupported'}, MediaDecision.rejected, false),
      ({..._deny, 'requestId': 'other'}, MediaDecision.unavailable, false),
      ({'status': 'pending'}, MediaDecision.pending, false),
      (
        {
          'status': 'approved',
          'profile': {
            'revision': 9,
            'avatar': {'url': 'file:///private', 'animated': false},
          },
        },
        MediaDecision.unavailable,
        false,
      ),
    ]) {
      result = reply;
      final r = await _send(store, still, slot: ProfileSlot.cover);
      expect(r.decision, decision);
      expect(r.warned, warn);
      expect(current.value!.revision, 3);
      expect(current.value!.cover!.url, _public['url']);
    }
  });

  test('profile lookups batch, ignore old responses and never expose private moderation to visitors', () async {
    final receive = Completer<(int, Map)>();
    final batches = <List>[];
    String? session = 'a';
    final store = ProfileMediaStore.test((_, req) async {
      if (req['act'] == 'profiles') {
        batches.add(req['uids']);
        return receive.future;
      }
      return (
        200,
        {
          'media': 1,
          'status': 'approved',
          'profile': _card,
          'requestId': 'abc',
        },
      );
    }, () => session)..accountChanged();
    final me = store.watch('a'), other = store.watch('b');
    store.watch('b');
    await Future<void>.delayed(const Duration(milliseconds: 95));
    expect(batches, [
      ['a', 'b'],
    ]);
    await _send(store, still);
    receive.complete((
      200,
      {
        'media': 1,
        'profiles': {
          'a': {'revision': 2},
          'b': {..._card, 'review': _deny},
        },
      },
    ));
    await Future<void>.delayed(Duration.zero);
    expect(me.value!.revision, 3);
    expect(other.value!.avatar!.animated, true);
    expect(other.value!.review, isNull);
    expect(
      ProfileMedia.parse({
        ..._card,
        'review': _deny,
      }, mine: true)!.review!.warned,
      true,
    );
    session = null;
    store.accountChanged();
    expect(me.value, isNull);
    expect(other.value, isNull);
  });

  Future<void> open(WidgetTester t, Widget child, {double w = 320}) async {
    t.view.physicalSize = Size(w, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        builder: (c, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: MediaQuery.of(c).copyWith(disableAnimations: true),
            child: child!,
          ),
        ),
        home: child,
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  Widget edit(ProfilePhoto photo, ProfileMediaStore store) => ProfileEditor(
    uid: 'a',
    name: 'علي حيدر',
    avatar: '',
    book: HonorBook(earned: 1000000),
    sampleStore: store,
    samplePick: (_) async => photo,
  );

  testWidgets(
    'free cover upsell cannot grant premium, free animated avatar can be cropped',
    (t) async {
      final store = _repo(
        (_, req) async => (200, {'media': 1, 'profiles': {}}),
      );
      await open(t, edit(motion, store));
      await tap(t, find.byKey(const Key('select-cover')));
      expect(find.text('غلاف متحرّك'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('عرض اشتراك البرميوم'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('عرض اشتراك البرميوم'), findsOneWidget);
      expect(find.byKey(const Key('media-accept')), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(t, find.byKey(const Key('select-avatar')));
      expect(find.text('صورة متحرّكة مجانية'), findsOneWidget);
      await tap(t, find.byKey(const Key('media-accept')));
      expect(find.byTooltip('تراجع عن الاختيار'), findsOneWidget);
      await tap(t, find.byTooltip('تراجع عن الاختيار'));
      expect(find.byTooltip('تراجع عن الاختيار'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'subscription works with a hidden gold seal and cover can be zoomed',
    (t) async {
      ModStore.instance.apply(
        null,
        false,
        prem: {
          'a': {'at': 1},
        },
        badge: false,
      );
      addTearDown(() => ModStore.instance.apply(null, false));
      await open(
        t,
        edit(
          motion,
          _repo((_, req) async => (200, {'media': 1, 'profiles': {}})),
        ),
        w: 390,
      );
      await tap(t, find.byKey(const Key('select-cover')));
      expect(find.textContaining('غلاف متحرّك'), findsOneWidget);
      final slider = find.byKey(const Key('media-zoom'));
      await tap(t, slider);
      expect(t.widget<Slider>(slider).value, greaterThan(1));
      await t.drag(find.byKey(const Key('media-window')), const Offset(44, 10));
      await t.pump();
      await tap(t, find.text('إعادة الضبط'));
      expect(t.widget<Slider>(slider).value, 1);
      await tap(t, find.byKey(const Key('media-accept')));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'confirmed cover rejection displays warning and preserves the original',
    (t) async {
      final store = _repo(
        (_, req) async => req['act'] == 'profiles'
            ? (
                200,
                {
                  'media': 1,
                  'profiles': {
                    'a': {'revision': 3},
                  },
                },
              )
            : (422, {'media': 1, 'requestId': req['requestId'], ..._deny}),
      );
      await open(t, edit(still, store));
      await tap(t, find.byKey(const Key('select-cover')));
      await tap(t, find.byKey(const Key('media-accept')));
      await tap(t, find.byKey(const Key('media-save')));
      expect(find.text('انحجب الغلاف'), findsOneWidget);
      expect(find.text('تسجّل إنذار على حسابك'), findsOneWidget);
      expect(store.watch('a').value!.cover, isNull);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('owner preview hides review notices and playback can be paused', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: StudentProfile(
          uid: 'a',
          name: 'علي',
          sample: HonorBook(),
          sampleMedia: const ProfileMedia(
            revision: 3,
            avatar: PublishedPhoto(
              'https://media.example.org/animated.webp',
              true,
            ),
            review: MediaReview(MediaDecision.rejected, warned: true),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('إنذار'), findsOneWidget);
    await tap(t, find.byTooltip('إيقاف الحركة'));
    expect(find.byTooltip('تشغيل الحركة'), findsOneWidget);
    await tap(t, find.byTooltip('تشغيل الحركة'));
    await tap(t, find.text('عرض كزائر'));
    expect(find.textContaining('إنذار'), findsNothing);
    expect(find.byTooltip('تغيير الغلاف'), findsNothing);
    expect(find.text('تعديل الملف'), findsNothing);
  });

  testWidgets(
    'visitor sees no editor or private review, can switch tabs and expand both pictures',
    (t) async {
      await open(
        t,
        StudentProfile(
          uid: 'a',
          name: 'علي حيدر',
          sample: HonorBook(earned: 1000000),
          sampleMedia: const ProfileMedia(
            revision: 1,
            review: MediaReview(MediaDecision.rejected, warned: true),
          ),
          sampleRelation: FriendState.stranger,
        ),
      );
      expect(find.text('تعديل الملف'), findsNothing);
      expect(find.textContaining('إنذار'), findsNothing);
      for (final k in ['profile-photo', 'profile-cover']) {
        await tap(t, find.byKey(Key(k)));
        expect(find.byType(ProfileViewer), findsOneWidget);
        await tap(t, find.byTooltip('إغلاق'));
      }
      await tap(t, find.text('المسيرة'));
      expect(find.text('كل الإنجازات'), findsOneWidget);
      await tap(t, find.text('الشارات'));
      expect(find.text('معرض الشارات'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
