// اشرحلي على السبورة: the board the tutor plans (lib/data/board.dart) drawn
// step by step like a teacher writing: the words appear as if written, the
// bonds and boxes are drawn like a pen, and the phone's own voice reads each
// step. Pause, a step back or forward, 1x / 1.5x, the voice on or off; at the
// end the board as a picture to share, play it again, or ask about a step.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';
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

class BoardPage extends StatefulWidget {
  final String q, subject;
  final ({String type, String data})? image;

  /// A ready board (tests, or one opened again).
  final Board? board;

  /// Tests switch the voice off.
  final bool voice;
  const BoardPage({
    super.key,
    this.q = '',
    this.subject = '',
    this.image,
    this.board,
    this.voice = true,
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
  double t = 0, speed = 1, held = 0;
  bool playing = true, voiceOn = true, speaking = false;
  int spoken = -1;
  late final Ticker ticker = createTicker(_tick);
  Duration last = Duration.zero;
  final scroll = ScrollController();
  double viewH = 400;
  FlutterTts? tts;

  @override
  void initState() {
    super.initState();
    voiceOn = widget.voice;
    if (widget.board != null) {
      board = widget.board;
    } else {
      _load();
    }
    ticker.start();
  }

  @override
  void dispose() {
    ticker.dispose();
    scroll.dispose();
    _stopVoice();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      error = null;
      board = null;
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
      });
    } on BoardErr catch (e) {
      if (mounted) setState(() => error = e.msg);
    }
  }

  // ---------------- the voice
  void _say(String s) {
    _stopVoice();
    if (!voiceOn || s.isEmpty) return;
    () async {
      try {
        tts ??= FlutterTts();
        final v = tts!;
        v.setCompletionHandler(() => speaking = false);
        v.setCancelHandler(() => speaking = false);
        v.setErrorHandler((_) => speaking = false);
        await v.setLanguage('ar-SA');
        await v.setSpeechRate(kIsWeb ? speed : (speed > 1 ? .62 : .5));
        speaking = true;
        await v.speak(s);
      } catch (_) {
        speaking = false;
      }
    }();
  }

  void _stopVoice() {
    speaking = false;
    try {
      tts?.stop().catchError((_) => 0);
    } catch (_) {}
  }

  // ---------------- the clock
  void _tick(Duration now) {
    final dt = ((now - last).inMicroseconds / 1e6).clamp(0.0, .1);
    last = now;
    final l = lay;
    if (l == null || !playing || !mounted) return;
    final cur = l.stepAt(t);
    if (spoken != cur) {
      spoken = cur;
      held = 0;
      _say(board!.steps[cur].say);
    }
    var nt = t + dt * speed;
    // the voice still reading at the step's end: wait for it (up to 6 s)
    if (nt >= l.stepEnd[cur] && speaking && voiceOn && held < 6) {
      held += dt;
      nt = l.stepEnd[cur] - .001;
    }
    if (nt >= l.total) {
      nt = l.total;
      playing = false;
      _stopVoice();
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
    final target = (bottom - viewH * .7).clamp(
      0.0,
      scroll.position.maxScrollExtent,
    );
    final cur = scroll.offset;
    if ((target - cur).abs() > .5) scroll.jumpTo(cur + (target - cur) * .12);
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
          _stopVoice();
        } else {
          spoken = -1;
          t = l.stepStart[l.stepAt(t)];
        }
      }
    });
  }

  void _jump(int d) {
    final l = lay;
    if (l == null) return;
    final cur = l.stepAt(t);
    var to = cur + d;
    if (d < 0 && t - l.stepStart[cur] > 1.2) to = cur;
    if (to >= l.stepStart.length) {
      setState(() => t = l.total);
      _stopVoice();
      return;
    }
    to = to.clamp(0, l.stepStart.length - 1);
    setState(() {
      t = l.stepStart[to];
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
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.scale(s);
      c.drawRect(
        Rect.fromLTWH(0, 0, layW, l.height + 40),
        Paint()..color = Colors.white,
      );
      BoardPainter(l, l.total).paint(c, Size(layW, l.height));
      final tp = TextPainter(
        text: const TextSpan(
          text: 'أكاديمي · المعلم الذكي',
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: AppColors.green,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(c, Offset((layW - tp.width) / 2, l.height + 10));
      final img = await rec.endRecording().toImage(
        (layW * s).round(),
        ((l.height + 40) * s).round(),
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
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('ما كدرت أسوي الصورة')));
      }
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
                  backgroundColor: AppColors.greenLight,
                  child: Text(
                    '${k + 1}',
                    style: const TextStyle(
                      color: AppColors.green,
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
      if (it.t.isNotEmpty) it.t,
  ].join('\n');

  // ---------------- building
  @override
  Widget build(BuildContext context) {
    final b = board, l = lay;
    final cur = l == null ? 0 : l.stepAt(t);
    final done = l != null && t >= l.total;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'السبورة',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (widget.subject.isNotEmpty)
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.copperLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  widget.subject,
                  style: const TextStyle(
                    color: AppColors.copper,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          if (b != null)
            IconButton(
              key: const Key('board-voice'),
              tooltip: voiceOn ? 'اسكت الصوت' : 'شغل الصوت',
              icon: Icon(
                voiceOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              ),
              onPressed: () => setState(() {
                voiceOn = !voiceOn;
                if (!voiceOn) {
                  _stopVoice();
                } else {
                  spoken = -1;
                }
              }),
            ),
          if (b != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 14),
              child: Center(
                child: Text(
                  '${cur + 1}/${b.steps.length}',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: error != null
            ? _error()
            : b == null
            ? _loading()
            : Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: AppColors.border),
                        ),
                        clipBehavior: Clip.antiAlias,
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
                              child: CustomPaint(
                                key: const Key('board-canvas'),
                                size: Size(
                                  c.maxWidth,
                                  math.max(ll.height, c.maxHeight),
                                ),
                                painter: BoardPainter(ll, t),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  if (!done && l != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                      child: SizedBox(
                        height: 44,
                        child: Text(
                          b.steps[cur].say,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF4A433D),
                            fontSize: 13.5,
                            height: 1.55,
                          ),
                        ),
                      ),
                    ),
                  done ? _endBar() : _controls(),
                ],
              ),
      ),
    );
  }

  Widget _round(String key, IconData i, VoidCallback on, String tip) =>
      Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
        child: IconButton(
          key: Key(key),
          tooltip: tip,
          onPressed: on,
          icon: Icon(i, color: AppColors.text),
          iconSize: 26,
          padding: const EdgeInsets.all(10),
        ),
      );

  Widget _controls() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
    child: Row(
      children: [
        TextButton(
          key: const Key('board-speed'),
          style: TextButton.styleFrom(
            backgroundColor: AppColors.greenLight,
            foregroundColor: AppColors.green,
            minimumSize: const Size(52, 40),
          ),
          onPressed: () => setState(() {
            speed = speed == 1 ? 1.5 : 1;
            if (playing) spoken = -1;
          }),
          child: Text(
            speed == 1 ? '1x' : '1.5x',
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        const Spacer(),
        _round('board-prev', Icons.skip_next_rounded, () => _jump(-1), 'رجوع'),
        const SizedBox(width: 14),
        Material(
          color: AppColors.green,
          shape: const CircleBorder(),
          elevation: 3,
          child: IconButton(
            key: const Key('board-play'),
            tooltip: playing ? 'وقف' : 'كمل',
            onPressed: _toggle,
            iconSize: 32,
            padding: const EdgeInsets.all(14),
            icon: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 14),
        _round(
          'board-next',
          Icons.skip_previous_rounded,
          () => _jump(1),
          'الخطوة الجاية',
        ),
        const Spacer(),
      ],
    ),
  );

  Widget _endBar() {
    final b = board!;
    Widget small(String key, IconData i, String t, VoidCallback on) => Expanded(
      child: OutlinedButton.icon(
        key: Key(key),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.text,
          backgroundColor: Colors.white,
          side: const BorderSide(color: AppColors.border),
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: on,
        icon: Icon(i, size: 19),
        label: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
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
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: _askStep,
            icon: const Icon(Icons.help_outline_rounded),
            label: const Text(
              'ما فهمت خطوة؟ اسأل عنها',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            [
              'الشرح من المعلم الذكي، تأكد من ملزمتك',
              if (b.left != null) 'باقيلك اليوم ${b.left}',
            ].join(' · '),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF9A8F85), fontSize: 11.5),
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
          child: CircularProgressIndicator(strokeWidth: 3.5),
        ),
        const SizedBox(height: 16),
        const Text(
          'المعلم يجهز السبورة…',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 4),
        Text(
          'ثواني وتبدي الشرح',
          style: TextStyle(color: AppColors.muted.withValues(alpha: .9)),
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
        ],
      ),
    ),
  );
}

