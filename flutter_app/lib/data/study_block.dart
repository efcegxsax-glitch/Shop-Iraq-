import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'reminders.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

/// Study blocks: no timer that gives points counts on and on by itself.
///
/// The student picks how long a session is ([blockLens]). Through it
/// nothing asks or interrupts: the app can be left for YouTube. When it
/// ends the timer stops counting, the minutes stay counted, and a
/// notification says so with a «كمّل» button; only a press starts the next
/// session. One asleep gets one session, not hours.
///
/// Timers with a fixed length of their own (الحصاد, البوصلة, الطيارة…)
/// stop the same way every [blockMax] minutes.

const blockLens = [25, 50, 90];
const blockDefault = 50, blockMax = 90;
const blockLenKey = 'isp_block_len', blockMoreKey = 'isp_block_more';

/// The sessions' part of a timer's run: [len] the chosen length and [goal]
/// the minute this session ends at (it grows by [len] at each «كمّل»).
mixin BlockRun {
  int len = blockDefault, goal = blockDefault;

  /// The most one run counts (its timer's limit).
  int get maxMins;

  /// The most the run counts until the next «كمّل».
  int get capMs => math.min(goal, maxMins) * 60000;

  /// This session is over and another can follow.
  bool blockDone(int elapsedMs) => goal < maxMins && elapsedMs >= goal * 60000;

  /// Starts the next session.
  void nextBlock() => goal = math.min(maxMins, goal + len);

  void blockStart(int minutes) {
    len = blockFix(minutes);
    goal = len;
  }

  Map<String, Object?> get blockJson => {'len': len, 'goal': goal};

  /// A run saved before sessions came keeps its old limit.
  void readBlock(Map j) {
    len = blockFix(j['len']);
    final g = j['goal'];
    goal = g is num && g > 0 ? g.toInt() : maxMins;
  }
}

/// One of [blockLens] ([blockDefault] for anything else).
int blockFix(Object? m) =>
    m is num && blockLens.contains(m.toInt()) ? m.toInt() : blockDefault;

/// The length the student chose last.
class BlockLen {
  static int last = blockDefault;
  static Future<int> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      last = blockFix(p.getInt(blockLenKey));
    } catch (_) {}
    return last;
  }

  static Future<void> pick(int m) async {
    last = blockFix(m);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(blockLenKey, last);
    } catch (_) {}
  }
}

/// The notification at a session's end, with its «كمّل» button. The
/// button works without opening the app: the press is kept on the phone
/// and the timer takes it (with the time it was pressed) when it next looks.
class BlockAlarm {
  static const kinds = [
    'room',
    'glow',
    'shan',
    'window',
    'train',
    'harvest',
    'compass',
    'baghdad',
    'flight',
  ];
  static const _base = 7700;
  static bool isBlockId(int id) => id >= _base && id < _base + 100;

  /// Set by Reminders once the phone's notifications are ready.
  static FlutterLocalNotificationsPlugin? plugin;

  /// Tests: what was asked, instead of the phone.
  static List<String>? debugCalls;

  static const _channel = AndroidNotificationDetails(
    'isp_blocks',
    'نهاية جلسة الدراسة',
    channelDescription: 'يخبرك من تخلص الجلسة حتى تكمّل وحدة ثانية',
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_stat_onesignal_default',
    color: Color(0xFF1C5B3A),
    actions: [
      AndroidNotificationAction(
        'more',
        'كمّل جلسة ثانية',
        cancelNotification: true,
      ),
    ],
  );

  /// The notification for [kind] [inMs] from now ([title]: the timer's name,
  /// [mins]: the minutes this session).
  static Future<void> set(
    String kind,
    int inMs, {
    required String title,
    required int mins,
  }) async {
    final i = kinds.indexOf(kind);
    if (i < 0) return;
    final calls = debugCalls;
    if (calls != null) {
      calls.add('set:$kind:${(inMs / 60000).round()}');
      return;
    }
    final p = plugin;
    if (p == null) return;
    try {
      final android = p
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final exact = await android?.canScheduleExactNotifications() ?? false;
      await p.zonedSchedule(
        id: _base + i,
        title: '$title: خلصت الجلسة',
        body: 'انحسبتلك $mins دقيقة. خذ استراحة، ومن تريد اضغط «كمّل».',
        scheduledDate: tz.TZDateTime.from(
          DateTime.now().add(Duration(milliseconds: math.max(1000, inMs))),
          tz.UTC,
        ),
        notificationDetails: const NotificationDetails(
          android: _channel,
          iOS: Reminders.iosDetails,
        ),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'block:$kind',
      );
    } catch (e) {
      debugPrint('block alarm: $e');
    }
  }

  static Future<void> clear(String kind) async {
    final i = kinds.indexOf(kind);
    if (i < 0) return;
    final calls = debugCalls;
    if (calls != null) {
      calls.add('clear:$kind');
      return;
    }
    try {
      await plugin?.cancel(id: _base + i);
    } catch (_) {}
  }

  /// «كمّل» pressed on the notification: kept for the timer.
  static Future<void> pressed(String kind, {int? wall}) async {
    final p = await SharedPreferences.getInstance();
    final m = _read(p);
    m[kind] = wall ?? DateTime.now().millisecondsSinceEpoch;
    await p.setString(blockMoreKey, jsonEncode(m));
  }

  /// A «كمّل» pressed for [kind]: how long ago (ms), or null. Taken once.
  static Future<int?> take(String kind) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.reload();
      final m = _read(p);
      final at = m.remove(kind);
      if (at is! num) return null;
      await p.setString(blockMoreKey, jsonEncode(m));
      return math.max(0, DateTime.now().millisecondsSinceEpoch - at.toInt());
    } catch (_) {
      return null;
    }
  }

  /// Forgets a press (a new run starts fresh).
  static Future<void> drop(String kind) async {
    try {
      final p = await SharedPreferences.getInstance();
      final m = _read(p);
      if (m.remove(kind) != null) {
        await p.setString(blockMoreKey, jsonEncode(m));
      }
    } catch (_) {}
  }

  static Map<String, Object?> _read(SharedPreferences p) {
    try {
      final v = jsonDecode(p.getString(blockMoreKey) ?? '{}');
      if (v is Map) return Map<String, Object?>.from(v);
    } catch (_) {}
    return {};
  }
}

/// The «كمّل» button pressed with the app away (a background isolate).
@pragma('vm:entry-point')
Future<void> blockActionInBackground(NotificationResponse r) async {
  if (r.actionId != 'more') return;
  final go = r.payload ?? '';
  if (!go.startsWith('block:')) return;
  await BlockAlarm.pressed(go.substring(6));
}
