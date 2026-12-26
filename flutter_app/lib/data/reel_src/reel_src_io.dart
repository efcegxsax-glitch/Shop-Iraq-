import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

/// Phone: a reel's video and poster are saved in the app's own folder, so
/// once fetched they play at once and with no internet.
Future<Directory> _dir() async {
  final d = Directory('${(await getApplicationSupportDirectory()).path}/reels');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

/// Fetches [url] into the reels folder as [name]; the saved file's path, or
/// null when it failed. A file already there is used as it is.
Future<String?> reelFetch(
  String url,
  String name, {
  bool direct = false,
}) async {
  try {
    final d = await _dir();
    final f = File('${d.path}/$name');
    if (await f.exists() && await f.length() > 0) return f.path;
    final part = File('${f.path}.part');
    final rq = http.Request('GET', Uri.parse(url));
    final rs = await http.Client()
        .send(rq)
        .timeout(const Duration(seconds: 30));
    if (rs.statusCode != 200) return null;
    final sink = part.openWrite();
    await rs.stream.pipe(sink);
    await part.rename(f.path);
    return f.path;
  } catch (_) {
    return null;
  }
}

/// Removes saved files whose name does not start with one of [keep].
Future<void> reelPrune(Set<String> keep) async {
  try {
    final d = await _dir();
    await for (final e in d.list()) {
      final n = e.uri.pathSegments.last;
      if (!keep.any(n.startsWith)) await e.delete();
    }
  } catch (_) {}
}

VideoPlayerController reelController(String src) =>
    VideoPlayerController.file(File(src));

Widget reelImage(String src) => Image.file(File(src), fit: BoxFit.cover);
