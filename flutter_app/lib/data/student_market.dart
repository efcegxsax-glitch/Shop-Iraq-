import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ChangeNotifier;

import 'auth.dart';
import 'stages.dart';

const maxMarketPdf = 5 * 1024 * 1024;
const marketCovers = ['biology', 'physics', 'chemistry', 'planner'];

enum MarketKind {
  summary('ملخّصات', 'ملخّص'),
  notes('ملاحظات', 'ملاحظات'),
  design('تصاميم', 'تصميم');

  final String plural, label;
  const MarketKind(this.plural, this.label);
}

enum MarketStatus { approved, pending, rejected, withdrawn }

class MarketIssue implements Exception {
  final String message;
  const MarketIssue(this.message);
}

const _badResponse = MarketIssue('ردّ السوق ناقص، حدّث الصفحة وجرّب من جديد');
const marketUnavailable = MarketIssue('سوق الطلاب بعده ما تفعّل');

int _count(Object? value) => value is int && value >= 0 ? value : 0;
String _str(Object? value) => value is String ? value.trim() : '';
bool _validId(String s) => RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(s);

int? marketPrice(String input) {
  final s = input.trim().replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
    final c = m[0]!.codeUnitAt(0);
    return (c - (c >= 0x6f0 ? 0x6f0 : 0x660)).toString();
  });
  if (!RegExp(r'^\d{1,6}$').hasMatch(s)) return null;
  final amount = int.parse(s);
  return amount > 0 ? amount : null;
}

bool isMarketPdf(Uint8List bytes) =>
    bytes.length >= 5 &&
    bytes.length <= maxMarketPdf &&
    bytes[0] == 37 &&
    bytes[1] == 80 &&
    bytes[2] == 68 &&
    bytes[3] == 70 &&
    bytes[4] == 45;

/// Only listing metadata goes in the catalog. No private object names, URLs
/// or PDF data. Preview and full access are separate server authorizations.
class MarketItem {
  final String id, sellerId, author, title, description, subject, grade, cover;
  final MarketKind kind;
  final MarketStatus status;
  final int price, pages, sales, ratingCount, myRating;
  final double rating;
  final bool mine, owned;
  final String reason;

  const MarketItem({
    required this.id,
    required this.sellerId,
    required this.author,
    required this.title,
    required this.description,
    required this.subject,
    required this.grade,
    required this.cover,
    required this.kind,
    required this.price,
    required this.pages,
    this.sales = 0,
    this.rating = 0,
    this.ratingCount = 0,
    this.myRating = 0,
    this.mine = false,
    this.owned = false,
    this.reason = '',
    this.status = MarketStatus.approved,
  });

  bool get published => status == MarketStatus.approved;
  bool get canBuy => published && !owned && !mine;

  static MarketItem? parse(Map row) {
    final id = _str(row['id']), seller = _str(row['sellerId']);
    final title = _str(row['title']), grade = _str(row['grade']);
    final status = MarketStatus.values.asNameMap()[row['status']];
    final kind = MarketKind.values.asNameMap()[row['kind']];
    final mine = row['mine'] == true, owned = row['owned'] == true;
    final price = _count(row['price']), pages = _count(row['pages']);
    if (!_validId(id) ||
        !_validId(seller) ||
        title.isEmpty ||
        !isStage(grade) ||
        kind == null ||
        status == null ||
        price < 1 ||
        (status == MarketStatus.approved && pages < 1) ||
        (!mine &&
            status != MarketStatus.approved &&
            !(owned && status == MarketStatus.withdrawn))) {
      return null;
    }
    final author = _str(row['author']);
    final rating = row['rating'];
    return MarketItem(
      id: id,
      sellerId: seller,
      author: author.isEmpty ? 'طالب' : author,
      title: title,
      description: _str(row['description']),
      subject: _str(row['subject']),
      grade: grade,
      cover: marketCovers.contains(row['cover']) ? row['cover'] : 'planner',
      kind: kind,
      status: status,
      price: price,
      pages: pages,
      mine: mine,
      owned: owned,
      sales: _count(row['sales']),
      rating: rating is num && rating >= 0 && rating <= 5
          ? rating.toDouble()
          : 0,
      ratingCount: _count(row['ratingCount']),
      myRating: _count(row['myRating']).clamp(0, 5),
      reason: mine ? _str(row['reason']) : '',
    );
  }
}

