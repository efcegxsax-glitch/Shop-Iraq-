import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import '../data/auth.dart';
import '../data/study_log.dart';
import '../widgets/common.dart';
import '../widgets/embed/g3d.dart';

/// المكالمة الصوتية: the student talks by voice with ست نور, a 3D teacher
/// (web/voice3d.html: an iframe on the web, a WebView on phones). The page
/// runs the call itself (Gemini Live); this screen asks the Worker for each
/// call's one-use token, gives it to the page, and tells the Worker how long
/// the call really was, so only those minutes count.
const voiceTeacher = 'ست نور';

/// Who made the parts of the character (web/voice3d/CREDITS.md).
const voiceCredits =
    'الشخصية مسوّاة ببرنامج MakeHuman (MPFB) من أدوات مجانية:\n'
    '• الشعر والنعال: Elvaerwyn (CC-BY)\n'
    '• القميص: EWS · التنورة: scsouza (أدوات MakeHuman، AGPL3)\n'
    '• النظارة: spamrakuen · الحواجب: Mindfront (CC0)\n'
    '• الجسم والوجه والعيون: فريق MakeHuman (CC0)\n'
    '• العرض: three.js و meshoptimizer (MIT)\n'
    'الصوت والحجي: Google Gemini.';
const _akadmy = 'https://efcegxsax-glitch.github.io/Asiacell-Iraq-/akadmy/';

/// The Worker, behind a seam for tests.
abstract class VoiceApi {
  Future<(int, Map)> post(Map<String, dynamic> body);
  Future<bool> askMic();
}

class _RealVoiceApi implements VoiceApi {
  @override
  Future<(int, Map)> post(Map<String, dynamic> body) =>
      Auth.instance.workerPost(body);

  @override
  Future<bool> askMic() async {
    // the web asks in the page itself; a phone asks the app first
    if (kIsWeb) return true;
    final r = AudioRecorder();
    try {
      return await r.hasPermission();
    } catch (_) {
      return false;
    } finally {
      r.dispose();
    }
  }
}

class VoicePage extends StatefulWidget {
  const VoicePage({super.key, this.api, this.view});

  @visibleForTesting
  final VoiceApi? api;

  /// For tests: what stands in for the 3D page.
  @visibleForTesting
  final Widget Function(G3dLink link, void Function(Map) onMsg)? view;

  @override
  State<VoicePage> createState() => VoicePageState();
}

@visibleForTesting
class VoicePageState extends State<VoicePage> {
  final link = G3dLink();
  late final VoiceApi api = widget.api ?? _RealVoiceApi();
  Widget? view;
  bool failed = false;

  /// The call that is on: its id and when it started.
  String? callId;
  DateTime? callAt;

  @override
  void initState() {
    super.initState();
    view = widget.view != null
        ? widget.view!(link, onMsg)
        : g3dView(
            src: kIsWeb ? 'voice3d.html' : '${_akadmy}voice3d.html',
            link: link,
            onMsg: onMsg,
            mic: true,
          );
  }

  @override
  void dispose() {
    // left while talking: count only the time it was on
    final id = callId, at = callAt;
    if (id != null && at != null) {
      api.post({
        'mode': 'voiceend',
        'id': id,
        'used': DateTime.now().difference(at).inSeconds,
      }).ignore();
    }
    super.dispose();
  }

  @visibleForTesting
  Future<void> onMsg(Map m) async {
    switch (m['t']) {
      case 'ok':
        await _info();
      case 'fail':
        if (mounted) setState(() => failed = true);
      case 'start':
        await _start();
      case 'end':
        final id = '${m['id'] ?? ''}';
        if (id.isEmpty || id != callId) return;
        callId = null;
        callAt = null;
        final used = m['used'] is num ? (m['used'] as num).round() : 0;
        try {
          await api.post({'mode': 'voiceend', 'id': id, 'used': used});
        } catch (_) {}
      case 'text':
        if (mounted) Navigator.of(context).maybePop();
    }
  }

  Future<void> _info() async {
    try {
      final (code, j) = await api.post({'mode': 'voiceleft'});
      if (code != 200) return;
      link.send({
        't': 'info',
        'left': j['left'] is num ? j['left'] : 0,
        'on': j['on'] != false,
        'teacher': voiceTeacher,
      });
    } catch (_) {}
  }

  Future<void> _start() async {
    if (!await api.askMic()) {
      link.send({'t': 'fail', 'e': 'mic'});
      return;
    }
    try {
      final (code, j) = await api.post({
        'mode': 'voicestart',
        'sub': StudyLog.instance.subject,
        'teacher': voiceTeacher,
      });
      if (code != 200 || j['token'] is! String) {
        final e = '${j['error'] ?? ''}';
        link.send({
          't': 'fail',
          'e': code == 401
              ? 'signin'
              : e == 'limit' || e == 'off'
              ? e
              : 'server',
        });
        return;
      }
      callId = '${j['id']}';
      callAt = DateTime.now();
      link.send({
        't': 'token',
        'token': j['token'],
        'model': j['model'],
        'sec': j['sec'],
        'id': j['id'],
      });
    } catch (e) {
      link.send({'t': 'fail', 'e': '$e'.contains('signin') ? 'signin' : 'net'});
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF154A2F),
    body: Stack(
      children: [
        Positioned.fill(
          child:
              view ??
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'المكالمة الصوتية تشتغل بالموبايل والموقع.',
                    key: Key('voice-none'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
              ),
        ),
        if (failed)
          const Positioned(
            left: 16,
            right: 16,
            bottom: 140,
            child: Text(
              'ما كدرت أحمّل الشخصية. تأكد من النت وارجع جرب.',
              key: Key('voice-fail'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white),
            ),
          ),
        PositionedDirectional(
          top: 0,
          end: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Material(
                color: Colors.black26,
                shape: const CircleBorder(),
                child: IconButton(
                  key: const Key('voice-credits'),
                  tooltip: 'حقوق الشخصية',
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('حقوق الشخصية'),
                      content: const SingleChildScrollView(
                        child: Text(
                          voiceCredits,
                          key: Key('voice-credits-text'),
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(c).pop(),
                          child: const Text('تمام'),
                        ),
                      ],
                    ),
                  ),
                  icon: const Icon(
                    Icons.info_outline_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          top: 0,
          start: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Material(
                color: Colors.black26,
                shape: const CircleBorder(),
                child: IconButton(
                  key: const Key('voice-back'),
                  tooltip: 'رجوع',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The card on المعلم الذكي that opens the call.
class VoiceCallCard extends StatelessWidget {
  const VoiceCallCard({super.key});

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFF154A2F),
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      key: const Key('voice-call-card'),
      borderRadius: BorderRadius.circular(18),
      onTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const VoicePage())),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF2FB36B),
              ),
              child: const Icon(Icons.call_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FullText(
                    'احجي ويا $voiceTeacher 🎙️',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'مكالمة صوتية بالعراقي، تشرحلك وتسمعك مثل التلفون',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_left_rounded, color: Colors.white70),
          ],
        ),
      ),
    ),
  );
}
