import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';

/// دفتر الملاحظات: where the notebooks live (js/notes.js Store and cloud).
/// A notebook is the website's own shape, so the cloud copy works both ways:
/// {id, title, ts, folder?, pages: [{id, bg, col, objs: [...], v}]}.
/// On the phone every notebook is one preference (isp_nt:n:{id}) and the
/// list of ids is isp_nt:idx. The cloud copy is noteBackup/{uid}/{id} =
/// {t, ts, pg, d} with d = 'z:' + base64(gzip(json)), private to the student.

final _rnd = math.Random();
String ntUid() =>
    DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
    List.generate(4, (_) => _rnd.nextInt(36).toRadixString(36)).join();

/// A deep copy that keeps the numbers as doubles in the points.
dynamic ntDeep(dynamic v) {
  if (v is Map) {
    return <String, dynamic>{
      for (final e in v.entries)
        if (!'${e.key}'.startsWith('_')) '${e.key}': ntDeep(e.value),
    };
  }
  if (v is List) return [for (final x in v) ntDeep(x)];
  return v;
}

/// Points as `List<List<double>>` and numbers as doubles, after JSON.
Map<String, dynamic> ntNormObj(Map o) {
  final out = ntDeep(o) as Map<String, dynamic>;
  final p = out['p'];
  if (out['t'] == 's') {
    out['p'] = <List<double>>[
      if (p is List)
        for (final q in p)
          if (q is List && q.length >= 2 && q[0] is num && q[1] is num)
            [
              (q[0] as num).toDouble(),
              (q[1] as num).toDouble(),
              q.length > 2 && q[2] is num ? (q[2] as num).toDouble() : 0.5,
            ],
    ];
  }
  for (final k in ['x', 'y', 'w', 'h', 'sz']) {
    if (out[k] is num) out[k] = (out[k] as num).toDouble();
  }
  return out;
}

Map<String, dynamic> ntNewPage([String bg = 'ruled', String col = '#ffffff']) =>
    {'id': ntUid(), 'bg': bg, 'col': col, 'objs': <dynamic>[], 'v': null};

Map<String, dynamic>? ntNormNote(Object? v) {
  if (v is! Map) return null;
  final n = ntDeep(v) as Map<String, dynamic>;
  n.remove('th');
  final pages = <Map<String, dynamic>>[];
  if (n['pages'] is List) {
    for (final pg in n['pages'] as List) {
      if (pg is! Map) continue;
      final p = Map<String, dynamic>.from(pg);
      p['objs'] = <dynamic>[
        if (pg['objs'] is List)
          for (final o in pg['objs'] as List)
            if (o is Map && o['t'] is String) ntNormObj(o),
      ];
      p['bg'] ??= 'blank';
      p['col'] ??= '#ffffff';
      p['id'] ??= ntUid();
      pages.add(p);
    }
  }
  if (pages.isEmpty) pages.add(ntNewPage());
  n['pages'] = pages;
  n['id'] ??= ntUid();
  return n;
}

/// The packed cloud copy: gzip when it can, plain JSON as a fallback.
String ntPack(Map n) {
  final c = ntDeep(n) as Map;
  c.remove('th');
  final j = jsonEncode(c);
  try {
    return 'z:${base64Encode(GZipEncoder().encodeBytes(utf8.encode(j)))}';
  } catch (_) {
    return 'j:$j';
  }
}

Map<String, dynamic>? ntUnpack(String d) {
  try {
    if (d.startsWith('j:')) return ntNormNote(jsonDecode(d.substring(2)));
    final raw = GZipDecoder().decodeBytes(base64Decode(d.substring(2)));
    return ntNormNote(jsonDecode(utf8.decode(raw)));
  } catch (_) {
    return null;
  }
}

class NoteStore {
  NoteStore._();
  static final instance = NoteStore._();
  static const _idx = 'isp_nt:idx', _pre = 'isp_nt:n:';
  static const maxCloud = 1400000, maxCloudNotes = 30;

  Future<List<Map<String, dynamic>>> all() async {
    final p = await SharedPreferences.getInstance();
    final out = <Map<String, dynamic>>[];
    for (final id in p.getStringList(_idx) ?? const <String>[]) {
      try {
        final n = ntNormNote(jsonDecode(p.getString('$_pre$id') ?? 'null'));
        if (n != null) out.add(n..['id'] = id);
      } catch (_) {}
    }
    return out;
  }

