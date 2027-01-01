import 'dart:async';

import 'package:academy_app/data/honors.dart';
import 'package:academy_app/data/profile_gifts.dart';
import 'package:academy_app/data/push.dart';
import 'package:academy_app/data/student_friends.dart';
import 'package:academy_app/screens/profile_gift_gallery.dart';
import 'package:academy_app/screens/send_profile_gift.dart';
import 'package:academy_app/screens/student_profile.dart';
import 'package:academy_app/widgets/gift_stage.dart';
import 'package:academy_app/widgets/profile_gift_art.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const secret = 'تستاهل يا بطل، عقبال طب بغداد!';
const first = {
  'id': 'g1',
  'kind': 'dragon',
  'public': false,
  'opened': false,
  'fromUid': 'friend',
  'fromName': 'زينب كريم',
  'note': secret,
};
const second = {
  'id': 'g2',
  'kind': 'rose',
  'public': true,
  'opened': true,
  'fromUid': 'friend',
  'fromName': 'مرسل',
  'note': 'خاص',
};

class GiftFixture {
  String? account = 'me';
  int coins = 125000;
  final calls = <Map<String, dynamic>>[];
  final receipts = <String, Map>{};
  final items = <Map>[
    {...first},
    {...second},
  ];
  bool lose = false, decline = false;
  Completer<void>? gate;
  late final gifts = ProfileGifts.test(
    'me',
    () => account,
    post,
    () async => coins,
  );

  Future<(int, Map)> post(String owner, Map<String, dynamic> b) async {
    calls.add(b);
    expect(owner, 'me');
    if (gate != null) await gate!.future;
    if (decline) return (403, {'error': 'friends'});
    switch (b['action']) {
      case 'list':
        return (200, {'ok': true, 'uid': b['uid'], 'items': items});
      case 'inbox':
        return (200, {'ok': true, 'uid': 'me', 'gift': items.first});
      case 'visibility':
        final g = items.firstWhere((v) => v['id'] == b['id']);
        g['public'] = b['public'];
        g['opened'] = true;
        return (200, {'ok': true, 'uid': 'me', ...g});
      case 'send':
        final key = b['requestId'] as String;
        final cost = ProfileGift.values.byName(b['kind']).price;
        if (!receipts.containsKey(key)) {
          if (coins < cost) return (400, {'error': 'balance'});
          coins -= cost;
          receipts[key] = {
            'ok': true,
            'id': 'g1',
            'requestId': key,
            'kind': b['kind'],
            'to': b['to'],
            'balance': coins,
            'cost': cost,
          };
        }
        if (lose) {
          lose = false;
          throw TimeoutException('after commit');
        }
        return (200, receipts[key]!);
      default:
        throw StateError('Unknown action');
    }
  }
}

