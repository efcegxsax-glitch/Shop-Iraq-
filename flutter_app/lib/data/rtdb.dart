import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Reads the app's Firebase Realtime Database over its REST API.
///
/// Same database as the website, so everything the admin panel changes shows
/// up here too. Only public nodes are read for now (".read": true in the rules);
/// nothing is written, so the website's data can't be damaged.
/// The last good answer of every path is cached, so the app still shows
/// something when there is no internet.
class Rtdb {
  Rtdb._();
  static final instance = Rtdb._();

  static const baseUrl =
      'https://iraqi-student-platform-9918d-default-rtdb.firebaseio.com';

  final _client = http.Client();

  /// GET /path.json with optional query parameters.
  /// Returns the cached copy when the network fails; null if there is none.
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    final uri = Uri.parse('$baseUrl/$path.json')
        .replace(queryParameters: query?.isEmpty ?? true ? null : query);
    final cacheKey = 'rtdb:$uri';
    try {
      final res = await _client.get(uri).timeout(const Duration(seconds: 20));
      if (res.statusCode == 200) {
        final body = utf8.decode(res.bodyBytes);
        _save(cacheKey, body);
        return await decode(body);
      }
    } catch (_) {
      // fall through to the cache
    }
    return cached(path, query: query);
  }

  /// JSON to Dart. A big answer (the leaderboard, with its photos) is read on
  /// a background thread, so the page doesn't stutter while it opens.
  static Future<dynamic> decode(String body) async =>
      body.length < 64 * 1024 ? jsonDecode(body) : compute(jsonDecode, body);

  /// GET without keeping a copy (big nodes such as PDF pieces); null on
  /// failure.
  Future<dynamic> getFresh(String path) async {
    try {
      final res = await _client
          .get(Uri.parse('$baseUrl/$path.json'))
          .timeout(const Duration(seconds: 60));
      if (res.statusCode == 200) return jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {}
    return null;
  }

  /// The answer as it is now, or ok: false when it didn't come (so an empty
  /// node isn't mistaken for no internet).
  Future<({bool ok, Object? v})> read(String path) async {
    try {
      final res = await _client
          .get(Uri.parse('$baseUrl/$path.json'))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 200) {
        final Object? v = await decode(utf8.decode(res.bodyBytes));
        return (ok: true, v: v);
      }
    } catch (_) {}
    return (ok: false, v: null);
  }

  /// The cached copy only (instant, for the first frame).
  Future<dynamic> cached(String path, {Map<String, String>? query}) async {
    final uri = Uri.parse('$baseUrl/$path.json')
        .replace(queryParameters: query?.isEmpty ?? true ? null : query);
    try {
      final prefs = await SharedPreferences.getInstance();
      final s = prefs.getString('rtdb:$uri');
      return s == null ? null : await decode(s);
    } catch (_) {
      return null;
    }
  }

  Future<void> _save(String key, String body) async {
    // base64 images make some nodes big; don't fill the storage with them
    if (body.length > 4 * 1024 * 1024) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, body);
    } catch (_) {}
  }
}
