// اشرحلي على السبورة: the board the tutor plans (lib/data/board.dart) drawn
// step by step like a teacher writing: a small pen moves on the board and the
// words come out under it with a soft edge, the bonds and boxes are drawn as
// strokes, and Gemini's voice (the voice of المكالمة الصوتية) reads each
// step's line, its words lit as they are said. On top: the voice, 1x / 1.5x,
// pause, the steps (tap one to go to it) and close; at the end the board as a
// picture to share, play it again, or ask about a step.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/board.dart';
import '../data/mistakes.dart';
import '../widgets/common.dart';
import 'tutor_page.dart';

/// Opens the board for a question of دفتر الغلطات (its choices, the right
/// one, and its photo when it has one).
Future<void> boardForMistake(BuildContext context, Map it) async {
  final q = '${it['q'] ?? ''}'.trim();
  final String text;
  if (mkIsChoice(it)) {
    final ch = [for (final c in it['ch'] as List) '$c'];
    text =
        '$q\nالخيارات: ${[for (var i = 0; i < ch.length; i++) '${i < mkLetters.length ? mkLetters[i] : i + 1}) ${ch[i]}'].join('، ')}\nالجواب الصحيح: ${ch[it['a'] as int]}';
  } else {
    final a = '${it['ans'] ?? ''}'.trim();
    text = [q, if (a.isNotEmpty) 'الجواب: $a'].join('\n');
  }
  ({String type, String data})? img;
  if (it['img'] == true) {
    final v = await Mistakes.instance.image('${it['id']}');
    if (v != null && v.big.contains(',')) {
      final m = RegExp(r'^data:(image/[a-z]+);base64,').firstMatch(v.big);
      img = (type: m?.group(1) ?? 'image/jpeg', data: v.big.split(',')[1]);
    }
  }
  if (!context.mounted) return;
  final s = '${it['s'] ?? ''}'.trim();
  await BoardPage.open(context, q: text, subject: s, image: img);
}

/// What fetches and plays the steps' voice: Gemini through the tutor's
/// server and just_audio here; a stand-in in tests.
abstract class BoardVoice {
  Future<BoardClip> load(String id, int k, BoardStep st);
  Future<void> play(BoardClip c, double speed);
  Future<void> stop();
  Future<void> setSpeed(double s);
  bool get playing;
  void dispose();
}

class _GeminiVoice implements BoardVoice {
  AudioPlayer? _p;
  bool _on = false;
  int _n = 0;

  @override
  Future<BoardClip> load(String id, int k, BoardStep st) =>
      fetchBoardVoice(id, k, st);

  @override
  bool get playing => _on;

  @override
  Future<void> play(BoardClip c, double speed) async {
    final n = ++_n;
    _on = true;
    try {
      final p = _p ??= AudioPlayer()
        ..playerStateStream.listen((s) {
          if (s.processingState == ProcessingState.completed) _on = false;
        }, onError: (_) => _on = false);
      if (kIsWeb) {
        await p.setAudioSource(
          AudioSource.uri(Uri.dataFromBytes(c.wav, mimeType: 'audio/wav')),
        );
      } else {
        final dir = Directory('${(await getTemporaryDirectory()).path}/board');
        await dir.create(recursive: true);
        final f = File('${dir.path}/v${c.wav.length}_${c.wav.hashCode}.wav');
        if (!await f.exists()) await f.writeAsBytes(c.wav, flush: true);
        await p.setFilePath(f.path);
      }
      if (n != _n) return;
      await p.setSpeed(speed);
      p.play().catchError((_) => _on = false);
    } catch (_) {
      _on = false;
    }
  }

  @override
  Future<void> stop() async {
    _n++;
    _on = false;
    try {
      await _p?.stop();
    } catch (_) {}
  }

  @override
  Future<void> setSpeed(double s) async {
    try {
      await _p?.setSpeed(s);
    } catch (_) {}
  }

  @override
  void dispose() {
    _on = false;
    _p?.dispose();
    _p = null;
  }
}

/// Where the pen is, kept between frames so it glides from one stroke to the
/// next.
class BoardPen {
  Offset? at;
  bool writing = false;
}

class BoardPage extends StatefulWidget {
  final String q, subject;
  final ({String type, String data})? image;

  /// A ready board (tests, or one opened again).
  final Board? board;

  /// Tests switch the voice off, or give their own.
  final bool voice;
  @visibleForTesting
  final BoardVoice? voiceApi;
  const BoardPage({
    super.key,
    this.q = '',
    this.subject = '',
    this.image,
    this.board,
    this.voice = true,
    this.voiceApi,
  });