class MarketSnapshot {
  final int points, feePercent, gross, fees, sales;
  final bool premium;
  final String name;
  final List<MarketItem> items;
  final Set<String> saved;

  const MarketSnapshot({
    required this.points,
    required this.feePercent,
    required this.premium,
    required this.name,
    required this.items,
    this.saved = const {},
    this.sales = 0,
    this.gross = 0,
    this.fees = 0,
  });

  int get net => gross - fees;

  // Quote only. The Worker settles whole points for each purchase.
  int feeFor(int price) => (price * feePercent + 50) ~/ 100;

  MarketItem? byId(String id) => items.where((it) => it.id == id).firstOrNull;
  Iterable<MarketItem> get mine => items.where((it) => it.mine);
  Iterable<MarketItem> get library => items.where((it) => it.owned);

  factory MarketSnapshot.fromJson(Map data) {
    final points = data['points'], pct = data['feePercent'];
    final rows = data['items'], saved = data['saved'];
    if (points is! int ||
        points < 0 ||
        pct is! int ||
        pct < 0 ||
        pct >= 100 ||
        data['premium'] is! bool ||
        rows is! List ||
        saved is! List) {
      throw _badResponse;
    }
    final seen = <String>{};
    final items = rows
        .whereType<Map>()
        .map(MarketItem.parse)
        .whereType<MarketItem>()
        .where((i) => seen.add(i.id))
        .toList();
    final totals = data['totals'];
    final gross = totals is Map ? _count(totals['gross']) : 0;
    final fees = totals is Map ? _count(totals['fees']) : 0;
    if (fees > gross) throw _badResponse;
    return MarketSnapshot(
      points: points,
      premium: data['premium'],
      feePercent: pct,
      name: _str(data['name']),
      items: items,
      saved: saved.whereType<String>().where(seen.contains).toSet(),
      sales: totals is Map ? _count(totals['sales']) : 0,
      gross: gross,
      fees: fees,
    );
  }
}

typedef MarketRequest = Future<Map> Function(
  String action,
  Map<String, Object> args,
);

/// The same authenticated Worker as the app. An unrecognised request must
/// never look like a successful sale, even if another mode returns HTTP 200.
class MarketCloud {
  final String owner;
  MarketCloud(this.owner);

  void _check() {
    if (owner.isEmpty || Auth.instance.uid != owner) {
      throw const MarketIssue('سجّل دخولك من جديد');
    }
  }

  Future<Map> call(String action, Map<String, Object> args) async {
    _check();
    final (code, data) = await Auth.instance.workerPost({
      ...args,
      'mode': 'studentMarket',
      'act': action,
    });
    _check();
    return marketResponse(code, data);
  }
}

Map marketResponse(int code, Map body) {
  if (code == 200 && body['market'] == 1 && body['error'] == null) {
    return body;
  }
  if (code == 404 && body['error'] == null ||
      body['error'] == 'empty' ||
      body['error'] == 'disabled' ||
      code == 200 && body['market'] != 1) {
    throw marketUnavailable;
  }
  throw MarketIssue(switch ((code, body['error'])) {
    (401, _) => 'سجّل دخولك من جديد',
    (_, 'premium') => 'فتح المتجر ورفع الملفات يحتاج برميوم فعّال',
    (_, 'balance') => 'رصيدك ما يكفي، حدّث السوق',
    (_, 'price') ||
    (_, 'fee') => 'السعر أو العمولة تغيّرت، حدّث السوق وراجع المبلغ',
    (_, 'owned') => 'الملف بمكتبتك، حدّث السوق',
    (_, 'self') => 'هذا ملفّك، ما تحتاج تشتريه',
    (_, 'pdf') || (413, _) => 'اختار ملف PDF سليم بحجم 5 ميگابايت أو أقل',
    (403, _) || (404, _) => 'الملف مو متاح هسه',
    (429, _) => 'انتظر شوية وجرّب من جديد',
    _ => 'تعذّر تأكيد الطلب، حدّث السوق قبل ما تعيد المحاولة',
  });
}

