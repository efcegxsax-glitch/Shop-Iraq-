import 'dart:async';

import 'package:academy_app/data/wallet_ops.dart';
import 'package:academy_app/screens/gift_camera_page.dart';
import 'package:academy_app/screens/gift_page.dart';
import 'package:academy_app/screens/section_pages.dart';
import 'package:academy_app/widgets/gift_stage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'wallet_ops_test.dart' show FakeDb, world;

const _code = 'PT-TEST-GJFT-2345';
const _scan = BarcodeCapture(
  barcodes: [Barcode(format: BarcodeFormat.qrCode, rawValue: _code)],
);

class _Wallet extends FakeDb {
  _Wallet() : super('me', world()) {
    root['users']['me']['points'] = 2450;
    root['pointCodes'][_code] = {
      'points': 500,
      'used': false,
      'g': 'batch',
      'i': 1,
    };
  }

  /// [lost]: the write goes through, but its answer never arrives.
  bool reject = false, lost = false, beaten = false;
  final reads = <String>[];

  @override
  Future<dynamic> get(String path) async {
    reads.add(path);
    return super.get(path);
  }

  @override
  Future<int?> addPoints(int n, Map<String, dynamic> extra) async {
    final total = root['users']['me']['points'] as int;
    if (beaten) {
      final c = root['pointCodes'][_code] as Map;
      c['used'] = true;
      c['usedBy'] = 'ali';
      return null;
    }
    if (reject || await super.addPoints(n, extra) == null) return null;
    root['users']['me']['points'] = total + n;
    return lost ? null : total + n;
  }

  /// The lines of سجل المعاملات.
  List<Map> get log => [
    ...?(root['walletTransactions']?['me'] as Map?)?.values.cast<Map>(),
  ];
}

class _Scanner extends MobileScannerPlatform {
  int starts = 0, stops = 0, flashes = 0, images = 0;
  bool denied = false;
  final frames = StreamController<BarcodeCapture?>.broadcast();

  @override
  Stream<BarcodeCapture?> get barcodesStream => frames.stream;
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    starts++;
    expect(startOptions.formats, [BarcodeFormat.qrCode]);
    if (denied) {
      throw const MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      );
    }
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: Size(640, 960),
    );
  }

  @override
  Future<BarcodeCapture?> analyzeImage(
    String path, {
    List<BarcodeFormat> formats = const [],
  }) async {
    images++;
    expect(path, 'gift.png');
    expect(formats, [BarcodeFormat.qrCode]);
    return _scan;
  }

  @override
  Widget buildCameraView() => const ColoredBox(color: Colors.black);
  @override
  Future<void> updateScanWindow(Rect? window) async {}
  @override
  Future<void> toggleTorch() async {
    flashes++;
  }

  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> dispose() async {}
}

class _Picker extends Fake implements ImagePicker {
  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    expect(source, ImageSource.gallery);
    expect(requestFullMetadata, isFalse);
    return XFile('gift.png');
  }
}

