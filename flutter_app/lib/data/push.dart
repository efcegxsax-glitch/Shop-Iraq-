import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_data.dart';
import 'honors.dart' show validStudent;
import 'auth.dart';
import 'models.dart';
import 'rtdb.dart';

/// One kind of notification the student can switch off (the website's PN_LIST).
class PushKind {
  final String key, title, sub;
  const PushKind(this.key, this.title, this.sub);
}

/// Every kind, in the website's order and with its words.
const pushKinds = [
  PushKind('urgent', 'الأخبار العاجلة', 'خبر مهم ومستعجل من الوزارة'),
  PushKind('motiv', 'رسائل التحفيز', 'رسائل تحفيز لدراستك بأوقات الدوام'),
  PushKind(
    'holiday',
    'الدوام والعطل',
    'باچر دوام لو عطلة؟ وقرارات الدوام لمحافظتك',
  ),
  PushKind(
    'announcement',
    'الأخبار والإعلانات الرسمية',
    'القرارات والنتائج والإعلانات',
  ),
  PushKind('tgnews', 'أخبار عامة', 'الأخبار اللي تنزل لحالها خلال اليوم'),
  PushKind('weather', 'الأنواء الجوية', 'حالة الطقس والتنبيهات الجوية'),
  PushKind('res', 'ملازم جديدة', 'لما تنزل ملزمة جديدة'),
  PushKind('tube', 'محاضرات المدرسين', 'لما أستاذ ينزل فيديو جديد'),
  PushKind('tg', 'قنوات تلكرام المدرسين', 'لما أستاذ ينزل منشور أو ملف بقناته'),
  PushKind('general', 'إعلانات عامة من الإدارة', 'أخبار ومناسبات عامة'),
  PushKind('coach', 'رسائل المعلم', 'تشجيع وتذكير بالدراسة'),
  PushKind('lec', 'تذكير المحاضرات', 'قبل موعد محاضرتك بجدولك'),
  PushKind('msg', 'رسائل الأصدقاء', 'لما يراسلك صديق'),
  PushKind('call', 'المكالمات', 'لما أحد يتصل بيك'),
  PushKind('shan', 'شارع الشناشيل', 'لما جارك بالشارع يبدي يبني بيته'),
];

/// The governorate codes of the push tag `gov` (the website's GOV_CODES).
const pushGovCodes = {
  'بغداد': 'baghdad',
  'البصرة': 'basra',
  'نينوى': 'nineveh',
  'أربيل': 'erbil',
  'السليمانية': 'sulaymaniyah',
  'دهوك': 'duhok',
  'حلبجة': 'halabja',
  'كركوك': 'kirkuk',
  'الأنبار': 'anbar',
  'صلاح الدين': 'salahaddin',
  'ديالى': 'diyala',
  'بابل': 'babil',
  'كربلاء': 'karbala',
  'النجف': 'najaf',
  'واسط': 'wasit',
  'القادسية': 'qadisiyah',
  'ذي قار': 'dhiqar',
  'ميسان': 'maysan',
  'المثنى': 'muthanna',
};

/// The broadcast kinds the server filters on with the tag `off_<kind>`.
const _offTagKinds = [
  'urgent',
  'announcement',
  'weather',
  'res',
  'general',
  'holiday',
  'motiv',
  'tgnews',
];

/// Is a push with this data of a kind the student switched off? (the website's
/// _pushOff and its Android PushFilter.java; android/.../PushFilter.kt does the
/// same while the app is closed)
bool pushIsOff(Map d, Set<String> off, Set<String> tgOff) {
  bool on(String k) => !off.contains(k);
  final kind = '${d['kind'] ?? ''}';
  if (kind == 'profileGift') return !on('msg');
  if (kind == 'msg' || kind == 'call' || kind == 'shan') return !on(kind);
  final cat = '${d['cat'] ?? ''}'.toLowerCase();
  if (cat.isNotEmpty && pushKinds.any((k) => k.key == cat) && !on(cat)) {
    return true;
  }
  if (d.containsKey('nb') && !on('tgnews')) return true;
  if (d.containsKey('motiv') && !on('motiv')) return true;
  if (d.containsKey('coach') && !on('coach')) return true;
  if (d.containsKey('tube') && !on('tube')) return true;
  if (d.containsKey('tb') && !on('lec')) return true;
  if (d.containsKey('tg')) {
    return !on('tg') || tgOff.contains('${d['tg']}'.toLowerCase());
  }
  return false;
}

