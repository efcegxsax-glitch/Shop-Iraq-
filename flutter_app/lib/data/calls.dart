import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/embed/tones.dart';
import 'auth.dart';
import 'live.dart';
import 'points.dart';

// Voice calls in messages, one to one (website js/calls.js). The audio goes
// straight between the two phones over WebRTC, always encrypted; when they
// can't reach each other it goes through a TURN relay from the Worker that
// only forwards the encrypted packets. Both sides can compare a security code
// made from the two phones' keys. Every 25 minutes of talking gives each side
// 10 points (up to 120 a day from calls).
//
//   callRing/{to}/{from} = {id, n, a?, at}
//   calls/{chatId} = {id, from, to, at, st, by?, offer, answer, oc/{k},
//                     ac/{k}, mute/{uid}}   st: ring → on → end|no|busy|miss

const callRingMs = 45000, callLostMs = 30000;
const callBlockS = 25 * 60, callBlockPts = 10, callCapDay = 120;
const _stun = [
  {
    'urls': [
      'stun:stun.cloudflare.com:3478',
      'stun:stun.l.google.com:19302',
      'stun:stun1.l.google.com:19302',
    ],
  },
];

/// m:ss or h:mm:ss.
String callClock(int s) {
  if (s < 0) s = 0;
  final h = s ~/ 3600, m = (s ~/ 60) % 60, x = '${s % 60}'.padLeft(2, '0');
  return h > 0 ? '$h:${'$m'.padLeft(2, '0')}:$x' : '$m:$x';
}

/// Opus for speech: steady bitrate, error correction on, mono, 20 ms frames.
String tuneOpus(String sdp) {
  final m = RegExp(
    r'a=rtpmap:(\d+) opus/48000',
    caseSensitive: false,
  ).firstMatch(sdp);
  if (m == null) return sdp;
  final pt = m[1]!;
  const want = {
    'useinbandfec': '1',
    'usedtx': '0',
    'stereo': '0',
    'sprop-stereo': '0',
    'maxaveragebitrate': '32000',
    'maxplaybackrate': '48000',
    'cbr': '0',
  };
  final re = RegExp('a=fmtp:$pt ([^\\r\\n]*)');
  if (re.hasMatch(sdp)) {
    sdp = sdp.replaceFirstMapped(re, (x) {
      final o = <String, String>{};
      for (final kv in x[1]!.split(';')) {
        final i = kv.indexOf('=');
        final k = (i < 0 ? kv : kv.substring(0, i)).trim();
        if (k.isNotEmpty) o[k] = i < 0 ? '' : kv.substring(i + 1).trim();
      }
      o.addAll(want);
      return 'a=fmtp:$pt ${o.entries.map((e) => '${e.key}=${e.value}').join(';')}';
    });
  } else {
    sdp = sdp.replaceFirstMapped(
      RegExp('(a=rtpmap:$pt opus/48000[^\\r\\n]*)'),
      (x) =>
          '${x[1]}\r\na=fmtp:$pt ${want.entries.map((e) => '${e.key}=${e.value}').join(';')}',
    );
  }
  if (!sdp.contains('a=ptime:')) {
    sdp = sdp.replaceFirstMapped(
      RegExp('(a=fmtp:$pt [^\\r\\n]*)'),
      (x) => '${x[1]}\r\na=ptime:20',
    );
  }
  return sdp;
}

/// The safety number: the same 12 digits on both phones when nobody sits in
/// the middle (from the two DTLS fingerprints).
String callSafetyCode(String? a, String? b) {
  String fp(String? s) =>
      (RegExp(
                r'a=fingerprint:\S+ ([0-9A-F:]+)',
                caseSensitive: false,
              ).firstMatch(s ?? '')?[1] ??
              '')
          .toUpperCase();
  final l = [fp(a), fp(b)]..sort();
  final both = l.join('|');
  if (both.replaceFirst('|', '').isEmpty) return '';
  final h = crypto.sha256.convert(utf8.encode(both)).bytes;
  var out = '';
  for (var i = 0; out.length < 12; i += 2) {
    out += '${((h[i] << 8) | h[i + 1]) % 1000}'.padLeft(3, '0');
  }
  out = out.substring(0, 12);
  return '${out.substring(0, 4)} ${out.substring(4, 8)} ${out.substring(8)}';
}

