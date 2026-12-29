import 'dart:async';

import 'package:academy_app/data/admin_check.dart';
import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/shop_store.dart';
import 'package:academy_app/data/shop_checkout.dart';
import 'package:academy_app/screens/shop_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _png =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

class FakeCheckout extends ShopCheckout {
  ShopWallet state = const ShopWallet(true, 15000);
  bool offline = false, changed = false;
  int reads = 0;
  List<Map<String, dynamic>> cashOrders = [], pointsOrders = [];
  Completer<bool>? pending;
  @override
  Future<ShopWallet> wallet(String owner) async {
    reads++;
    if (offline) throw Exception('offline');
    if (changed) Auth.instance.uid = 'other';
    return state;
  }

  @override
  Future<bool> cash(Map<String, dynamic> updates) async {
    cashOrders.add(updates);
    return pending == null ? true : await pending!.future;
  }

  @override
  Future<bool> spend(int price, String id, Map<String, dynamic> updates) async {
    pointsOrders.add(updates);
    return price == 15000 && updates['shopOrders/$id'] != null;
  }
}

void main() {
  final store = ShopStore.instance;
  void sample() {
    store.setSample(
      cats: [
        {'id': 'a', 'n': 'كتب وملازم'},
        {'id': 'b', 'n': 'القرطاسية'},
        {'id': 'c', 'n': 'إلكترونيات'},
      ],
      items: [
        {'id': 'i1', 'cat': 'a', 'n': 'ملزمة الأحياء', 'pd': 1500, 'img': _png},
        {'id': 'i2', 'cat': 'b', 'n': 'أقلام ملوّنة', 'pd': 500, 'img': _png},
        {'id': 'i3', 'cat': 'c', 'n': 'ساعة', 'pd': 6000, 'img': _png},
      ],
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Auth.instance.uid = 'student';
    AdminCheck.debugValue = false;
    store.cart = {};
    sample();
  });
  tearDown(() {
    AdminCheck.debugValue = null;
    Auth.instance.uid = null;
    store.cart = {};
  });

  test('Arabic catalog and explicit admin placement', () async {
    expect(libraryText(' أَحـياء '), 'احياء');
    expect(store.libraryItems.map((x) => x['id']), ['i1', 'i2']);
    expect(onLibraryShelf({'n': 'دفتر', 'pd': 10}, ''), isTrue);
    expect(onLibraryShelf({'n': 'مكتب', 'pd': 10}, 'أثاث مكتبي'), isFalse);
    expect(
      onLibraryShelf({'pd': 500, 'h': true}, 'كتب', placement: true),
      isFalse,
    );
    expect(onLibraryShelf({'pd': 0}, 'كتب', placement: true), isFalse);
    await store.setPlacement('i3', true);
    await store.setPlacement('i2', false);
    expect(store.libraryItems.map((x) => x['id']), ['i1', 'i3']);
    await store.setPlacement('i2', null);
    expect(store.libraryItems, hasLength(3));
    expect(store.items, hasLength(3));
  });

  test('active, permanent, invalid and expired grants', () {
    for (final v in [
      null,
      false,
      {},
      {'until': 0, 'at': 1},
      {'until': 100, 'at': 1},
      {'until': '200', 'at': 1},
    ]) {
      expect(shopPremium(v, 100), isFalse);
    }
    expect(shopPremium({'until': 101}, 100), isTrue);
    expect(shopPremium({'at': 10}, 100), isTrue);
  });

  test(
    'points recheck before spend and order index, no silent fallback',
    () async {
      final gateway = FakeCheckout();
      final order = {'u': 'student', 'pay': 'points', 'totalP': 15000};
      gateway.state = const ShopWallet(false, 99999);
      expect(await gateway.submit('a', order), ShopIssue.premium);
      gateway.state = const ShopWallet(true, 14999);
      expect(await gateway.submit('b', order), ShopIssue.balance);
      gateway.offline = true;
      expect(await gateway.submit('c', order), ShopIssue.failed);
      gateway.offline = false;
      gateway.changed = true;
      expect(await gateway.submit('d', order), ShopIssue.account);
      expect(gateway.pointsOrders, isEmpty);
      expect(gateway.cashOrders, isEmpty);
      gateway.changed = false;
      Auth.instance.uid = 'student';
      gateway.state = const ShopWallet(true, 15000);
      expect(await gateway.submit('e', order), isNull);
      expect(gateway.pointsOrders.single, {
        'shopOrders/e': order,
        'shopMine/student/e': true,
      });
      gateway.offline = true;
      expect(await gateway.submit('f', {...order, 'pay': 'cash'}), isNull);
      expect(gateway.cashOrders, hasLength(1));
      Auth.instance.uid = null;
      expect(await gateway.submit('g', order), ShopIssue.account);
    },
  );

  Future<void> pump(
    WidgetTester t,
    Widget child, {
    double width = 390,
    double height = 844,
  }) async {
    t.view.physicalSize = Size(width, height);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: child,
      ),
    );
    await t.pumpAndSettle();
  }

  for (final width in [320.0, 390.0, 800.0]) {
    testWidgets('library search, quantities and shared cart at $width', (
      t,
    ) async {
      await pump(t, const ShopPage(tab: 'shop'), width: width);
      await t.tap(find.text('مكتبة أكادمي'));
      await t.pumpAndSettle();
      expect(find.byType(AkadmyLibraryPage), findsOneWidget);
      expect(find.text('ساعة'), findsNothing);
      expect(find.byTooltip('إدارة المكتبة'), findsNothing);
      await t.ensureVisible(find.text('القرطاسية').first);
      await t.pumpAndSettle();
      await t.tap(find.text('القرطاسية').first);
      await t.pumpAndSettle();
      expect(find.text('ملزمة الأحياء'), findsNothing);
      await t.ensureVisible(find.text('الكل'));
      await t.pumpAndSettle();
      await t.tap(find.text('الكل'));
      await t.enterText(find.byType(TextField).first, 'احياء');
      await t.pumpAndSettle();
      expect(find.text('أقلام ملوّنة'), findsNothing);
      await t.ensureVisible(find.byTooltip('أضف للسلة').first);
      await t.tap(find.byTooltip('أضف للسلة').first);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('زيادة الكمية'));
      await t.pumpAndSettle();
      expect(store.cart, {'i1': 2});
      expect(find.text('3,000 د.ع'), findsOneWidget);
      await t.tap(find.byTooltip('تقليل الكمية'));
      await t.pumpAndSettle();
      await t.tap(find.text('عرض السلة (1)'));
      await t.pumpAndSettle();
      expect(find.text('إكمال الطلب'), findsOneWidget);
      expect(store.cart, {'i1': 1});
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('empty library stays reachable and admin can curate', (t) async {
    AdminCheck.debugValue = true;
    await store.setPlacement('i1', false);
    await store.setPlacement('i2', false);
    await pump(t, const AkadmyLibraryPage());
    expect(find.text('بعد ما نزلت منتجات بالمكتبة'), findsOneWidget);
    await t.tap(find.byTooltip('إدارة المكتبة'));
    await t.pumpAndSettle();
    await t.tap(find.text('تلقائي').last);
    await t.pumpAndSettle();
    await t.tap(find.text('عرض').last);
    await t.pumpAndSettle();
    expect(store.libraryItems.single['id'], 'i3');
    await t.pumpWidget(const SizedBox());
  });

  Future<void> checkout(WidgetTester t, FakeCheckout gateway) async {
    store.cart = {'i1': 1};
    await pump(
      t,
      CartPage(
        checkout: gateway,
        sampleProfile: const {
          'fullName': 'طالب',
          'phone': '٠٧٧٠٠٠٠٠٠٠٠',
          'governorate': 'بغداد',
        },
      ),
      width: 320,
      height: 1520,
    );
    await t.tap(find.text('إكمال الطلب'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(2), 'المنصور قرب المدرسة');
    await t.pumpAndSettle();
  }

  testWidgets('non-member cash order, Arabic digits, duplicate tap blocked', (
    t,
  ) async {
    final gateway = FakeCheckout()
      ..state = const ShopWallet(false, 99000)
      ..pending = Completer<bool>();
    await checkout(t, gateway);
    expect(find.text('للمشتركين فقط'), findsOneWidget);
    await t.tap(find.text('15,000 نقطة'));
    await t.pumpAndSettle();
    await t.tap(find.text('أرسل الطلب'));
    await t.tap(find.text('أرسل الطلب'));
    await t.pump();
    expect(gateway.cashOrders, hasLength(1));
    expect(gateway.pointsOrders, isEmpty);
    final order = gateway.cashOrders.single.values.first as Map;
    expect(order['phone'], '07700000000');
    expect(order['pay'], 'cash');
    expect(order['totalD'], 1500);
    gateway.pending!.complete(true);
    await t.pumpAndSettle();
    expect(store.cart, isEmpty);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('expiry after choosing points leaves basket intact', (t) async {
    final gateway = FakeCheckout();
    await checkout(t, gateway);
    await t.tap(find.text('15,000 نقطة'));
    await t.pumpAndSettle();
    expect(find.text('رصيدك بعد الطلب 0 نقطة'), findsOneWidget);
    gateway.state = const ShopWallet(false, 15000);
    await t.tap(find.text('أرسل الطلب'));
    await t.pumpAndSettle();
    expect(gateway.reads, greaterThanOrEqualTo(2));
    expect(store.cart, {'i1': 1});
    expect(gateway.cashOrders, isEmpty);
    expect(gateway.pointsOrders, isEmpty);
    expect(
      find.text('ما تم إرسال الطلب. اختار طريقة دفع متاحة.'),
      findsOneWidget,
    );
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('active member explicitly spends and receives confirmation', (
    t,
  ) async {
    final gateway = FakeCheckout();
    await checkout(t, gateway);
    await t.tap(find.text('15,000 نقطة'));
    await t.pumpAndSettle();
    await t.tap(find.text('أرسل الطلب'));
    await t.pumpAndSettle();
    final values = gateway.pointsOrders.single;
    final order = values.values.first as Map;
    expect(order['pay'], 'points');
    expect(order['items']['i1']['q'], 1);
    expect(order['totalP'], 15000);
    expect(order['gov'], 'بغداد');
    expect(gateway.cashOrders, isEmpty);
    expect(store.cart, isEmpty);
    expect(find.text('تم الطلب'), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'catalog sorting, detail entry and basket shared with the store',
    (t) async {
      store.cart = {'i3': 1};
      await pump(t, const AkadmyLibraryPage());
      await t.tap(find.byTooltip('ترتيب المنتجات'));
      await t.pumpAndSettle();
      await t.tap(find.text('الأقل سعراً'));
      await t.pumpAndSettle();
      expect(
        t.getCenter(find.text('أقلام ملوّنة')).dy,
        lessThan(t.getCenter(find.text('ملزمة الأحياء')).dy),
      );
      await t.tap(find.byTooltip('أضف للسلة').first);
      await t.pumpAndSettle();
      expect(store.cart, {'i3': 1, 'i2': 1});
      await t.tap(find.byTooltip('حذف من السلة'));
      await t.pumpAndSettle();
      expect(store.cart, {'i3': 1});
      await t.tap(find.text('ملزمة الأحياء'));
      await t.pumpAndSettle();
      expect(find.text('اطلب هسه'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('bookmarks are local and never change basket contents', (
    t,
  ) async {
    await pump(t, const AkadmyLibraryPage(), width: 390);
    await t.tap(find.byTooltip('حفظ').first);
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
    await pump(t, const AkadmyLibraryPage(), width: 390);
    await t.ensureVisible(find.text('المحفوظات'));
    await t.pumpAndSettle();
    await t.tap(find.text('المحفوظات'));
    await t.pumpAndSettle();
    expect(find.text('ملزمة الأحياء'), findsOneWidget);
    expect(find.text('أقلام ملوّنة'), findsNothing);
    await t.tap(find.byTooltip('إزالة من المحفوظات'));
    await t.pumpAndSettle();
    expect(find.text('ما حفظت أي منتج بعد'), findsOneWidget);
    expect(store.cart, isEmpty);
    await t.pumpWidget(const SizedBox());
  });

  for (final member in [true, false]) {
    testWidgets(
      'library checkout respects membership and sends only once ($member)',
      (t) async {
        final gateway = FakeCheckout()..state = ShopWallet(member, 20000);
        store.cart = {'i1': 1};
        await pump(
          t,
          CartPage(
            library: true,
            checkout: gateway,
            sampleProfile: const {
              'fullName': 'طالب',
              'phone': '٠٧٧٠٠٠٠٠٠٠٠',
              'governorate': 'بغداد',
            },
          ),
          width: 320,
          height: 1150,
        );
        await t.tap(find.text('إكمال الطلب'));
        await t.pumpAndSettle();
        await t.tap(find.text('15,000 نقطة'));
        await t.pumpAndSettle();
        if (member) {
          expect(find.text('رصيدك بعد الطلب'), findsOneWidget);
          expect(find.text('5,000 نقطة'), findsOneWidget);
        } else {
          expect(find.text('للمشتركين فقط'), findsOneWidget);
        }
        await t.enterText(find.byType(TextField).at(2), 'المنصور قرب المدرسة');
        await t.pumpAndSettle();
        await t.ensureVisible(find.text('أرسل الطلب'));
        await t.pumpAndSettle();
        await t.tap(find.text('أرسل الطلب'));
        await t.pumpAndSettle();
        expect(gateway.pointsOrders, hasLength(member ? 1 : 0));
        expect(gateway.cashOrders, hasLength(member ? 0 : 1));
        expect(store.cart, isEmpty);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  for (final w in [320.0, 396.0, 800.0]) {
    testWidgets(
      'grid toggle remembers layout and keeps search and basket at $w',
      (t) async {
        await pump(t, const AkadmyLibraryPage(), width: w);
        await t.tap(find.byTooltip('عرض شبكي'));
        await t.pumpAndSettle();
        expect(find.byType(SliverGrid), findsOneWidget);
        await t.tap(find.byTooltip('أضف للسلة').first);
        await t.pumpAndSettle();
        expect(store.cart, {'i1': 1});
        await t.pumpWidget(const SizedBox());
        await pump(t, const AkadmyLibraryPage(), width: w);
        expect(find.byType(SliverGrid), findsOneWidget);
        await t.enterText(find.byType(TextField).first, 'احياء');
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('عرض القائمة'));
        await t.pumpAndSettle();
        expect(find.text('ملزمة الأحياء'), findsOneWidget);
        expect(find.text('أقلام ملوّنة'), findsNothing);
        expect(store.cart, {'i1': 1});
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
