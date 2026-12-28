// اشرحلي على السبورة: the explanation the tutor's server plans (tutor-worker
// src/board.js, mode 'board') and how the app lays it out and times it. The
// server only says what each step writes and says; here every item gets its
// place on the board, top to bottom, and its moment on the timeline.
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;

import 'auth.dart';

const boardFont = 'Ruqaa';
const bBlue = Color(0xFF2456C9),
    bRed = Color(0xFFD9363E),
    bGreen = Color(0xFF16884A),
    bInk = Color(0xFF22201D);

class BoardItem {
  final String k, t;
  final String? c;
  final List<List<String>> rows;
  final List<String> grid;
  final bool circle, arrow;
  const BoardItem({
    required this.k,
    this.t = '',
    this.c,
    this.rows = const [],
    this.grid = const [],
    this.circle = false,
    this.arrow = false,
  });

  static const kinds = ['title', 'text', 'eq', 'box', 'tip', 'table', 'grid'];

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
    final t = '${v['t'] ?? ''}'.trim();
    if (k == 'table' && rows.isEmpty) return null;
    if (k == 'grid' && grid.isEmpty) return null;
    if (k != 'table' && k != 'grid' && t.isEmpty) return null;
    return BoardItem(
      k: k,
      t: t,
      c: v['c'] is String ? v['c'] as String : null,
      rows: rows,
      grid: grid,
      circle: v['circle'] == true,
      arrow: v['arrow'] == true,
    );
  }

  Color get color => switch (c) {
    'blue' => bBlue,
    'red' => bRed,
    'green' => bGreen,
    'ink' => bInk,
    _ => switch (k) {
      'title' || 'text' => bBlue,
      'box' => bGreen,
      'tip' => bRed,
      _ => bInk,
    },
  };
}

class BoardStep {
  final String say;
  final List<BoardItem> items;
  const BoardStep(this.say, this.items);
}

class Board {
  final String title;
  final List<BoardStep> steps;
  final int? left, limit;
  const Board(this.title, this.steps, {this.left, this.limit});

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
      steps.add(BoardStep('${s['say'] ?? ''}'.trim(), items));
    }
    if (!steps.any((s) => s.items.isNotEmpty)) return null;
    final t = '${v['title'] ?? ''}'.trim();
    return Board(
      t.isEmpty ? 'شرح على السبورة' : t,
      steps,
      left: v['left'] is num ? (v['left'] as num).toInt() : null,
      limit: v['limit'] is num ? (v['limit'] as num).toInt() : null,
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
  final List<double> rowH;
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

TextStyle boardStyle(BoardItem it, double size) => TextStyle(
  fontFamily: boardFont,
  fontFamilyFallback: const ['Tajawal'],
  fontSize: size,
  height: 1.45,
  color: it.color,
);

double _fs(String k) => switch (k) {
  'title' => 23,
  'eq' => 21,
  'box' => 22,
  'tip' => 19,
  _ => 20,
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
  const pad = 18.0, gap = 16.0;
  final w = width - pad * 2;
  var y = pad + 4;
  var t = 0.4;
  final out = <Placed>[];
  final ss = <double>[], se = <double>[];
  Rect? prev;
  for (var si = 0; si < b.steps.length; si++) {
    final st = b.steps[si];
    ss.add(t);
    var it0 = t + .2;
    for (final it in st.items) {
      final k = it.k;
      final arrow = it.arrow && prev != null ? .5 : 0.0;
      if (arrow > 0) y += 18;
      Rect rect;
      double dur;
      TextPainter? tp;
      var cells = <TextPainter>[];
      var cell = 0.0;
      var rowH = <double>[];
      if (k == 'grid') {
        final cols = math.max(1, gridCols(it.grid));
        cell = math.min(30.0, w / cols);
        final gw = cell * cols, gh = cell * 1.25 * it.grid.length;
        rect = Rect.fromLTWH(pad + (w - gw) / 2, y, gw, gh);
        dur = (gridTokens(it.grid).length * .12).clamp(.8, 4.0);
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
                style: boardStyle(
                  it,
                  16,
                ).copyWith(color: r == 0 ? bBlue : it.color),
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
        dur = (.5 + cells.length * .18).clamp(1.0, 4.0);
      } else {
        final inner = k == 'box' ? w - 28 : (k == 'tip' ? w - 4 : w);
        final ltr = k == 'eq' || _ltrText(it.t);
        tp = TextPainter(
          text: TextSpan(text: it.t, style: boardStyle(it, _fs(k))),
          textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
          textAlign: k == 'eq' || k == 'box'
              ? TextAlign.center
              : (ltr ? TextAlign.left : TextAlign.right),
        )..layout(minWidth: inner, maxWidth: inner);
        var h = tp.height;
        if (k == 'box') h += 24;
        if (k == 'tip') h += 34;
        if (k == 'title') h += 8;
        rect = Rect.fromLTWH(pad, y, w, h);
        dur = (it.t.length * (k == 'eq' ? .06 : .045)).clamp(.5, 3.0);
        if (k == 'box') dur += .6;
        if (k == 'tip') dur += .3;
        if (k == 'title') dur += .5;
      }
      final circle = it.circle ? .8 : 0.0;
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
      it0 = p.end + .15;
      y = rect.bottom + gap + (it.circle ? 8 : 0);
      prev = rect;
    }
    final end = math.max(it0, ss[si] + boardSayTime(st.say)) + .5;
    se.add(end);
    t = end;
  }
  return BoardLayout(out, ss, se, y + pad);
}