/// Whose internet is the problem: null when all is well (website _clNetNow).
({String lvl, String text})? callNetNow({
  required String st,
  required String otherName,
  required double inLoss,
  required double outLoss,
  required double jit,
  required double rtt,
}) {
  if (st != 'on' && st != 'reconnect') return null;
  final first = otherName.trim().split(RegExp(r'\s+')).first;
  final who = first.isEmpty ? 'الطرف الثاني' : first;
  if (st == 'reconnect') {
    return (lvl: 'lost', text: 'انقطع الاتصال، يمكن نت $who مقطوع');
  }
  final mine = outLoss > .08, theirs = inLoss > .08 || jit > .08;
  if (mine && theirs) return (lvl: 'weak', text: 'النت ضعيف عندك وعند $who');
  if (mine) return (lvl: 'weak', text: 'نتّك ضعيف');
  if (theirs) return (lvl: 'weak', text: 'نت $who ضعيف');
  if (rtt > .8) return (lvl: 'weak', text: 'الاتصال ضعيف (بطيء)');
  return null;
}

/// The words when a call ends (website _clEnd).
String callByeText(String why, bool caller) =>
    {
      'end': 'انتهت المكالمة',
      'cancel': 'انلغت المكالمة',
      'no': caller ? 'رفض المكالمة' : 'رفضت المكالمة',
      'busy': 'مشغول بمكالمة ثانية',
      'miss': caller ? 'ما رد' : 'فاتتك مكالمة',
      'lost': 'انقطع الاتصال',
      'mic': 'ما اشتغل المايك',
      'fail': 'ما كدرت أتصل، جرب مرة ثانية',
    }[why] ??
    'انتهت المكالمة';

String _rid() {
  final t = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final r = (DateTime.now().microsecondsSinceEpoch * 2654435761) & 0xFFFFFFFFFF;
  return t + r.toRadixString(36).padLeft(8, '0').substring(0, 8);
}

class Call {
  Call(this.role, this.me, this.otherUid, this.otherName, this.otherAvatar)
    : chat = ([me, otherUid]..sort()).join('_');
  final String role, me, otherUid, chat;
  String otherName, otherAvatar;
  String id = '', st = '';
  int at = 0, secs = 0, pts = 0, startedAt = 0, lostAt = 0;
  int offerV = 0, answerV = 0, q = 3, blocks = 0;
  bool muted = false, otherMuted = false, spk = false, min = false;
  bool showCode = false;
  String code = '';
  double level = 0, myLevel = 0;
  ({String lvl, String text})? net;
  int _netN = 0, _netClear = 0;
  double _lossA = 0, _outA = 0;
  num _lastLost = 0, _lastRec = 0;
  Map? offer;
  rtc.RTCPeerConnection? pc;
  rtc.MediaStream? stream;
  rtc.RTCVideoRenderer? audio;
  LiveNode? node;
  final seen = <String>{};
  final pend = <rtc.RTCIceCandidate>[];
  Timer? ringT, connT, blipT, restartT, tickT, statT, toneT;
  bool get caller => role == 'caller';
  String get initials => otherName
      .trim()
      .split(RegExp(r'\s+'))
      .take(2)
      .map((w) => w.isEmpty ? '' : String.fromCharCode(w.runes.first))
      .join();
}

class Calls extends ChangeNotifier {
  Calls._();
  static final instance = Calls._();

  Call? cur;

  /// Shows [c] as the current call without any connection (for tests).
  @visibleForTesting
  void debugShow(Call? c) {
    cur = c;
    notifyListeners();
  }

  /// The goodbye line, shown for a moment after a call ends.
  String? bye;
  int byeSecs = 0, byePts = 0;

  /// A short message for the screen (a toast), read by the call layer.
  final toasts = StreamController<String>.broadcast();

  LiveNode? _rings;
  String? _ringUid;
  final _handled = <String>{};
  bool _started = false;
  List<Map<String, dynamic>>? _ice;
  int _iceAt = 0;
  bool _iceOk = false;

  int get _now => Points.instance.now();
  Auth get _a => Auth.instance;

  void start() {
    if (_started) return;
    _started = true;
    _a.addListener(_authChanged);
    _authChanged();
  }

  void _authChanged() {
    final u = _a.uid;
    if (u == _ringUid) return;
    _ringUid = u;
    _rings?.dispose();
    _rings = null;
    if (u == null) {
      if (cur != null) _end('end');
      return;
    }
    final n = _rings = LiveNode('callRing/$u');
    n.addListener(() => _ringsChanged(n));
  }

  void _ringsChanged(LiveNode n) {
    final v = n.value;
    if (v is! Map) return;
    for (final e in v.entries) {
      final r = e.value;
      if (r is! Map || r['id'] == null) continue;
      final key = '${e.key}/${r['id']}';
      if (_handled.contains(key)) continue;
      _handled.add(key);
      _incoming('${e.key}', r);
    }
  }