  /// Opens the board for a question.
  static Future<void> open(
    BuildContext context, {
    required String q,
    String subject = '',
    ({String type, String data})? image,
  }) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => BoardPage(q: q, subject: subject, image: image),
    ),
  );

  @override
  State<BoardPage> createState() => _BoardPageState();
}

class _BoardPageState extends State<BoardPage>
    with SingleTickerProviderStateMixin {
  Board? board;
  String? error;
  BoardLayout? lay;
  double layW = 0;
  double t = 0, speed = 1, held = 0, wait = 0, sayT = 0;
  bool playing = true, voiceOn = true;
  int spoken = -1;
  late final Ticker ticker = createTicker(_tick);
  Duration last = Duration.zero;
  final scroll = ScrollController();
  final pen = BoardPen();
  double viewH = 400;
  late final BoardVoice voice = widget.voiceApi ?? _GeminiVoice();

  /// Each step's voice once asked for (null: it has none).
  final clips = <int, BoardClip?>{};
  bool voiceGone = false;

  bool get _hasVoice =>
      (widget.voice || widget.voiceApi != null) &&
      board?.id != null &&
      !voiceGone;

  @override
  void initState() {
    super.initState();
    voiceOn = widget.voice || widget.voiceApi != null;
    if (widget.board != null) {
      board = widget.board;
      _prefetch();
    } else {
      _load();
    }
    ticker.start();
  }

  @override
  void dispose() {
    ticker.dispose();
    scroll.dispose();
    voice.stop();
    voice.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      error = null;
      board = null;
      lay = null;
    });
    try {
      final b = await fetchBoard(
        q: widget.q,
        subject: widget.subject,
        image: widget.image,
      );
      if (!mounted) return;
      setState(() {
        board = b;
        t = 0;
        spoken = -1;
        playing = true;
        clips.clear();
      });
      _prefetch();
    } on BoardErr catch (e) {
      if (mounted) setState(() => error = e.msg);
    }
  }

  // ---------------- the voice
  /// Asks for the steps' voice one after another, the first first.
  Future<void> _prefetch() async {
    final b = board;
    if (b == null || !_hasVoice) return;
    for (var k = 0; k < b.steps.length; k++) {
      if (!mounted || board != b) return;
      if (b.steps[k].say.isEmpty || b.steps[k].sig == null) {
        clips[k] = null;
        continue;
      }
      try {
        clips[k] = await voice.load(b.id!, k, b.steps[k]);
      } on BoardVoiceErr catch (e) {
        clips[k] = null;
        if (const ['limit', 'off', 'signin'].contains(e.code)) {
          voiceGone = true;
          _tell(
            e.code == 'limit'
                ? 'خلصت دقايق الصوت اليوم، الشرح يكمل بالكتابة.'
                : e.code == 'off'
                ? 'صوت السبورة موقوف هسه، الشرح يكمل بالكتابة.'
                : 'سجّل دخولك حتى يشتغل الصوت.',
          );
          if (mounted) setState(() {});
          return;
        }
        if (k == 0) _tell('ما كدرت أجيب الصوت، الشرح يكمل بالكتابة.');
      } catch (_) {
        clips[k] = null;
      }
      if (mounted) setState(() {});
    }
  }

  void _tell(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  void _sayStep(int k) {
    voice.stop();
    sayT = 0;
    final c = clips[k];
    if (voiceOn && c != null) voice.play(c, speed);
  }

  // ---------------- the clock
  void _tick(Duration now) {
    final dt = ((now - last).inMicroseconds / 1e6).clamp(0.0, .1);
    last = now;
    final l = lay;
    if (l == null || !playing || !mounted) return;
    final cur = l.stepAt(t);
    if (spoken != cur) {
      // the step's voice is still on its way: the pen waits (up to 15 s)
      if (voiceOn && _hasVoice && !clips.containsKey(cur) && wait < 15) {
        setState(() => wait += dt);
        return;
      }
      wait = 0;
      spoken = cur;
      held = 0;
      _sayStep(cur);
    }
    sayT += dt * speed;
    var nt = t + dt * speed;
    // the voice still reading at the step's end: wait for it (up to 30 s)
    if (nt >= l.stepEnd[cur] && voiceOn && voice.playing && held < 30) {
      held += dt;
      nt = l.stepEnd[cur] - .001;
    }
    if (nt >= l.total) {
      nt = l.total;
      playing = false;
      voice.stop();
      setState(() => t = nt);
      if (scroll.hasClients) {
        scroll.animateTo(
          scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
        );
      }
      return;
    }
    setState(() => t = nt);
    _follow();
  }

  void _follow() {
    final l = lay;
    if (l == null || !scroll.hasClients) return;
    var bottom = 0.0;
    for (final p in l.items) {
      if (p.start <= t) bottom = math.max(bottom, p.rect.bottom);
    }
    final target = (bottom - viewH * .62).clamp(
      0.0,
      scroll.position.maxScrollExtent,
    );
    final cur = scroll.offset;
    if ((target - cur).abs() > .5) scroll.jumpTo(cur + (target - cur) * .1);
  }

  void _toggle() {
    final l = lay;
    if (l == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (t >= l.total) {
        t = 0;
        spoken = -1;
        playing = true;
        if (scroll.hasClients) scroll.jumpTo(0);
      } else {
        playing = !playing;
        if (!playing) {
          voice.stop();
        } else {
          spoken = -1;
          t = l.stepStart[l.stepAt(t)];
        }
      }
    });
  }

  void _goTo(int k) {
    final l = lay;
    if (l == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      t = l.stepStart[k.clamp(0, l.stepStart.length - 1)];
      spoken = -1;
      playing = true;
    });
  }

  // ---------------- the end
  Future<void> _share() async {
    final l = lay, b = board;
    if (l == null || b == null) return;
    try {
      const s = 2.0;
      final h =
          l.items.fold(0.0, (m, p) => math.max(m, p.rect.bottom)) + 24 - 50;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.scale(s);
      c.drawRect(
        Rect.fromLTWH(0, 0, layW, h + 40),
        Paint()..color = Colors.white,
      );
      c.save();
      c.translate(0, -50);
      BoardPainter(l, l.total).paint(c, Size(layW, h + 50));
      c.restore();
      final tp = TextPainter(
        text: const TextSpan(
          text: 'أكاديمي · المعلم الذكي',
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: bPurple,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(c, Offset((layW - tp.width) / 2, h + 10));
      final img = await rec.endRecording().toImage(
        (layW * s).round(),
        ((h + 40) * s).round(),
      );
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              png.buffer.asUint8List(),
              mimeType: 'image/png',
              name: 'سبورة.png',
            ),
          ],
          fileNameOverrides: ['سبورة.png'],
          text: b.title,
        ),
      );
    } catch (_) {
      _tell('ما كدرت أسوي الصورة');
    }
  }

  Future<void> _askStep() async {
    final b = board;
    if (b == null) return;
    final i = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (bc) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'يا خطوة ما فهمتها؟',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
            for (var k = 0; k < b.steps.length; k++)
              ListTile(
                key: Key('board-ask-$k'),
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: bSoft,
                  child: Text(
                    '${k + 1}',
                    style: const TextStyle(
                      color: bPurple,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                title: Text(
                  b.steps[k].say.isEmpty
                      ? _stepText(b.steps[k])
                      : b.steps[k].say,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.pop(bc, k),
              ),
          ],
        ),
      ),
    );
    if (i == null || !mounted) return;
    final st = b.steps[i];
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TutorPage(
          initialText:
              'ما فهمت هاي الخطوة من شرح السبورة (${b.title}):\n${st.say}\n${_stepText(st)}\nاشرحها أبسط وبمثال.',
        ),
      ),
    );
  }

  String _stepText(BoardStep s) => [
    for (final it in s.items)
      if (it.t.isNotEmpty) it.t else ...it.parts,
  ].join('\n');

  // ---------------- building
  @override
  Widget build(BuildContext context) {
    final b = board, l = lay;
    final done = l != null && t >= l.total;
    return Scaffold(
      backgroundColor: Colors.white,
      body: error != null
          ? SafeArea(child: _error())
          : b == null
          ? SafeArea(child: _loading())
          : Stack(
              children: [
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      viewH = c.maxHeight;
                      if (lay == null || layW != c.maxWidth) {
                        layW = c.maxWidth;
                        lay = layoutBoard(b, layW);
                      }
                      final ll = lay!;
                      return SingleChildScrollView(
                        controller: scroll,
                        padding: EdgeInsets.only(
                          top: MediaQuery.paddingOf(context).top,
                        ),
                        child: CustomPaint(
                          key: const Key('board-canvas'),
                          size: Size(
                            c.maxWidth,
                            math.max(ll.height, c.maxHeight),
                          ),
                          painter: BoardPainter(ll, t, pen: pen),
                        ),
                      );
                    },
                  ),
                ),
                // a white fade under the buttons, and the buttons
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: IgnorePointer(
                    child: Container(
                      height: MediaQuery.paddingOf(context).top + 72,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [.7, 1],
                          colors: [Colors.white, Color(0x00FFFFFF)],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: SafeArea(bottom: false, child: _top()),
                ),
                if (l != null && !done)
                  Positioned(left: 0, right: 0, bottom: 0, child: _caption()),
                if (done)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: SafeArea(top: false, child: _endBar()),
                  ),
              ],
            ),
    );
  }

  Widget _ic(String key, String tip, VoidCallback on, Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 3),
    child: Material(
      color: const Color(0xFFF3F2F8),
      shape: const CircleBorder(),
      child: InkWell(
        key: Key(key),
        customBorder: const CircleBorder(),
        onTap: on,
        child: Tooltip(
          message: tip,
          child: SizedBox(width: 38, height: 38, child: Center(child: child)),
        ),
      ),
    ),
  );

  Widget _top() {
    final l = lay, b = board!;
    final cur = l == null ? 0 : l.stepAt(t);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          _ic(
            'board-voice',
            voiceOn ? 'اسكت الصوت' : 'شغل الصوت',
            () => setState(() {
              voiceOn = !voiceOn;
              if (!voiceOn) {
                voice.stop();
              } else {
                spoken = -1;
              }
            }),
            Icon(
              voiceOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              size: 19,
              color: bInk,
            ),
          ),
          _ic(
            'board-speed',
            'السرعة',
            () => setState(() {
              speed = speed == 1 ? 1.5 : 1;
              voice.setSpeed(speed);
            }),
            Text(
              speed == 1 ? '1x' : '1.5x',
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: bInk,
              ),
            ),
          ),
          _ic(
            'board-play',
            playing ? 'وقف' : 'كمل',
            _toggle,
            Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 21,
              color: bInk,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              textDirection: TextDirection.rtl,
              children: [
                for (var k = 0; k < b.steps.length; k++)
                  Expanded(
                    child: GestureDetector(
                      key: Key('board-step-$k'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _goTo(k),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 14,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: SizedBox(
                            height: 4,
                            child: LinearProgressIndicator(
                              value: l == null
                                  ? 0
                                  : k < cur
                                  ? 1
                                  : k > cur
                                  ? 0
                                  : ((t - l.stepStart[k]) /
                                            (l.stepEnd[k] - l.stepStart[k]))
                                        .clamp(0.0, 1.0),
                              backgroundColor: const Color(0xFFECEAF3),
                              color: bPurple,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _ic(
            'board-close',
            'سد',
            () => Navigator.of(context).maybePop(),
            const Icon(Icons.close_rounded, size: 20, color: bInk),
          ),
        ],
      ),
    );
  }

  /// The step's line under the board, its words lit as they are said.
  Widget _caption() {
    final l = lay!, b = board!;
    final cur = l.stepAt(t);
    final say = b.steps[cur].say;
    final words = say.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final clip = clips[cur];
    final dur = clip != null && voiceOn
        ? clip.sec
        : (l.stepEnd[cur] - l.stepStart[cur]) * .85;
    final lit = spoken == cur
        ? (sayT / math.max(.5, dur) * words.length).ceil()
        : 0;
    final waiting = wait > .3;
    return IgnorePointer(
      child: Container(
        padding: EdgeInsets.fromLTRB(
          26,
          46,
          26,
          18 + MediaQuery.paddingOf(context).bottom,
        ),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, .45],
            colors: [Color(0x00FFFFFF), Colors.white],
          ),
        ),
        child: waiting
            ? const Text(
                'المعلم يجهز الصوت…',
                key: Key('board-wait'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF8C88A8),
                ),
              )
            : Text.rich(
                key: const Key('board-say'),
                TextSpan(
                  children: [
                    for (var i = 0; i < words.length; i++)
                      TextSpan(
                        text: i == 0 ? words[i] : ' ${words[i]}',
                        style: TextStyle(
                          color: i < lit ? bInk : const Color(0xFFBDBACD),
                        ),
                      ),
                  ],
                ),
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                  height: 1.65,
                ),
              ),
      ),
    );
  }

  Widget _endBar() {
    final b = board!;
    Widget small(String key, IconData i, String t, VoidCallback on) => Expanded(
      child: TextButton.icon(
        key: Key(key),
        style: TextButton.styleFrom(
          foregroundColor: bInk,
          backgroundColor: const Color(0xFFF3F2F8),
          padding: const EdgeInsets.symmetric(vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        onPressed: on,
        icon: Icon(i, size: 18),
        label: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFECEAF3)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A25215E),
            blurRadius: 28,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              small(
                'board-share',
                Icons.ios_share_rounded,
                'شارك الصورة',
                _share,
              ),
              const SizedBox(width: 8),
              small('board-again', Icons.replay_rounded, 'أعد الشرح', _toggle),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('board-ask'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.green,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: _askStep,
            icon: const Icon(Icons.help_outline_rounded, size: 20),
            label: const Text(
              'ما فهمت خطوة؟ اسأل عنها',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            [
              'الشرح من المعلم الذكي، تأكد من ملزمتك',
              if (b.left != null) 'باقيلك اليوم ${b.left}',
            ].join(' · '),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF9C98B4), fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _loading() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 42,
          height: 42,
          child: CircularProgressIndicator(strokeWidth: 3.5, color: bPurple),
        ),
        const SizedBox(height: 16),
        const Text(
          'المعلم يجهز السبورة…',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 16,
            color: bInk,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'ثواني وتبدي الشرح',
          style: TextStyle(color: AppColors.muted.withValues(alpha: .9)),
        ),
        const SizedBox(height: 18),
        TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('رجوع'),
        ),
      ],
    ),
  );

  Widget _error() => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_rounded, size: 54, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(
            error!,
            key: const Key('board-error'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, height: 1.6),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _load, child: const Text('جرب مرة ثانية')),
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('رجوع'),
          ),
        ],
      ),
    ),
  );
}

