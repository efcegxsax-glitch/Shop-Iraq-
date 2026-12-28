// اشرحلي على السبورة: the explanation the tutor's server plans (tutor-worker
// src/board.js, mode 'board') and how the app lays it out and times it. The
// server only says what each step writes and says; here every item gets its
// place on the board, top to bottom, centred, and its moment on the timeline.
// Each step's line is read by Gemini's voice (mode 'boardvoice', the same
// voice as المكالمة الصوتية), fetched here as 16-bit PCM and made a WAV.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;

import 'auth.dart';

const boardFont = 'Marhey';
const bInk = Color(0xFF25215E),
    bBlue = Color(0xFF3442B0),
    bPurple = Color(0xFF5B4BC4),
    bSoft = Color(0xFFEEEBFB),
    bRed = Color(0xFFD63842),
    bGreen = Color(0xFF1D7A4C);

class BoardItem {
  final String k, t;
  final String? c;
  final List<List<String>> rows;
  final List<String> grid, parts;
  final bool circle, arrow;
  const BoardItem({
    required this.k,
    this.t = '',
    this.c,
    this.rows = const [],
    this.grid = const [],
    this.parts = const [],
    this.circle = false,
    this.arrow = false,
  });

  static const kinds = [
    'title',
    'text',
    'eq',
    'box',
    'tip',
    'table',
    'grid',
    'flow',
  ];

  static BoardItem? parse(Object? v) {
    if (v is! Map || !kinds.contains(v['k'])) return null;
    final k = '${v['k']}';
    final rows = <List<String>>[
      if (v['rows'] is List)
        for (final r in v['rows'] as List)
          if (r is List) [for (final c in r) '${c ?? ''}'],
    ];
    final grid = <String>[
      if (v['grid'] is List)
        for (final l in v['grid'] as List) '$l',
    ];
    final parts = <String>[
      if (v['parts'] is List)
        for (final l in v['parts'] as List)
          if ('$l'.trim().isNotEmpty) '$l'.trim(),
    ];
    final t = '${v['t'] ?? ''}'.trim();
    if (k == 'table' && rows.isEmpty) return null;
    if (k == 'grid' && grid.isEmpty) return null;
    if (k == 'flow' && parts.length < 2) return null;
    if (!const ['table', 'grid', 'flow'].contains(k) && t.isEmpty) return null;
    return BoardItem(
      k: k,
      t: t,
      c: v['c'] is String ? v['c'] as String : null,
      rows: rows,
      grid: grid,
      parts: parts,
      circle: v['circle'] == true,
      arrow: v['arrow'] == true,
    );
  }

  Color get color => switch (c) {
    'blue' => bBlue,
    'red' => bRed,
    'green' => bGreen,
    'ink' => bInk,
    _ => k == 'tip' ? bRed : bInk,
  };
}

class BoardStep {
  final String say;
  final List<BoardItem> items;

  /// The server's signature of [say], sent back to have it read aloud.
  final String? sig;
  const BoardStep(this.say, this.items, [this.sig]);
}

class Board {
  final String title;
  final List<BoardStep> steps;
  final int? left, limit;

  /// For its voice: the server keeps the lines a day under this id.
  final String? id;
  const Board(this.title, this.steps, {this.left, this.limit, this.id});

  static Board? parse(Object? v) {
    if (v is! Map || v['steps'] is! List) return null;
    final steps = <BoardStep>[];
    for (final s in v['steps'] as List) {
      if (s is! Map) continue;
      final items = [
        if (s['items'] is List)
          for (final x in s['items'] as List) ?BoardItem.parse(x),
      ];
      if (items.isEmpty && '${s['say'] ?? ''}'.trim().isEmpty) continue;
      final sig = s['v'];
      steps.add(
        BoardStep(
          '${s['say'] ?? ''}'.trim(),
          items,
          sig is String && RegExp(r'^[0-9a-f]{32}$').hasMatch(sig) ? sig : null,
        ),
      );
    }
    if (!steps.any((s) => s.items.isNotEmpty)) return null;
    final t = '${v['title'] ?? ''}'.trim();
    return Board(
      t.isEmpty ? 'شرح على السبورة' : t,
      steps,
      left: v['left'] is num ? (v['left'] as num).toInt() : null,
      limit: v['limit'] is num ? (v['limit'] as num).toInt() : null,
      id: v['id'] is String && RegExp(r'^[a-z0-9]{8,24}$').hasMatch(v['id'])
          ? v['id'] as String
          : null,
    );
  }
}