  void _toast(String s) => toasts.add(s);

  // ---------------------------------------------------------------- ring tone
  void _tone(Call c, String kind) {
    _toneStop(c);
    void play() => kind == 'in'
        ? playTones(
            const [
              (659, 0, .18),
              (784, .2, .18),
              (659, .6, .18),
              (784, .8, .18),
            ],
            .22,
            buzz: true,
          )
        : playTones(const [(440, 0, 1.1)], .08);
    play();
    c.toneT = Timer.periodic(
      Duration(milliseconds: kind == 'in' ? 2200 : 3000),
      (_) => play(),
    );
  }

  void _toneStop(Call c) {
    c.toneT?.cancel();
    c.toneT = null;
  }

  // ------------------------------------------------------------ starting one
  /// The phone button in a chat.
  Future<void> call(String uid, String name, String avatar) async {
    if (!_a.signedIn) {
      _toast('سجل دخول حتى تتصل');
      return;
    }
    if (cur != null) {
      maximize();
      return;
    }
    final me = _a.uid!;
    try {
      final b = await _a.getAs('blockedUsers/$me/$uid');
      if (b != null) {
        _toast('ما تكدر تتصل بهذا الشخص');
        return;
      }
    } catch (_) {}
    final c = cur = Call('caller', me, uid, name, avatar);
    c.id = _rid();
    c.st = 'out';
    bye = null;
    notifyListeners();
    unawaited(refreshPeerAvatar(c, _a.getAs));
    _tone(c, 'out');
    final ready = Future.wait([mic(), iceServers()]);
    final my = await _myProfile();
    final ring = <String, dynamic>{
      'id': c.id,
      'n': _cut('${my['fullName'] ?? 'طالب'}', 60),
      'at': {'.sv': 'timestamp'},
      if ('${my['avatar'] ?? ''}'.isNotEmpty && '${my['avatar']}'.length <= 600)
        'a': '${my['avatar']}',
    };
    final ok = await _a.patchAs('', {
      'calls/${c.chat}': {
        'id': c.id,
        'from': me,
        'to': uid,
        'at': {'.sv': 'timestamp'},
        'st': 'ring',
      },
      'callRing/$uid/$me': ring,
    });
    if (!ok) {
      ready.then((r) => stopStream(r[0] as rtc.MediaStream?));
      if (cur == c) _end('fail');
      return;
    }
    unawaited(_a.notifyPush('call', uid, c.id).catchError((_) {}));
    if (cur != c) return;
    _watch(c);
    c.ringT = Timer(const Duration(milliseconds: callRingMs), () {
      if (cur == c && c.st == 'out') _end('miss');
    });
    final r = await ready;
    final stream = r[0] as rtc.MediaStream?;
    if (cur != c) {
      stopStream(stream);
      return;
    }
    if (stream == null) {
      _end('mic');
      return;
    }
    c.stream = stream;
    try {
      await _pc(c, r[1] as List<Map<String, dynamic>>);
      final offer = await c.pc!.createOffer({});
      await c.pc!.setLocalDescription(offer);
      c.offerV = 1;
      await _a.patchAs('calls/${c.chat}', {
        'offer': {'sdp': tuneOpus(offer.sdp ?? ''), 'type': offer.type, 'v': 1},
      });
    } catch (e) {
      debugPrint('call offer failed $e');
      if (cur == c) _end('fail');
    }
  }

  /// The ring only carries 600 characters and chat summaries can be stale.
  /// Read just the peer's public photo, as in friends search. Never delay
  /// ringing or replace a different call's image when a late reply arrives.
  Future<void> refreshPeerAvatar(
    Call c,
    Future<Object?> Function(String path) read,
  ) async {
    Object? photo;
    try {
      photo = await read('leaderboard/${c.otherUid}/avatar');
    } catch (_) {
      return; // Keep the supplied image when offline.
    }
    if (cur != c || photo is! String) return;
    final src = photo.trim();
    if (src == c.otherAvatar) return;
    c.otherAvatar = src;
    notifyListeners();
  }

  Future<Map> _myProfile() async {
    try {
      final u = await _a.getAs('users/${_a.uid}');
      if (u is Map) return u;
    } catch (_) {}
    return {};
  }

  String _cut(String s, int n) => s.length > n ? s.substring(0, n) : s;