/// Where a tapped push leads (the website's _pushOpen), or null.
({String go, String id, String ch})? pushTarget(Map x) {
  final kind = '${x['kind'] ?? ''}';
  if (kind == 'profileGift') {
    final id = x['id'], to = x['to'];
    if (id is! String ||
        to is! String ||
        !validStudent(id) ||
        !validStudent(to)) {
      return null;
    }
    return (go: 'profileGift', id: id, ch: to);
  }
  if (kind == 'msg' || kind == 'call') {
    final from = '${x['from'] ?? ''}';
    return from.isEmpty
        ? null
        : (go: 'chat', id: from, ch: '${x['fromName'] ?? ''}');
  }
  if (kind == 'shan') return (go: 'shan', id: '${x['sid'] ?? ''}', ch: '');
  final tube = x['tube'];
  if (tube is String && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(tube)) {
    return (go: 'tube', id: tube, ch: '${x['ch'] ?? ''}');
  }
  final tg = x['tg'];
  if (tg is String && tg.isNotEmpty) return (go: 'tg', id: tg, ch: '');
  if (x['tb'] != null && x['tb'] != false) return (go: 'table', id: '', ch: '');
  final go = x['go'];
  if (go is String && RegExp(r'^(news|res|holiday)$').hasMatch(go)) {
    return (go: go, id: '${x['id'] ?? ''}', ch: '');
  }
  return null;
}

/// Phone notifications through OneSignal, the same service and the same
/// account link as the website: the student's uid is OneSignal's external id,
/// and the tags (governorate, the switched-off kinds, teachers' channels) are
/// the ones the website writes, so everything the server sends (news, the
/// "باچر دوام؟" of a governorate, messages, calls, lecture reminders, teachers'
/// videos) reaches the phone even when the app is closed.
class Push extends ChangeNotifier {
  Push._();
  static final instance = Push._();

  static const appId = '6ab91884-6fd7-43a1-a318-a4975260944e';

  /// Opens the page a tapped notification is about (set by main.dart).
  void Function(({String go, String id, String ch}) to)? onOpen;

  /// The friend whose chat is on screen (their message needs no notification).
  String? chatOpen;

  /// The student's switches: every kind is on unless it is in here.
  Set<String> off = {};
  Set<String> tgOff = {};

  /// null = not asked yet, true = allowed, false = refused
  bool? allowed;

  bool _started = false;
  String? _pulledFor;
  String _tagSig = '';
  Timer? _soon;
  ({String go, String id, String ch})? _pending;

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool isOn(String k) => !off.contains(k);

  Future<void> start() async {
    if (_started) return;
    _started = true;
    await _loadLocal();
    Auth.instance.addListener(_authChanged);
    AppData.instance.addListener(_soonSync);
    if (!supported) return;
    try {
      await OneSignal.initialize(appId);
      OneSignal.Notifications.addPermissionObserver((g) {
        allowed = g;
        notifyListeners();
        _soonSync();
      });
      OneSignal.Notifications.addForegroundWillDisplayListener((e) {
        final d = e.notification.additionalData ?? const {};
        if (_redundant(d) || pushIsOff(d, off, tgOff)) e.preventDefault();
      });
      OneSignal.Notifications.addClickListener((e) {
        final to = pushTarget(e.notification.additionalData ?? const {});
        if (to == null) return;
        _pending = to;
        _runPending();
      });
      allowed = await _permission();
      notifyListeners();
      _authChanged();
      // asked a few seconds after opening, every time until the student answers
      if (allowed == null) {
        Future.delayed(const Duration(seconds: 4), () async {
          if (allowed == null) await ask();
        });
      }
    } catch (e) {
      debugPrint('push: $e');
    }
  }

  /// The page is ready for a tapped notification (the first frame is drawn).
  void ready() => _runPending();

