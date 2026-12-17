import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import 'auth.dart';
import 'calls.dart';
import 'live.dart';

/// The voice of غرفة المشرفين (website js/modroom.js): every phone inside is
/// connected to every other one (WebRTC, audio only, a full mesh). Each
/// connection opens with an empty audio line; sitting on a seat just puts the
/// microphone on it (replaceTrack), so nothing is renegotiated. The smaller
/// uid sends the offer. Connection messages go through
/// modRoom/sig/{to}/{from}/{k} = {t: offer|answer|ice|bye, d, at, s}.
class MdrVoice extends ChangeNotifier {
  MdrVoice(this.uid, this.sid);
  final String uid;
  final int sid;

  final _pcs = <String, _Peer>{};
  rtc.MediaStream? stream;
  List<Map<String, dynamic>>? _ice;
  LiveNode? _sig;
  final _seen = <String>{};
  bool deaf = false, closed = false;
  Set<String> silenced = {};

  /// How loud each one is now (0..1), for the talking ring.
  final levels = <String, double>{};
  Timer? _statT;

  Future<void> start() async {
    _ice = await Calls.instance.iceServers();
    if (closed) return;
    final n = _sig = LiveNode('modRoom/sig/$uid');
    n.addListener(() => _signals(n.value));
    _statT = Timer.periodic(const Duration(milliseconds: 300), (_) => _stats());
  }

  /// How many connections are up, of the others inside.
  int get live => _pcs.values.where((p) => p.up).length;

  /// One connection per other member that is fresh.
  void members(Map m, List<String> fresh) {
    if (_ice == null || closed) return;
    final want = fresh.where((u) => u != uid).toSet();
    for (final u in want) {
      final s = (m[u] is Map ? (m[u] as Map)['s'] : null) as num?;
      final cur = _pcs[u];
      if (cur != null && cur.theirSid != s) _drop(u);
      if (!_pcs.containsKey(u)) _connect(u, s);
    }
    for (final u in [..._pcs.keys]) {
      if (!want.contains(u)) _drop(u);
    }
  }

  void _drop(String u) {
    final p = _pcs.remove(u);
    levels.remove(u);
    if (p == null) return;
    try {
      p.pc?.close();
    } catch (_) {}
    try {
      p.audio?.srcObject = null;
      p.audio?.dispose();
    } catch (_) {}
  }

