import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ban.dart';
import 'rtdb.dart';
import 'stages.dart';
import 'social/popup_io.dart'
    if (dart.library.js_interop) 'social/popup_web.dart';

/// Signing in with the same Firebase accounts as the website, over
/// Firebase's REST API. Keeps the website's rules:
///  - a phone number is looked up to its email the same way (the Worker)
///  - a banned account can't sign in, and this phone is reported as banned
///  - one account per phone ("deviceOwners"), unless the admin freed it
///  - an email account must have confirmed its email
class Auth extends ChangeNotifier {
  Auth._();
  static final instance = Auth._();

  static const apiKey = 'AIzaSyBTb8xXZka320h1vS9Przl4ygzHXwesUWI';
  static const defaultWorker = 'https://isp-tutor.efceg-xsax.workers.dev';

  /// accounts made after this need a confirmed email (same date as the website)
  static final evFrom = DateTime.utc(2026, 12, 7, 12);

  http.Client _client = http.Client();
  @visibleForTesting
  set clientForTest(http.Client c) => _client = c;

  String? uid;
  String? email;
  String? _idToken;
  String? _refreshToken;
  DateTime _expires = DateTime(2000);

  bool get signedIn => uid != null;

  /// The saved session has been read (the start screen waits for this).
  bool ready = false;

