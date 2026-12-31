import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Phone: each published photo is fetched once and kept in the app's cache
/// folder (the system may empty it; the oldest go when it grows).
ImageProvider photoFile(String url) => SavedPhoto(url);

class SavedPhoto extends ImageProvider<SavedPhoto> {
  final String url;
  const SavedPhoto(this.url);

  @override
  Future<SavedPhoto> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(SavedPhoto key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(
        codec: _load(key, decode),
        scale: 1,
        debugLabel: url,
      );

  Future<ui.Codec> _load(SavedPhoto key, ImageDecoderCallback decode) async {
    try {
      final bytes = await PhotoFiles.instance.bytes(url);
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    } catch (_) {
      // a failure is not remembered: the next time asks again
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is SavedPhoto && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

class PhotoFiles {
  static final instance = PhotoFiles(
    () async => Directory('${(await getTemporaryDirectory()).path}/photos'),
    http.Client(),
  );
  final Future<Directory> Function() _folder;
  final http.Client _client;
  final int room;
  PhotoFiles(this._folder, this._client, {this.room = 80 << 20});

  Future<Directory>? _ready;
  final _busy = <String, Future<Uint8List>>{};

  /// The server names a photo by its own random id, a new one for each
  /// version, so the name is enough.
  static String? name(String url) {
    final m = RegExp(r'/p/([A-Za-z0-9]{20,40})/([a-f0-9]{24}\.webp)$')
        .firstMatch(url);
    return m == null ? null : '${m[1]}_${m[2]}';
  }

  Future<Uint8List> bytes(String url) =>
      _busy[url] ??= _bytes(url).whenComplete(() {
        // no arrow: remove() hands back this same future, and it would wait
        // for itself
        _busy.remove(url);
      });

  Future<Uint8List> _bytes(String url) async {
    final n = name(url);
    File? f;
    try {
      if (n != null) {
        final d = await (_ready ??= _open());
        f = File('${d.path}/$n');
        if (await f.exists()) {
          final b = await f.readAsBytes();
          if (_whole(b)) return b;
        }
      }
    } catch (_) {
      _ready = null;
      f = null;
    }
    final r = await _client
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 60));
    if (r.statusCode != 200) throw HttpException('${r.statusCode}');
    if (f != null && _whole(r.bodyBytes)) {
      try {
        final part = File('${f.path}.part');
        await part.writeAsBytes(r.bodyBytes, flush: true);
        await part.rename(f.path);
      } catch (_) {
        // shown from memory; saved another time
      }
    }
    return r.bodyBytes;
  }

  // RIFF and its own length: a file cut in the middle is fetched again
  static bool _whole(Uint8List b) =>
      b.length > 20 &&
      b[0] == 0x52 &&
      b[1] == 0x49 &&
      ByteData.sublistView(b, 4, 8).getUint32(0, Endian.little) + 8 <= b.length;

  Future<Directory> _open() async {
    final d = await _folder();
    await d.create(recursive: true);
    final all = <(File, DateTime, int)>[];
    int size = 0;
    await for (final e in d.list()) {
      if (e is! File) continue;
      final s = await e.stat();
      all.add((e, s.modified, s.size));
      size += s.size;
    }
    if (size > room) {
      all.sort((a, b) => a.$2.compareTo(b.$2));
      for (final (f, _, n) in all) {
        if (size <= room * 3 ~/ 4) break;
        await f.delete();
        size -= n;
      }
    }
    return d;
  }
}
