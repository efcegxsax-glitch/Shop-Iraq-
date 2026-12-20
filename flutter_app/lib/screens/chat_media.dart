import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as im;
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';

import '../widgets/common.dart';

// The chat's voice messages, PDF files and pictures, the same way the website
// keeps them in a message (js/chat.js): a data URL inside the message itself.
//   voice: {type:'voice', audioUrl:'data:audio/...;base64,...', duration: s}
//   file:  {type:'file', fileUrl:'data:application/pdf;base64,...', fileName, fileSize}
//   image: {type:'image', imageUrl:'data:image/jpeg;base64,...', w, h}

/// The longest voice message (the website's MAX_VOICE) and the biggest one.
const chatMaxVoiceSecs = 120;
const chatMaxVoiceChars = 7000000;
const chatMaxPdfBytes = 5 * 1024 * 1024;

/// A data URL the website would accept for this kind (safeAudioUrl,
/// safeFileUrl), or an https address; null otherwise.
String? chatSafeUrl(Object? v, {required bool audio}) {
  final s = '${v ?? ''}';
  final re = audio
      ? RegExp(
          r'^data:audio/[a-z0-9.+-]+(;[a-z0-9=.+-]+)*;base64,',
          caseSensitive: false,
        )
      : RegExp(r'^data:application/pdf;base64,', caseSensitive: false);
  if (re.hasMatch(s)) return s;
  final u = Uri.tryParse(s);
  return u != null && u.scheme == 'https' ? s : null;
}

/// The bytes and the MIME type of a data URL.
({Uint8List bytes, String mime})? chatDataBytes(String url) {
  final i = url.indexOf(',');
  if (!url.startsWith('data:') || i < 0) return null;
  final head = url.substring(5, i);
  try {
    return (
      bytes: base64Decode(url.substring(i + 1)),
      mime: head.split(';').first.toLowerCase(),
    );
  } catch (_) {
    return null;
  }
}

String _extOf(String mime) => switch (mime) {
  'audio/webm' => 'webm',
  'audio/ogg' => 'ogg',
  'audio/mpeg' => 'mp3',
  'audio/aac' => 'aac',
  'audio/wav' || 'audio/x-wav' => 'wav',
  _ => 'm4a',
};

String chatClock(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// A picture as the website sends it (prepImage): a JPEG on white, at most
/// 1280 px, made smaller until it fits 330 000 characters. Null when it can't.
Future<({String url, int w, int h})?> chatPrepImage(Uint8List bytes) =>
    compute(_prep, bytes);

({String url, int w, int h})? _prep(Uint8List bytes) {
  final src = im.decodeImage(bytes);
  if (src == null) return null;
  final o = im.bakeOrientation(src);
  ({String url, int w, int h}) make(int side, int q) {
    final k = min(1.0, side / max(o.width, o.height));
    final w = max(1, (o.width * k).round()), h = max(1, (o.height * k).round());
    final flat = im.Image(width: w, height: h);
    im.fill(flat, color: im.ColorRgb8(255, 255, 255));
    im.compositeImage(flat, im.copyResize(o, width: w, height: h));
    return (
      url:
          'data:image/jpeg;base64,${base64Encode(im.encodeJpg(flat, quality: q))}',
      w: w,
      h: h,
    );
  }

  var r = make(1280, 74);
  if (r.url.length > 330000) r = make(1024, 62);
  if (r.url.length > 330000) r = make(800, 55);
  return r.url.length < 600000 ? r : null;
}

/// Opens a PDF sent in a chat: on the phone in its own PDF app (or the share
/// sheet when there is none), on the web through the browser's share / save.
Future<String?> chatOpenFile(Map raw) async {
  final url = chatSafeUrl(raw['fileUrl'], audio: false);
  if (url == null) return 'ما كدرت أفتح هذا الملف';
  var name = '${raw['fileName'] ?? 'file.pdf'}'
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
      .trim();
  if (name.isEmpty) name = 'file.pdf';
  if (!name.toLowerCase().endsWith('.pdf')) name = '$name.pdf';
  Uint8List? bytes = chatDataBytes(url)?.bytes;
  if (bytes == null) {
    try {
      bytes = (await http.get(Uri.parse(url))).bodyBytes;
    } catch (_) {
      return 'تعذر تحميل الملف، تحقق من النت';
    }
  }
  if (kIsWeb) {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: name)],
        fileNameOverrides: [name],
      ),
    );
    return null;
  }
  final dir = Directory('${(await getTemporaryDirectory()).path}/chat_files');
  await dir.create(recursive: true);
  final f = File('${dir.path}/$name');
  await f.writeAsBytes(bytes, flush: true);
  final res = await OpenFilex.open(f.path, type: 'application/pdf');
  if (res.type != ResultType.done) {
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
  }
  return null;
}

/// A voice message in a bubble: play / pause, how far it is, its length, and
/// the speed (1x, 1.5x, 2x) like the website. One plays at a time.
class ChatVoice extends StatefulWidget {
  final String url;
  final int seconds;
  final bool mine;
  const ChatVoice({
    super.key,
    required this.url,
    required this.seconds,
    required this.mine,
  });

  @override
  State<ChatVoice> createState() => _ChatVoiceState();
}