  Future<void> restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      uid = p.getString('auth_uid');
      email = p.getString('auth_email');
      _refreshToken = p.getString('auth_refresh');
      if (uid == null || _refreshToken == null) uid = null;
    } catch (_) {
      uid = null;
    }
    ready = true;
    notifyListeners();
  }

  /// Sends the "choose a new password" email (email or phone number).
  Future<String?> resetPassword(String identifier) async {
    identifier = identifier.trim();
    if (identifier.isEmpty) return 'اكتب بريدك أو رقم هاتفك أول';
    var mail = identifier;
    if (!identifier.contains('@')) {
      final pk = phoneKey(identifier);
      final found = pk.isEmpty ? null : await _phoneToEmail(pk);
      if (found == null) return 'ما لكيت حساب بهذا الرقم، اكتب بريدك';
      mail = found;
    }
    try {
      final r = await _client.post(
        Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$apiKey',
        ),
        headers: {
          'Content-Type': 'application/json',
          'X-Firebase-Locale': 'ar',
        },
        body: jsonEncode({'requestType': 'PASSWORD_RESET', 'email': mail}),
      );
      if (r.statusCode != 200) {
        final m = '${jsonDecode(r.body)['error']?['message'] ?? ''}';
        if (m.contains('EMAIL_NOT_FOUND')) return 'ما لكيت حساب بهذا البريد';
        return 'تعذر الإرسال، حاول بعد شوية';
      }
    } catch (_) {
      return 'تعذر الاتصال بالخادم، تحقق من اتصالك بالإنترنت';
    }
    return null;
  }

  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    if (uid == null) {
      await p.remove('auth_uid');
      await p.remove('auth_email');
      await p.remove('auth_refresh');
    } else {
      await p.setString('auth_uid', uid!);
      await p.setString('auth_email', email ?? '');
      await p.setString('auth_refresh', _refreshToken ?? '');
    }
  }

  /// A fresh ID token for database requests (refreshed when old).
  Future<String?> token() async {
    if (uid == null) return null;
    if (_idToken != null && DateTime.now().isBefore(_expires)) return _idToken;
    try {
      final r = await _client.post(
        Uri.parse('https://securetoken.googleapis.com/v1/token?key=$apiKey'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body:
            'grant_type=refresh_token&refresh_token=${Uri.encodeQueryComponent(_refreshToken ?? '')}',
      );
      final j = jsonDecode(r.body);
      if (r.statusCode != 200) {
        final msg = '${j['error']?['message'] ?? ''}';
        // the account was deleted or disabled, or the password changed
        if (msg.contains('TOKEN_EXPIRED') ||
            msg.contains('USER_DISABLED') ||
            msg.contains('USER_NOT_FOUND') ||
            msg.contains('INVALID_REFRESH_TOKEN')) {
          await signOut();
        }
        return null;
      }
      _idToken = j['id_token'];
      _refreshToken = j['refresh_token'];
      _expires = DateTime.now().add(
        Duration(seconds: int.parse('${j['expires_in']}') - 120),
      );
      await _persist();
      return _idToken;
    } catch (_) {
      return null; // offline: keep the session, try later
    }
  }

  /// Signs in with an email or an Iraqi phone number.
  /// Returns null when signed in, otherwise the message to show.
  /// What [signIn] returns for an account whose details are still to fill in
  /// ([pendingProfile]).
  static const needProfile = 'ak/profile';

  Future<String?> signIn(String identifier, String password) async {
    identifier = identifier.trim();
    if (identifier.isEmpty || password.isEmpty) {
      return 'اكتب البريد أو رقم الهاتف وكلمة المرور';
    }
    var loginEmail = identifier;
    if (!identifier.contains('@')) {
      final pk = phoneKey(identifier);
      if (pk.isEmpty) return 'رقم الهاتف غير صحيح';
      final found = await _phoneToEmail(pk);
      if (found == null) {
        return 'لا يوجد حساب مرتبط برقم الهاتف هذا، جرّب البريد الإلكتروني';
      }
      loginEmail = found;
    }

    Map j;
    try {
      final r = await _client.post(
        Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$apiKey',
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': loginEmail,
          'password': password,
          'returnSecureToken': true,
        }),
      );
      j = jsonDecode(r.body);
      if (r.statusCode != 200) {
        return _authError('${j['error']?['message'] ?? ''}');
      }
    } catch (_) {
      return 'تعذر الاتصال بالخادم، تحقق من اتصالك بالإنترنت';
    }

    final newUid = '${j['localId']}';
    final idToken = '${j['idToken']}';

    // email confirmation, as on the website
    final ev = await _needsEmailCheck(idToken);
    if (ev) {
      return 'لازم تأكد بريدك الإلكتروني أول. افتح بريدك (وشوف مجلد Spam) واضغط رابط التأكيد، بعدين سجّل دخول.';
    }

    // no name in the record: the details first (nothing is written before)
    final named = await hasName(newUid, idToken);
    if (named == null) return 'تعذر قراءة الحساب، تأكد من النت وحاول';
    if (!named) {
      // a banned account is stopped here too, without writing anything
      try {
        if (BanWatch.isOn(await _read('bannedUsers/$newUid', idToken))) {
          return 'هذا الحساب محظور من المنصة';
        }
      } catch (_) {}
      pendingProfile = SocialPending(
        provider: 'password',
        uid: newUid,
        idToken: idToken,
        refreshToken: '${j['refreshToken']}',
        expires: DateTime.now().add(
          Duration(seconds: int.parse('${j['expiresIn']}') - 120),
        ),
        email: loginEmail,
        name: '',
        photo: '',
      );
      return needProfile;
    }
    // bans and one account per phone
    final guard = await _accountGuard(newUid, idToken);
    if (guard != null) return guard;

    uid = newUid;
    email = loginEmail;
    _idToken = idToken;
    _refreshToken = '${j['refreshToken']}';
    _expires = DateTime.now().add(
      Duration(seconds: int.parse('${j['expiresIn']}') - 120),
    );
    await _persist();
    notifyListeners();
    return null;
  }

  // ----- new accounts: email, Google, Apple, Facebook -----

  static const governorates = [
    'بغداد',
    'البصرة',
    'نينوى',
    'أربيل',
    'السليمانية',
    'الأنبار',
    'بابل',
    'كربلاء',
    'النجف',
    'واسط',
    'صلاح الدين',
    'كركوك',
    'ديالى',
    'دهوك',
    'حلبجة',
    'ذي قار',
    'ميسان',
    'المثنى',
    'القادسية',
  ];

  /// An Iraqi mobile number as 07XXXXXXXXX, '' when it is not one (the
  /// website's _regPhone).
  static String regPhone(String v) {
    var d = _westernDigits(v).replaceAll(RegExp(r'\D'), '');
    if (d.startsWith('00964')) {
      d = d.substring(5);
    } else if (d.startsWith('964')) {
      d = d.substring(3);
    }
    if (d.length == 10 && d.startsWith('7')) d = '0$d';
    return RegExp(r'^07[3-9]\d{8}$').hasMatch(d) ? d : '';
  }

  /// The email of the account that already holds this number ('' when free).
  Future<String> phoneHolder(String p, {String? mine}) async {
    if (p.isEmpty) return '';
    final url = await _workerUrl();
    for (final k in [p, '964${p.substring(1)}', p.substring(1)]) {
      try {
        final r = await _client
            .post(
              Uri.parse('$url/'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'mode': 'phonelogin', 'pk': k}),
            )
            .timeout(const Duration(seconds: 8));
        if (r.statusCode != 200) return '';
        final j = jsonDecode(r.body);
        final e = j['e'] is String ? j['e'] as String : '';
        if (e.isNotEmpty &&
            j['free'] != true &&
            e.toLowerCase() != (mine ?? '').toLowerCase()) {
          return e;
        }
      } catch (_) {
        return ''; // can't check now; the database still refuses a taken number
      }
    }
    return '';
  }

  /// May this phone open a new account? null when yes, otherwise why not
  /// (the "one account per device" rule, or a banned device).
  Future<String?> canOpenNewAccount() => _deviceFreeForNew();

  /// Is [msg] the "one account per device" answer (or a banned device)?
  static bool isDeviceLimit(String msg) => msg.contains('الجهاز');

  /// One account per phone: may this phone open a new one?
  Future<String?> _deviceFreeForNew({String? self}) async {
    final id = await deviceId();
    try {
      Future<dynamic> pub(String p) async {
        final r = await _client.get(Uri.parse('${Rtdb.baseUrl}/$p.json'));
        return r.statusCode == 200 ? jsonDecode(r.body) : null;
      }

      final r = await Future.wait([
        pub('bannedDevices/$id'),
        pub('deviceOwners/$id'),
        pub('deviceMulti/$id'),
        Rtdb.instance.get('siteConfig'),
      ]).timeout(const Duration(seconds: 8));
      if (BanWatch.isOn(r[0])) {
        unawaited(BanWatch.instance.show(BanWatch.infoOf(r[0])));
        return 'هذا الجهاز محظور من المنصة';
      }
      final f = r[3] is Map ? (r[3] as Map)['features'] : null;
      final one = !(f is Map && f['oneAccount'] == false);
      if (r[1] != null && r[1] != self && r[2] == null && one) {
        return 'هذا الجهاز بيه حساب مسجّل من قبل. كل جهاز يفتح حساب واحد بس، سجّل دخول بحسابك، وإذا تحتاج حساب ثاني تواصل ويا إدارة المنصة.';
      }
    } catch (_) {}
    return null;
  }

  Future<String> _studentNumber(String token) async {
    final r = Random();
    for (var i = 0; i < 10; i++) {
      final n = '${10000 + r.nextInt(90000)}';
      try {
        if (await _read('numIndex/$n', token) == null) return n;
      } catch (_) {
        return n;
      }
    }
    return '${DateTime.now().millisecondsSinceEpoch}'.substring(8);
  }

  /// The new student's record, the same fields as the website's
  /// _completeRegistration. Returns false when the database refused it.
  /// An invite link (`?ref=<uid>`) is remembered until the visitor makes an
  /// account (website: isp_ref), for 30 days.
  static Future<void> rememberInviteRef(Uri u) async {
    final c = u.queryParameters['ref'] ?? '';
    if (!RegExp(r'^[A-Za-z0-9]{20,40}$').hasMatch(c)) return;
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getString('isp_ref') != null) return;
      await p.setString(
        'isp_ref',
        jsonEncode({'c': c, 't': DateTime.now().millisecondsSinceEpoch}),
      );
    } catch (_) {}
  }

  /// The friend who invited this new account, once (null when none).
  @visibleForTesting
  static Future<String?> takeInviteRef(String uid) async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('isp_ref');
      if (raw == null) return null;
      await p.remove('isp_ref');
      final o = jsonDecode(raw);
      if (o is! Map) return null;
      final c = '${o['c'] ?? ''}';
      final t = o['t'] is num ? (o['t'] as num).toInt() : 0;
      final age = DateTime.now().millisecondsSinceEpoch - t;
      if (c.isEmpty || c == uid || age > 30 * 86400000) return null;
      return c;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _writeProfile(
    String uid,
    String token, {
    required String fullName,
    required String governorate,
    required String phone,
    required String email,
    String grade = 'scientific',
    String photo = '',
  }) async {
    if (!isStage(grade)) grade = 'scientific';
    // a bare record (no name) is completed: its points, balance and number stay
    Map? old;
    try {
      final v = await _read('users/$uid', token);
      if (v is Map) old = v;
    } catch (_) {}
    final avatar = photo.startsWith('https://')
        ? photo
        : 'https://ui-avatars.com/api/?name=${Uri.encodeComponent(fullName)}&background=2563EB&color=fff&size=200';
    final oldNumber = '${old?['studentNumber'] ?? ''}';
    final number = oldNumber.isNotEmpty
        ? oldNumber
        : await _studentNumber(token);
    Future<bool> send(String method, String path, Object body) async {
      try {
        final req =
            http.Request(
                method,
                Uri.parse('${Rtdb.baseUrl}/$path.json?auth=$token'),
              )
              ..headers['Content-Type'] = 'application/json'
              ..body = jsonEncode(body);
        final r = await _client.send(req);
        return r.statusCode == 200;
      } catch (_) {
        return false;
      }
    }

    final ok = await send('PATCH', 'users/$uid', {
      'fullName': fullName,
      'governorate': governorate,
      'phone': phone,
      'email': email,
      'avatar': avatar,
      'grade': grade,
      'weeklyChange': 0,
      'studentNumber': number,
      if (old == null) ...{
        'studySessions': 0,
        'youtubeStudyCooldownUntil': 0,
        'loginStreak': 0,
        'lastLoginDate': '',
        'points': 0,
        'balance': 0,
      },
      'updatedAt': {'.sv': 'timestamp'},
    });
    if (!ok) return false;
    final ref = await takeInviteRef(uid);
    await Future.wait([
      if (ref != null) send('PUT', 'refJoin/$ref/$uid', {'.sv': 'timestamp'}),
      send('PATCH', 'leaderboard/$uid', {
        'name': fullName,
        'avatar': avatar,
        'grade': grade,
        if (old == null) ...{'weeklyChange': 0, 'points': 0},
      }),
      send('PATCH', 'pub/$uid', {
        'n': fullName.length > 80 ? fullName.substring(0, 80) : fullName,
        's': number,
        'g': governorate,
      }),
      send('PUT', 'numIndex/$number', uid),
      if (phoneKey(phone).isNotEmpty && email.isNotEmpty)
        send('PATCH', 'phoneIndex/${phoneKey(phone)}', {'e': email, 'u': uid}),
    ]);
    return true;
  }

  void _adopt(
    String newUid,
    String mail,
    String id,
    String refresh,
    DateTime exp,
  ) {
    uid = newUid;
    email = mail;
    _idToken = id;
    _refreshToken = refresh;
    _expires = exp;
  }

  /// A new account with an email and a password. The account works once the
  /// email is confirmed (as on the website), so this does not sign in.
  /// Returns null when made, otherwise the message to show.
  Future<String?> register({
    required String fullName,
    required String governorate,
    String grade = 'scientific',
    required String phone,
    required String email,
    required String password,
  }) async {
    final cfg = await Rtdb.instance.get('siteConfig');
    final f = cfg is Map ? cfg['features'] : null;
    if (f is Map && f['emailSignup'] == false) {
      return 'التسجيل بالبريد متوقف حالياً، استخدم حساب Google';
    }
    email = email.trim();
    if (fullName.trim().isEmpty) return 'اكتب اسمك الثلاثي';
    if (governorate.isEmpty) return 'اختر محافظتك';
    final p = regPhone(phone);
    if (p.isEmpty) return 'اكتب رقم هاتفك الصحيح (11 رقم يبدي بـ 07)';
    if (!email.contains('@')) return 'اكتب بريدك الإلكتروني';
    if (password.length < 6) return 'كلمة المرور لازم 6 أحرف أو أكثر';
    final holder = await phoneHolder(p);
    if (holder.isNotEmpty) {
      return holder.toLowerCase() == email.toLowerCase()
          ? 'عندك حساب من قبل بهذا الرقم والبريد، سجّل دخول بكلمة المرور اللي حطيتها أول مرة'
          : 'هذا الرقم مسجّل بحساب ثاني. إذا هو رقمك سجّل دخول بحسابك القديم';
    }
    final dev = await _deviceFreeForNew();
    if (dev != null) return dev;
    Map j;
    try {
      final r = await _client
          .post(
            Uri.parse(
              'https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=$apiKey',
            ),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email,
              'password': password,
              'returnSecureToken': true,
            }),
          )
          .timeout(const Duration(seconds: 20));
      j = jsonDecode(r.body);
      if (r.statusCode != 200) {
        final m = '${j['error']?['message'] ?? ''}';
        if (m.contains('EMAIL_EXISTS')) {
          return 'هذا البريد مستخدم من قبل، جرّب تسجيل الدخول';
        }
        if (m.contains('INVALID_EMAIL')) {
          return 'صيغة البريد الإلكتروني غير صحيحة';
        }
        if (m.contains('WEAK_PASSWORD')) {
          return 'كلمة المرور ضعيفة، لازم 6 أحرف أو أكثر';
        }
        if (m.contains('TOO_MANY_ATTEMPTS')) {
          return 'محاولات كثيرة جداً، حاول بعد شوية';
        }
        return 'تعذر إنشاء الحساب، حاول مرة ثانية';
      }
    } catch (_) {
      return 'تعذر الاتصال بالخادم، تحقق من اتصالك بالإنترنت';
    }
    final newUid = '${j['localId']}', token = '${j['idToken']}';
    // the link that confirms the email (a made-up email never gets it)
    try {
      await _client.post(
        Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=$apiKey',
        ),
        headers: {
          'Content-Type': 'application/json',
          'X-Firebase-Locale': 'ar',
        },
        body: jsonEncode({'requestType': 'VERIFY_EMAIL', 'idToken': token}),
      );
    } catch (_) {}
    final saved = await _writeProfile(
      newUid,
      token,
      fullName: fullName.trim(),
      governorate: governorate,
      phone: p,
      email: email,
      grade: grade,
    );
    await _accountGuard(newUid, token);
    if (!saved) return 'انعمل الحساب بس ما انحفظت بياناتك، سجّل دخول وكمّلها';
    return null;
  }

  /// Google / Apple / Facebook. A known account is signed in at once; a new
  /// one comes back as [SocialPending] for its name, governorate and phone.
  Future<({String? error, SocialPending? pending})> socialSignIn(
    String provider,
  ) async {
    final names = {
      'google.com': 'Google',
      'apple.com': 'Apple',
      'facebook.com': 'Facebook',
    };
    final name = names[provider] ?? provider;
    Map j;
    try {
      j = jsonDecode(await socialPopup(provider)) as Map;
    } catch (_) {
      return (error: 'تعذر الدخول بحساب $name', pending: null);
    }
    if (j['ok'] != true) {
      final code = '${j['code'] ?? ''}';
      if (code.contains('popup-closed') ||
          code.contains('cancelled-popup') ||
          code.contains('user-cancelled')) {
        return (error: '', pending: null);
      }
      final msg = switch (code) {
        'auth/popup-blocked' =>
          'المتصفح منع نافذة $name، اسمح بالنوافذ المنبثقة وحاول مرة ثانية',
        'auth/operation-not-allowed' =>
          'الدخول بحساب $name ما انفعّل بعد، استخدم طريقة ثانية',
        'auth/unauthorized-domain' =>
          'هذا الموقع مو مضاف لقائمة المواقع المسموحة بإعدادات Firebase',
        'auth/network-request-failed' =>
          'تعذر الاتصال بالخادم، تحقق من اتصالك بالإنترنت',
        'auth/account-exists-with-different-credential' =>
          'هذا الإيميل مسجّل بطريقة ثانية، سجّل دخول بيها أول',
        'ak/timeout' => 'نافذة $name ما ردّت، حاول مرة ثانية',
        'ak/no-auth' => 'الدخول بحساب $name يشتغل من التطبيق على المتصفح بس',
        'ak/android-later' =>
          'الدخول بحساب $name ما انفعّل بعد بالتطبيق، استخدم Google أو البريد',
        'ak/google-clientConfigurationError' ||
        'ak/google-providerConfigurationError' ||
        'ak/google-unknownError' => 'دخول Google يحتاج تفعيل بإعدادات Firebase لهذا التطبيق، استخدم البريد هسه',
        _ => 'تعذر الدخول بحساب $name${code.isEmpty ? '' : ' ($code)'}',
      };
      return (error: msg, pending: null);
    }
    final s = SocialPending(
      provider: provider,
      uid: '${j['uid']}',
      idToken: '${j['idToken']}',
      refreshToken: '${j['refreshToken']}',
      expires: DateTime.fromMillisecondsSinceEpoch(
        (j['exp'] as num?)?.toInt() ?? 0,
      ).subtract(const Duration(minutes: 2)),
      email: '${j['email'] ?? ''}',
      name: '${j['name'] ?? ''}',
      photo: '${j['photo'] ?? ''}',
    );
    // a record without a name counts as new: its details are asked
    final known = await hasName(s.uid, s.idToken);
    if (known == null) {
      return (error: 'تعذر قراءة الحساب، تأكد من النت وحاول', pending: null);
    }
    if (!known) {
      // a new account: the one-account-per-device rule first, so the student
      // isn't asked for their details for nothing
      final dev = await _deviceFreeForNew(self: s.uid);
      if (dev != null) return (error: dev, pending: null);
      return (error: null, pending: s);
    }
    final guard = await _accountGuard(s.uid, s.idToken);
    if (guard != null) return (error: guard, pending: null);
    _adopt(s.uid, s.email, s.idToken, s.refreshToken, s.expires);
    await _persist();
    notifyListeners();
    return (error: null, pending: null);
  }

  /// A new Google / Apple / Facebook account: its record, then signed in.
  Future<String?> finishSocial(
    SocialPending s, {
    required String fullName,
    required String governorate,
    String grade = 'scientific',
    required String phone,
  }) async {
    if (fullName.trim().isEmpty) return 'اكتب اسمك الثلاثي';
    if (governorate.isEmpty) return 'اختر محافظتك';
    final p = regPhone(phone);
    if (p.isEmpty) return 'اكتب رقم هاتفك الصحيح (11 رقم يبدي بـ 07)';
    if ((await phoneHolder(p, mine: s.email)).isNotEmpty) {
      return 'هذا الرقم مسجّل بحساب ثاني. إذا هو رقمك سجّل دخول بحسابك القديم';
    }
    final dev = await _deviceFreeForNew(self: s.uid);
    if (dev != null) return dev;
    try {
      if (BanWatch.isOn(await _read('bannedUsers/${s.uid}', s.idToken))) {
        return 'هذا الحساب محظور من المنصة';
      }
    } catch (_) {}
    final ok = await _writeProfile(
      s.uid,
      s.idToken,
      fullName: fullName.trim(),
      governorate: governorate,
      phone: p,
      email: s.email,
      grade: grade,
      photo: s.photo,
    );
    if (!ok) return 'تعذر إنشاء الحساب، حاول مرة ثانية';
    final guard = await _accountGuard(s.uid, s.idToken);
    if (guard != null) return guard;
    _adopt(s.uid, s.email, s.idToken, s.refreshToken, s.expires);
    await _persist();
    notifyListeners();
    return null;
  }

  Future<void> signOut() async {
    uid = null;
    email = null;
    _idToken = null;
    _refreshToken = null;
    await _persist();
    notifyListeners();
  }

  // ----- deleting the account (website: openDeleteAccount / deleteAccount) -----

  /// How this account signs in: 'password', 'google.com', 'apple.com'...
  Future<List<String>> signInWays() async {
    final t = await token();
    if (t == null) return [];
    try {
      final r = await _client.post(
        Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=$apiKey',
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'idToken': t}),
      );
      if (r.statusCode != 200) return [];
      final u = (jsonDecode(r.body)['users'] as List).first as Map;
      return [
        for (final p in (u['providerUserInfo'] as List? ?? const []))
          '${(p as Map)['providerId']}',
      ];
    } catch (_) {
      return [];
    }
  }

  /// Firebase deletes only after a fresh sign-in: the password again, or
  /// the same Google / Apple / Facebook account. Null when it is the owner,
  /// otherwise the message to show ('' when they closed the window).
  Future<String?> confirmOwner({String? password, String? provider}) async {
    final me = uid;
    if (me == null) return 'سجّل دخول أول';
    Map j;
    try {
      if (password != null) {
        if (password.isEmpty) return 'اكتب كلمة السر';
        final r = await _client.post(
          Uri.parse(
            'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$apiKey',
          ),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email,
            'password': password,
            'returnSecureToken': true,
          }),
        );
        j = jsonDecode(r.body) as Map;
        if (r.statusCode != 200) {
          final m = '${j['error']?['message'] ?? ''}';
          return m.contains('TOO_MANY')
              ? 'محاولات كثيرة، جرب بعد شوية'
              : m.contains('PASSWORD') || m.contains('CREDENTIAL')
              ? 'كلمة السر غلط'
              : 'ما كدرت أتأكد منك، تأكد من النت';
        }
        j = {
          'uid': j['localId'],
          'idToken': j['idToken'],
          'refreshToken': j['refreshToken'],
          'exp':
              DateTime.now().millisecondsSinceEpoch +
              (int.tryParse('${j['expiresIn']}') ?? 3600) * 1000,
        };
      } else {
        j = jsonDecode(await socialPopup(provider ?? 'google.com')) as Map;
        if (j['ok'] != true) {
          final code = '${j['code'] ?? ''}';
          return code.contains('closed') || code.contains('cancel')
              ? ''
              : 'ما كدرت أتأكد منك، جرب مرة ثانية';
        }
      }
    } catch (_) {
      return 'ما كدرت أتأكد منك، تأكد من النت';
    }
    if ('${j['uid']}' != me) {
      return 'هذا مو نفس الحساب، اختار الحساب اللي داخل بيه';
    }
    _idToken = '${j['idToken']}';
    _refreshToken = '${j['refreshToken']}';
    _expires = DateTime.fromMillisecondsSinceEpoch(
      (j['exp'] as num?)?.toInt() ?? 0,
    ).subtract(const Duration(minutes: 2));
    await _persist();
    return null;
  }

  /// A new password (غيّر كلمة السر): the current one first, then the new
  /// one. Null when changed, otherwise the message to show. Firebase signs
  /// the other phones out; this one keeps going with the new tokens.
  Future<String?> changePassword(String current, String next) async {
    if (next.length < 6) return 'كلمة السر الجديدة لازم 6 أحرف أو أكثر';
    if (next == current) return 'كلمة السر الجديدة نفس القديمة';
    final who = await confirmOwner(password: current);
    if (who != null) return who;
    try {
      final r = await _client.post(
        Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:update?key=$apiKey',
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'idToken': _idToken,
          'password': next,
          'returnSecureToken': true,
        }),
      );
      final j = jsonDecode(r.body) as Map;
      if (r.statusCode != 200) {
        final m = '${j['error']?['message'] ?? ''}';
        return m.contains('WEAK_PASSWORD')
            ? 'كلمة السر الجديدة ضعيفة، خليها أطول'
            : 'ما تغيّرت، جرب مرة ثانية';
      }
      _idToken = '${j['idToken']}';
      _refreshToken = '${j['refreshToken']}';
      _expires = DateTime.now().add(
        Duration(seconds: (int.tryParse('${j['expiresIn']}') ?? 3600) - 120),
      );
      await _persist();
      return null;
    } catch (_) {
      return 'تعذر الاتصال بالخادم، تحقق من اتصالك بالإنترنت';
    }
  }

  /// Deletes the sign-in account itself (after [confirmOwner]), then signs
  /// out. False when Firebase refused.
  Future<bool> deleteSignIn() async {
    final t = _idToken;
    if (t == null) return false;
    try {
      final r = await _client.post(
        Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:delete?key=$apiKey',
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'idToken': t}),
      );
      if (r.statusCode != 200) return false;
    } catch (_) {
      return false;
    }
    await signOut();
    return true;
  }

  // ----- helpers -----

  static String phoneKey(String p) {
    final d = _westernDigits(p).replaceAll(RegExp(r'[^0-9]'), '');
    return d.length >= 7 && d.length <= 20 ? d : '';
  }

  static String _westernDigits(String s) => s
      .replaceAllMapped(
        RegExp('[٠-٩]'),
        (m) => '${m[0]!.codeUnitAt(0) - 0x0660}',
      )
      .replaceAllMapped(
        RegExp('[۰-۹]'),
        (m) => '${m[0]!.codeUnitAt(0) - 0x06F0}',
      );

  /// The tutor's server ('' when the admin turned the tutor off).
  Future<String> tutorUrl() async {
    final cfg = await Rtdb.instance.get('siteConfig');
    final f = cfg is Map ? cfg['features'] : null;
    if (f is Map && f['tutor'] == false) return '';
    return _workerUrl();
  }

  Future<String> _workerUrl() async {
    final cfg = await Rtdb.instance.get('siteConfig');
    if (cfg is Map) {
      final u = '${cfg['tutorUrl'] ?? ''}'.trim().replaceAll(
        RegExp(r'/+$'),
        '',
      );
      if (RegExp(r'^https://\S+$').hasMatch(u)) return u;
    }
    return defaultWorker;
  }

  Future<String?> _phoneToEmail(String pk) async {
    final url = await _workerUrl();
    if (url.isEmpty) return null;
    try {
      final r = await _client.post(
        Uri.parse('$url/'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'mode': 'phonelogin', 'pk': pk}),
      );
      if (r.statusCode == 200) {
        final j = jsonDecode(r.body);
        return j['e'] is String ? j['e'] : null;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> _needsEmailCheck(String idToken) async {
    try {
      final r = await _client.post(
        Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=$apiKey',
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'idToken': idToken}),
      );
      if (r.statusCode != 200) return false;
      final u = (jsonDecode(r.body)['users'] as List).first as Map;
      if (u['emailVerified'] == true || '${u['email'] ?? ''}'.isEmpty) {
        return false;
      }
      final providers = [
        for (final p in (u['providerUserInfo'] as List? ?? const []))
          '${(p as Map)['providerId']}',
      ];
      if (!providers.contains('password') || providers.contains('google.com')) {
        return false;
      }
      final made = DateTime.fromMillisecondsSinceEpoch(
        int.tryParse('${u['createdAt']}') ?? 0,
        isUtc: true,
      );
      if (!made.isBefore(evFrom)) return true;
      final cfg = await Rtdb.instance.get('siteConfig');
      final a = cfg is Map ? cfg['auth'] : null;
      return a is Map && a['strictOld'] == true;
    } catch (_) {
      return false;
    }
  }

  /// This phone's id, same format the website uses
  Future<String> deviceId() async {
    final p = await SharedPreferences.getInstance();
    var id = p.getString('isp_did') ?? '';
    if (!RegExp(r'^[a-z0-9]{16,40}$').hasMatch(id)) {
      final r = Random.secure();
      const chars = '0123456789abcdefghijklmnopqrstuvwxyz';
      id =
          List.generate(16, (_) => chars[r.nextInt(36)]).join() +
          DateTime.now().millisecondsSinceEpoch.toRadixString(36).substring(2);
      await p.setString('isp_did', id);
    }
    return id;
  }

  /// Does this account's record have a name? False for no record or a
  /// record without one (made outside the sign-up pages, or lost and rebuilt
  /// bare), null when it can't be read.
  Future<bool?> hasName(String id, String token) async {
    try {
      final v = await _read('users/$id/fullName', token);
      return v is String && v.trim().isNotEmpty;
    } catch (_) {
      return null;
    }
  }

  /// A signed-in account without a name: its details are asked before
  /// anything else (see [checkProfile] and the sign-in page).
  SocialPending? pendingProfile;

  /// At start: an account already signed in whose record has no name.
  Future<SocialPending?> checkProfile() async {
    final id = uid, t = await token();
    if (id == null || t == null) return null;
    if (await hasName(id, t) != false) return null;
    return pendingProfile = SocialPending(
      provider: 'password',
      uid: id,
      idToken: t,
      refreshToken: _refreshToken ?? '',
      expires: _expires,
      email: email ?? '',
      name: '',
      photo: '',
    );
  }

  Future<dynamic> _read(String path, String token) async {
    final r = await _client.get(
      Uri.parse('${Rtdb.baseUrl}/$path.json?auth=$token'),
    );
    if (r.statusCode != 200) throw Exception('read $path ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  /// Writes like the website does; a refused write is ignored, as there.
  Future<void> _put(String path, String token, Object value) async {
    try {
      await _client.put(
        Uri.parse('${Rtdb.baseUrl}/$path.json?auth=$token'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(value),
      );
    } catch (_) {}
  }

  /// Same checks as the website's _accountGuard. Returns null when allowed.
  Future<String?> _accountGuard(String uid, String token) async {
    final id = await deviceId();
    try {
      final r = await Future.wait([
        _read('bannedUsers/$uid', token),
        _read('bannedDevices/$id', token),
        _read('deviceOwners/$id', token),
        _read('deviceMulti/$id', token),
        Rtdb.instance.get('siteConfig'),
      ]);
      final ban = r[0], dban = r[1], owner = r[2], multi = r[3], cfg = r[4];
      // a timed ban (until) ends by itself
      final onU = BanWatch.isOn(ban), onD = BanWatch.isOn(dban);
      if (onU || onD) {
        final b = BanWatch.infoOf(onU ? ban : dban);
        final reason = b.reason;
        if (onU && dban == null) {
          await _put('bannedDevices/$id', token, {
            'uid': uid,
            'reason': reason.length > 200 ? reason.substring(0, 200) : reason,
            'at': {'.sv': 'timestamp'},
            if (b.timed) 'until': b.until,
          });
        }
        unawaited(BanWatch.instance.show(b));
        return 'هذا الحساب محظور${reason.isEmpty ? '' : ': $reason'}';
      }
      final features = cfg is Map ? cfg['features'] : null;
      final oneAccount =
          !(features is Map && features['oneAccount'] == false) &&
          multi == null;
      if (oneAccount && owner != null && owner != uid) {
        return 'هذا الجهاز مربوط بحساب ثاني. كل جهاز يشتغل بيه حساب واحد بس. سجّل دخول بحسابك الأصلي، وإذا تحتاج تغيره تواصل ويا إدارة المنصة.';
      }
      if (owner == null && multi == null) {
        await _put('deviceOwners/$id', token, uid);
      }
      await _put('users/$uid/dev/$id', token, {'.sv': 'timestamp'});
    } catch (_) {
      // the website lets the sign-in through when the check itself fails
    }
    return null;
  }

  String _authError(String code) {
    if (code.contains('INVALID_EMAIL')) {
      return 'صيغة البريد الإلكتروني غير صحيحة';
    }
    if (code.contains('EMAIL_NOT_FOUND') ||
        code.contains('INVALID_PASSWORD') ||
        code.contains('INVALID_LOGIN_CREDENTIALS')) {
      return 'البريد أو كلمة المرور غير صحيحة';
    }
    if (code.contains('USER_DISABLED')) return 'هذا الحساب موقوف';
    if (code.contains('TOO_MANY_ATTEMPTS')) {
      return 'محاولات كثيرة جداً، يرجى المحاولة لاحقاً';
    }
    if (code.contains('CONFIGURATION_NOT_FOUND')) {
      return 'خدمة تسجيل الدخول غير مُفعّلة على الخادم حالياً، تواصل مع الدعم';
    }
    return 'تعذر تسجيل الدخول، يرجى المحاولة مرة أخرى';
  }

  /// Reads a private node of the signed-in student (users/{uid}/...).
  Future<dynamic> readMine(String path) async {
    final t = await token();
    if (t == null) return null;
    try {
      return await _read(path, t);
    } catch (_) {
      return null;
    }
  }

  /// GET a node as the signed-in student. Throws when refused or offline.
  Future<dynamic> getAs(String path, {Map<String, String>? query}) async {
    final t = await token();
    if (t == null) throw Exception('signed out');
    final uri = Uri.parse('${Rtdb.baseUrl}/$path.json')
        .replace(queryParameters: {...?query, 'auth': t});
    final r = await _client.get(uri).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw Exception('read $path ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  /// A transaction on one node, like the website's runTransaction: read
  /// the value with its ETag, write [update]'s result only if nobody changed
  /// it in between (if-match), and try again with the new value if they did.
  /// [update] returns null to give up, or [txDelete] to remove the node.
  /// Returns the saved value, or null. [guest] lets a signed-out visitor
  /// try too (for nodes the rules open to everyone).
  static const txDelete = '\u0000delete';
  Future<dynamic> transact(
    String path,
    dynamic Function(dynamic current) update, {
    int tries = 5,
    bool guest = false,
  }) async {
    final t = await token();
    if (t == null && !guest) return null;
    final uri = Uri.parse(
      '${Rtdb.baseUrl}/$path.json${t == null ? '' : '?auth=$t'}',
    );
    try {
      var r = await _client
          .get(uri, headers: {'X-Firebase-ETag': 'true'})
          .timeout(const Duration(seconds: 20));
      for (var i = 0; i < tries; i++) {
        if (r.statusCode != 200 && r.statusCode != 412) return null;
        final etag = r.headers['etag'];
        if (etag == null) return null;
        final next = update(jsonDecode(utf8.decode(r.bodyBytes)));
        if (next == null) return null;
        r = await _client
            .put(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'if-match': etag,
                'X-Firebase-ETag': 'true',
              },
              body: next == txDelete ? 'null' : jsonEncode(next),
            )
            .timeout(const Duration(seconds: 20));
        if (r.statusCode == 200) return next;
        // 412: someone else wrote first; the answer carries the new value and ETag
      }
    } catch (_) {}
    return null;
  }

  /// PATCH (multi-path update) as the signed-in student. True when saved.
  Future<bool> patchAs(String path, Map<String, dynamic> value) async =>
      await patchCode(path, value) == 200;

  /// PATCH where the rules let anyone write (the usage numbers): with the
  /// student's token when there is one. True when saved.
  Future<bool> patchOpen(String path, Map<String, dynamic> value) async {
    try {
      final t = await token();
      final r = await _client
          .patch(
            Uri.parse(
              '${Rtdb.baseUrl}/$path.json${t == null ? '' : '?auth=$t'}',
            ),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(value),
          )
          .timeout(const Duration(seconds: 20));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// The same PATCH, giving the HTTP status (0 when offline or signed out),
  /// so a refusal by the rules (401) can be told apart from no network.
  Future<int> patchCode(String path, Map<String, dynamic> value) async {
    final t = await token();
    if (t == null) return 0;
    try {
      final r = await _client
          .patch(
            Uri.parse(
              '${Rtdb.baseUrl}/${path.isEmpty ? '' : path}.json?auth=$t',
            ),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(value),
          )
          .timeout(const Duration(seconds: 20));
      return r.statusCode;
    } catch (_) {
      return 0;
    }
  }

  /// PUT (set) as the signed-in student. True when saved.
  Future<bool> putAs(String path, Object? value) async {
    final t = await token();
    if (t == null) return false;
    try {
      final r = await _client
          .put(
            Uri.parse('${Rtdb.baseUrl}/$path.json?auth=$t'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(value),
          )
          .timeout(const Duration(seconds: 20));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// A call to the Worker as the signed-in student (same as the website's
  /// workerCall). Throws when signed out, refused or offline.
  Future<Map> workerCall(Map<String, dynamic> body) async {
    final (code, j) = await workerPost(body);
    if (code != 200) throw Exception('worker $code');
    return j;
  }

  /// Same as [workerCall], but a refusal comes back as its status and
  /// body (`{error: ...}`) instead of throwing. Throws when signed out or offline.
  Future<(int, Map)> workerPost(Map<String, dynamic> body) => _post(body);

  /// Isolate private uploads from the tutor's default prompt handler and
  /// never send a selection using a different student's session.
  Future<(int, Map)> profilePost(String owner, Map<String, dynamic> body) =>
      _post(body, expectedUid: owner, path: '/profile-media');

  Future<(int, Map)> profileGiftPost(String owner, Map<String, dynamic> body) =>
      _post(body, expectedUid: owner, path: '/profile-gifts');

  Future<(int, Map)> _post(
    Map<String, dynamic> body, {
    String? expectedUid,
    String path = '',
  }) async {
    final url = await _workerUrl();
    final t = await token();
    if (url.isEmpty ||
        t == null ||
        (expectedUid != null && uid != expectedUid)) {
      throw Exception('signin');
    }
    final sent = jsonEncode(body);
    final r = await _client
        .post(
          Uri.parse('$url$path'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $t',
          },
          body: sent,
        )
        // photos on a slow line: another second for each 60 KB
        .timeout(Duration(seconds: 30 + sent.length ~/ 60000));
    Object? j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {}
    return (r.statusCode, j is Map ? j : const {});
  }

  /// Asks the Worker to send a push notification (as the website does after a message).
  Future<void> notifyPush(String kind, String to, Object mid) async {
    try {
      final url = await _workerUrl();
      final t = await token();
      if (url.isEmpty || t == null) return;
      await _client.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $t',
        },
        body: jsonEncode({
          'mode': 'notify',
          'kind': kind,
          'to': to,
          'mid': mid,
        }),
      );
    } catch (_) {}
  }
}

/// A Google / Apple / Facebook sign-in whose student record is not made yet.
class SocialPending {
  final String provider, uid, idToken, refreshToken, email, name, photo;
  final DateTime expires;
  const SocialPending({
    required this.provider,
    required this.uid,
    required this.idToken,
    required this.refreshToken,
    required this.expires,
    required this.email,
    required this.name,
    required this.photo,
  });
}
