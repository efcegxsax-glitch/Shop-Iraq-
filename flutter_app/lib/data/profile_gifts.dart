import 'dart:math';

import 'package:flutter/foundation.dart';

import 'auth.dart';
import 'honors.dart' show validStudent;

enum ProfileGift {
  rose('وردة ذهبية', 500),
  crown('تاج ملكي', 10000),
  dragon('تنين متحرك', 50000),
  galaxy('مجرّة فضائية', 100000);

  const ProfileGift(this.title, this.price);
  final String title;
  final int price;
  String get asset => 'assets/gift/$name.webp';
}

enum GiftIssue implements Exception {
  account('سجّل دخولك من جديد'),
  friendship('الهدايا بين الأصدقاء فقط'),
  balance('رصيدك ما يكفي لهالهدية'),
  message('عدّل كلمة الإهداء وجرّب من جديد'),
  unavailable('خدمة هدايا الأصدقاء بعد ما تفعّلت'),
  retry('ما كدرت أتصل بخدمة الهدايا، جرّب مرة ثانية'),
  uncertain('ما تأكد الإرسال. أعد المحاولة لنفس الهدية حتى ما تنخصم مرتين.');

  const GiftIssue(this.text);
  final String text;
}

/// The ID belongs to one confirmed intent. A lost reply must never turn a
/// retry into a second purchase, even when the balance has since changed.
class GiftOrder {
  GiftOrder(this.to, this.kind, String message)
    : note = message.trim(),
      requestId = _newId();
  final String to, note, requestId;
  final ProfileGift kind;
  static const maxNote = 80;

  static String _newId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}

class ReceivedGift {
  const ReceivedGift._(
    this.id,
    this.kind,
    this.isPublic,
    this.opened,
    this.fromUid,
    this.fromName,
    this.note,
  );
  final String id;
  final ProfileGift kind;
  final bool isPublic, opened;
  final String? fromUid, fromName, note;

  // Also used for the owner's "view as visitor". Never keep the message,
  // sender or a private item in a public result, even if the server over-sends.
  static ReceivedGift? parse(Object? item, {required bool mine}) {
    if (item is! Map || item['id'] is! String || !validStudent(item['id'])) {
      return null;
    }
    final kind = ProfileGift.values
        .where((k) => k.name == item['kind'])
        .firstOrNull;
    final visible = item['public'] == true;
    if (kind == null || !mine && !visible) return null;
    String? field(String k, int max) {
      final value = item[k];
      return value is String && value.length <= max && value.trim().isNotEmpty
          ? value.trim()
          : null;
    }

    final sender = mine ? field('fromUid', 128) : null;
    return ReceivedGift._(
      item['id'],
      kind,
      visible,
      !mine || item['opened'] == true,
      validStudent(sender) ? sender : null,
      mine ? field('fromName', 100) : null,
      mine ? field('note', GiftOrder.maxNote) : null,
    );
  }
}

typedef GiftBatch = ({List<ReceivedGift> gifts, String? next});
typedef GiftPost = Future<(int, Map)> Function(String, Map<String, dynamic>);

/// Only the authenticated Worker can debit points, deliver and publish gifts.
/// No client-side debit or public database copy of a private note.
class ProfileGifts {
  ProfileGifts(this.actor)
    : _uid = (() => Auth.instance.uid),
      _post = Auth.instance.profileGiftPost,
      _balance = (() => Auth.instance.getAs('users/$actor/points'));
  @visibleForTesting
  ProfileGifts.test(this.actor, this._uid, this._post, this._balance);
  final String actor;
  final String? Function() _uid;
  final GiftPost _post;
  final Future<Object?> Function() _balance;
  bool get active => validStudent(actor) && actor == _uid();
  void _check() {
    if (!active) throw GiftIssue.account;
  }

  Future<int> balance() async {
    _check();
    try {
      final n = await _balance();
      _check();
      if (n == null) return 0;
      if (n is int && n >= 0) return n;
    } catch (_) {
      _check();
    }
    throw GiftIssue.retry;
  }

  Future<Map> _call(String action, Map<String, Object> fields) async {
    _check();
    final failure = action == 'send' ? GiftIssue.uncertain : GiftIssue.retry;
    final (int, Map) result;
    try {
      result = await _post(actor, {'action': action, ...fields});
    } catch (_) {
      _check();
      throw failure;
    }
    _check();
    final (status, data) = result;
    if (status == 200 && data['ok'] == true) return data;
    throw switch ((status, data['error'])) {
      (401, _) => GiftIssue.account,
      (404, _) || (400, 'empty') || (_, 'disabled') => GiftIssue.unavailable,
      (_, 'balance') => GiftIssue.balance,
      (_, 'message') => GiftIssue.message,
      (403, _) || (_, 'friends') || (_, 'blocked') => GiftIssue.friendship,
      _ => failure,
    };
  }

  Future<int> send(GiftOrder order) async {
    if (!validStudent(order.to) || actor == order.to) {
      throw GiftIssue.friendship;
    }
    if (order.note.length > GiftOrder.maxNote) throw GiftIssue.message;
    final r = await _call('send', {
      'to': order.to,
      'kind': order.kind.name,
      'requestId': order.requestId,
      if (order.note.isNotEmpty) 'note': order.note,
    });
    final points = r['balance'];
    if (r['requestId'] != order.requestId ||
        r['to'] != order.to ||
        r['kind'] != order.kind.name ||
        r['cost'] != order.kind.price ||
        points is! int ||
        points < 0 ||
        r['id'] is! String ||
        !validStudent(r['id'])) {
      throw GiftIssue.uncertain;
    }
    return points;
  }

  Future<GiftBatch> list(
    String uid, {
    required bool mine,
    String? cursor,
  }) async {
    if (!validStudent(uid) || mine && uid != actor) throw GiftIssue.account;
    final r = await _call('list', {
      'uid': uid,
      'scope': mine ? 'mine' : 'public',
      'cursor': ?cursor,
    });
    final items = r['items'];
    if (r['uid'] != uid || items is! List) throw GiftIssue.retry;
    final next = r['next'];
    return (
      gifts: [for (final raw in items) ?ReceivedGift.parse(raw, mine: mine)],
      next:
          next is String &&
              next.isNotEmpty &&
              next.length <= 512 &&
              next != cursor
          ? next
          : null,
    );
  }

  Future<ReceivedGift?> inbox({String? id}) async {
    if (id != null && !validStudent(id)) throw GiftIssue.retry;
    final r = await _call('inbox', {'id': ?id});
    if (r['uid'] != actor) throw GiftIssue.account;
    final g = ReceivedGift.parse(r['gift'], mine: true);
    if (g == null || (id == null ? g.opened : g.id != id)) return null;
    return g;
  }

  Future<void> visibility(String id, {required bool show}) async {
    if (!validStudent(id)) throw GiftIssue.retry;
    final r = await _call('visibility', {'id': id, 'public': show});
    if (r['id'] != id ||
        r['uid'] != actor ||
        r['public'] != show ||
        r['opened'] != true) {
      throw GiftIssue.retry;
    }
  }
}
