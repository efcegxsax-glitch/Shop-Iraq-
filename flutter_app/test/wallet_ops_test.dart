import 'dart:convert';

import 'package:academy_app/data/wallet_ops.dart';
import 'package:academy_app/screens/wallet_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A tiny database: a tree, multi-path updates, and the rules that matter
/// here (a used code can't be used again, an incoming transfer is claimed
/// once, a balance never goes below zero).
class FakeDb implements WalletDb {
  @override
  String? uid;
  final Map<String, dynamic> root;
  final txs = <String>[];
  final points = <(int, Map<String, dynamic>)>[];
  FakeDb(this.uid, this.root);

  dynamic _at(String path) {
    dynamic n = root;
    for (final k in path.split('/')) {
      if (n is! Map) return null;
      n = n[k];
    }
    return n;
  }

  void _put(String path, dynamic v) {
    final ks = path.split('/');
    Map n = root;
    for (final k in ks.take(ks.length - 1)) {
      n = (n[k] ??= <String, dynamic>{}) as Map;
    }
    n[ks.last] = v;
  }

  @override
  Future<dynamic> get(String path) async => _at(path);

  @override
  Future<bool> patch(Map<String, dynamic> u) async {
    for (final e in u.entries) {
      final k = e.key;
      if (RegExp(r'^(topupCodes|gemCodes|pointCodes)/[^/]+/used$')
              .hasMatch(k) &&
          _at(k) == true) {
        return false;
      }
      if (RegExp(r'^incoming/[^/]+/[^/]+/claimed$').hasMatch(k) &&
          _at(k) != false) {
        return false;
      }
      if (k.endsWith('/balance') && (e.value as num) < 0) return false;
    }
    u.forEach(_put);
    return true;
  }

  @override
  Future<int?> addPoints(int n, Map<String, dynamic> extra) async {
    if (!await patch(extra)) return null;
    points.add((n, extra));
    return n;
  }

  @override
  Future<void> tx({
    required String title,
    required String amount,
    bool negative = false,
    String icon = '',
    String color = '',
  }) async => txs.add('$title $amount');

  @override
  int now() => 1700000000000;
}

Map<String, dynamic> world() =>
    jsonDecode(jsonEncode(_world)) as Map<String, dynamic>;

const _world = {
  'users': {
    'me': {'balance': 5.0, 'gems': 3, 'fullName': 'سارة'},
    'ali': {'balance': 1.0},
  },
  'numIndex': {'48321': 'ali', '11111': 'me'},
  'pub': {
    'ali': {'n': 'علي حسن', 's': '48321', 'g': 'بغداد'},
  },
  'topupCodes': {
    'ABCD-1234': {'value': 13250, 'used': false},
  },
  'pointCodes': {
    'PT-77AA': {'points': 500, 'used': false},
  },
  'gemCodes': {
    'GM-ZZ99': {'gems': 40, 'used': false},
  },
};