  // ---------------------------------------------------------- a ring arrives
  Future<void> _incoming(String from, Map r) async {
    final me = _a.uid;
    if (me == null) return;
    final chat = ([me, from]..sort()).join('_');
    Object? call;
    try {
      call = await _a.getAs('calls/$chat');
    } catch (_) {}
    void dropRing() => unawaited(
      _a.putAs('callRing/$me/$from', null).catchError((_) => false),
    );
    if (call is! Map ||
        call['st'] != 'ring' ||
        call['id'] != r['id'] ||
        call['from'] != from) {
      dropRing();
      return;
    }
    final at = (call['at'] as num?)?.toInt() ?? 0;
    // a ring that waited too long (the app was closed) is a missed call
    if (at > 0 && _now - at > callRingMs + 8000) {
      dropRing();
      unawaited(_a.patchAs('calls/$chat', {'st': 'miss', 'by': me}));
      final c = Call(
        'callee',
        me,
        from,
        '${r['n'] ?? 'طالب'}',
        '${r['a'] ?? ''}',
      )..at = at;
      unawaited(_log(c, 'miss', byCallee: true));
      return;
    }
    try {
      if (await _a.getAs('blockedUsers/$me/$from') != null) {
        unawaited(_a.patchAs('calls/$chat', {'st': 'no', 'by': me}));
        dropRing();
        return;
      }
    } catch (_) {}
    if (cur != null) {
      if (cur!.id == r['id']) return;
      unawaited(_a.patchAs('calls/$chat', {'st': 'busy', 'by': me}));
      dropRing();
      return;
    }
    final c = cur = Call(
      'callee',
      me,
      from,
      '${r['n'] ?? 'طالب'}',
      '${r['a'] ?? ''}',
    );
    c.id = '${r['id']}';
    c.st = 'in';
    c.offer = call['offer'] is Map ? call['offer'] as Map : null;
    c.at = at;
    bye = null;
    notifyListeners();
    unawaited(refreshPeerAvatar(c, _a.getAs));
    unawaited(iceServers());
    _tone(c, 'in');
    _watch(c);
    c.ringT = Timer(const Duration(milliseconds: callRingMs + 5000), () {
      if (cur == c && c.st == 'in') _end('miss', remote: true);
    });
  }

  Future<void> accept() async {
    final c = cur;
    if (c == null || c.st != 'in') return;
    _toneStop(c);
    c.st = 'connecting';
    notifyListeners();
    final r = await Future.wait([mic(), iceServers()]);
    final stream = r[0] as rtc.MediaStream?;
    if (cur != c) {
      stopStream(stream);
      return;
    }
    if (stream == null) {
      _end('mic');
      return;
    }
    c.stream = stream;
    // the caller's phone may still be getting its side ready
    for (var i = 0; c.offer == null && i < 150 && cur == c; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (cur != c) return;
    if (c.offer == null) {
      _end('fail');
      return;
    }
    try {
      await _pc(c, r[1] as List<Map<String, dynamic>>);
      await _answer(c, c.offer!, {'st': 'on'});
      _waitConn(c);
      unawaited(
        _a
            .putAs('callRing/${c.me}/${c.otherUid}', null)
            .catchError((_) => false),
      );
    } catch (e) {
      debugPrint('call answer failed $e');
      if (cur == c) _end('fail');
    }
  }

  void decline() {
    final c = cur;
    if (c != null && c.st == 'in') _end('no');
  }

  void hangup() {
    final c = cur;
    if (c != null) _end(c.st == 'out' ? 'cancel' : 'end');
  }

  void toggleMute() {
    final c = cur;
    if (c == null || c.stream == null) return;
    c.muted = !c.muted;
    for (final t in c.stream!.getAudioTracks()) {
      t.enabled = !c.muted;
    }
    unawaited(_a.putAs('calls/${c.chat}/mute/${c.me}', c.muted ? true : null));
    notifyListeners();
  }

  /// Out loud or to the ear (phones only).
  Future<void> toggleSpeaker() async {
    final c = cur;
    if (c == null || kIsWeb) return;
    c.spk = !c.spk;
    try {
      await rtc.Helper.setSpeakerphoneOn(c.spk);
    } catch (_) {}
    notifyListeners();
  }

  void minimize() {
    if (cur != null) {
      cur!.showCode = false;
      cur!.min = true;
      notifyListeners();
    }
  }

  void maximize() {
    if (cur != null) {
      cur!.min = false;
      notifyListeners();
    }
  }

  void toggleCode() {
    if (cur != null) {
      cur!.showCode = !cur!.showCode;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------------ inside
  Future<rtc.MediaStream?> mic() async {
    try {
      final s = await rtc.navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
          'channelCount': 1,
        },
        'video': false,
      });
      if (!kIsWeb) {
        try {
          await rtc.Helper.setSpeakerphoneOn(false);
        } catch (_) {}
      }
      return s;
    } catch (e) {
      final s = '$e';
      _toast(
        s.contains('NotAllowed') || s.contains('ermission')
            ? 'اسمح للتطبيق يستخدم المايك حتى تتصل'
            : 'ما كدرت أشغل المايك',
      );
      return null;
    }
  }

