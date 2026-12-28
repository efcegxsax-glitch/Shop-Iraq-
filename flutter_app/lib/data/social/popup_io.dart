import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

/// The Web client of the Firebase project (the same one the website's
/// Android app uses): Google gives back an ID token for it, and Firebase
/// signs in with that token.
const _webClientId =
    '16734952715-2kq836nngnijovq262o4vd5414u07t13.apps.googleusercontent.com';
/// The iPhone client (GoogleService-Info.plist of iq.academy.academyApp).
const _iosClientId =
    '16734952715-5reies577af9vvb446q8alnn394omdkq.apps.googleusercontent.com';
const _apiKey = 'AIzaSyBTb8xXZka320h1vS9Przl4ygzHXwesUWI';

bool _ready = false;

/// On the phone: Google's own account picker, then Firebase's REST sign-in.
/// Answers in the same JSON shape as the browser's pop-up (web/social.js).
Future<String> socialPopup(String provider) async {
  String fail(String code, [String msg = '']) =>
      jsonEncode({'ok': false, 'code': code, 'msg': msg});
  if (provider != 'google.com') {
    return fail('ak/android-later');
  }
  String idToken;
  try {
    final g = GoogleSignIn.instance;
    if (!_ready) {
      await g.initialize(
        clientId: Platform.isIOS ? _iosClientId : null,
        serverClientId: _webClientId,
      );
      _ready = true;
    }
    final acc = await g
        .authenticate(scopeHint: const ['email', 'profile'])
        .timeout(const Duration(seconds: 90));
    final t = acc.authentication.idToken;
    if (t == null || t.isEmpty) return fail('ak/no-token');
    idToken = t;
  } on GoogleSignInException catch (e) {
    if (e.code == GoogleSignInExceptionCode.canceled ||
        e.code == GoogleSignInExceptionCode.interrupted) {
      return fail('auth/popup-closed-by-user');
    }
    return fail('ak/google-${e.code.name}', e.description ?? '');
  } on TimeoutException {
    return fail('ak/google-clientConfigurationError');
  } catch (e) {
    return fail('ak/google', '$e');
  }
  try {
    final r = await http.post(
      Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=$_apiKey',
      ),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'postBody':
            'id_token=${Uri.encodeQueryComponent(idToken)}&providerId=google.com',
        'requestUri': 'http://localhost',
        'returnSecureToken': true,
        'returnIdpCredential': true,
      }),
    );
    final j = jsonDecode(r.body) as Map;
    if (r.statusCode != 200) {
      final m = '${j['error']?['message'] ?? ''}';
      if (m.contains('OPERATION_NOT_ALLOWED')) {
        return fail('auth/operation-not-allowed');
      }
      return fail('ak/idp', m);
    }
    final secs = int.tryParse('${j['expiresIn']}') ?? 3600;
    return jsonEncode({
      'ok': true,
      'uid': j['localId'],
      'idToken': j['idToken'],
      'refreshToken': j['refreshToken'],
      'exp': DateTime.now().millisecondsSinceEpoch + secs * 1000,
      'email': j['email'] ?? '',
      'name': j['displayName'] ?? j['fullName'] ?? '',
      'photo': j['photoUrl'] ?? '',
    });
  } catch (_) {
    return fail('auth/network-request-failed');
  }
}