class _ChatVoiceState extends State<ChatVoice> {
  static _ChatVoiceState? _playing;
  AudioPlayer? _p;
  StreamSubscription? _s1, _s2;
  bool _on = false, _loading = false, _bad = false;
  Duration _pos = Duration.zero, _len = Duration.zero;
  double _speed = 1;

  Future<void> _toggle() async {
    if (_bad) return;
    if (_on) {
      await _p?.pause();
      return;
    }
    if (_playing != null && _playing != this) await _playing!._p?.pause();
    _playing = this;
    try {
      if (_p == null) {
        setState(() => _loading = true);
        final p = _p = AudioPlayer();
        _s1 = p.playerStateStream.listen((st) {
          if (!mounted) return;
          if (st.processingState == ProcessingState.completed) {
            p.pause();
            p.seek(Duration.zero);
          }
          setState(
            () => _on =
                st.playing && st.processingState != ProcessingState.completed,
          );
        });
        _s2 = p.positionStream.listen((d) {
          if (mounted) setState(() => _pos = d);
        });
        _len = await _load(p) ?? Duration(seconds: widget.seconds);
        if (mounted) setState(() => _loading = false);
      }
      await _p!.setSpeed(_speed);
      unawaited(_p!.play());
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _bad = true;
        });
      }
    }
  }

  Future<Duration?> _load(AudioPlayer p) async {
    final u = chatSafeUrl(widget.url, audio: true);
    if (u == null) throw StateError('bad url');
    if (kIsWeb || !u.startsWith('data:')) return p.setUrl(u);
    final d = chatDataBytes(u);
    if (d == null) throw StateError('bad data');
    final dir = Directory('${(await getTemporaryDirectory()).path}/chat_voice');
    await dir.create(recursive: true);
    final f = File(
      '${dir.path}/${u.hashCode.toUnsigned(32)}.${_extOf(d.mime)}',
    );
    if (!await f.exists()) await f.writeAsBytes(d.bytes, flush: true);
    return p.setFilePath(f.path);
  }

  void _nextSpeed() {
    setState(() => _speed = _speed == 1 ? 1.5 : (_speed == 1.5 ? 2 : 1));
    _p?.setSpeed(_speed);
  }

  @override
  void dispose() {
    if (_playing == this) _playing = null;
    _s1?.cancel();
    _s2?.cancel();
    _p?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.mine ? Colors.white : AppColors.text;
    final soft = widget.mine
        ? Colors.white.withValues(alpha: .22)
        : AppColors.green.withValues(alpha: .12);
    final total = _len.inMilliseconds > 0
        ? _len
        : Duration(seconds: widget.seconds);
    final k = total.inMilliseconds == 0
        ? 0.0
        : (_pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    final shown = _on || _pos > Duration.zero ? _pos : total;
    return SizedBox(
      width: 210,
      child: Row(
        children: [
          InkResponse(
            onTap: _toggle,
            radius: 24,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(shape: BoxShape.circle, color: soft),
              child: _loading
                  ? Padding(
                      padding: const EdgeInsets.all(10),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: fg,
                      ),
                    )
                  : Icon(
                      _bad
                          ? Icons.error_outline
                          : (_on
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded),
                      color: fg,
                    ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: k,
                    minHeight: 4,
                    color: fg,
                    backgroundColor: soft,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _bad ? 'ما ينشغل بهذا الجهاز' : chatClock(shown.inSeconds),
                  style: TextStyle(
                    fontSize: 11,
                    color: fg.withValues(alpha: .75),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: _nextSpeed,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: soft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${_speed == 1.5 ? '1.5' : _speed.toInt()}x',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Records a voice message (AAC in an .m4a on phones, Opus on the web: both
/// play on the website), and gives it back as the website's data URL.
class ChatRecorder {
  final _r = AudioRecorder();
  DateTime? _from;
  bool get on => _from != null;
  int get seconds =>
      _from == null ? 0 : DateTime.now().difference(_from!).inSeconds;

  /// False when the microphone is not allowed.
  Future<bool> start() async {
    if (!await _r.hasPermission()) return false;
    final web = kIsWeb;
    final path = web
        ? ''
        : '${(await getTemporaryDirectory()).path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _r.start(
      RecordConfig(
        encoder: web ? AudioEncoder.opus : AudioEncoder.aacLc,
        bitRate: 64000,
        sampleRate: 44100,
        numChannels: 1,
        autoGain: true,
      ),
      path: path,
    );
    _from = DateTime.now();
    return true;
  }

  /// The message ({url, secs}), or null when too short or nothing came out.
  Future<({String url, int secs})?> stop() async {
    final secs = seconds;
    _from = null;
    final at = await _r.stop();
    if (at == null || secs < 1) return null;
    Uint8List bytes;
    String mime;
    if (kIsWeb) {
      final r = await http.get(Uri.parse(at));
      bytes = r.bodyBytes;
      mime = (r.headers['content-type'] ?? 'audio/webm').split(';').first;
    } else {
      final f = File(at);
      bytes = await f.readAsBytes();
      mime = 'audio/mp4';
      unawaited(f.delete().catchError((_) => f));
    }
    if (bytes.isEmpty) return null;
    return (url: 'data:$mime;base64,${base64Encode(bytes)}', secs: secs);
  }

  Future<void> cancel() async {
    _from = null;
    await _r.cancel();
  }

  void dispose() => _r.dispose();
}
