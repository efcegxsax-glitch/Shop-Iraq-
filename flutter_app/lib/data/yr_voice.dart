import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import 'auth.dart';
import 'calls.dart';
import 'live.dart';

/// The voice line inside a YouTube room, the same as the website's
/// (js/ytroom.js, yrVoiceJoin): ytRooms/{rid}/voice/{uid} = {n, s (session),
/// m (muted), at}; messages at ytSig/{rid}/{to}/{from}/{k} = {t, d, at, s}.
/// The smaller uid offers; everyone hears everyone (a plain mesh).
const yrVoiceStale = 150000;

/// The rows of students on the line now (a fresh heartbeat and a session).
Map<String, Map> yrVoiceFresh(Object? raw, int now) => {
  if (raw is Map)
    for (final e in raw.entries)
      if (e.value is Map &&
          '${(e.value as Map)['s'] ?? ''}'.isNotEmpty &&
          now - _num((e.value as Map)['at']) < yrVoiceStale)
        '${e.key}': e.value as Map,
};

/// The unread messages of my box, oldest first.
List<Map> yrVoiceInbox(Object? box, Set<String> seen) {
  final out = <Map>[];
  if (box is! Map) return out;
  for (final f in box.entries) {
    final from = '${f.key}';
    if (f.value is! Map) continue;
    for (final m in (f.value as Map).entries) {
      final key = '$from/${m.key}';
      if (seen.contains(key) || m.value is! Map) continue;
      out.add({...(m.value as Map), 'from': from, 'k': '${m.key}', 'key': key});
    }
  }
  out.sort((a, b) => _num(a['at']).compareTo(_num(b['at'])));
  return out;
}