  void stopStream(rtc.MediaStream? s) {
    if (s == null) return;
    for (final t in s.getTracks()) {
      t.stop();
    }
    s.dispose();
  }

  /// TURN addresses from the Worker (mode "turn"), kept for an hour.
  Future<List<Map<String, dynamic>>> iceServers() async {
    if (_ice != null &&
        DateTime.now().millisecondsSinceEpoch - _iceAt <
            (_iceOk ? 3600000 : 600000)) {
      return _ice!;
    }
    var list = <Map<String, dynamic>>[..._stun];
    var ok = false;
    try {
      final r = await _a
          .workerCall({'mode': 'turn'})
          .timeout(const Duration(seconds: 4));
      final s = r['iceServers'];
      if (s is List && s.isNotEmpty) {
        list = [
          ...list,
          for (final x in s)
            if (x is Map) Map<String, dynamic>.from(x),
        ];
        ok = true;
      }
    } catch (_) {}
    _ice = list;
    _iceOk = ok;
    _iceAt = DateTime.now().millisecondsSinceEpoch;
    return list;
  }

  Future<void> _pc(Call c, List<Map<String, dynamic>> ice) async {
    final pc = c.pc = await rtc.createPeerConnection({
      'iceServers': ice,
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
      'iceCandidatePoolSize': 2,
      'sdpSemantics': 'unified-plan',
    });
    final mine = c.caller ? 'oc' : 'ac';
    for (final t in c.stream!.getAudioTracks()) {
      await pc.addTrack(t, c.stream!);
    }
    pc.onIceCandidate = (cand) {
      if (cur != c || cand.candidate == null) return;
      unawaited(
        _a.putAs('calls/${c.chat}/$mine/${_rid()}', {
          'candidate': cand.candidate,
          'sdpMid': cand.sdpMid,
          'sdpMLineIndex': cand.sdpMLineIndex,
        }),
      );
    };
    pc.onTrack = (ev) async {
      if (!kIsWeb) return; // phones play the far side by themselves
      final s = ev.streams.isNotEmpty ? ev.streams.first : null;
      if (s == null) return;
      final r = c.audio ??= rtc.RTCVideoRenderer();
      try {
        await r.initialize();
      } catch (_) {}
      r.srcObject = s;
    };
    pc.onConnectionState = (_) => _netState(c);
    pc.onIceConnectionState = (_) => _netState(c);
  }

  Future<void> _answer(Call c, Map offer, [Map<String, dynamic>? extra]) async {
    await c.pc!.setRemoteDescription(
      rtc.RTCSessionDescription('${offer['sdp']}', '${offer['type']}'),
    );
    c.offerV = (offer['v'] as num?)?.toInt() ?? 1;
    _flush(c);
    final ans = await c.pc!.createAnswer({});
    await c.pc!.setLocalDescription(ans);
    await _a.patchAs('calls/${c.chat}', {
      'answer': {
        'sdp': tuneOpus(ans.sdp ?? ''),
        'type': ans.type,
        'v': c.offerV,
      },
      ...?extra,
    });
  }

  /// Answered but the two phones never reached each other.
  void _waitConn(Call c) {
    c.connT ??= Timer(const Duration(seconds: 25), () {
      c.connT = null;
      if (cur == c && c.st == 'connecting') _end('fail');
    });
  }

  void _flush(Call c) {
    final l = [...c.pend];
    c.pend.clear();
    for (final x in l) {
      c.pc?.addCandidate(x).catchError((_) {});
    }
  }

  void _watch(Call c) {
    final n = c.node = LiveNode('calls/${c.chat}');
    n.addListener(() => _signal(c, n.value));
  }