Future<void> display(
  WidgetTester t,
  Widget child, {
  bool still = true,
  double width = 390,
  double height = 835,
}) async {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      builder: (c, body) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: still),
        child: Directionality(textDirection: TextDirection.rtl, child: body!),
      ),
      home: child,
    ),
  );
  if (still) {
    await t.pumpAndSettle();
  } else {
    await t.pump();
  }
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  late GiftFixture fixture;
  setUp(() => fixture = GiftFixture());

  test(
    'four fixed prices and unique purchase intents, never a client debit',
    () async {
      expect(ProfileGift.values.map((v) => v.price), [
        500,
        10000,
        50000,
        100000,
      ]);
      fixture.coins = 200000;
      for (final k in ProfileGift.values) {
        final order = GiftOrder('friend', k, '  مبروك  ');
        expect(await fixture.gifts.send(order), fixture.coins);
        expect(fixture.calls.last, {
          'action': 'send',
          'kind': k.name,
          'to': 'friend',
          'note': 'مبروك',
          'requestId': order.requestId,
        });
      }
      expect(fixture.receipts.length, 4);
    },
  );
  test(
    'a lost response reuses its request, self and invalid recipient forbidden',
    () async {
      final client = fixture.gifts;
      final order = GiftOrder('you', ProfileGift.galaxy, '');
      for (final to in ['me', '', 'a/b']) {
        await expectLater(
          client.send(GiftOrder(to, ProfileGift.rose, '')),
          throwsA(GiftIssue.friendship),
        );
      }
      await expectLater(
        client.send(GiftOrder('you', ProfileGift.rose, 'a' * 81)),
        throwsA(GiftIssue.message),
      );
      expect(fixture.calls, isEmpty);
      fixture.lose = true;
      await expectLater(client.send(order), throwsA(GiftIssue.uncertain));
      expect(await client.send(order), 25000);
      expect(fixture.coins, 25000);
      expect(fixture.calls.first, fixture.calls.last);
      expect(fixture.calls.first.containsKey('note'), isFalse);
    },
  );
  test(
    'worker controls cost, recipient, receipt and insufficient balance',
    () async {
      final order = GiftOrder('friend', ProfileGift.crown, '');
      fixture.coins = 9999;
      await expectLater(fixture.gifts.send(order), throwsA(GiftIssue.balance));
      fixture.decline = true;
      await expectLater(
        fixture.gifts.send(order),
        throwsA(GiftIssue.friendship),
      );
      expect(fixture.coins, 9999);
      for (final corrupt in [
        {'cost': 3},
        {'id': ''},
        {'requestId': 'else'},
        {'balance': -1},
        {'to': 'else'},
        {'kind': 'rose'},
        {'ok': false},
      ]) {
        final service = ProfileGifts.test(
          'me',
          () => 'me',
          (_, b) async => (
            200,
            {
              'ok': true,
              'id': 'g1',
              'balance': 7,
              'cost': 10000,
              ...b,
              ...corrupt,
            },
          ),
          () async => 0,
        );
        await expectLater(service.send(order), throwsA(GiftIssue.uncertain));
      }
    },
  );
  test('public list ignores private and unpublished gifts and strips personal data', () async {
    fixture.items.addAll([
      {'kind': 'galaxy', 'id': 'g3'},
      {'kind': 'other', 'id': 'g4', 'public': true},
      {'kind': 'dragon', 'id': 'bad/1', 'public': true},
    ]);
    for (final id in ['friend', 'me']) {
      final g = (await fixture.gifts.list(id, mine: false)).gifts.single;
      expect(g.kind, ProfileGift.rose);
      expect([g.fromUid, g.fromName, g.note], [null, null, null]);
      expect(fixture.calls.last['scope'], 'public');
    }
    await expectLater(
      fixture.gifts.list('friend', mine: true),
      throwsA(GiftIssue.account),
    );
    expect(
      (await fixture.gifts.list('me', mine: true)).gifts.first.note,
      secret,
    );
  });
  test(
    'auth switches before or during a request invalidate private replies',
    () async {
      final gate = fixture.gate = Completer();
      final sent = fixture.gifts.send(
        GiftOrder('ali', ProfileGift.crown, 'hi'),
      );
      final inbox = fixture.gifts.inbox();
      fixture.account = 'someone';
      gate.complete();
      await Future.wait([
        expectLater(sent, throwsA(GiftIssue.account)),
        expectLater(inbox, throwsA(GiftIssue.account)),
      ]);
      await expectLater(
        fixture.gifts.visibility('g1', show: true),
        throwsA(GiftIssue.account),
      );
      expect(fixture.calls.length, 2);
    },
  );
  test(
    'push contains identifiers only, unread lookup and update match this gift',
    () async {
      expect(
        pushTarget({
          'kind': 'profileGift',
          'to': 'me',
          'id': 'g1',
          'note': secret,
        }),
        (go: 'profileGift', id: 'g1', ch: 'me'),
      );
      expect(
        pushTarget({'kind': 'profileGift', 'to': 'me', 'id': 'bad/path'}),
        isNull,
      );
      expect(pushIsOff({'kind': 'profileGift'}, {'msg'}, {}), isTrue);
      expect((await fixture.gifts.inbox())?.id, 'g1');
      expect(await fixture.gifts.inbox(id: 'g2'), isNull);
      await fixture.gifts.visibility('g1', show: false);
      expect(await fixture.gifts.inbox(), isNull);
      expect((await fixture.gifts.inbox(id: 'g1'))?.isPublic, isFalse);
    },
  );

  Widget profile([FriendState? rel]) => StudentProfile(
    uid: rel == null ? 'me' : 'ali',
    name: 'علي حيدر',
    sample: HonorBook(earned: 1000000),
    sampleRelation: rel,
    sampleGifts: fixture.gifts,
  );
  Widget shop() => SendProfileGift(
    gifts: fixture.gifts,
    to: 'ali',
    name: 'علي حيدر',
    avatar: '',
  );
  final next = find.byKey(const Key('gift-continue'));
  testWidgets(
    'friend only, small screen, personal message and one send on repeated taps',
    (t) async {
      await display(t, profile(FriendState.friends), width: 320, height: 630);
      await tap(t, find.text('إرسال هدية'));
      for (final k in ProfileGift.values) {
        expect(find.text(k.title), findsOneWidget);
      }
      await tap(t, find.byKey(const ValueKey(ProfileGift.dragon)));
      expect(fixture.calls, isEmpty);
      await tap(t, next);
      expect(find.text('75,000'), findsOneWidget);
      await t.enterText(find.byType(TextField), secret);
      final gate = fixture.gate = Completer<void>();
      await t.ensureVisible(next);
      await t.pumpAndSettle();
      await t.tap(next);
      await t.tap(next);
      await t.pump();
      expect(fixture.calls.single['note'], secret);
      gate.complete();
      await t.pumpAndSettle();
      expect(find.text('رصيدك الجديد'), findsOneWidget);
      expect(find.text('75,000'), findsOneWidget);
      await tap(t, find.text('تم'));
      expect(find.byType(StudentProfile), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('a stranger cannot see the send action', (t) async {
    await display(t, profile(FriendState.stranger));
    expect(find.text('إرسال هدية'), findsNothing);
    await tap(t, find.text('الهدايا'));
    expect(find.text('وردة ذهبية'), findsOneWidget);
    expect(find.text('تنين متحرك'), findsNothing);
    expect(fixture.calls.single['scope'], 'public');
  });
  testWidgets(
    'low balance does not send, return to choose an affordable gift',
    (t) async {
      fixture.coins = 500;
      await display(t, shop(), width: 320, height: 578);
      await tap(t, find.text('مجرّة فضائية'));
      await tap(t, next);
      expect(t.widget<FilledButton>(next).onPressed, isNull);
      await tap(t, find.byTooltip('رجوع'));
      await tap(t, find.text('وردة ذهبية'));
      await tap(t, next);
      expect(find.text('0'), findsOneWidget);
      expect(fixture.calls, isEmpty);
    },
  );
  testWidgets('network loss locks the message and reuses one intent', (
    t,
  ) async {
    fixture.lose = true;
    await display(t, shop());
    await tap(t, find.text('تاج ملكي'));
    await tap(t, next);
    await tap(t, next);
    expect(find.text(GiftIssue.uncertain.text), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    await tap(t, find.byTooltip('رجوع'));
    expect(find.textContaining('راجع سجل المحفظة'), findsOneWidget);
    await tap(t, find.text('أبقى هنا'));
    expect(fixture.calls, hasLength(1));
    await tap(t, next);
    expect(find.text('115,000'), findsOneWidget);
    expect(fixture.calls[0], fixture.calls[1]);
  });
  testWidgets('leaving an uncertain order never resends it', (t) async {
    fixture.lose = true;
    await display(t, profile(FriendState.friends));
    await tap(t, find.text('إرسال هدية'));
    await tap(t, find.text('وردة ذهبية'));
    await tap(t, next);
    await tap(t, next);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, find.text('خروج'));
    expect(find.byType(StudentProfile), findsOneWidget);
    expect(find.byType(SendProfileGift), findsNothing);
    expect(fixture.calls, hasLength(1));
    expect(fixture.coins, 124500);
  });
  testWidgets('private receipt, replay, public projection and visitor mode', (
    t,
  ) async {
    await display(t, profile(), width: 320, height: 620);
    await tap(t, find.text('الهدايا'));
    await tap(t, find.text('تنين متحرك'));
    expect(find.text('وصلتك هدية!'), findsOneWidget);
    expect(find.text(secret), findsOneWidget);
    expect(find.byType(GiftBoxFrame), findsNothing);
    await tap(t, find.byTooltip('إعادة الحركة'));
    await tap(t, find.text('احتفاظ خاص'));
    expect(find.text('هدية خاصة'), findsOneWidget);
    await tap(t, find.text('عرض كزائر'));
    expect(find.text('تنين متحرك'), findsNothing);
    await tap(t, find.text('وردة ذهبية'));
    expect(find.text('مرسل'), findsNothing);
    expect(find.text('خاص'), findsNothing);
    expect(find.text('احتفاظ خاص'), findsNothing);
    await tap(t, find.text('رجوع للملف'));
    await tap(t, find.text('رجوع لملفي'));
    await tap(t, find.text('تنين متحرك'));
    await tap(t, find.text('عرض بملفي'));
    await tap(t, find.text('عرض كزائر'));
    await tap(t, find.text('تنين متحرك'));
    expect(find.text(secret), findsNothing);
    expect(find.textContaining('زينب'), findsNothing);
    expect(
      fixture.calls
          .where((q) => q['action'] == 'visibility')
          .map((q) => q['public']),
      [false, true],
    );
    expect(t.takeException(), isNull);
  });
  testWidgets('animated box opens and replays without an additional purchase', (
    t,
  ) async {
    final gift = ReceivedGift.parse(first, mine: true)!;
    await display(
      t,
      ProfileGiftView(gift: gift, gifts: fixture.gifts, owner: true),
      still: false,
    );
    await t.pump(const Duration(milliseconds: 650));
    expect(find.byType(GiftBoxFrame), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1200));
    expect(find.byType(GiftBoxFrame), findsNothing);
    expect(find.byType(ProfileGiftArt), findsOneWidget);
    await t.tap(find.byTooltip('إعادة الحركة'));
    await t.pump();
    expect(find.byType(GiftBoxFrame), findsOneWidget);
    expect(fixture.calls, isEmpty);
    await t.pumpWidget(const SizedBox());
    expect(t.takeException(), isNull);
  });
}