void main() {
  final w = WalletOps.instance;
  tearDown(() => w.db = FakeDb(null, {}));

  test('a top-up code adds its dinar to the balance, once', () async {
    final db = FakeDb('me', world());
    w.db = db;
    final r = await w.redeem(' abcd-1234 ');
    expect(r.ok, isTrue);
    expect(r.msg, contains('13,250'));
    expect(db.root['users']['me']['balance'], 15.0);
    expect(db.root['users']['me']['bt'], 'ABCD-1234');
    expect(db.root['topupCodes']['ABCD-1234']['used'], isTrue);
    expect(db.root['topupCodes']['ABCD-1234']['usedBy'], 'me');
    expect(db.txs.single, contains('إيداع بكود تعبئة'));
    final again = await w.redeem('ABCD-1234');
    expect(again.ok, isFalse);
    expect(again.msg, contains('مستخدم'));
    expect(db.root['users']['me']['balance'], 15.0);
    expect((await w.redeem('NOPE-0000')).msg, contains('غير موجود'));
    expect((await w.redeem('a/b')).msg, contains('غير صحيح'));
  });

  test('points and diamond codes', () async {
    final db = FakeDb('me', world());
    w.db = db;
    final p = await w.redeem('pt-77aa');
    expect(p.ok, isTrue);
    expect(db.points.single.$1, 500);
    expect(db.points.single.$2['users/me/pc'], 'pointCodes/PT-77AA');
    expect((await w.redeem('PT-77AA')).ok, isFalse);
    final g = await w.redeem('GM-ZZ99');
    expect(g.ok, isTrue);
    expect(db.root['users']['me']['gems'], 43);
    expect((await w.redeem('GM-ZZ99')).ok, isFalse);
  });

  test('a transfer leaves my balance and waits for my friend', () async {
    final db = FakeDb('me', world());
    w.db = db;
    final ali = await w.find('48321');
    expect(ali!.name, 'علي حسن');
    expect(await w.find('99999'), isNull);
    expect((await w.send(ali, 9, 'سارة')).msg, contains('ما يكفي'));
    expect(db.root['users']['me']['balance'], 5.0);
    final r = await w.send(ali, 2.005, 'سارة');
    expect(r.ok, isTrue);
    expect(db.root['users']['me']['balance'], 2.99);
    final inc = db.root['incoming']['ali'] as Map;
    final id = inc.keys.single as String;
    expect(id, matches(RegExp(r'^tr_[0-9]+_[0-9]+$')));
    expect(inc[id], {
      'from': 'me',
      'name': 'سارة',
      'amount': 2.01,
      'at': 1700000000000,
      'claimed': false,
    });
    expect(db.root['users']['me']['bs'], id);
    expect(db.root['transfers'][id]['to'], 'ali');
    expect(db.txs.single, contains('تحويل إلى علي حسن'));
    final me = (uid: 'me', name: 'سارة', gov: '', number: '11111');
    expect((await w.send(me, 1, 'سارة')).ok, isFalse);

    // Ali's app adds it to his balance, once
    db.uid = 'ali';
    final heard = <String>[];
    w.onIncoming = (n, a) => heard.add('$n $a');
    expect(await w.claimIncoming(), 2.01);
    expect(db.root['users']['ali']['balance'], 3.01);
    expect(db.root['users']['ali']['bi'], id);
    expect(inc[id]['claimed'], isTrue);
    expect(heard, ['سارة 2.01']);
    expect(await w.claimIncoming(), 0);
    expect(db.root['users']['ali']['balance'], 3.01);
    w.onIncoming = null;
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('wallet: code and transfer sheets at $width', (t) async {
      final db = FakeDb('me', world());
      w.db = db;
      t.view.physicalSize = Size(width * 3, 760 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WalletPage(
              sampleUser: {
                'balance': 5.0,
                'points': 1200,
                'gems': 3,
                'fullName': 'سارة',
                'studentNumber': '11111',
              },
              sampleTxs: [],
            ),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('إيداع بكود'), findsOneWidget);
      expect(find.text('تحويل'), findsOneWidget);

      await t.tap(find.text('إيداع بكود'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.enterText(find.byType(TextField), 'ABCD-1234');
      await t.tap(find.text('تأكيد الإيداع'));
      await t.pumpAndSettle();
      expect(find.textContaining('انضاف 13,250 د.ع'), findsOneWidget);
      expect(db.root['users']['me']['balance'], 15.0);

      await t.tap(find.text('تحويل'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.enterText(find.byType(TextField).first, '48321');
      await t.tap(find.text('دوّر'));
      await t.pumpAndSettle();
      expect(find.text('علي حسن'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, '2');
      await t.pump();
      expect(find.textContaining('2,650'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'تحويل'));
      await t.pump();
      expect(find.textContaining('متأكد؟'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.text('إي، حوّل'));
      await t.pumpAndSettle();
      expect(find.textContaining('ووصل لـ علي حسن'), findsOneWidget);
      expect(db.root['users']['me']['balance'], 13.0);
      expect(t.takeException(), isNull);
    });
  }
}
