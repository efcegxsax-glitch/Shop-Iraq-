import 'package:academy_app/data/admin_check.dart';
import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/shop_store.dart';
import 'package:academy_app/screens/ini_page.dart';
import 'package:academy_app/screens/shop_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _png =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

void main() {
  test('prices, links and numbers', () {
    expect(shopPts({'pd': 2500}, 10), 25000);
    expect(shopPts({'pd': 2500}, 0), 25000);
    expect(shopPts({'price': 'اسأل'}, 10), 0);
    expect(shopFmt(1234567), '1,234,567');
    expect(shopFmt(999), '999');
    expect(shopImg('http://x.com/a.png'), '');
    expect(shopImg('https://x.com/a.png'), 'https://x.com/a.png');
    expect(shopImg(_png), _png);
    expect(
      shopTtId('https://www.tiktok.com/@a/video/7312345678901234567'),
      '7312345678901234567',
    );
    expect(shopTtId('https://vm.tiktok.com/ZM123/'), '');
    expect(shopPhone.hasMatch('07701234567'), isTrue);
    expect(shopPhone.hasMatch('+9647701234567'), isTrue);
    expect(shopPhone.hasMatch('0770123'), isFalse);
  });

  test('giveaway phone, queue and numbers', () {
    expect(iniPhone('٠٧٧٠ ١٢٣ ٤٥٦٧'), '07701234567');
    expect(iniPhone('+964 770 123 4567'), '07701234567');
    expect(iniPhone('7701234567'), '07701234567');
    expect(iniPhoneFmt('07701234567'), '0770 123 4567');
    final joins = {
      'g1': {
        'a': {'at': 100},
        'b': {'at': 200, 's': true},
        'me': {'at': 300},
        'z': {'at': 400},
      },
    };
    expect(iniPos('g1', joins, {'st': 'new'}, 'me'), 2);
    expect(iniPos('g1', joins, {'st': 'sent'}, 'me'), 0);
    expect(iniLeft({'id': 'g1', 'goal': 10}, joins), 6);
    expect(iniLeft({'id': 'g1'}, joins), isNull);
    expect(iniMine(joins, 'g1', 'me'), isTrue);
    final now = DateTime(2026, 5, 1, 12);
    final n = iniNums(
      [
        {'id': 'g1'},
      ],
      {
        'g1': {
          'a': {'at': now.millisecondsSinceEpoch - 60000},
          'b': {'at': now.millisecondsSinceEpoch - 5 * 3600000},
          'c': {'at': 1},
        },
      },
      {
        'g1': {'n': 2, 'done': 4},
      },
      {
        'g1': {'n': 5, 'prog': 1},
      },
      now,
    );
    expect(n, (asked: 8, done: 4, prog: 1, hour: 1, today: 2));
    expect(iniStatus({'st': 'sent'}).$1, 'طلبك بالطريق إلك');
    expect(
      iniWhen({
        'end': now.millisecondsSinceEpoch + 3 * 86400000,
      }, now.millisecondsSinceEpoch),
      'باقي 3 يوم',
    );
    expect(
      donKinds({
        'money': true,
        'pay': {
          'a': {'n': 'زين كاش', 'v': '0780'},
        },
      }).money,
      isTrue,
    );
    expect(donKinds({'money': true}).money, isFalse);
  });

  Future<void> pumpShop(WidgetTester t, String tab) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    ShopStore.instance.setSample(
      cats: [
        {'id': 'c1', 'n': 'قرطاسية', 'o': 0},
      ],
      items: [
        {'id': 'i1', 'n': 'دفتر', 'cat': 'c1', 'img': _png, 'pd': 1500},
        {
          'id': 'i2',
          'n': 'قلم',
          'cat': 'c1',
          'img': _png,
          'pd': 500,
          'd': 'أزرق',
        },
      ],
      inits: [
        {
          'id': 'g1',
          't': 'ملزمة فيزياء مجانية',
          'at': 1,
          'goal': 50,
          'd': 'توصل لباب البيت',
        },
      ],
    );
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ShopPage(tab: tab),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  testWidgets('shop: products, product sheet, cart', (t) async {
    await pumpShop(t, 'shop');
    expect(find.text('دفتر'), findsOneWidget);
    expect(find.text('1,500 د.ع'), findsOneWidget);
    expect(find.text('15,000 نقطة'), findsOneWidget);
    await t.tap(find.text('دفتر'));
    await t.pumpAndSettle();
    expect(find.text('أضف للسلة'), findsOneWidget);
    await t.tap(find.byTooltip('زيد'));
    await t.pump();
    await t.tap(find.text('أضف للسلة'));
    await t.pump();
    expect(ShopStore.instance.cart['i1'], 2);
    await t.tap(find.text('اطلب هسه'));
    await t.pumpAndSettle();
    expect(find.text('المجموع'), findsOneWidget);
    expect(find.text('6,000 د.ع'), findsOneWidget);
    expect(find.text('أو 60,000 نقطة'), findsOneWidget);
    await ShopStore.instance.saveCart({});
  });

  testWidgets('giveaways tab and its page', (t) async {
    await pumpShop(t, 'ini');
    expect(find.text('ملزمة فيزياء مجانية'), findsOneWidget);
    expect(find.text('اطلبه مجاناً'), findsOneWidget);
    await t.tap(find.text('ملزمة فيزياء مجانية'));
    await t.pumpAndSettle();
    expect(find.text('توصل لباب البيت'), findsOneWidget);
    expect(find.text('توصيل مجاني'), findsOneWidget);
    // tabs keep their timers; let the page go
    await t.pumpWidget(const SizedBox());
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('shop new design fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      ShopStore.instance.setSample(
        cats: [
          {'id': 'c1', 'n': 'قرطاسية', 'o': 0},
          {'id': 'c2', 'n': 'كتب وملازم', 'o': 1},
        ],
        items: [
          for (var i = 0; i < 6; i++)
            {
              'id': 'k$i',
              'n': 'منتج طويل الاسم شوية رقم $i',
              'cat': i.isEven ? 'c1' : 'c2',
              'img': _png,
              'pd': 12500 + i,
              'd': 'وصف قصير',
              if (i == 0)
                'tt': 'https://www.tiktok.com/@a/video/7312345678901234567',
            },
        ],
      );
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: const ShopPage(tab: 'shop'),
          ),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      expect(find.text('✦ مختار إلك'), findsWidgets);
      await t.tap(find.text('كتب وملازم').first);
      await t.pumpAndSettle();
      expect(find.text('كل الأقسام'), findsOneWidget);
      await t.tap(find.text('كل الأقسام'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, 'رقم 3');
      await t.pumpAndSettle();
      expect(find.text('نتائج البحث'), findsOneWidget);
      await t.tap(find.byTooltip('امسح'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byTooltip('أضف للسلة').first);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('أضف للسلة').first);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('كمّل الطلب'), findsOneWidget);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -600));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('منتج طويل الاسم شوية رقم 0').last);
      await t.pumpAndSettle();
      await t.tap(find.text('منتج طويل الاسم شوية رقم 0').last);
      await t.pumpAndSettle();
      expect(find.text('شوف فيديو المنتج (تيك توك)'), findsOneWidget);
      await t.tap(find.byTooltip('زيد'));
      await t.pump();
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('اطلب هسه'));
      await t.pump();
      await t.tap(find.text('اطلب هسه'));
      await t.pumpAndSettle();
      expect(find.text('ملخص الطلب'), findsOneWidget);
      expect(find.text('المجموع'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.tap(find.byTooltip('نقّص').first);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await ShopStore.instance.saveCart({});
      await t.pumpAndSettle();
      expect(find.text('السلة فارغة'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }

  for (final w in [320.0, 390.0]) {
    testWidgets('giveaways new design fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Auth.instance.uid = 'test-uid';
      addTearDown(() => Auth.instance.uid = null);
      final s = ShopStore.instance;
      final now = DateTime.now().millisecondsSinceEpoch;
      s.setSample(
        inits: [
          {
            'id': 'g1',
            't': 'ملزمة رياضيات السادس العلمي مجانية للكل',
            'at': 1,
            'goal': 50,
            'd': 'توصل لباب البيت',
            'place': 'كل المحافظات',
            'end': now + 3 * 86400000,
          },
          {'id': 'g2', 't': 'دفتر مجاني', 'at': 2, 'goal': 10},
          {'id': 'g3', 't': 'قديمة', 'at': 3, 'end': now - 86400000},
        ],
      );
      s.joins = {
        'g1': {
          'a': {'at': now - 60000, 'g': 'بغداد'},
          'test-uid': {'at': now},
        },
        'g2': {
          'b': {'at': now - 120000, 'g': 'البصرة'},
        },
      };
      s.req['g1'] = {
        'st': 'new',
        'gov': 'بغداد',
        'dist': 'الكرخ',
        'near': 'قرب الجامع',
        'phone': '07701234567',
        'msg': 'نجهزه باجر',
      };
      AdminCheck.debugValue = false;
      addTearDown(() {
        s.joins = {};
        s.req.clear();
        AdminCheck.debugValue = null;
      });
      Widget page() => MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ShopPage(key: UniqueKey(), tab: 'ini'),
        ),
      );
      // a student: no live numbers box
      await t.pumpWidget(page());
      await t.pump();
      await t.pump(const Duration(milliseconds: 1000));
      expect(t.takeException(), isNull);
      expect(find.text('الأرقام الحقيقية'), findsNothing);
      // the admin sees it
      AdminCheck.debugValue = true;
      await t.pumpWidget(page());
      await t.pump();
      await t.pump(const Duration(milliseconds: 1000));
      expect(t.takeException(), isNull);
      expect(find.text('الأرقام الحقيقية'), findsOneWidget);
      expect(find.text('طلبك'), findsOneWidget);
      expect(find.text('هدايا مفتوحة هسه'), findsOneWidget);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await t.pump(const Duration(milliseconds: 500));
      expect(t.takeException(), isNull);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await t.pump(const Duration(milliseconds: 500));
      expect(t.takeException(), isNull);
      expect(find.text('مبادرات خلصت'), findsOneWidget);
      await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.text('ملزمة رياضيات السادس العلمي مجانية للكل').first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('تذكرة طلبك'), findsOneWidget);
      expect(find.text('الغي طلبي'), findsOneWidget);
      expect(find.text('ملاحظة من الإدارة: نجهزه باجر'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.drag(find.byType(Scrollable).last, const Offset(0, -800));
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
  test('admin check: the panel account or admins/{uid} true', () {
    expect(adminFrom(panelAdminEmail, null), isTrue);
    expect(adminFrom('student@x.com', true), isTrue);
    expect(adminFrom('student@x.com', null), isFalse);
    expect(adminFrom(null, 'true'), isFalse);
    expect(adminFrom(null, false), isFalse);
  });
}