  void _runPending() {
    final to = _pending, open = onOpen;
    if (to == null || open == null) return;
    _pending = null;
    if (to.go == 'chat' && !Auth.instance.signedIn) return;
    open(to);
  }

  Future<bool?> _permission() async {
    try {
      final p = await OneSignal.Notifications.permissionNative();
      if (p == OSNotificationPermission.authorized ||
          p == OSNotificationPermission.provisional ||
          p == OSNotificationPermission.ephemeral) {
        return true;
      }
      if (p == OSNotificationPermission.denied) {
        return await OneSignal.Notifications.canRequest() ? null : false;
      }
      return null;
    } catch (_) {
      return OneSignal.Notifications.permission ? true : null;
    }
  }

  /// Asks the phone for permission (the system's own question).
  Future<bool> ask({bool settings = false}) async {
    if (!supported) return false;
    try {
      final g = await OneSignal.Notifications.requestPermission(settings);
      allowed = g ? true : (await _permission());
      notifyListeners();
      _soonSync();
      return g;
    } catch (_) {
      return false;
    }
  }

  /// While the app is open a call rings by itself and an open chat shows its
  /// message (the website's _pushIsRedundant).
  bool _redundant(Map d) {
    final kind = '${d['kind'] ?? ''}';
    if (kind == 'call') return true;
    return kind == 'msg' && chatOpen != null && chatOpen == '${d['from']}';
  }

  // ----- the switches -----