Uint8List marketFile(Map response) {
  final pdf = response['pdf'];
  if (pdf is String && pdf.length <= (maxMarketPdf + 2) ~/ 3 * 4) {
    try {
      final bytes = base64Decode(pdf);
      if (isMarketPdf(bytes)) return bytes;
    } on FormatException {
      throw _badResponse;
    }
  }
  throw _badResponse;
}

/// A single in-flight operation across tabs, detail routes and sheets.
/// An answer must establish ownership before a successful purchase is shown.
class MarketSession extends ChangeNotifier {
  final MarketRequest request;
  MarketSession(this.request);
  MarketSnapshot? _snapshot;
  MarketSnapshot? get data => _snapshot;
  bool _busy = false, _closed = false;
  bool get busy => _busy;

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }

  Future<T> _exclusive<T>(Future<T> Function() work) async {
    if (_closed || _busy) throw const MarketIssue('انتظر لحد ما يخلص الطلب');
    _busy = true;
    notifyListeners();
    try {
      return await work();
    } finally {
      _busy = false;
      if (!_closed) notifyListeners();
    }
  }

  Future<void> _change(String act, [Map<String, Object> args = const {}]) =>
      _exclusive(() async {
        final result = await request(act, args);
        final next = MarketSnapshot.fromJson(result);
        final id = args['id'] as String?;
        final updated = id == null ? null : next.byId(id);
        if (act == 'buy' && updated?.owned != true ||
            act == 'save' && next.saved.contains(id) != args['saved'] ||
            act == 'rate' && updated?.myRating != args['stars']) {
          throw _badResponse;
        }
        if (act == 'submit') {
          final pending = next.byId(_str(result['submittedId']));
          if (pending == null ||
              !pending.mine ||
              pending.status != MarketStatus.pending) {
            throw _badResponse;
          }
        }
        if (!_closed) _snapshot = next;
      });

  Future<void> load() => _change('load');

  Future<void> bookmark(MarketItem item) =>
      _change('save', {'id': item.id, 'saved': !data!.saved.contains(item.id)});

  Future<void> buy(MarketItem item) async {
    final current = data!.byId(item.id);
    if (current == null || !current.canBuy || current.price != item.price) {
      throw const MarketIssue('حدّث السوق وراجع الملف');
    }
    if (item.price > data!.points) throw const MarketIssue('رصيدك ما يكفي');
    await _change('buy', {'id': item.id, 'expectedPrice': item.price});
  }

  Future<void> rate(MarketItem item, int stars) async {
    if (!item.owned || !item.published || stars < 1 || stars > 5) {
      throw const MarketIssue('التقييم للمشترين فقط');
    }
    await _change('rate', {'id': item.id, 'stars': stars});
  }

  Future<void> submit(
    MarketItem draft,
    Uint8List pdf,
    String requestId, {
    required bool original,
  }) async {
    final view = data!;
    if (!view.premium) throw const MarketIssue('البيع يحتاج برميوم فعّال');
    if (!original ||
        draft.title.trim().isEmpty ||
        draft.description.trim().isEmpty ||
        draft.subject.trim().isEmpty ||
        !isStage(draft.grade) ||
        !marketCovers.contains(draft.cover) ||
        draft.price < 1 ||
        draft.price > 999999 ||
        draft.price <= view.feeFor(draft.price) ||
        !isMarketPdf(pdf)) {
      throw const MarketIssue('تأكد من بيانات الملف والسعر وحقوق النشر');
    }
    await _change('submit', {
      'requestId': requestId,
      'title': draft.title,
      'kind': draft.kind.name,
      'cover': draft.cover,
      'grade': draft.grade,
      'subject': draft.subject,
      'description': draft.description,
      'price': draft.price,
      'expectedFeePercent': view.feePercent,
      'original': true,
      'pdf': base64Encode(pdf),
    });
  }

  Future<Uint8List> file(MarketItem item, {required bool preview}) =>
      _exclusive(() async {
        if (preview ? !item.published : !(item.owned || item.mine)) {
          throw const MarketIssue('هذا الملف مو متاح');
        }
        return marketFile(
          await request(preview ? 'preview' : 'download', {'id': item.id}),
        );
      });
}