int _num(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

final _rnd = Random();
String _id() =>
    DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
    _rnd.nextInt(1 << 30).toRadixString(36);

class _Peer {
  _Peer(this.pc, this.theirSid);
  final rtc.RTCPeerConnection pc;
  String? theirSid;
  final queue = <rtc.RTCIceCandidate>[];
  bool haveRemote = false;
  int tries = 0;
  String state = 'new';
  rtc.RTCVideoRenderer? audio;
}

class YrVoice extends ChangeNotifier {
  YrVoice(this.rid, {required this.now, this.onToast});
  final String rid;
  final int Function() now;
  final void Function(String)? onToast;

  /// Who is on the line (fresh rows only).
  Map<String, Map> peers = {};
  bool joined = false, busy = false, muted = false;

  LiveNode? _pres, _box;
  rtc.MediaStream? _stream;
  List<Map<String, dynamic>> _ice = const [];
  String _sid = '';
  final _pcs = <String, _Peer>{};
  var _seen = <String>{};
  Timer? _hb, _tick;
  String _myName = '';
  bool _working = false, _again = false, _closed = false;

  String get _me => Auth.instance.uid ?? '';
  Auth get _a => Auth.instance;

  /// The connection state of one student ('me', 'new', 'connecting',
  /// 'connected', 'failed'…).
  String stateOf(String u) => u == _me ? 'me' : _pcs[u]?.state ?? 'new';

  Object? _raw;

  /// The room's voice rows, as the room page reads them now and then.
  void presence(Object? raw) {
    if (_pres != null) return; // the live line is quicker while on it
    _raw = raw;
    _presChanged();
  }

  void _presChanged() {
    if (_closed) return;
    final p = _pres;
    if (p != null && p.ready) _raw = p.value;
    peers = yrVoiceFresh(_raw, now());
    if (joined && !peers.containsKey(_me)) {
      // my own row may take a moment to come back
      peers[_me] = {'n': _myName, 's': _sid, 'm': muted, 'at': now()};
    }
    if (joined) {
      _sync();
      unawaited(_signals());
    }
    notifyListeners();
  }

  Future<void> join(String name) async {
    if (joined || busy || _me.isEmpty || _closed) return;
    if (Calls.instance.cur != null) {
      onToast?.call('سكّر المكالمة أول حتى تدخل الصوت');
      return;
    }
    busy = true;
    notifyListeners();
    rtc.MediaStream? s;
    try {
      s = await rtc.navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
          'channelCount': 1,
        },
        'video': false,
      });
    } catch (e) {
      busy = false;
      final t = '$e';
      onToast?.call(
        t.contains('NotAllowed') || t.contains('ermission')
            ? 'اسمح للتطبيق يستخدم المايك حتى تتكلم'
            : 'ما كدرت أشغل المايك',
      );
      notifyListeners();
      return;
    }
    _ice = await Calls.instance.iceServers();
    if (_closed) {
      Calls.instance.stopStream(s);
      return;
    }
    _stream = s;
    _sid = _id();
    muted = false;
    final ok = await _a.putAs('ytRooms/$rid/voice/$_me', {
      'n': name.length > 40 ? name.substring(0, 40) : name,
      's': _sid,
      'm': false,
      'at': {'.sv': 'timestamp'},
    });
    busy = false;
    if (!ok || _closed) {
      Calls.instance.stopStream(s);
      _stream = null;
      if (!ok) onToast?.call('ما كدرت أدخل الصوت');
      notifyListeners();
      return;
    }
    joined = true;
    if (!kIsWeb) {
      try {
        await rtc.Helper.setSpeakerphoneOnButPreferBluetooth();
      } catch (_) {}
    }
    _hb = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _a.patchAs('ytRooms/$rid/voice/$_me', {
        'at': {'.sv': 'timestamp'},
      }),
    );
    _myName = name;
    final b = _box = LiveNode('ytSig/$rid/$_me');
    b.addListener(() => unawaited(_signals()));
    final n = _pres = LiveNode('ytRooms/$rid/voice');
    n.addListener(_presChanged);
    // rows go stale without any write: look again now and then
    _tick = Timer.periodic(const Duration(seconds: 15), (_) => _presChanged());
    _presChanged();
  }

  void toggleMute() {
    if (!joined) return;
    muted = !muted;
    for (final t in _stream?.getAudioTracks() ?? <rtc.MediaStreamTrack>[]) {
      t.enabled = !muted;
    }
    unawaited(_a.patchAs('ytRooms/$rid/voice/$_me', {'m': muted}));
    notifyListeners();
  }

  /// Leaves the line (the room stays open).
  Future<void> leave({bool quiet = false}) async {
    if (!joined) return;
    joined = false;
    _hb?.cancel();
    _box?.dispose();
    _box = null;
    _pres?.dispose();
    _pres = null;
    _tick?.cancel();
    for (final u in _pcs.keys.toList()) {
      _send(u, 'bye', '');
      _drop(u);
    }
    Calls.instance.stopStream(_stream);
    _stream = null;
    peers.remove(_me);
    unawaited(_a.putAs('ytRooms/$rid/voice/$_me', null));
    if (!quiet) notifyListeners();
  }

  @override
  void dispose() {
    unawaited(leave(quiet: true));
    _closed = true;
    super.dispose();
  }

  void _drop(String u) {
    final p = _pcs.remove(u);
    if (p == null) return;
    try {
      p.pc.close();
    } catch (_) {}
    try {
      p.audio?.srcObject = null;
      p.audio?.dispose();
    } catch (_) {}
  }

  // connect to whoever is on the line, drop whoever left or came back anew
  void _sync() {
    for (final u in _pcs.keys.toList()) {
      final p = _pcs[u]!;
      if (!peers.containsKey(u) ||
          (p.theirSid != null && p.theirSid != '${peers[u]!['s']}')) {
        _drop(u);
      }
    }
    for (final u in peers.keys) {
      if (u != _me && !_pcs.containsKey(u) && _me.compareTo(u) < 0) {
        unawaited(_connect(u, '${peers[u]!['s']}'));
      }
    }
  }

  Future<_Peer?> _connect(String u, String theirSid, {int tries = 0}) async {
    if (!joined || _pcs.containsKey(u)) return _pcs[u];
    final pc = await rtc.createPeerConnection({
      'iceServers': _ice,
      'bundlePolicy': 'max-bundle',
      'sdpSemantics': 'unified-plan',
    });
    if (!joined || _pcs.containsKey(u)) {
      unawaited(pc.close());
      return _pcs[u];
    }
    final p = _pcs[u] = _Peer(pc, theirSid)..tries = tries;
    final offer = _me.compareTo(u) < 0;
    pc.onTrack = (ev) async {
      if (!kIsWeb) return; // phones play the far side by themselves
      var s = ev.streams.isNotEmpty ? ev.streams.first : null;
      if (s == null) {
        s = await rtc.createLocalMediaStream('yr$u');
        await s.addTrack(ev.track);
      }
      final r = p.audio ??= rtc.RTCVideoRenderer();
      try {
        await r.initialize();
      } catch (_) {}
      r.srcObject = s;
    };
    pc.onIceCandidate = (c) {
      if (c.candidate == null || _pcs[u] != p) return;
      _send(
        u,
        'ice',
        jsonEncode({
          'candidate': c.candidate,
          'sdpMid': c.sdpMid,
          'sdpMLineIndex': c.sdpMLineIndex,
        }),
      );
    };
    pc.onConnectionState = (st) {
      if (_pcs[u] != p) return;
      p.state = st.name
          .replaceFirst('RTCPeerConnectionState', '')
          .toLowerCase();
      if (st == rtc.RTCPeerConnectionState.RTCPeerConnectionStateFailed &&
          p.tries < 3) {
        final t = p.tries + 1;
        _drop(u);
        Timer(Duration(milliseconds: 1500 * t), () {
          if (joined && peers.containsKey(u) && !_pcs.containsKey(u) && offer) {
            unawaited(_connect(u, '${peers[u]!['s']}', tries: t));
          }
        });
      }
      notifyListeners();
    };
    if (offer) {
      final track = _stream?.getAudioTracks().firstOrNull;
      if (track != null) {
        await pc.addTrack(track, _stream!);
      } else {
        await pc.addTransceiver(
          kind: rtc.RTCRtpMediaType.RTCRtpMediaTypeAudio,
          init: rtc.RTCRtpTransceiverInit(
            direction: rtc.TransceiverDirection.SendRecv,
          ),
        );
      }
      try {
        final o = await pc.createOffer();
        await pc.setLocalDescription(o);
        _send(u, 'offer', o.sdp ?? '');
      } catch (_) {}
    }
    notifyListeners();
    return p;
  }

  void _send(String to, String t, String d) {
    unawaited(
      _a.putAs('ytSig/$rid/$to/$_me/${_id()}', {
        't': t,
        'd': d.length > 8000 ? d.substring(0, 8000) : d,
        'at': {'.sv': 'timestamp'},
        's': _sid,
      }),
    );
  }

  Future<void> _signals() async {
    if (!joined) return;
    if (_working) {
      _again = true;
      return;
    }
    _working = true;
    try {
      for (final m in yrVoiceInbox(_box?.value, _seen)) {
        if (!joined) return;
        final from = '${m['from']}';
        final pres = peers[from];
        if (pres == null) continue; // wait for the presence row
        _seen.add('${m['key']}');
        unawaited(_a.putAs('ytSig/$rid/$_me/$from/${m['k']}', null));
        if ('${m['s'] ?? ''}' != '${pres['s']}') continue; // an old session
        var p = _pcs[from];
        final d = '${m['d'] ?? ''}';
        try {
          switch (m['t']) {
            case 'offer':
              if (p != null && p.theirSid != m['s']) {
                _drop(from);
                p = null;
              }
              p ??= await _connect(from, '${m['s']}');
              if (p == null) continue;
              p.theirSid = '${m['s']}';
              await p.pc.setRemoteDescription(
                rtc.RTCSessionDescription(d, 'offer'),
              );
              p.haveRemote = true;
              final txs = await p.pc.getTransceivers();
              final track = _stream?.getAudioTracks().firstOrNull;
              if (txs.isNotEmpty) {
                await txs.first.setDirection(rtc.TransceiverDirection.SendRecv);
                if (track != null) await txs.first.sender.replaceTrack(track);
              }
              final ans = await p.pc.createAnswer();
              await p.pc.setLocalDescription(ans);
              _send(from, 'answer', ans.sdp ?? '');
              await _flush(p);
            case 'answer':
              if (p != null &&
                  p.pc.signalingState ==
                      rtc.RTCSignalingState.RTCSignalingStateHaveLocalOffer) {
                await p.pc.setRemoteDescription(
                  rtc.RTCSessionDescription(d, 'answer'),
                );
                p.haveRemote = true;
                await _flush(p);
              }
            case 'ice':
              if (p == null) break;
              final c = jsonDecode(d);
              if (c is! Map) break;
              final ic = rtc.RTCIceCandidate(
                '${c['candidate'] ?? ''}',
                c['sdpMid'] as String?,
                (c['sdpMLineIndex'] as num?)?.toInt(),
              );
              if (p.haveRemote) {
                await p.pc.addCandidate(ic);
              } else {
                p.queue.add(ic);
              }
            case 'bye':
              _drop(from);
              notifyListeners();
          }
        } catch (_) {
          // a bad message is skipped
        }
      }
      if (_seen.length > 400) _seen = _seen.skip(_seen.length - 200).toSet();
    } finally {
      _working = false;
      if (_again) {
        _again = false;
        unawaited(_signals());
      }
    }
  }

  Future<void> _flush(_Peer p) async {
    for (final c in p.queue.toList()) {
      try {
        await p.pc.addCandidate(c);
      } catch (_) {}
    }
    p.queue.clear();
  }
}