// ---------------- drawing ----------------

class BoardPainter extends CustomPainter {
  final BoardLayout l;
  final double t;

  /// The pen; none for the shared picture.
  final BoardPen? pen;
  BoardPainter(this.l, this.t, {this.pen});

  /// Where the pen is writing in this frame, if it is.
  Offset? _at;

  // (a hair under 1 from rounding counts as done, or the pen would stay)
  static double _p(double t, double a, double d) {
    if (d <= 0) return t >= a ? 1 : 0;
    final v = ((t - a) / d).clamp(0.0, 1.0);
    return v > .9999 ? 1 : v;
  }

  Paint _stroke(Color c, [double w = 2]) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// [f] of [path] drawn; the pen sits at its end while it is drawn.
  void _partial(Canvas c, Path path, double f, Paint p) {
    if (f <= 0) return;
    if (f >= 1) return c.drawPath(path, p);
    final ms = path.computeMetrics().toList();
    final total = ms.fold(0.0, (a, m) => a + m.length);
    var left = total * f;
    for (final m in ms) {
      if (left <= 0) break;
      final d = math.min(m.length, left);
      c.drawPath(m.extractPath(0, d), p);
      if (left <= m.length) _at = m.getTangentForOffset(d)?.position;
      left -= d;
    }
  }

