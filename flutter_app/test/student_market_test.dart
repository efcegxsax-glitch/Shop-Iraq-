import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:academy_app/data/student_market.dart';
import 'package:academy_app/screens/student_market_page.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart' show XFile;

final samplePdf = Uint8List.fromList(ascii.encode('%PDF-1.7\n%%EOF'));
const listing = <String, dynamic>{
  'id': 'dna',
  'sellerId': 'z',
  'author': 'زينب علي',
  'title': 'ملخّص الوراثة',
  'subject': 'أحياء',
  'grade': 'scientific',
  'price': 50,
  'pages': 24,
  'description': 'مسائل محلولة خطوة بخطوة',
  'cover': 'biology',
  'kind': 'summary',
  'status': 'approved',
  'sales': 99,
  'rating': 4.9,
  'ratingCount': 38,
};

Map<String, dynamic> snapshot({
  bool premium = false,
  bool owned = false,
  int points = 320,
}) => {
  'market': 1,
  'points': points,
  'feePercent': 10,
  'premium': premium,
  'name': 'زينب علي',
  'items': [
    {...listing, 'owned': owned, 'mine': premium},
  ],
  'saved': <String>[],
  'totals': {
    'sales': premium ? 100 : 0,
    'gross': premium ? 5000 : 0,
    'fees': premium ? 500 : 0,
  },
};

final class _File extends PlatformFile {
  @override
  String get name => 'ملخص الكيمياء.pdf';
  @override
  Uri get uri => Uri.file(name);
  @override
  XFile get xFile => XFile.fromData(samplePdf, name: name);
  @override
  int lengthSync() => samplePdf.length;
  @override
  Future<int> length() async => samplePdf.length;
  @override
  Future<Uint8List> readAsBytes() async => samplePdf;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(samplePdf);
}

class _Picker extends FilePickerPlatform {
  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    expect(allowedExtensions, ['pdf']);
    return [_File()];
  }
}