  Future<void> _signal(Call c, Object? v) async {
    if (cur != c) return;
    if (v is! Map || v['id'] != c.id) {
      if (v == null || (v is Map && v['id'] != null)) {
        _end('gone', remote: true);
      }
      return;
    }
    final st = '${v['st'] ?? ''}';
    if (['end', 'no', 'busy', 'miss'].contains(st) && v['by'] != c.me) {
      _end(st, remote: true);
      return;
    }
    if (!c.caller && c.offer == null && v['offer'] is Map) {
      c.offer = v['offer'] as Map;
    }
    if (v['at'] is num) c.at = (v['at'] as num).toInt();
    final om = v['mute'] is Map && (v['mute'] as Map)[c.otherUid] == true;
    if (om != c.otherMuted) {
      c.otherMuted = om;
      notifyListeners();
    }
    // the other side's network addresses
    final theirs = v[c.caller ? 'ac' : 'oc'];
    if (theirs is Map) {
      for (final e in theirs.entries) {
        if (c.seen.contains('${e.key}')) continue;
        final x = e.value;
        if (x is! Map || x['candidate'] == null) continue;
        c.seen.add('${e.key}');
        final cand = rtc.RTCIceCandidate(
          '${x['candidate']}',
          x['sdpMid'] as String?,
          (x['sdpMLineIndex'] as num?)?.toInt(),
        );
        final pc = c.pc;
        if (pc != null && await pc.getRemoteDescription() != null) {
          pc.addCandidate(cand).catchError((_) {});
        } else {
          c.pend.add(cand);
        }
      }
    }
    final pc = c.pc;
    if (pc == null) return;
    if (c.caller) {
      final ans = v['answer'];
      if (ans is Map &&
          ans['v'] == c.offerV &&
          c.answerV != c.offerV &&
          pc.signalingState ==
              rtc.RTCSignalingState.RTCSignalingStateHaveLocalOffer) {
        c.answerV = c.offerV;
        _toneStop(c);
        if (c.st == 'out') {
          c.st = 'connecting';
          notifyListeners();
          _waitConn(c);
        }
        try {
          await pc.setRemoteDescription(
            rtc.RTCSessionDescription('${ans['sdp']}', '${ans['type']}'),
          );
          _flush(c);
        } catch (e) {
          debugPrint('answer $e');
        }
      }
    } else if (v['offer'] is Map &&
        (((v['offer'] as Map)['v'] as num?) ?? 1) > c.offerV &&
        pc.signalingState == rtc.RTCSignalingState.RTCSignalingStateStable) {
      // the caller restarted the connection (new network)
      try {
        await _answer(c, v['offer'] as Map);
      } catch (e) {
        debugPrint('re-answer $e');
      }
    }
  }

  void _netState(Call c) {
    final pc = c.pc;
    if (cur != c || pc == null) return;
    final s = pc.connectionState;
    final ice = pc.iceConnectionState;
    final up =
        s == rtc.RTCPeerConnectionState.RTCPeerConnectionStateConnected ||
        ice == rtc.RTCIceConnectionState.RTCIceConnectionStateConnected ||
        ice == rtc.RTCIceConnectionState.RTCIceConnectionStateCompleted;
    if (up) {
      c.lostAt = 0;
      c.blipT?.cancel();
      c.blipT = null;
      c.restartT?.cancel();
      c.restartT = null;
      if (c.st != 'on') {
        final first = c.startedAt == 0;
        c.st = 'on';
        if (first) {
          c.startedAt = DateTime.now().millisecondsSinceEpoch;
          c.connT?.cancel();
          c.connT = null;
          _toneStop(c);
          playTones(const [(880, 0, .14), (1175, .16, .14)], .1);
          HapticFeedback.lightImpact();
          _code(c);
          c.tickT = Timer.periodic(const Duration(seconds: 1), (_) => _tick(c));
          c.statT = Timer.periodic(
            const Duration(milliseconds: 500),
            (_) => _stats(c),
          );
        }
        notifyListeners();
      }
      return;
    }
    final failed =
        s == rtc.RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
        ice == rtc.RTCIceConnectionState.RTCIceConnectionStateFailed;
    final down =
        failed ||
        s == rtc.RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
        ice == rtc.RTCIceConnectionState.RTCIceConnectionStateDisconnected;
    if (!down || (c.st != 'on' && c.st != 'reconnect')) return;
    if (c.lostAt == 0) c.lostAt = DateTime.now().millisecondsSinceEpoch;
    // a short drop comes back by itself; only one that lasts is repaired
    c.blipT ??= Timer(Duration(milliseconds: failed ? 0 : 3500), () {
      c.blipT = null;
      if (cur != c || c.lostAt == 0) return;
      if (c.st == 'on') {
        c.st = 'reconnect';
        notifyListeners();
      }
      if (c.caller && c.restartT == null) _restart(c);
    });
  }