  Future<void> _connect(String u, num? theirSid, {int tries = 0}) async {
    final p = _pcs[u] = _Peer(theirSid)..tries = tries;
    try {
      final pc = p.pc = await rtc.createPeerConnection({
        'iceServers': _ice,
        'bundlePolicy': 'max-bundle',
        'sdpSemantics': 'unified-plan',
      });
      if (_pcs[u] != p) {
        pc.close();
        return;
      }
      // the one who offers opens the audio line; the other takes the line
      // that came with the offer
      if (uid.compareTo(u) < 0) {
        final tx = await pc.addTransceiver(
          kind: rtc.RTCRtpMediaType.RTCRtpMediaTypeAudio,
          init: rtc.RTCRtpTransceiverInit(
            direction: rtc.TransceiverDirection.SendRecv,
          ),
        );
        _useLine(p, tx);
      }
      pc.onTrack = (ev) async {
        p.remote = ev.track;
        _applyMute(u, p);
        if (!kIsWeb) return;
        final s = ev.streams.isNotEmpty ? ev.streams.first : null;
        if (s == null) return;
        final r = p.audio ??= rtc.RTCVideoRenderer();
        try {
          await r.initialize();
        } catch (_) {}
        r.srcObject = s;
        _applyMute(u, p);
      };
      pc.onIceCandidate = (c) {
        if (c.candidate == null) return;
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
      pc.onConnectionState = (s) {
        if (_pcs[u] != p) return;
        p.up = s == rtc.RTCPeerConnectionState.RTCPeerConnectionStateConnected;
        if (s == rtc.RTCPeerConnectionState.RTCPeerConnectionStateFailed &&
            p.tries < 3) {
          // try again with a fresh connection, a few times
          final t = p.tries + 1;
          _drop(u);
          Timer(Duration(milliseconds: 1500 * t), () {
            if (!closed && !_pcs.containsKey(u)) {
              _connect(u, theirSid, tries: t);
            }
          });
        }
        notifyListeners();
      };
      if (uid.compareTo(u) < 0) {
        final offer = await pc.createOffer({});
        await pc.setLocalDescription(offer);
        _send(u, 'offer', offer.sdp ?? '');
      }
    } catch (e) {
      debugPrint('mdr connect $e');
    }
  }

  void _useLine(_Peer p, rtc.RTCRtpTransceiver tx) {
    p.sender = tx.sender;
    final tr = stream?.getAudioTracks().firstOrNull;
    if (tr != null) tx.sender.replaceTrack(tr).catchError((_) {});
  }

  String _key() {
    final r = math.Random();
    return DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
        List.generate(6, (_) => r.nextInt(36).toRadixString(36)).join();
  }

  void _send(String to, String t, String d) {
    if (closed) return;
    unawaited(
      Auth.instance.putAs('modRoom/sig/$to/$uid/${_key()}', {
        't': t,
        'd': d.length > 8000 ? d.substring(0, 8000) : d,
        'at': {'.sv': 'timestamp'},
        's': sid,
      }),
    );
  }

  Future<void> _signals(Object? box) async {
    if (closed || box is! Map) return;
    final list = <(String, String, Map)>[];
    for (final f in box.entries) {
      if (f.value is! Map) continue;
      for (final k in (f.value as Map).entries) {
        final key = '${f.key}/${k.key}';
        if (_seen.contains(key) || k.value is! Map) continue;
        list.add(('${f.key}', '${k.key}', k.value as Map));
      }
    }
    list.sort(
      (a, b) =>
          ((a.$3['at'] as num?) ?? 0).compareTo((b.$3['at'] as num?) ?? 0),
    );
    for (final (from, k, m) in list) {
      _seen.add('$from/$k');
      unawaited(Auth.instance.putAs('modRoom/sig/$uid/$from/$k', null));
      var p = _pcs[from];
      try {
        switch (m['t']) {
          case 'offer':
            if (p != null && p.theirSid != m['s']) {
              _drop(from);
              p = null;
            }
            if (p == null) {
              await _connect(from, m['s'] as num?);
              p = _pcs[from];
            }
            final pc = p?.pc;
            if (p == null || pc == null) continue;
            p.theirSid = m['s'] as num?;
            await pc.setRemoteDescription(
              rtc.RTCSessionDescription('${m['d']}', 'offer'),
            );
            p.haveRemote = true;
            if (p.sender == null) {
              final txs = await pc.getTransceivers();
              if (txs.isNotEmpty) {
                await txs.first.setDirection(rtc.TransceiverDirection.SendRecv);
                _useLine(p, txs.first);
              }
            }
            final ans = await pc.createAnswer({});
            await pc.setLocalDescription(ans);
            _send(from, 'answer', ans.sdp ?? '');
            _flush(p);
          case 'answer':
            final pc = p?.pc;
            if (p != null &&
                pc != null &&
                pc.signalingState ==
                    rtc.RTCSignalingState.RTCSignalingStateHaveLocalOffer) {
              await pc.setRemoteDescription(
                rtc.RTCSessionDescription('${m['d']}', 'answer'),
              );
              p.haveRemote = true;
              _flush(p);
            }
          case 'ice':
            if (p == null) continue;
            final c = jsonDecode('${m['d']}');
            if (c is! Map) continue;
            final cand = rtc.RTCIceCandidate(
              '${c['candidate']}',
              c['sdpMid'] as String?,
              (c['sdpMLineIndex'] as num?)?.toInt(),
            );
            if (p.haveRemote) {
              p.pc?.addCandidate(cand).catchError((_) {});
            } else {
              p.queue.add(cand);
            }
          case 'bye':
            _drop(from);
        }
      } catch (_) {
        // a bad message is skipped
      }
    }
    if (_seen.length > 400) {
      final keep = _seen.toList().sublist(_seen.length - 200);
      _seen
        ..clear()
        ..addAll(keep);
    }
  }

  void _flush(_Peer p) {
    final q = [...p.queue];
    p.queue.clear();
    for (final c in q) {
      p.pc?.addCandidate(c).catchError((_) {});
    }
  }

  // ------------------------------------------------------------- microphone
  /// Turns the microphone on and puts it on every line.
  Future<bool> micOn(bool muted) async {
    final s = stream ?? await Calls.instance.mic();
    if (s == null || closed) {
      if (closed) Calls.instance.stopStream(s);
      return false;
    }
    stream = s;
    final tr = s.getAudioTracks().firstOrNull;
    if (tr != null) tr.enabled = !muted;
    for (final p in _pcs.values) {
      p.sender?.replaceTrack(tr).catchError((_) {});
    }
    return true;
  }

  void micOff() {
    for (final p in _pcs.values) {
      p.sender?.replaceTrack(null).catchError((_) {});
    }
    Calls.instance.stopStream(stream);
    stream = null;
    levels.remove(uid);
  }

  void setMuted(bool m) {
    final tr = stream?.getAudioTracks().firstOrNull;
    if (tr != null) tr.enabled = !m;
  }

  /// Whom this phone doesn't play: everyone when deaf, and the muted or
  /// silenced ones.
  void setHeard({required bool deaf, required Set<String> off}) {
    this.deaf = deaf;
    silenced = off;
    for (final e in _pcs.entries) {
      _applyMute(e.key, e.value);
    }
  }

  void _applyMute(String u, _Peer p) {
    final off = deaf || silenced.contains(u);
    try {
      p.remote?.enabled = !off;
    } catch (_) {}
    try {
      p.audio?.muted = off;
    } catch (_) {}
  }

  Future<void> _stats() async {
    if (closed) return;
    var changed = false;
    for (final e in [..._pcs.entries]) {
      final pc = e.value.pc;
      if (pc == null || !e.value.up) continue;
      try {
        for (final r in await pc.getStats()) {
          final v = r.values;
          if (r.type == 'inbound-rtp' && v['kind'] == 'audio') {
            final l = (v['audioLevel'] as num?)?.toDouble() ?? 0;
            levels[e.key] = l;
            changed = true;
          }
          if (r.type == 'media-source' &&
              v['kind'] == 'audio' &&
              stream != null) {
            levels[uid] = (v['audioLevel'] as num?)?.toDouble() ?? 0;
          }
        }
      } catch (_) {}
    }
    if (changed) notifyListeners();
  }

  /// Talking now: loud enough on the line.
  bool talking(String u) => (levels[u] ?? 0) > .03;

  void close() {
    if (closed) return;
    for (final u in [..._pcs.keys]) {
      _send(u, 'bye', '');
      _drop(u);
    }
    closed = true;
    _statT?.cancel();
    _sig?.dispose();
    micOff();
  }
}

class _Peer {
  _Peer(this.theirSid);
  num? theirSid;
  rtc.RTCPeerConnection? pc;
  rtc.RTCRtpSender? sender;
  rtc.MediaStreamTrack? remote;
  rtc.RTCVideoRenderer? audio;
  bool haveRemote = false, up = false;
  int tries = 0;
  final queue = <rtc.RTCIceCandidate>[];
}