  @override
  void paint(Canvas c, Size size) {
    _at = null;
    // dots like squared paper
    final dot = Paint()..color = const Color(0xFFE6E4EE);
    for (var y = 9.0; y < size.height; y += 18) {
      for (var x = 9.0; x < size.width; x += 18) {
        c.drawCircle(Offset(x, y), 1, dot);
      }
    }
    Placed? next;
    for (final p in l.items) {
      if (t < p.start) {
        next ??= p;
        continue;
      }
      final it = p.item;
      if (p.arrowFrom != null) _arrow(c, p, _p(t, p.start, p.arrowDur));
      final f = _p(t, p.writeStart, p.dur);
      switch (it.k) {
        case 'grid':
          _grid(c, p, f);
        case 'table':
          _table(c, p, f);
        case 'flow':
          _flow(c, p, f);
        default:
          _text(c, p, f);
      }
      if (p.circleDur > 0) {
        _circle(c, p, _p(t, p.writeStart + p.dur, p.circleDur));
      }
    }
    final pn = pen;
    if (pn == null) return;
    // writing: on the stroke; between: glide to where the next one starts,
    // a little above the board; at the end: off to the side
    final Offset target;
    if (_at != null) {
      target = _at!;
    } else if (next != null) {
      target = _startOf(next) + const Offset(4, -10);
    } else {
      // all written: the pen is put away
      pn.at = null;
      pn.writing = false;
      return;
    }
    final from = pn.at ?? Offset(size.width + 40, target.dy + 120);
    pn.writing = _at != null;
    pn.at = pn.writing ? target : Offset.lerp(from, target, .16);
    _drawPen(c, pn.at!, pn.writing);
  }