void main() {
  final wallet = WalletOps.instance;
  late _Wallet db;
  late _Scanner scanner;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final oldDb = wallet.db;
    final oldPlatform = MobileScannerPlatform.instance;
    db = _Wallet();
    wallet.db = db;
    scanner = _Scanner();
    MobileScannerPlatform.instance = scanner;
    addTearDown(() async {
      wallet.db = oldDb;
      MobileScannerPlatform.instance = oldPlatform;
      await scanner.frames.close();
    });
  });

  test('only complete panel points codes can reach the wallet', () async {
    for (final payload in [
      'GM-TEST-GJFT-2345',
      'ABCD-1234',
      'https://example.org/$_code',
      'PT-77AA',
      '$_code/used',
      '$_code 900',
      'PT-1111-0000-0000',
      'AKADMY:DEMO:GIFT:PREVIEW-7Z28P',
    ]) {
      await expectLater(
        wallet.redeemGift(payload, owner: 'me'),
        throwsA(PointCodeIssue.invalid),
      );
    }
    expect(db.reads, isEmpty);
    expect(db.points, isEmpty);
  });

  test(
    'one claim uses the wallet total and does not overwrite batch metadata',
    () async {
      final receipt = await wallet.redeemGift(
        '  ${_code.toLowerCase()}  ',
        owner: 'me',
      );
      expect(receipt, (points: 500, balance: 2950));
      final wrote = {...db.points.single.$2}
        ..removeWhere((k, _) => k.startsWith('walletTransactions/me/'));
      expect(wrote, {
        'pointCodes/$_code/used': true,
        'pointCodes/$_code/usedBy': 'me',
        'pointCodes/$_code/usedAt': db.now(),
        'users/me/pc': 'pointCodes/$_code',
      });
      expect(db.root['pointCodes'][_code]['g'], 'batch');
      expect(db.log.single['title'], 'باركود هدية');
      expect(db.log.single['amount'], '+500 نقطة');
      await expectLater(
        wallet.redeemGift(_code, owner: 'me'),
        throwsA(PointCodeIssue.mine),
      );
      expect((await wallet.redeem(_code)).ok, isFalse);
      db.uid = 'ali';
      await expectLater(
        wallet.redeemGift(_code, owner: 'ali'),
        throwsA(PointCodeIssue.used),
      );
      expect(db.points, hasLength(1));
    },
  );

  test(
    'cancelled or changed login and unconfirmed writes cannot yield a receipt',
    () async {
      db.uid = null;
      await expectLater(
        wallet.redeemGift(_code, owner: 'me'),
        throwsA(PointCodeIssue.signIn),
      );
      db.uid = 'ali';
      await expectLater(
        wallet.redeemGift(_code, owner: 'me'),
        throwsA(PointCodeIssue.signIn),
      );
      db.uid = 'me';
      db.reject = true;
      await expectLater(
        wallet.redeemGift(_code, owner: 'me'),
        throwsA(PointCodeIssue.unconfirmed),
      );
      expect(db.points, isEmpty);
      expect(db.root['pointCodes'][_code]['used'], isFalse);
      expect(db.log, isEmpty);
    },
  );

  test('a gift whose answer was lost is still a received gift', () async {
    db.lost = true;
    expect(await wallet.redeemGift(_code, owner: 'me'), (
      points: 500,
      balance: 2950,
    ));
    expect(db.log, hasLength(1));
    expect(db.points, hasLength(1));
  });

  test('somebody else was faster: no points and no line', () async {
    db.beaten = true;
    await expectLater(
      wallet.redeemGift(_code, owner: 'me'),
      throwsA(PointCodeIssue.used),
    );
    expect(db.log, isEmpty);
    expect(db.root['users']['me']['points'], 2450);
  });

  Future<void> show(
    WidgetTester t, {
    GiftPicker? pick,
    Widget? home,
    bool reduced = false,
  }) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: child!,
          ),
        ),
        home: home ?? GiftPage(pick: pick ?? () => pickGiftCodes(_Picker())),
      ),
    );
    await t.pump();
  }

  Future<void> tap(WidgetTester t, String title) async {
    final f = find.text(title);
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.pump();
  }

  testWidgets('More ends in the signed-in gift card and search finds it', (
    t,
  ) async {
    final item = moreSections.last.$3.last;
    expect(item.title, 'باركود هدية');
    expect(item.needsLogin, isTrue);
    expect(item.page, isA<GiftPage>());
    await show(t, home: const Scaffold(body: MorePage()));
    await t.enterText(find.byType(TextField).first, 'باركود هديه');
    await t.pump();
    await t.ensureVisible(find.byType(GiftBanner));
    expect(find.byType(GiftBanner), findsOneWidget);
    expect(find.text('ماكو قسم بهذا الاسم'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'gallery works with no camera session, rewards once and reports a reused code',
    (t) async {
      await show(t);
      await tap(t, 'اختيار من الاستوديو');
      await t.pump(const Duration(seconds: 3));
      expect(scanner.starts, 0);
      expect(scanner.images, 1);
      expect(find.text('+500'), findsOneWidget);
      expect(find.text('2,950'), findsNWidgets(2));
      await tap(t, 'تم');
      await tap(t, 'اختيار من الاستوديو');
      expect(find.text('استلمت هذي الهدية من قبل'), findsOneWidget);
      expect(db.points, hasLength(1));
    },
  );

  testWidgets('live QR, torch, resume and rapid detections give one receipt', (
    t,
  ) async {
    await show(t);
    await tap(t, 'مسح بالكاميرا');
    expect(find.byType(MobileScanner), findsOneWidget);
    expect(scanner.starts, 1);
    await tap(t, 'الفلاش');
    expect(scanner.flashes, 1);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(scanner.stops, 1);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(scanner.starts, 2);
    scanner.frames
      ..add(_scan)
      ..add(_scan);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 3));
    expect(db.points, hasLength(1));
    expect(find.text('+500'), findsOneWidget);
    expect(scanner.stops, greaterThanOrEqualTo(2));
  });

  testWidgets('camera denial leaves the gallery usable', (t) async {
    scanner.denied = true;
    await show(t);
    await tap(t, 'مسح بالكاميرا');
    expect(find.textContaining('إذن الكاميرا'), findsOneWidget);
    await tap(t, 'الاستوديو');
    await t.pump(const Duration(seconds: 3));
    expect(db.points, hasLength(1));
    expect(scanner.images, 1);
  });

  testWidgets(
    'picker cancellation, unreadable or ambiguous images never spend a code',
    (t) async {
      final picks = <List<String>?>[
        null,
        [],
        [_code, 'PT-2345-2345-2345'],
        ['https://example.com'],
      ];
      await show(t, pick: () async => picks.removeAt(0), reduced: true);
      await tap(t, 'اختيار من الاستوديو');
      expect(find.text('هديّة بانتظارك'), findsOneWidget);
      await tap(t, 'اختيار من الاستوديو');
      expect(find.text('ما لكيت باركود'), findsOneWidget);
      await tap(t, 'اختيار من الاستوديو');
      expect(find.text('أكو أكثر من باركود'), findsOneWidget);
      await tap(t, 'اختيار من الاستوديو');
      expect(find.text('باركود غير صالح'), findsOneWidget);
      expect(db.points, isEmpty);
    },
  );

  testWidgets(
    'two taps cannot run two pickers or claim on a different account',
    (t) async {
      final picker = Completer<List<String>?>();
      var opened = 0;
      await show(
        t,
        pick: () {
          opened++;
          return picker.future;
        },
      );
      final button = find.text('اختيار من الاستوديو');
      await t.tap(button);
      await t.tap(button);
      await t.pump();
      expect(opened, 1);
      db.uid = 'ali';
      picker.complete([_code]);
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
      expect(find.text('سجّل دخولك من جديد'), findsOneWidget);
      expect(db.points, isEmpty);
    },
  );

  testWidgets(
    'gallery dismissal on the camera restarts scanning without a claim',
    (t) async {
      await show(t, pick: () async => null);
      await tap(t, 'مسح بالكاميرا');
      await tap(t, 'الاستوديو');
      expect(scanner.starts, 2);
      expect(scanner.stops, 1);
      expect(db.points, isEmpty);
      expect(find.byType(MobileScanner), findsOneWidget);
      await t.tap(find.byTooltip('إغلاق'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.pump();
      expect(find.byType(MobileScanner), findsNothing);
      expect(db.points, isEmpty);
    },
  );

  testWidgets('unconfirmed claim offers a retry without celebrating', (
    t,
  ) async {
    db.reject = true;
    await show(t, reduced: true);
    await tap(t, 'اختيار من الاستوديو');
    expect(find.text('ما تأكد الاستلام'), findsOneWidget);
    expect(find.text('+500'), findsNothing);
    expect(find.text('2,450'), findsOneWidget);
    db.reject = false;
    await tap(t, 'اختيار من الاستوديو');
    expect(find.text('+500'), findsOneWidget);
    expect(find.text('2,950'), findsNWidgets(2));
    expect(db.points, hasLength(1));
  });
}