class BoardErr implements Exception {
  final String msg;
  BoardErr(this.msg);
}

String boardErrorText(int status, String code, int? limit) => switch (status) {
  429 when code == 'limit' =>
    'خلصت شروحات السبورة اليوم${limit != null ? ' ($limit)' : ''}. ترجعلك باجر، وويا الاشتراك المميز تصير أكثر.',
  429 => 'شوية شوية، جرب بعد دقيقة.',
  403 => 'السبورة موقوفة هسه من الإدارة.',
  401 => 'سجّل دخولك حتى تستخدم السبورة.',
  400 => 'اكتب السؤال أو صوّره أول.',
  _ => 'ما كدرت أجهز الشرح، جرب مرة ثانية.',
};

/// Asks the tutor's server for a board.
Future<Board> fetchBoard({
  required String q,
  String subject = '',
  ({String type, String data})? image,
  http.Client? client,
}) async {
  final url = await Auth.instance.tutorUrl();
  final token = await Auth.instance.token();
  if (url.isEmpty) throw BoardErr('المعلم الذكي مو شغال هسه.');
  if (token == null) throw BoardErr(boardErrorText(401, '', null));
  final c = client ?? http.Client();
  final http.Response r;
  try {
    r = await c
        .post(
          Uri.parse(url),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'mode': 'board',
            'q': q.length > 1500 ? q.substring(0, 1500) : q,
            'subject': subject,
            if (image != null)
              'image': {'type': image.type, 'data': image.data},
          }),
        )
        .timeout(const Duration(seconds: 90));
  } catch (_) {
    throw BoardErr('تأكد من النت وجرب مرة ثانية.');
  }
  Object? data;
  try {
    data = jsonDecode(utf8.decode(r.bodyBytes));
  } catch (_) {}
  if (r.statusCode != 200) {
    final m = data is Map ? data : const {};
    throw BoardErr(
      boardErrorText(
        r.statusCode,
        '${m['error'] ?? ''}',
        m['limit'] is num ? (m['limit'] as num).toInt() : null,
      ),
    );
  }
  final b = Board.parse(data);
  if (b == null) throw BoardErr(boardErrorText(502, '', null));
  return b;
}

// ---------------- the voice ----------------

/// One step read aloud: a WAV and how long it is.
class BoardClip {
  final Uint8List wav;
  final double sec;
  const BoardClip(this.wav, this.sec);
}

/// Why there is no voice: 'limit' (the day's call minutes are used up),
/// 'off' (from the panel) or anything else (net, server).
class BoardVoiceErr implements Exception {
  final String code;
  BoardVoiceErr(this.code);
}