// ---------------- drawing ----------------

class BoardPainter extends CustomPainter {
  final BoardLayout l;
  final double t;
  BoardPainter(this.l, this.t);

  static double _p(double t, double a, double d) =>
      d <= 0 ? (t >= a ? 1 : 0) : ((t - a) / d).clamp(0.0, 1.0);

  Paint _pen(Color c, [double w = 2.6]) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _partial(Canvas c, Path path, double f, Paint p) {
    if (f <= 0) return;
    if (f >= 1) return c.drawPath(path, p);
    for (final m in path.computeMetrics()) {
      c.drawPath(m.extractPath(0, m.length * f), p);
    }
  }

  @override
  void paint(Canvas c, Size size) {
    // dots like a notebook
    final dot = Paint()..color = const Color(0xFFEDE8E0);
    for (var y = 9.0; y < size.height; y += 18) {
      for (var x = 9.0; x < size.width; x += 18) {
        c.drawCircle(Offset(x, y), 1, dot);
      }
    }
    for (final p in l.items) {
      if (t < p.start) continue;
      final it = p.item;
      if (p.arrowFrom != null) _arrow(c, p, _p(t, p.start, p.arrowDur));
      final f = _p(t, p.writeStart, p.dur);
      switch (it.k) {
        case 'grid':
          _grid(c, p, f);
        case 'table':
          _table(c, p, f);
        default:
          _text(c, p, f);
      }
      if (p.circleDur > 0) {
        _circle(c, p, _p(t, p.writeStart + p.dur, p.circleDur));
      }
    }
  }

