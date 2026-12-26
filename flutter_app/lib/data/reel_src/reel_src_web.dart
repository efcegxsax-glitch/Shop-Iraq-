import 'dart:js_interop';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:web/web.dart' as web;

final _blobs = <String, String>{};

/// Browser: the whole video is fetched first and kept as a blob, so it plays
/// with no waiting and no stops. If the storage does not let the page read
/// it ([direct]), the video plays from its link instead.
Future<String?> reelFetch(
  String url,
  String name, {
  bool direct = false,
}) async {
  final had = _blobs[name];
  if (had != null) return had;
  try {
    final r = await http
        .get(Uri.parse(url))
        .timeout(const Duration(minutes: 3));
    if (r.statusCode != 200) return direct ? url : null;
    final type = r.headers['content-type'] ?? 'video/mp4';
    final blob = web.Blob(
      [r.bodyBytes.toJS].toJS,
      web.BlobPropertyBag(type: type),
    );
    return _blobs[name] = web.URL.createObjectURL(blob);
  } catch (_) {
    return direct ? url : null;
  }
}

Future<void> reelPrune(Set<String> keep) async {
  for (final n in _blobs.keys.toList()) {
    if (!keep.any(n.startsWith)) web.URL.revokeObjectURL(_blobs.remove(n)!);
  }
}

VideoPlayerController reelController(String src) =>
    VideoPlayerController.networkUrl(Uri.parse(src));

Widget reelImage(String src) => Image.network(src, fit: BoxFit.cover);