/// 16-bit mono PCM as a WAV file.
Uint8List wavFromPcm(List<Uint8List> parts, int rate) {
  final n = parts.fold(0, (a, p) => a + p.length);
  final b = BytesBuilder(copy: false);
  final h = ByteData(44);
  void str(int o, String s) {
    for (var i = 0; i < 4; i++) {
      h.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  h.setUint32(4, 36 + n, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  h.setUint32(16, 16, Endian.little);
  h.setUint16(20, 1, Endian.little);
  h.setUint16(22, 1, Endian.little);
  h.setUint32(24, rate, Endian.little);
  h.setUint32(28, rate * 2, Endian.little);
  h.setUint16(32, 2, Endian.little);
  h.setUint16(34, 16, Endian.little);
  str(36, 'data');
  h.setUint32(40, n, Endian.little);
  b.add(h.buffer.asUint8List());
  for (final p in parts) {
    b.add(p);
  }
  return b.toBytes();
}

/// The clip from a 'boardvoice' answer.
BoardClip? boardClipFrom(Object? j) {
  if (j is! Map || j['a'] is! List) return null;
  final rate = j['rate'] is num ? (j['rate'] as num).toInt() : 24000;
  if (rate < 8000 || rate > 48000) return null;
  final parts = <Uint8List>[];
  try {
    for (final a in j['a'] as List) {
      if (a is String) parts.add(base64Decode(a));
    }
  } catch (_) {
    return null;
  }
  final n = parts.fold(0, (a, p) => a + p.length);
  if (n < rate) return null; // less than half a second: nothing said
  return BoardClip(wavFromPcm(parts, rate), n / (rate * 2));
}

/// Asks the tutor's server to read step [k] of board [id].
Future<BoardClip> fetchBoardVoice(
  String id,
  int k,
  BoardStep st, {
  http.Client? client,
}) async {
  final url = await Auth.instance.tutorUrl();
  final token = await Auth.instance.token();
  if (url.isEmpty || token == null) throw BoardVoiceErr('signin');
  final c = client ?? http.Client();
  final http.Response r;
  try {
    r = await c
        .post(
          Uri.parse(url),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'mode': 'boardvoice',
            'id': id,
            'k': k,
            't': st.say,
            'v': st.sig,
          }),
        )
        .timeout(const Duration(seconds: 45));
  } catch (_) {
    throw BoardVoiceErr('net');
  }
  Object? j;
  try {
    j = jsonDecode(utf8.decode(r.bodyBytes));
  } catch (_) {}
  if (r.statusCode != 200) {
    throw BoardVoiceErr(j is Map ? '${j['error'] ?? r.statusCode}' : 'server');
  }
  final clip = boardClipFrom(j);
  if (clip == null) throw BoardVoiceErr('empty');
  return clip;
}

// ---------------- layout and timing ----------------

/// One item in its place: [rect] on the board, [start] and [dur] on the
/// timeline (seconds, at 1x), and what it needs to be drawn.
class Placed {
  final BoardItem item;
  final int step;
  final Rect rect;
  final double start, dur, arrowDur, circleDur;
  final TextPainter? tp;
  final List<TextPainter> cells;
  final Rect? arrowFrom;
  final double cell; // grid cell / table column width
  final List<double> rowH; // table rows; flow: each box's width
  Placed({
    required this.item,
    required this.step,
    required this.rect,
    required this.start,
    required this.dur,
    this.arrowDur = 0,
    this.circleDur = 0,
    this.tp,
    this.cells = const [],
    this.arrowFrom,
    this.cell = 0,
    this.rowH = const [],
  });
  double get end => start + arrowDur + dur + circleDur;
  double get writeStart => start + arrowDur;
}

class BoardLayout {
  final List<Placed> items;
  final List<double> stepStart, stepEnd;
  final double height;
  BoardLayout(this.items, this.stepStart, this.stepEnd, this.height);
  double get total => stepEnd.isEmpty ? 0 : stepEnd.last;
  int stepAt(double t) {
    for (var i = stepStart.length - 1; i >= 0; i--) {
      if (t >= stepStart[i]) return i;
    }
    return 0;
  }
}

/// How long saying [s] takes at 1x, about 13 letters a second.
double boardSayTime(String s) => s.isEmpty ? 0 : math.max(1.5, s.length / 13);

TextStyle boardStyle(
  BoardItem it,
  double size, {
  bool bold = false,
  Color? color,
}) => TextStyle(
  fontFamily: boardFont,
  fontFamilyFallback: const ['BoardSymbols', 'Tajawal'],
  fontSize: size,
  height: 1.5,
  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
  color: color ?? it.color,
);

double _fs(String k) => switch (k) {
  'title' => 28,
  'eq' => 20,
  'box' => 21,
  'tip' => 17,
  _ => 17,
};

bool _ltrText(String s) {
  final ar = RegExp(r'[\u0600-\u06FF]').allMatches(s).length;
  final la = RegExp(r'[A-Za-z0-9]').allMatches(s).length;
  return la > ar;
}

/// Grid tokens in reading order: (row, col, text) for atoms and bonds.
List<(int, int, String)> gridTokens(List<String> g) {
  final out = <(int, int, String)>[];
  for (var r = 0; r < g.length; r++) {
    final cs = g[r].runes.map(String.fromCharCode).toList();
    for (var c = 0; c < cs.length; c++) {
      final ch = cs[c];
      if (ch.trim().isEmpty) continue;
      // a lower-case letter after an atom belongs to it (Cl, Na, Br)
      if (RegExp(r'[a-z]').hasMatch(ch) &&
          out.isNotEmpty &&
          out.last.$1 == r &&
          out.last.$2 == c - 1 &&
          RegExp(r'^[A-Z]').hasMatch(out.last.$3)) {
        final l = out.removeLast();
        out.add((l.$1, l.$2, l.$3 + ch));
        continue;
      }
      out.add((r, c, ch));
    }
  }
  return out;
}

int gridCols(List<String> g) =>
    g.fold(0, (m, l) => math.max(m, l.runes.length));

BoardLayout layoutBoard(Board b, double width) {
  const pad = 22.0, gap = 14.0;
  final w = width - pad * 2;
  var y = 74.0; // under the buttons on top
  var t = 0.6;
  final out = <Placed>[];
  final ss = <double>[], se = <double>[];
  Rect? prev;
  for (var si = 0; si < b.steps.length; si++) {
    final st = b.steps[si];
    ss.add(t);
    var it0 = t + .25;
    for (final it in st.items) {
      final k = it.k;
      final arrow = it.arrow && prev != null ? .6 : 0.0;
      if (arrow > 0) y += 26;
      Rect rect;
      double dur;
      TextPainter? tp;
      var cells = <TextPainter>[];
      var cell = 0.0;
      var rowH = <double>[];
      if (k == 'grid') {
        final cols = math.max(1, gridCols(it.grid));
        cell = math.min(28.0, w / cols);
        final gw = cell * cols, gh = cell * 1.3 * it.grid.length;
        rect = Rect.fromLTWH(pad + (w - gw) / 2, y, gw, gh);
        dur = (gridTokens(it.grid).length * .2).clamp(1.0, 6.0);
      } else if (k == 'table') {
        final ncol = it.rows.fold(0, (m, r) => math.max(m, r.length));
        cell = w / math.max(1, ncol);
        for (var r = 0; r < it.rows.length; r++) {
          var h = 0.0;
          for (var c = 0; c < ncol; c++) {
            final txt = c < it.rows[r].length ? it.rows[r][c] : '';
            final p = TextPainter(
              text: TextSpan(
                text: txt,
                style: boardStyle(it, r == 0 ? 13 : 14, bold: r == 0),
              ),
              textDirection: _ltrText(txt)
                  ? TextDirection.ltr
                  : TextDirection.rtl,
              textAlign: TextAlign.center,
            )..layout(maxWidth: cell - 10);
            cells.add(p);
            h = math.max(h, p.height + 12);
          }
          rowH.add(h);
        }
        rect = Rect.fromLTWH(pad, y, w, rowH.fold(0.0, (a, b) => a + b));
        dur = (1.4 + cells.length * .4).clamp(2.0, 7.0);
      } else if (k == 'flow') {
        // boxes from the right, an arrow between each two
        const arrowW = 30.0;
        var size = 14.0;
        while (true) {
          cells = [
            for (final s in it.parts)
              TextPainter(
                text: TextSpan(text: s, style: boardStyle(it, size)),
                textDirection: _ltrText(s)
                    ? TextDirection.ltr
                    : TextDirection.rtl,
              )..layout(),
          ];
          rowH = [for (final p in cells) p.width + 22];
          final total =
              rowH.fold(0.0, (a, b) => a + b) + arrowW * (cells.length - 1);
          if (total <= w || size <= 10) {
            rect = Rect.fromLTWH(
              pad + math.max(0, (w - total) / 2),
              y,
              math.min(w, total),
              cells.first.height + 16,
            );
            break;
          }
          size -= 1;
        }
        dur = (it.parts.length * 1.4).clamp(2.0, 6.0);
      } else {
        final inner = k == 'box' ? w - 36 : w;
        final ltr = k == 'eq' || _ltrText(it.t);
        tp = TextPainter(
          text: TextSpan(
            text: it.t,
            style: boardStyle(
              it,
              _fs(k),
              bold: k == 'title' || k == 'box' || k == 'tip',
            ),
          ),
          textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
          textAlign: TextAlign.center,
        )..layout(minWidth: inner, maxWidth: inner);
        var h = tp.height;
        if (k == 'box') h += 30;
        if (k == 'tip') h += 34;
        if (k == 'title') h += 12;
        rect = Rect.fromLTWH(pad, y, w, h);
        dur = (it.t.length * (k == 'eq' ? .07 : .06)).clamp(.6, 3.6);
        if (k == 'box') dur += 1.4;
        if (k == 'tip') dur += .4;
        if (k == 'title') dur += .7;
      }
      final circle = it.circle ? 1.2 : 0.0;
      final p = Placed(
        item: it,
        step: si,
        rect: rect,
        start: it0,
        dur: dur,
        arrowDur: arrow,
        circleDur: circle,
        tp: tp,
        cells: cells,
        arrowFrom: arrow > 0 ? prev : null,
        cell: cell,
        rowH: rowH,
      );
      out.add(p);
      it0 = p.end + .3;
      y = rect.bottom + gap + (it.circle ? 10 : 0) + (k == 'title' ? 4 : 0);
      prev = rect;
    }
    final end = math.max(it0, ss[si] + boardSayTime(st.say)) + .4;
    se.add(end);
    t = end;
  }
  return BoardLayout(out, ss, se, y + 240);
}