Future<void> render(
  WidgetTester t,
  MarketRequest request, {
  double width = 360,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 740);
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: StudentMarketPage(request: request)));
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, String label) async {
  final target = find.text(label).first;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  test('prices, commission, and original PDF validation', () {
    final data = MarketSnapshot.fromJson(snapshot(premium: true));
    expect(data.net, 4500);
    expect(data.feeFor(50), 5);
    expect(data.feeFor(35), 4);
    expect(marketPrice('٥٠'), 50);
    expect(marketPrice('۱۲۳'), 123);
    for (final p in ['0', '-2', '0.50', '١٢٫٥', '1000000', '']) {
      expect(marketPrice(p), isNull);
    }
    expect(isMarketPdf(samplePdf), isTrue);
    expect(isMarketPdf(Uint8List(maxMarketPdf + 1)), isFalse);
    expect(() => marketFile({'pdf': 'bad'}), throwsA(isA<MarketIssue>()));
  });

  test('unrecognised Worker replies cannot turn into a purchase', () {
    for (final code in [200, 400, 401, 403, 404, 409, 500]) {
      expect(() => marketResponse(code, {}), throwsA(isA<MarketIssue>()));
    }
    expect(
      () => MarketSnapshot.fromJson({...snapshot(), 'feePercent': -2}),
      throwsA(isA<MarketIssue>()),
    );
    expect(
      () => marketResponse(200, {'market': 1, 'error': 'balance'}),
      throwsA(isA<MarketIssue>()),
    );
  });

  test(
    'only reviewed products enter browse, pending and reasons stay private',
    () {
      final result = MarketSnapshot.fromJson({
        ...snapshot(),
        'items': [
          {...listing, 'reason': 'private'},
          listing,
          {...listing, 'id': '../unsafe'},
          {...listing, 'id': 'r', 'status': 'rejected'},
          {...listing, 'id': 'bad', 'status': 'unknown'},
          {
            ...listing,
            'id': 'p',
            'status': 'pending',
            'mine': true,
            'pages': 0,
          },
          {...listing, 'id': 'p2', 'status': 'pending'},
          {...listing, 'id': 'w', 'status': 'withdrawn', 'owned': true},
        ],
      });
      expect(result.items.where((i) => i.published).single.reason, isEmpty);
      expect(result.mine.single.id, 'p');
      expect(result.library.single.id, 'w');
    },
  );

  test('preview and purchase are separate, duplicate taps never send another debit', () async {
    final pending = Completer<Map>();
    final actions = <String>[];
    final session = MarketSession((act, args) async {
      actions.add(act);
      if (act == 'preview' || act == 'download') {
        return {'pdf': base64Encode(samplePdf)};
      }
      if (act == 'buy') {
        expect(args, {'id': 'dna', 'expectedPrice': 50});
        return pending.future;
      }
      return snapshot();
    });
    addTearDown(session.dispose);
    await session.load();
    final item = session.data!.items.single;
    expect(await session.file(item, preview: true), samplePdf);
    await expectLater(
      session.file(item, preview: false),
      throwsA(isA<MarketIssue>()),
    );
    final buying = session.buy(item);
    expect(session.data!.points, 320);
    await expectLater(session.buy(item), throwsA(isA<MarketIssue>()));
    pending.complete(snapshot(owned: true, points: 270));
    await buying;
    await expectLater(session.buy(item), throwsA(isA<MarketIssue>()));
    final owned = session.data!.library.single;
    expect(session.data!.points, 270);
    expect(await session.file(owned, preview: false), samplePdf);
    expect(actions, ['load', 'preview', 'buy', 'download']);
  });

  test(
    'a refusal, stale price or missing receipt cannot unlock a PDF',
    () async {
      var data = snapshot();
      final session = MarketSession((_, _) async => data);
      addTearDown(session.dispose);
      await session.load();
      final item = session.data!.items.single;
      await expectLater(session.buy(item), throwsA(isA<MarketIssue>()));
      expect(session.data!.points, 320);
      expect(session.data!.library, isEmpty);
      for (final next in [
        snapshot(points: 1),
        snapshot(premium: true),
        {
          ...snapshot(),
          'items': [
            {...listing, 'price': 55},
          ],
        },
      ]) {
        data = next;
        await session.load();
        await expectLater(session.buy(item), throwsA(isA<MarketIssue>()));
      }
    },
  );

  test(
    'no submission without Premium, rights and server review acknowledgement',
    () async {
      var premium = false;
      int posts = 0;
      final market = MarketSession((act, args) async {
        if (act == 'submit') posts++;
        return snapshot(premium: premium);
      });
      addTearDown(market.dispose);
      await market.load();
      final item = market.data!.items.single;
      Future<void> submit(bool rights) =>
          market.submit(item, samplePdf, 'retry', original: rights);
      await expectLater(submit(true), throwsA(isA<MarketIssue>()));
      premium = true;
      await market.load();
      await expectLater(submit(false), throwsA(isA<MarketIssue>()));
      expect(posts, 0);
      await expectLater(submit(true), throwsA(isA<MarketIssue>()));
      expect(posts, 1);
    },
  );

  testWidgets(
    'buyer sees price, confirms once and finds the file in their library',
    (t) async {
      final actions = <String>[];
      await render(t, (act, args) async {
        actions.add(act);
        return act == 'buy' ? snapshot(owned: true, points: 270) : snapshot();
      }, width: 320);
      await tap(t, 'ملخّص الوراثة');
      expect(find.text('عاين صفحتين مجاناً'), findsOneWidget);
      await tap(t, 'شراء الملخّص');
      expect(find.text('رصيدك بعد الشراء'), findsOneWidget);
      expect(actions, ['load']);
      await tap(t, 'تأكيد الشراء بـ 50 نقطة');
      expect(find.text('تمّ الشراء'), findsOneWidget);
      expect(actions, ['load', 'buy']);
      await tap(t, 'الرجوع للسوق');
      await tap(t, 'مكتبتي');
      expect(find.text('بمكتبتي'), findsOneWidget);
    },
  );

  testWidgets('filters, search, saved items and read-only upgrade example', (
    t,
  ) async {
    final data = snapshot();
    await render(t, (act, args) async {
      if (act == 'save') data['saved'] = [args['id']];
      return data;
    });
    await t.enterText(find.byType(TextField), 'ملخص الوراثة');
    await t.pumpAndSettle();
    expect(find.text('ملخّص الوراثة'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'كيمياء');
    await t.pumpAndSettle();
    expect(find.text('ملخّص الوراثة'), findsNothing);
    await tap(t, 'مسح الفلاتر');
    await tap(t, 'تصاميم');
    expect(find.text('ملخّص الوراثة'), findsNothing);
    await tap(t, 'الكل');
    await t.tap(find.byIcon(Icons.bookmark_border));
    await t.pumpAndSettle();
    await tap(t, 'المحفوظات');
    expect(find.text('ملخّص الوراثة'), findsOneWidget);
    await tap(t, 'متجري');
    expect(find.text('شوف خطط البرميوم'), findsOneWidget);
    await tap(t, 'شوف مثال على متجرك');
    expect(find.text('4,500'), findsOneWidget);
    expect(find.text('إضافة ملف'), findsNothing);
  });

  testWidgets('Premium submits a PDF at 50 points for review, not for sale', (
    t,
  ) async {
    final old = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _Picker();
    addTearDown(() => FilePickerPlatform.instance = old);
    var sent = false;
    await render(t, (act, args) async {
      final data = snapshot(premium: true);
      if (act == 'submit') {
        expect(args['original'], true);
        expect(args['price'], 50);
        expect(args['pdf'], base64Encode(samplePdf));
        expect(args['expectedFeePercent'], 10);
        expect(args.keys, isNot(contains('status')));
        sent = true;
        data['submittedId'] = 'chem';
        data['items'] = [
          ...data['items'],
          {
            ...listing,
            'mine': true,
            'id': 'chem',
            'title': args['title'],
            'status': 'pending',
            'pages': 0,
          },
        ];
      }
      return data;
    }, width: 320);
    await tap(t, 'متجري');
    await tap(t, 'إضافة ملف');
    await tap(t, 'اختار ملف PDF');
    await t.enterText(
      find.widgetWithText(TextField, 'المادة أو الموضوع'),
      'كيمياء',
    );
    await t.drag(find.byType(ListView).last, const Offset(0, -600));
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextField, 'شنو راح يلكه الطالب بالملف؟'),
      'الاتزان الكيميائي',
    );
    await t.enterText(find.widgetWithText(TextField, 'السعر بالنقاط'), '٥٠');
    await t.pumpAndSettle();
    expect(find.text('45'), findsOneWidget);
    await tap(t, 'إرسال للمراجعة');
    expect(sent, false);
    final scroll = t.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await t.pumpAndSettle();
    await tap(t, 'هذا شغلي الأصلي وعندي حق بيعه');
    await tap(t, 'إرسال للمراجعة');
    expect(sent, true);
    expect(find.text('ملفّك قيد المراجعة'), findsOneWidget);
    await tap(t, 'الرجوع لمتجري');
    expect(find.text('قيد المراجعة'), findsOneWidget);
  });
}