  Future<void> _code(Call c) async {
    try {
      final l = await c.pc!.getLocalDescription();
      final r = await c.pc!.getRemoteDescription();
      c.code = callSafetyCode(l?.sdp, r?.sdp);
      if (cur == c) notifyListeners();
    } catch (_) {}
  }

  Future<void> _restart(Call c) async {
    final pc = c.pc;
    if (cur != c ||
        pc == null ||
        pc.signalingState != rtc.RTCSignalingState.RTCSignalingStateStable) {
      return;
    }
    try {
      final offer = await pc.createOffer({'iceRestart': true});
      await pc.setLocalDescription(offer);
      c.offerV += 1;
      c.answerV = 0;
      await _a.patchAs('calls/${c.chat}', {
        'offer': {
          'sdp': tuneOpus(offer.sdp ?? ''),
          'type': offer.type,
          'v': c.offerV,
        },
      });
    } catch (e) {
      debugPrint('ice restart $e');
    }
    c.restartT = Timer(const Duration(seconds: 6), () {
      c.restartT = null;
      if (cur == c && c.st == 'reconnect') _restart(c);
    });
  }

  void _tick(Call c) {
    if (cur != c) return;
    if (c.st == 'on') c.secs += 1;
    if (c.st == 'reconnect' &&
        c.lostAt > 0 &&
        DateTime.now().millisecondsSinceEpoch - c.lostAt > callLostMs) {
      _end('lost');
      return;
    }
    final b = c.secs ~/ callBlockS;
    if (b > c.blocks) {
      c.blocks = b;
      _award(c);
    }
    notifyListeners();
  }

  Future<void> _award(Call c) async {
    final day = DateTime.now().toIso8601String().substring(0, 10);
    final key = 'clPts:${c.me}:$day';
    final p = await SharedPreferences.getInstance();
    final got = p.getInt(key) ?? 0;
    if (got + callBlockPts > callCapDay) {
      _toast('وصلت حد نقاط المكالمات لليوم');
      return;
    }
    // the same minutes already paid by a study timer are not paid again
    if (await Points.instance.credit(callBlockS ~/ 60) <= 0) return;
    final r = await Points.instance.add(callBlockPts);
    if (r == null) return;
    await p.setInt(key, got + callBlockPts);
    c.pts += callBlockPts;
    playTones(const [(988, 0, .14), (1319, .16, .14), (1568, .32, .14)], .1);
    if (c.min) _toast('انضافتلك $callBlockPts نقاط من المكالمة');
    notifyListeners();
  }