  /// Where the pen starts an item: its first letter (on the right, for
  /// Arabic), or the start of its first stroke.
  Offset _startOf(Placed p) {
    final it = p.item;
    if (p.arrowFrom != null) {
      final a = p.arrowFrom!;
      return Offset(a.center.dx + 30, a.bottom + 4);
    }
    switch (it.k) {
      case 'grid':
        final toks = gridTokens(it.grid);
        return toks.isEmpty
            ? p.rect.topRight
            : _cellC(p, toks.first.$1, toks.first.$2);
      case 'table' || 'flow':
        return p.rect.topRight + const Offset(-6, 6);
      case 'box':
        return p.rect.topRight + const Offset(-14, 2);
      case 'tip':
        return p.rect.topCenter + const Offset(30, 12);
    }
    final tp = p.tp;
    if (tp == null) return p.rect.topRight;
    final o = _textOrigin(p);
    final ms = tp.computeLineMetrics();
    if (ms.isEmpty) return o;
    final m = ms.first;
    final rtl = tp.textDirection == TextDirection.rtl;
    return Offset(
      o.dx + m.left + (rtl ? m.width : 0),
      o.dy + m.baseline - m.ascent * .4,
    );
  }

  void _drawPen(Canvas c, Offset at, bool writing) {
    c.save();
    c.translate(at.dx, at.dy + (writing ? 0 : -4));
    if (writing) c.rotate(math.sin(t * 12) * .035);
    // the purple pill under the tip
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-12, 4, 26, 7),
        const Radius.circular(3.5),
      ),
      Paint()..color = bPurple.withValues(alpha: writing ? .85 : .5),
    );
    // its shadow
    c.drawPath(
      Path()
        ..moveTo(4, 2)
        ..lineTo(34, -36)
        ..lineTo(40, -32)
        ..lineTo(12, 4)
        ..close(),
      Paint()
        ..color = const Color(0x2225215E)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    // wood, graphite, body, eraser
    c.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(5, -12)
        ..lineTo(11, -8)
        ..close(),
      Paint()..color = const Color(0xFFF4D9B8),
    );
    c.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(2.2, -5.2)
        ..lineTo(4.8, -3.4)
        ..close(),
      Paint()..color = bInk,
    );
    final body = Path()
      ..moveTo(5, -12)
      ..lineTo(30, -48)
      ..lineTo(36, -44)
      ..lineTo(11, -8)
      ..close();
    c.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF8E80F0), Color(0xFF6E5DDB), Color(0xFF4A3BB0)],
        ).createShader(const Rect.fromLTWH(5, -48, 31, 40)),
    );
    c.drawPath(
      Path()
        ..moveTo(30, -48)
        ..lineTo(33, -52.5)
        ..quadraticBezierTo(36, -55, 39, -52.5)
        ..lineTo(39.5, -50)
        ..lineTo(36, -44)
        ..close(),
      Paint()..color = const Color(0xFFF7A9B8),
    );
    c.restore();
  }

  Offset _textOrigin(Placed p) => switch (p.item.k) {
    'box' => p.rect.topLeft + const Offset(18, 15),
    'tip' => p.rect.topLeft + const Offset(0, 34),
    _ => p.rect.topLeft,
  };

  /// The written part of a text, line by line from where reading starts,
  /// with a soft edge where the pen is.
  void _reveal(Canvas c, TextPainter tp, Offset o, double f, {double wig = 1}) {
    if (f <= 0) return;
    if (f >= 1) return tp.paint(c, o);
    final lines = tp.computeLineMetrics();
    final total = lines.fold(0.0, (a, m) => a + m.width);
    var left = total * f;
    final rtl = tp.textDirection == TextDirection.rtl;
    const soft = 14.0;
    for (final m in lines) {
      if (left <= 0) break;
      final w = math.min(m.width, left);
      final last = left <= m.width;
      left -= w;
      final top = o.dy + m.baseline - m.ascent - 6;
      final h = m.ascent + m.descent + 12;
      final full = Rect.fromLTWH(o.dx + m.left - 8, top, m.width + 16, h);
      if (!last) {
        c.save();
        c.clipRect(full);
        tp.paint(c, o);
        c.restore();
        continue;
      }
      // the edge: written up to x, fading out just past it
      final x = rtl ? o.dx + m.left + m.width - w : o.dx + m.left + w;
      c.saveLayer(full, Paint());
      tp.paint(c, o);
      final a = rtl ? x - soft : x + soft;
      c.drawRect(
        full,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
            Offset(rtl ? x : x, 0),
            Offset(a, 0),
            const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
          ),
      );
      c.restore();
      _at = Offset(
        x,
        o.dy +
            m.baseline -
            m.ascent * .4 +
            math.sin(t * 44) * m.ascent * .16 * wig,
      );
    }
  }

  void _text(Canvas c, Placed p, double f) {
    final it = p.item, tp = p.tp!;
    final d = p.dur;
    var tf = f;
    if (it.k == 'box') {
      // the frame, then the fill sweeping in, then the words
      final r = RRect.fromRectAndRadius(p.rect, const Radius.circular(12));
      final ff = _p(f * d, 0, .9);
      final sf = _p(f * d, .9, .5);
      if (sf > 0) {
        final e = Curves.easeOutCubic.transform(sf);
        c.save();
        c.clipRRect(r.deflate(4));
        c.drawRect(
          Rect.fromLTRB(
            p.rect.right - p.rect.width * e,
            p.rect.top,
            p.rect.right,
            p.rect.bottom,
          ),
          Paint()..color = bSoft,
        );
        c.restore();
      }
      _partial(
        c,
        Path()..addRRect(r),
        ff,
        _stroke(it.c == 'green' ? bGreen : bPurple, 2),
      );
      tf = _p(f * d, 1.4, d - 1.4);
    } else if (it.k == 'tip') {
      final cf = Curves.easeOut.transform(_p(f * d, 0, .4));
      final chip = TextPainter(
        text: const TextSpan(
          text: 'وزاري',
          style: TextStyle(
            fontFamily: boardFont,
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: bRed,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      final w = chip.width + 26;
      final r = Rect.fromLTWH(
        p.rect.center.dx - w / 2,
        p.rect.top + (1 - cf) * 6,
        w,
        26,
      );
      c.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(13)),
        Paint()..color = const Color(0xFFFDE8EA).withValues(alpha: cf),
      );
      if (cf > .4) {
        chip.paint(c, Offset(r.left + 13, r.top + (26 - chip.height) / 2));
      }
      tf = _p(f * d, .4, d - .4);
    } else if (it.k == 'title') {
      tf = _p(f * d, 0, d - .7);
    }
    final o = _textOrigin(p);
    _reveal(c, tp, o, tf, wig: it.k == 'title' ? 1.3 : 1);
    if (it.k == 'title') {
      final uf = _p(f * d, d - .7, .7);
      final lines = tp.computeLineMetrics();
      if (lines.isNotEmpty && uf > 0) {
        final m = lines.last;
        final y = o.dy + m.baseline + 10;
        final cx = o.dx + m.left + m.width / 2, hw = m.width * .42 + 10;
        final path = Path()
          ..moveTo(cx + hw, y)
          ..quadraticBezierTo(cx, y + 5, cx - hw, y + 1);
        _partial(c, path, uf, _stroke(bPurple, 3));
      }
    }
  }

  Offset _cellC(Placed p, int r, int col) => Offset(
    p.rect.left + (col + .5) * p.cell,
    p.rect.top + (r + .5) * p.cell * 1.3,
  );

  void _grid(Canvas c, Placed p, double f) {
    final toks = gridTokens(p.item.grid);
    final n = toks.length;
    final shown = f * n;
    final pen = _stroke(p.item.color, 2);
    final cw = p.cell, chh = p.cell * 1.3;
    for (var i = 0; i < n; i++) {
      final part = _p(shown - i, 0, 1);
      if (part <= 0) break;
      final (r, col, s) = toks[i];
      final ctr = _cellC(p, r, col);
      Path? path;
      switch (s) {
        case '-':
          path = Path()
            ..moveTo(ctr.dx - cw * .42, ctr.dy)
            ..lineTo(ctr.dx + cw * .42, ctr.dy);
        case '=':
          path = Path()
            ..moveTo(ctr.dx - cw * .42, ctr.dy - 3)
            ..lineTo(ctr.dx + cw * .42, ctr.dy - 3)
            ..moveTo(ctr.dx - cw * .42, ctr.dy + 3)
            ..lineTo(ctr.dx + cw * .42, ctr.dy + 3);
        case '|':
          path = Path()
            ..moveTo(ctr.dx, ctr.dy - chh * .4)
            ..lineTo(ctr.dx, ctr.dy + chh * .4);
        case '‖' || '"':
          path = Path()
            ..moveTo(ctr.dx - 3, ctr.dy - chh * .4)
            ..lineTo(ctr.dx - 3, ctr.dy + chh * .4)
            ..moveTo(ctr.dx + 3, ctr.dy - chh * .4)
            ..lineTo(ctr.dx + 3, ctr.dy + chh * .4);
        case '/' || '\\':
          final d = s == '/' ? 1 : -1;
          path = Path()
            ..moveTo(ctr.dx - cw * .38 * d, ctr.dy + chh * .38)
            ..lineTo(ctr.dx + cw * .38 * d, ctr.dy - chh * .38);
      }
      if (path != null) {
        _partial(c, path, part, pen);
      } else {
        final tp = TextPainter(
          text: TextSpan(
            text: s,
            style: TextStyle(
              fontFamily: boardFont,
              fontFamilyFallback: const ['BoardSymbols', 'Tajawal'],
              fontSize: cw * .86,
              height: 1,
              color: p.item.color,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final o = ctr - Offset(tp.width / 2, tp.height / 2);
        _reveal(c, tp, o, part, wig: .6);
      }
    }
  }

  void _table(Canvas c, Placed p, double f) {
    final rows = p.rowH.length;
    if (rows == 0) return;
    final ncol = p.cells.length ~/ rows;
    final d = p.dur;
    final ff = _p(f * d, 0, 1.2);
    final r = p.rect;
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(10));
    if (ff > 0) {
      c.save();
      c.clipRRect(rr);
      c.drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, p.rowH[0]),
        Paint()..color = bSoft.withValues(alpha: ff),
      );
      c.restore();
    }
    final path = Path()..addRRect(rr);
    var y = r.top;
    for (var i = 0; i < rows - 1; i++) {
      y += p.rowH[i];
      path
        ..moveTo(r.right, y)
        ..lineTo(r.left, y);
    }
    for (var j = 1; j < ncol; j++) {
      final x = r.right - j * p.cell;
      path
        ..moveTo(x, r.top)
        ..lineTo(x, r.bottom);
    }
    _partial(c, path, ff, _stroke(p.item.color, 1.6));
    final cf = _p(f * d, 1.2, d - 1.2);
    final shown = cf * p.cells.length;
    y = r.top;
    for (var i = 0; i < rows; i++) {
      for (var j = 0; j < ncol; j++) {
        final k = i * ncol + j;
        final part = _p(shown - k, 0, 1);
        if (part <= 0) continue;
        final tp = p.cells[k];
        // the first column on the right, as Arabic reads
        final x = r.right - (j + 1) * p.cell;
        final o = Offset(
          x + (p.cell - tp.width) / 2,
          y + (p.rowH[i] - tp.height) / 2,
        );
        _reveal(c, tp, o, part, wig: .6);
      }
      y += p.rowH[i];
    }
  }

  void _flow(Canvas c, Placed p, double f) {
    final n = p.cells.length;
    if (n == 0) return;
    const arrowW = 30.0;
    final each = 1 / n;
    var x = p.rect.right;
    final h = p.rect.height;
    final ink = _stroke(p.item.color, 1.6);
    for (var i = 0; i < n; i++) {
      final g = _p(f - i * each, 0, each);
      final bw = p.rowH[i];
      final box = Rect.fromLTWH(x - bw, p.rect.top, bw, h);
      if (g > 0) {
        _partial(
          c,
          Path()
            ..addRRect(RRect.fromRectAndRadius(box, const Radius.circular(10))),
          _p(g, 0, .4),
          ink,
        );
        final tp = p.cells[i];
        _reveal(
          c,
          tp,
          box.center - Offset(tp.width / 2, tp.height / 2),
          _p(g, .4, .45),
          wig: .6,
        );
        if (i < n - 1) {
          final ay = box.center.dy;
          final ax = box.left - 5, bx = box.left - arrowW + 5;
          _partial(
            c,
            Path()
              ..moveTo(ax, ay)
              ..lineTo(bx, ay)
              ..moveTo(bx + 7, ay - 6)
              ..lineTo(bx, ay)
              ..lineTo(bx + 7, ay + 6),
            _p(g, .85, .15),
            ink,
          );
        }
      }
      x -= bw + arrowW;
    }
  }

  Rect _bounds(Placed p) {
    final tp = p.tp;
    if (tp == null || p.item.k == 'box' || p.item.k == 'tip') return p.rect;
    final o = _textOrigin(p);
    Rect? u;
    for (final m in tp.computeLineMetrics()) {
      final r = Rect.fromLTWH(
        o.dx + m.left,
        o.dy + m.baseline - m.ascent,
        m.width,
        m.ascent + m.descent,
      );
      u = u == null ? r : u.expandToInclude(r);
    }
    return u ?? p.rect;
  }

  void _circle(Canvas c, Placed p, double f) {
    final b = _bounds(p).inflate(10);
    final path = Path();
    const n = 56;
    for (var i = 0; i <= n; i++) {
      // a hand-drawn ring: starts top right, goes round a bit past the start
      final a = -math.pi / 3 - i / n * math.pi * 2.1;
      final wob = 1 + math.sin(i / n * math.pi * 3) * .03;
      final pt = Offset(
        b.center.dx + math.cos(a) * b.width / 2 * wob,
        b.center.dy + math.sin(a) * b.height / 2 * wob,
      );
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    _partial(c, path, f, _stroke(bRed, 2.4));
  }

  void _arrow(Canvas c, Placed p, double f) {
    final a = p.arrowFrom!;
    final s = Offset(a.center.dx + 30, a.bottom + 4);
    final e = Offset(s.dx - 12, p.rect.top - 4);
    final path = Path()
      ..moveTo(s.dx, s.dy)
      ..quadraticBezierTo(s.dx + 2, (s.dy + e.dy) / 2, e.dx, e.dy);
    final pen = _stroke(bInk, 2);
    _partial(c, path, _p(f, 0, .8), pen);
    final hf = _p(f, .8, .2);
    if (hf > 0) {
      final head = Path()
        ..moveTo(e.dx + 9, e.dy - 3)
        ..lineTo(e.dx, e.dy)
        ..lineTo(e.dx + 1, e.dy - 9);
      _partial(c, head, hf, pen);
    }
  }

  @override
  bool shouldRepaint(BoardPainter o) => o.t != t || o.l != l;
}