  Offset _textOrigin(Placed p) => switch (p.item.k) {
    'box' => p.rect.topLeft + const Offset(14, 12),
    'tip' => p.rect.topLeft + const Offset(2, 32),
    _ => p.rect.topLeft,
  };

  /// The written part of a text, line by line, from the start of reading.
  void _reveal(Canvas c, TextPainter tp, Offset o, double f) {
    if (f <= 0) return;
    if (f >= 1) return tp.paint(c, o);
    final lines = tp.computeLineMetrics();
    final total = lines.fold(0.0, (a, m) => a + m.width);
    var left = total * f;
    final rtl = tp.textDirection == TextDirection.rtl;
    for (final m in lines) {
      if (left <= 0) break;
      final w = math.min(m.width, left);
      left -= w;
      final top = o.dy + m.baseline - m.ascent - 4;
      final h = m.ascent + m.descent + 8;
      final r = rtl
          ? Rect.fromLTWH(o.dx + m.left + m.width - w, top, w + 2, h)
          : Rect.fromLTWH(o.dx + m.left - 2, top, w + 2, h);
      c.save();
      c.clipRect(r);
      tp.paint(c, o);
      c.restore();
    }
  }

  void _text(Canvas c, Placed p, double f) {
    final it = p.item, tp = p.tp!;
    var tf = f;
    if (it.k == 'box') {
      final ff = _p(f, 0, .6 / (p.dur));
      final r = RRect.fromRectAndRadius(p.rect, const Radius.circular(10));
      final path = Path()..addRRect(r);
      _partial(c, path, ff, _pen(bGreen, 2.6));
      tf = ((f * p.dur - .6) / (p.dur - .6)).clamp(0.0, 1.0);
    } else if (it.k == 'tip') {
      final cf = _p(f, 0, .3 / p.dur);
      final chip = TextPainter(
        text: const TextSpan(
          text: 'وزاري',
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: AppColors.copper,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      final w = chip.width + 22;
      final r = Rect.fromLTWH(p.rect.right - w, p.rect.top, w, 26);
      c.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(13)),
        Paint()..color = AppColors.copperLight.withValues(alpha: cf),
      );
      if (cf > .5) chip.paint(c, Offset(r.left + 11, r.top + 4));
      tf = ((f * p.dur - .3) / (p.dur - .3)).clamp(0.0, 1.0);
    } else if (it.k == 'title') {
      tf = ((f * p.dur) / (p.dur - .5)).clamp(0.0, 1.0);
    }
    final o = _textOrigin(p);
    _reveal(c, tp, o, tf);
    if (it.k == 'title') {
      final uf = ((f * p.dur - (p.dur - .5)) / .5).clamp(0.0, 1.0);
      final lines = tp.computeLineMetrics();
      if (lines.isNotEmpty && uf > 0) {
        final m = lines.last;
        final y = o.dy + m.baseline + 8;
        final x0 = o.dx + m.left + m.width, x1 = o.dx + m.left;
        final path = Path()
          ..moveTo(x0, y)
          ..quadraticBezierTo((x0 + x1) / 2, y + 4, x1, y + 1);
        _partial(c, path, uf, _pen(bBlue, 2.2));
      }
    }
  }

  Offset _cellC(Placed p, int r, int col) => Offset(
    p.rect.left + (col + .5) * p.cell,
    p.rect.top + (r + .5) * p.cell * 1.25,
  );