  Future<void> _stats(Call c) async {
    final pc = c.pc;
    if (cur != c || pc == null) return;
    double lvl = 0, my = 0, loss = 0, rtt = 0, jit = 0, out = 0;
    try {
      for (final r in await pc.getStats()) {
        final v = r.values;
        double n(String k) => (v[k] is num) ? (v[k] as num).toDouble() : 0;
        if (r.type == 'inbound-rtp' && v['kind'] == 'audio') {
          lvl = n('audioLevel');
          jit = n('jitter');
          final lost = n('packetsLost'), rec = n('packetsReceived');
          final dl = lost - c._lastLost, dr = rec - c._lastRec;
          loss = dl + dr > 0 ? dl / (dl + dr) : 0;
          c._lastLost = lost;
          c._lastRec = rec;
        }
        if (r.type == 'remote-inbound-rtp' && v['kind'] == 'audio') {
          out = n('fractionLost');
        }
        if (r.type == 'media-source' && v['kind'] == 'audio') {
          my = n('audioLevel');
        }
        if (r.type == 'candidate-pair' &&
            (v['nominated'] == true || v['selected'] == true) &&
            v['state'] == 'succeeded') {
          rtt = n('currentRoundTripTime');
        }
      }
    } catch (_) {
      return;
    }
    c._lossA = c._lossA * .85 + loss * .15;
    c._outA = c._outA * .7 + out * .3;
    c.q = c._lossA > .08 || rtt > .6 || jit > .08
        ? 1
        : c._lossA > .02 || rtt > .3 || jit > .04
        ? 2
        : 3;
    c.level = (lvl <= 0 ? 0 : (lvl * 2.56)).clamp(0, 1).toDouble();
    c.myLevel = (my <= 0 ? 0 : (my * 2.56)).clamp(0, 1).toDouble();
    final now = callNetNow(
      st: c.st,
      otherName: c.otherName,
      inLoss: c._lossA,
      outLoss: c._outA,
      jit: jit,
      rtt: rtt,
    );
    // a weak reading must hold for two looks, a clear one for three
    if (now != null && now.lvl == 'lost') {
      c._netN = 3;
      c._netClear = 0;
      c.net = now;
    } else if (now != null) {
      c._netN++;
      c._netClear = 0;
      if (c._netN >= 2) c.net = now;
    } else {
      c._netN = 0;
      c._netClear++;
      if (c._netClear >= 3) c.net = null;
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- the end
  void _end(String why, {bool remote = false}) {
    final c = cur;
    if (c == null) return;
    if (why == 'end' && remote && c.st == 'in') why = 'miss';
    cur = null;
    _toneStop(c);
    for (final t in [c.ringT, c.restartT, c.connT, c.blipT, c.tickT, c.statT]) {
      t?.cancel();
    }
    c.node?.dispose();
    try {
      c.pc?.close();
    } catch (_) {}
    stopStream(c.stream);
    try {
      c.audio?.srcObject = null;
      c.audio?.dispose();
    } catch (_) {}
    if (!kIsWeb) {
      try {
        rtc.Helper.setSpeakerphoneOn(false);
      } catch (_) {}
    }
    {
      final st = why == 'no'
          ? 'no'
          : why == 'miss'
          ? 'miss'
          : why == 'busy'
          ? 'busy'
          : 'end';
      if (!remote) {
        unawaited(_a.patchAs('calls/${c.chat}', {'st': st, 'by': c.me}));
      }
      unawaited(
        _a
            .putAs(
              c.caller
                  ? 'callRing/${c.otherUid}/${c.me}'
                  : 'callRing/${c.me}/${c.otherUid}',
              null,
            )
            .catchError((_) => false),
      );
      // the caller writes the call into the chat; a call nobody picked up is
      // also written by the one who was called
      if (c.caller &&
          (c.startedAt > 0 ||
              ['no', 'busy', 'cancel', 'miss', 'end'].contains(why))) {
        unawaited(
          _log(
            c,
            c.startedAt > 0
                ? 'done'
                : const {'no': 'no', 'busy': 'busy', 'cancel': 'cancel'}[why] ??
                      'miss',
          ),
        );
      }
      if (!c.caller && c.startedAt == 0 && why == 'miss') {
        Timer(
          const Duration(seconds: 4),
          () => _log(c, 'miss', byCallee: true),
        );
      }
    }
    bye = callByeText(why, c.caller);
    byeSecs = c.secs;
    byePts = c.pts;
    playTones(const [(660, 0, .14), (440, .16, .14)], .1);
    notifyListeners();
    Timer(const Duration(milliseconds: 1900), () {
      if (cur == null && bye != null) {
        bye = null;
        notifyListeners();
      }
    });
  }

  /// The call as a message in the chat, like "voice call 4:12".
  Future<void> _log(Call c, String st, {bool byCallee = false}) async {
    final now = c.at > 0 ? c.at : _now;
    final me = await _myProfile();
    final text = st == 'done'
        ? 'مكالمة صوتية ${callClock(c.secs)}'
        : 'مكالمة فائتة';
    final caller = byCallee ? c.otherUid : c.me;
    String lite(String v) =>
        v.startsWith('data:image') && v.length > 9000 ? '' : v;
    final u = <String, dynamic>{
      'privateChats/${c.chat}/messages/$now': {
        'id': now,
        'from': c.me,
        'to': c.otherUid,
        'createdAt': now,
        'type': 'call',
        'st': st,
        'dur': c.secs,
        'caller': caller,
      },
    };
    final mine = {
      'otherUid': c.otherUid,
      'otherName': c.otherName.isEmpty ? 'طالب' : c.otherName,
      'otherAvatar': lite(c.otherAvatar),
      'lastMessage': text,
      'lastAt': now,
      'unread': byCallee,
    };
    final theirs = {
      'otherUid': c.me,
      'otherName': '${me['fullName'] ?? 'طالب'}',
      'otherAvatar': lite('${me['avatar'] ?? ''}'),
      'otherStudentNumber': '${me['studentNumber'] ?? ''}',
      'lastMessage': text,
      'lastAt': now,
      'unread': !byCallee,
    };
    for (final e in mine.entries) {
      u['userChats/${c.me}/${c.otherUid}/${e.key}'] = e.value;
    }
    for (final e in theirs.entries) {
      u['userChats/${c.otherUid}/${c.me}/${e.key}'] = e.value;
    }
    await _a.patchAs('', u); // the other end may already have written it
  }
}
