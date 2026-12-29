import 'dart:async';
import 'dart:math';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'auth.dart';
import 'nutrition.dart';
import 'push.dart';
import 'study_block.dart';
import 'timetable.dart';

/// One reminder the phone shows by itself at [at], even when the app is
/// closed. [go] is where a tap leads: 'table', `food:<meal>` or 'water'.
class Reminder {
  final int id;
  final DateTime at;
  final String title, body, go;
  const Reminder(this.id, this.at, this.title, this.body, this.go);

  @override
  String toString() => '$id ${at.toIso8601String()} $title';
}

/// جدولي: a reminder [rem.before] minutes before every lecture of today and
/// the next two days (the same words as the website's _tbPushRun / _tbTick).
List<Reminder> lectureReminders(Timetable? d, DateTime now) {
  if (d == null || d.rem['on'] != true) return const [];
  final before = (d.rem['before'] as num?)?.toInt() ?? 10;
  final out = <Reminder>[];
  final t = d.times;
  for (var k = 0; k < 3; k++) {
    final day = DateTime(now.year, now.month, now.day + k), g = day.weekday % 7;
    if (d.day(g) != 1) continue;
    for (var p = 0; p < t.length; p++) {
      final c = d.cell(g, p), sb = c == null ? null : d.sub(c['s']);
      if (sb == null) continue;
      final m = tbMins(t[p][0]);
      final at = DateTime(
        day.year,
        day.month,
        day.day,
        m ~/ 60,
        m % 60 - before,
      );
      if (!at.isAfter(now.add(const Duration(seconds: 30)))) continue;
      final note = '${c!['t'] ?? ''}';
      out.add(
        Reminder(
          100 + out.length,
          at,
          'محاضرة ${sb['n']} بعد $before دقيقة',
          'الساعة ${t[p][0]}${note.isNotEmpty ? ' - $note' : ''}. جهّز كتابك ودفترك.',
          'table',
        ),
      );
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out.length > 40 ? out.sublist(0, 40) : out;
}

/// غذائي ومائي: a quarter of an hour before each meal that is not logged yet,
/// and water every [every] minutes inside the day's hours while the cups are
/// under the goal (the website's _nutTick), for today and tomorrow.
List<Reminder> nutReminders(NutData o, DateTime now) {
  final out = <Reminder>[];
  var id = 300;
  for (var k = 0; k < 2; k++) {
    final day = DateTime(now.year, now.month, now.day + k), d = nutDate(day);
    final rec = o.peek(d);
    if (o.mealOn) {
      for (final meal in const ['breakfast', 'lunch', 'dinner']) {
        if (NutData.mealsOf(rec).any((x) => x['meal'] == meal)) continue;
        if (o.sent['$d:$meal'] != null) continue;
        final m = nutMin(o.meals[meal]) - 15;
        final at = DateTime(day.year, day.month, day.day, m ~/ 60, m % 60);
        if (!at.isAfter(now)) continue;
        final name = nutMeals[meal]!.$1;
        out.add(
          Reminder(
            id++,
            at,
            'قرب موعد $name',
            'باقي 15 دقيقة على $name. لا تفوّت $name، الأكل الزين يقوي ذاكرتك. سجّل شنو أكلت حتى أكلك رأيي بيه.',
            'food:$meal',
          ),
        );
      }
    }
    if (o.waterOn) {
      final cups = NutData.cupsOf(rec);
      var left = o.goal - cups.length;
      final f = nutMin(o.from), to = nutMin(o.to);
      final start = DateTime(day.year, day.month, day.day, f ~/ 60, f % 60);
      final end = DateTime(day.year, day.month, day.day, to ~/ 60, to % 60);
      final every = Duration(minutes: max(15, o.every));
      final last = [
        start.millisecondsSinceEpoch,
        if (cups.isNotEmpty) cups.last.toInt(),
        ((o.sent['$d:w'] as num?) ?? 0).toInt(),
      ].reduce(max);
      var at = DateTime.fromMillisecondsSinceEpoch(last).add(every);
      // when the time has passed already, the next one comes a minute from now
      if (!at.isAfter(now)) at = now.add(const Duration(minutes: 1));
      while (left > 0 && !at.isAfter(end) && out.length < 60) {
        out.add(
          Reminder(
            id++,
            at,
            'وكت الماي',
            'هدفك اليوم ${o.goal} أكواب. كوب ماي هسه يصحّي مخك ويرجعلك التركيز.',
            'water',
          ),
        );
        left--;
        at = at.add(every);
      }
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

/// The reminders scheduled on the phone itself (Android), so جدولي's lectures
/// and غذائي ومائي's meals and water are told even when the app is closed.
/// They are planned again whenever the timetable, the food page, the
/// notification switches or the account change, and each time the app opens.
class Reminders {
  Reminders._();
  static final instance = Reminders._();

  final _plugin = FlutterLocalNotificationsPlugin();

  /// Opens the page a tapped reminder is about (set by main.dart).
  void Function(String go)? onOpen;

  /// The phone shows the reminders itself (so the in-app ones stay quiet).
  bool active = false;

  bool _started = false;
  String? _pending;
  Timer? _soon;
  String _sig = '';

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// iPhone: shown as a banner even while the app is open. The phone keeps
  /// at most 64 waiting notifications, so the plan is cut at [iosMax].
  static const iosDetails = DarwinNotificationDetails(
    presentAlert: true,
    presentBanner: true,
    presentList: true,
    presentSound: true,
  );
  static const iosMax = 56;
  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  static const _channel = AndroidNotificationDetails(
    'isp_reminders',
    'تذكيرات الدراسة',
    channelDescription: 'تذكير المحاضرات والأكل والماي',
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_stat_onesignal_default',
    color: Color(0xFF1C5B3A),
  );

  /// The channel the server's pushes are shown in (PUSH_LOOK's
  /// existing_android_channel_id in tutor-worker). Its importance is the
  /// highest, so a push pops down over the screen like other apps' do; the
  /// library's own fallback channel ("Miscellaneous") only lands in the shade.
  /// A channel's importance can not be raised once made, hence a new id.
  static const alertChannel = AndroidNotificationChannel(
    'akadmy_alerts',
    'إشعارات أكاديمي',
    description: 'الرسائل والمكالمات والأخبار وتذكيرات الدراسة',
    importance: Importance.max,
  );

  static Future<void> createAlertChannel(
    FlutterLocalNotificationsPlugin p,
  ) async {
    await p
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(alertChannel);
  }

  Future<void> start() async {
    if (_started || !supported) return;
    _started = true;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_onesignal_default'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: _response,
        onDidReceiveBackgroundNotificationResponse: blockActionInBackground,
      );
      BlockAlarm.plugin = _plugin;
      await createAlertChannel(_plugin);
      if (_ios) {
        // the iPhone asks once; without leave the in-app notes stay on
        final ok = await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true, badge: false);
        if (ok != true) {
          _started = false;
          return;
        }
      }
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        _tapped(launch!.notificationResponse?.payload);
      }
      active = true;
      Auth.instance.addListener(soon);
      NutStore.instance.addListener(soon);
      Push.instance.addListener(soon);
      TimetableStore.instance.onSaved = soon;
      soon();
    } catch (e) {
      active = false;
      debugPrint('reminders: $e');
    }
  }

  void _response(NotificationResponse r) {
    final go = r.payload ?? '';
    if (go.startsWith('block:')) {
      // a study session's end: «كمّل», or a tap that just opens the app
      if (r.actionId == 'more') unawaited(BlockAlarm.pressed(go.substring(6)));
      return;
    }
    _tapped(go);
  }

  void _tapped(String? go) {
    if (go == null || go.isEmpty || go.startsWith('block:')) return;
    _pending = go;
    ready();
  }

  /// The page is ready for a tapped reminder.
  void ready() {
    final go = _pending, open = onOpen;
    if (go == null || open == null) return;
    _pending = null;
    open(go);
  }

  /// Plans again a moment later (several changes come together).
  void soon() {
    if (!_started) return;
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 1), () => unawaited(plan()));
  }

  Future<void> plan() async {
    if (!active) return;
    final now = DateTime.now();
    final list = [
      if (Push.instance.isOn('lec'))
        ...lectureReminders(await TimetableStore.instance.load(), now),
      ...nutReminders(await NutStore.instance.load(), now),
    ];
    final sig = list.join('|');
    if (sig == _sig) return;
    try {
      // the reminders only: a study session's end stays
      for (final r in await _plugin.pendingNotificationRequests()) {
        if (!BlockAlarm.isBlockId(r.id)) await _plugin.cancel(id: r.id);
      }
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final exact = await android?.canScheduleExactNotifications() ?? false;
      for (final r in _ios ? list.take(iosMax) : list) {
        await _plugin.zonedSchedule(
          id: r.id,
          title: r.title,
          body: r.body,
          scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
          notificationDetails: const NotificationDetails(
            android: _channel,
            iOS: iosDetails,
          ),
          androidScheduleMode: exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          payload: r.go,
        );
      }
      _sig = sig;
    } catch (e) {
      debugPrint('reminders plan: $e');
    }
  }
}