  void _grid(Canvas c, Placed p, double f) {
    final toks = gridTokens(p.item.grid);
    final n = toks.length;
    final shown = f * n;
    final pen = _pen(p.item.color, 2.4);
    final cw = p.cell, chh = p.cell * 1.25;
    for (var i = 0; i < n; i++) {
      final part = (shown - i).clamp(0.0, 1.0);
      if (part <= 0) break;
      final (r, col, s) = toks[i];
      final ctr = _cellC(p, r, col);
      Path? path;
      switch (s) {
        case '-':
          path = Path()
            ..moveTo(ctr.dx - cw * .45, ctr.dy)
            ..lineTo(ctr.dx + cw * .45, ctr.dy);
        case '=':
          path = Path()
            ..moveTo(ctr.dx - cw * .45, ctr.dy - 3)
            ..lineTo(ctr.dx + cw * .45, ctr.dy - 3)
            ..moveTo(ctr.dx - cw * .45, ctr.dy + 3)
            ..lineTo(ctr.dx + cw * .45, ctr.dy + 3);
        case '|':
          path = Path()
            ..moveTo(ctr.dx, ctr.dy - chh * .42)
            ..lineTo(ctr.dx, ctr.dy + chh * .42);
        case '‖' || '"':
          path = Path()
            ..moveTo(ctr.dx - 3.5, ctr.dy - chh * .42)
            ..lineTo(ctr.dx - 3.5, ctr.dy + chh * .42)
            ..moveTo(ctr.dx + 3.5, ctr.dy - chh * .42)
            ..lineTo(ctr.dx + 3.5, ctr.dy + chh * .42);
        case '/' || '\\':
          final d = s == '/' ? 1 : -1;
          path = Path()
            ..moveTo(ctr.dx - cw * .4 * d, ctr.dy + chh * .4)
            ..lineTo(ctr.dx + cw * .4 * d, ctr.dy - chh * .4);
      }
      if (path != null) {
        _partial(c, path, part, pen);
      } else {
        final tp = TextPainter(
          text: TextSpan(
            text: s,
            style: TextStyle(
              fontFamily: boardFont,
              fontSize: cw * .92,
              height: 1,
              color: p.item.color.withValues(alpha: part),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(c, ctr - Offset(tp.width / 2, tp.height / 2));
      }
    }
  }

  void _table(Canvas c, Placed p, double f) {
    final rows = p.rowH.length;
    if (rows == 0) return;
    final ncol = p.cells.length ~/ rows;
    final ff = _p(f, 0, .5 / p.dur);
    final pen = _pen(p.item.color.withValues(alpha: .85), 1.8);
    final r = p.rect;
    // the head row's tint
    c.drawRect(
      Rect.fromLTWH(r.left, r.top, r.width, p.rowH[0]),
      Paint()..color = bBlue.withValues(alpha: .06 * ff),
    );
    final path = Path()..addRect(r);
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
    _partial(c, path, ff, pen);
    final cf = ((f * p.dur - .5) / (p.dur - .5)).clamp(0.0, 1.0);
    final shown = cf * p.cells.length;
    y = r.top;
    for (var i = 0; i < rows; i++) {
      for (var j = 0; j < ncol; j++) {
        final k = i * ncol + j;
        final part = (shown - k).clamp(0.0, 1.0);
        if (part <= 0) continue;
        final tp = p.cells[k];
        // the first column on the right, as Arabic reads
        final x = r.right - (j + 1) * p.cell;
        final o = Offset(
          x + (p.cell - tp.width) / 2,
          y + (p.rowH[i] - tp.height) / 2,
        );
        _reveal(c, tp, o, part);
      }
      y += p.rowH[i];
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
    final b = _bounds(p).inflate(9);
    final path = Path();
    const n = 48;
    for (var i = 0; i <= n; i++) {
      // a hand-drawn ring: starts top right, goes round a bit past the start
      final a = -math.pi / 4 - i / n * math.pi * 2.12;
      final pt = Offset(
        b.center.dx + math.cos(a) * b.width / 2,
        b.center.dy + math.sin(a) * b.height / 2,
      );
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    _partial(c, path, f, _pen(bRed, 2.8));
  }

  void _arrow(Canvas c, Placed p, double f) {
    final a = p.arrowFrom!;
    final s = Offset(a.center.dx + a.width * .1, a.bottom + 2);
    final e = Offset(math.min(p.rect.right - 30, s.dx + 70), p.rect.top - 2);
    final path = Path()
      ..moveTo(s.dx, s.dy)
      ..quadraticBezierTo(s.dx + 4, e.dy, e.dx, e.dy);
    final pen = _pen(bRed, 2.6);
    _partial(c, path, f, pen);
    if (f >= 1) {
      final dir = (e - Offset(s.dx + 4, e.dy));
      final ang = math.atan2(dir.dy, dir.dx);
      for (final d in [2.6, -2.6]) {
        c.drawLine(
          e,
          e - Offset(math.cos(ang + d / 6), math.sin(ang + d / 6)) * 10,
          pen,
        );
      }
    }
  }

  @override
  bool shouldRepaint(BoardPainter o) => o.t != t || o.l != l;
}
