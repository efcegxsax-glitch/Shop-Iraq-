import 'dart:io';
import 'dart:typed_data';

import 'package:academy_app/data/photo_files/photo_files_io.dart';
import 'package:academy_app/data/profile_media.dart';
import 'package:academy_app/data/profile_photo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as im;

const _uid = 'studentAAAAAAAAAAAAAAAAAAAAA';
String _url(int n) =>
    'https://w.test/p/$_uid/${n.toRadixString(16).padLeft(24, '0')}.webp';

// the outside of a WebP: RIFF, its length, WEBP
Uint8List _webp(int size) => Uint8List(size)
  ..setAll(0, 'RIFF'.codeUnits)
  ..buffer.asByteData().setUint32(4, size - 8, Endian.little)
  ..setAll(8, 'WEBP'.codeUnits);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('what the student picks', () {
    im.Image big(int w, int h) {
      final i = im.Image(width: w, height: h);
      im.fill(i, color: im.ColorRgb8(20, 120, 220));
      im.fillRect(
        i,
        x1: 0,
        y1: 0,
        x2: w ~/ 2,
        y2: h ~/ 2,
        color: im.ColorRgb8(240, 40, 40),
      );
      return i;
    }

    test('a small photo goes untouched', () async {
      final jpg = im.encodeJpg(big(300, 200));
      final p = await ProfilePhoto.picked(jpg);
      expect(p.bytes, same(jpg));
      expect((p.width, p.height, p.animated), (300, 200, false));
    });

    test(
      'a very large still becomes a lighter JPEG of the same shape',
      () async {
        final p = await ProfilePhoto.picked(im.encodeJpg(big(4000, 3000)));
        expect((p.width, p.height), (2880, 2160));
        expect(p.bytes.sublist(0, 3), [0xff, 0xd8, 0xff]);
        final o = im.decodeJpg(p.bytes)!;
        expect(o.getPixel(200, 200).r, greaterThan(200));
        expect(o.getPixel(2600, 2000).b, greaterThan(180));
      },
    );

    test('a kind the server does not read becomes a JPEG', () async {
      final p = await ProfilePhoto.picked(im.encodeBmp(big(400, 300)));
      expect((p.width, p.height), (400, 300));
      expect(p.bytes.sublist(0, 3), [0xff, 0xd8, 0xff]);
    });

    test('a moving picture is never touched', () async {
      final a = big(3000, 40);
      a.addFrame(im.Image(width: 3000, height: 40));
      final gif = im.encodeGif(a);
      final p = await ProfilePhoto.picked(gif);
      expect(p.bytes, same(gif));
      expect((p.animated, p.width), (true, 3000));
    });

    test('what is not a picture is refused', () async {
      await expectLater(
        ProfilePhoto.picked(Uint8List(0)),
        throwsFormatException,
      );
      await expectLater(
        ProfilePhoto.picked(Uint8List.fromList([1, 2, 3])),
        throwsA(anything),
      );
      await expectLater(
        ProfilePhoto.picked(Uint8List(ProfilePhoto.maxPicked + 1)),
        throwsFormatException,
      );
    });
  });

  group('published photos on the phone', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('photos'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('fetched once, kept for the next start', () async {
      int asked = 0;
      final line = MockClient((_) async {
        asked++;
        return http.Response.bytes(_webp(500), 200);
      });
      final a = PhotoFiles(() async => dir, line);
      final two = await Future.wait([a.bytes(_url(1)), a.bytes(_url(1))]);
      expect((two[0].length, two[1].length, asked), (500, 500, 1));
      final b = PhotoFiles(() async => dir, line);
      expect((await b.bytes(_url(1))).length, 500);
      expect(asked, 1);
      await b.bytes(_url(2));
      expect(asked, 2);
      // a file cut in the middle is fetched again
      final f = dir.listSync().whereType<File>().first;
      f.writeAsBytesSync(f.readAsBytesSync().sublist(0, 100));
      await PhotoFiles(() async => dir, line).bytes(_url(1));
      await PhotoFiles(() async => dir, line).bytes(_url(2));
      expect(asked, 3);
    });

    test('a removed photo, or no folder', () async {
      final gone = PhotoFiles(
        () async => dir,
        MockClient((_) async => http.Response('no', 404)),
      );
      await expectLater(gone.bytes(_url(1)), throwsA(anything));
      expect(dir.listSync(), isEmpty);
      final none = PhotoFiles(
        () async => throw const FileSystemException('none'),
        MockClient((_) async => http.Response.bytes(_webp(90), 200)),
      );
      expect((await none.bytes(_url(1))).length, 90);
    });

    test('the oldest go when it grows', () async {
      final line = MockClient(
        (_) async => http.Response.bytes(_webp(1000), 200),
      );
      final a = PhotoFiles(() async => dir, line, room: 5000);
      for (int i = 0; i < 8; i++) {
        await a.bytes(_url(i));
        File('${dir.path}/${PhotoFiles.name(_url(i))}')
            .setLastModifiedSync(DateTime(2026, 1, 1 + i));
      }
      await PhotoFiles(() async => dir, line, room: 5000).bytes(_url(7));
      final left = dir.listSync().map((e) => e.path.split('_').last).toList()
        ..sort();
      expect(left, [for (int i = 5; i < 8; i++) _url(i).split('/').last]);
    });

    test('only the server\'s own names become files', () {
      expect(PhotoFiles.name(_url(3)), startsWith('${_uid}_'));
      expect(PhotoFiles.name('https://w.test/p/$_uid/../../x.webp'), isNull);
      expect(PhotoFiles.name('https://w.test/a/$_uid.jpg'), isNull);
    });
  });

  test(
    'friends come with the opened profile, and stay when a row asks',
    () async {
      final sent = <Map>[];
      int rev = 1;
      final store = ProfileMediaStore.test((_, req) async {
        sent.add(req);
        return (
          200,
          {
            'media': 1,
            'profiles': {
              for (final u in req['uids'])
                u: {
                  'revision': rev++,
                  if (req['open'] == u)
                    'friends': [
                      {'uid': 'studentBBBBBBBBBBBBBBBBBBBBB', 'name': 'علي'},
                    ],
                },
            },
          },
        );
      }, () => 'me')..accountChanged();
      Future<void> wait() =>
          Future<void>.delayed(const Duration(milliseconds: 90));
      final card = store.watch(_uid);
      await wait();
      expect(sent.single.containsKey('open'), false);
      expect(card.value!.friends, isEmpty);
      store.watch(_uid, refresh: true);
      await wait();
      expect(sent.last['open'], _uid);
      expect(card.value!.friends.single.name, 'علي');
      // the row is asked again by nobody for ten minutes
      store.watch(_uid);
      await wait();
      expect(sent.length, 2);
    },
  );
}