  Future<void> _loadLocal() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = jsonDecode(p.getString('iraqiStudentNotifPrefs') ?? '{}');
      if (raw is Map) {
        off = {
          for (final k in pushKinds)
            if (raw[k.key] == false) k.key,
        };
      }
      tgOff = {
        for (final x in jsonDecode(p.getString('isp_tg_hide') ?? '[]') as List)
          '$x'.toLowerCase(),
      };
    } catch (_) {}
  }

  /// Switches one kind on or off (or every kind with [k] null).
  Future<void> set(String? k, bool on) async {
    for (final x in pushKinds) {
      if (k != null && x.key != k) continue;
      on ? off.remove(x.key) : off.add(x.key);
    }
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await _saveLocal(p, DateTime.now().millisecondsSinceEpoch);
    final uid = Auth.instance.uid;
    if (uid != null) {
      unawaited(
        Auth.instance.patchAs(
          'npref/$uid',
          _npref(p.getInt('iraqiStudentNotifPrefsAt') ?? 0),
        ),
      );
    }
    _soonSync();
  }

  /// What npref/{uid} keeps (the website's _npCollect). The rules know no
  /// `coach` there (the website keeps it on the phone), so it stays out.
  Map<String, dynamic> _npref(int at) {
    final p = {
      for (final k in off)
        if (k != 'coach' && k != 'shan') k: false,
    };
    final th = tgOff.join(',');
    return {
      'p': p.isEmpty ? null : p,
      'at': at,
      'th': th.length > 2900 ? th.substring(0, 2900) : th,
    };
  }

  Future<void> _saveLocal(SharedPreferences p, int at) async {
    await p.setString(
      'iraqiStudentNotifPrefs',
      jsonEncode({for (final k in pushKinds) k.key: isOn(k.key)}),
    );
    await p.setInt('iraqiStudentNotifPrefsAt', at);
  }

  /// The teachers page changed which Telegram channels are hidden.
  Future<void> tgChanged() async {
    await _loadLocal();
    _soonSync();
  }

  // ----- the account -----

  void _authChanged() {
    final uid = Auth.instance.uid;
    if (uid != null && _pulledFor != uid) {
      _pulledFor = uid;
      unawaited(_pull(uid));
    }
    _soonSync();
  }

  /// The switches follow the account (npref/{uid}): the newest choice wins.
  Future<void> _pull(String uid) async {
    try {
      final r = await Auth.instance.readMine('npref/$uid');
      final p = await SharedPreferences.getInstance();
      final mine = p.getInt('iraqiStudentNotifPrefsAt') ?? 0;
      if (r is Map && (r['at'] is num) && (r['at'] as num) > mine) {
        final rp = r['p'];
        off = {
          for (final k in pushKinds)
            if (rp is Map && rp[k.key] == false) k.key,
        };
        if (r['th'] is String) {
          tgOff = {
            for (final x in '${r['th']}'.split(','))
              if (x.isNotEmpty) x.toLowerCase(),
          };
          await p.setString('isp_tg_hide', jsonEncode(tgOff.toList()));
        }
        await _saveLocal(p, (r['at'] as num).toInt());
        notifyListeners();
      } else if (mine > 0 && (r is! Map || mine > ((r['at'] as num?) ?? 0))) {
        await Auth.instance.patchAs('npref/$uid', _npref(mine));
      }
    } catch (_) {}
    _soonSync();
  }

  void _soonSync() {
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), () => unawaited(sync()));
  }

  /// Tells OneSignal and the database who the student is and what they want.
  Future<void> sync() async {
    final p = await SharedPreferences.getInstance();
    // the phone's own filter (PushFilter.kt) reads these while the app is closed
    await p.setString('isp_pn_off', ',${off.join(',')},');
    await p.setString('isp_pn_tgoff', ',${tgOff.join(',')},');
    final uid = Auth.instance.uid;
    if (uid != null) {
      // the server reads this before it sends a message or call push
      // a patch: the website's muted chats and quiet hours next to them stay
      final o = {
        for (final k in ['msg', 'call']) k: isOn(k) ? null : false,
      };
      final sig = '$uid${jsonEncode(o)}';
      if (p.getString('isp_pn_sig') != sig &&
          await Auth.instance.patchAs('pushPrefs/$uid', o)) {
        await p.setString('isp_pn_sig', sig);
      }
      // the street's switch on its own write (a database without it yet
      // refuses only this one)
      final sh = '$uid${isOn('shan')}';
      if (p.getString('isp_pn_shan') != sh &&
          await Auth.instance.patchAs('pushPrefs/$uid', {
            'shan': isOn('shan') ? null : false,
          })) {
        await p.setString('isp_pn_shan', sh);
      }
    }
    if (!supported || !_started) return;
    try {
      if (uid != null) {
        await OneSignal.login(uid);
      }
      final gov = normalizeGov(AppData.instance.governorate);
      final t = <String, dynamic>{
        'gov': pushGovCodes[gov] ?? '',
        'member': uid != null ? '1' : '0',
        'tube': isOn('tube') ? 'on' : 'off',
        'coach': isOn('coach') ? 'on' : 'off',
      };
      final rm = <String>[];
      for (final k in _offTagKinds) {
        isOn(k) ? rm.add('off_$k') : t['off_$k'] = '1';
      }
      for (final n in await _tgNames()) {
        t['tg_$n'] = !isOn('tg') || tgOff.contains(n) ? 'off' : 'on';
      }
      final sig = jsonEncode([t, rm]);
      if (sig != _tagSig) {
        await OneSignal.User.addTags(t);
        await OneSignal.User.removeTags(rm);
        _tagSig = sig;
      }
      // every kind off: the phone stops being a push subscriber at all
      final allOff = pushKinds.every((k) => !isOn(k.key));
      final was = p.getBool('isp_pn_out') ?? false;
      if (allOff && !was) {
        await OneSignal.User.pushSubscription.optOut();
        await p.setBool('isp_pn_out', true);
      } else if (!allOff && was) {
        await OneSignal.User.pushSubscription.optIn();
        await p.remove('isp_pn_out');
      }
    } catch (e) {
      debugPrint('push sync: $e');
    }
  }

  Future<List<String>> _tgNames() async {
    final v = await Rtdb.instance.get('tgChannels');
    if (v is! Map) return const [];
    return [
      for (final e in v.entries)
        '${(e.value is Map ? e.value['u'] : null) ?? e.key}'.toLowerCase(),
    ];
  }

  @visibleForTesting
  void resetForTest() {
    off = {};
    tgOff = {};
    allowed = null;
    _started = false;
    _pulledFor = null;
    _tagSig = '';
    _pending = null;
    onOpen = null;
    chatOpen = null;
  }
}