  Future<bool> put(Map n) async {
    try {
      final p = await SharedPreferences.getInstance();
      final id = '${n['id']}';
      final ok = await p.setString('$_pre$id', jsonEncode(ntDeep(n)));
      final ids = p.getStringList(_idx) ?? <String>[];
      if (!ids.contains(id)) await p.setStringList(_idx, [...ids, id]);
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<bool> del(String id) async {
    final p = await SharedPreferences.getInstance();
    await p.remove('$_pre$id');
    final ids = p.getStringList(_idx) ?? <String>[];
    return p.setStringList(_idx, [
      for (final x in ids)
        if (x != id) x,
    ]);
  }

  // ---------- the cloud copy ----------

  bool get cloudOk => Auth.instance.signedIn;

  /// 'ok' | 'big' | 'off' (not signed in) | 'fail'
  Future<String> cloudPut(Map n) async {
    if (!cloudOk) return 'off';
    try {
      final d = ntPack(n);
      if (d.length > maxCloud) return 'big';
      final t = '${n['title'] ?? ''}';
      final ok = await Auth.instance.putAs(
        'noteBackup/${Auth.instance.uid}/${n['id']}',
        {
          't': t.length > 60 ? t.substring(0, 60) : t,
          'ts': (n['ts'] as num?) ?? DateTime.now().millisecondsSinceEpoch,
          'pg': ((n['pages'] as List?)?.length ?? 1).clamp(1, 200),
          'd': d,
        },
      );
      return ok ? 'ok' : 'fail';
    } catch (_) {
      return 'fail';
    }
  }

  /// The list in the cloud (without unpacking), newest first. null: offline.
  Future<List<Map<String, dynamic>>?> cloudList() async {
    if (!cloudOk) return const [];
    try {
      final v = await Auth.instance.getAs('noteBackup/${Auth.instance.uid}');
      return [
        if (v is Map)
          for (final e in v.entries)
            if (e.value is Map)
              {
                'id': '${e.key}',
                't': '${(e.value as Map)['t'] ?? ''}',
                'ts': ((e.value as Map)['ts'] as num?)?.toInt() ?? 0,
                'pg': ((e.value as Map)['pg'] as num?)?.toInt() ?? 1,
                'd': '${(e.value as Map)['d'] ?? ''}',
              },
      ]..sort((a, b) => (b['ts'] as int).compareTo(a['ts'] as int));
    } catch (_) {
      return null;
    }
  }

  Future<bool> cloudDel(String id) async {
    if (!cloudOk) return false;
    return Auth.instance.putAs('noteBackup/${Auth.instance.uid}/$id', null);
  }
}

/// A small hand-made PDF with every page as a JPEG (js/notes.js buildPdf).
Uint8List ntBuildPdf(List<({int w, int h, Uint8List jpg})> imgs) {
  final out = BytesBuilder();
  final offs = <int, int>{};
  void add(Object x) =>
      out.add(x is String ? latin1.encode(x) : x as List<int>);
  final n = imgs.length, total = 3 + 3 * n;
  add('%PDF-1.4\n%âãÏÓ\n');
  offs[1] = out.length;
  add('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');
  offs[2] = out.length;
  add(
    '2 0 obj\n<< /Type /Pages /Count $n /Kids [${[for (var i = 0; i < n; i++) '${3 + 3 * i} 0 R'].join(' ')}] >>\nendobj\n',
  );
  for (var i = 0; i < n; i++) {
    final im = imgs[i];
    const w = 595;
    final h = math.max(40, (w * im.h / im.w).round());
    final po = 3 + 3 * i, co = po + 1, io = po + 2;
    offs[po] = out.length;
    add(
      '$po 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $w $h] /Resources << /XObject << /Im0 $io 0 R >> >> /Contents $co 0 R >>\nendobj\n',
    );
    final cs = 'q $w 0 0 $h 0 0 cm /Im0 Do Q';
    offs[co] = out.length;
    add(
      '$co 0 obj\n<< /Length ${cs.length} >>\nstream\n$cs\nendstream\nendobj\n',
    );
    offs[io] = out.length;
    add(
      '$io 0 obj\n<< /Type /XObject /Subtype /Image /Width ${im.w} /Height ${im.h} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${im.jpg.length} >>\nstream\n',
    );
    add(im.jpg);
    add('\nendstream\nendobj\n');
  }
  final xr = out.length;
  add(
    'xref\n0 $total\n0000000000 65535 f \n${[for (var k = 1; k < total; k++) '${offs[k].toString().padLeft(10, '0')} 00000 n \n'].join()}',
  );
  add('trailer\n<< /Size $total /Root 1 0 R >>\nstartxref\n$xr\n%%EOF');
  return out.toBytes();
}
