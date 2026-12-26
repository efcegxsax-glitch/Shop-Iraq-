import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/appeal_sheet.dart';
import '../widgets/common.dart' show appNavigatorKey;
import 'auth.dart';

/// What the panel says to one student about cheating, shown once:
/// - warns/{uid} = {at, k: warn | zero | cheat, m, seen}: a warning, a day
///   whose minutes were taken away, or the غشاش badge;
/// - appeals/{uid} = {uid, at, k, t, st: new | ok | no, re}: the student's own
///   objection; the panel's answer (st, re) comes back here.
class AdminWord with WidgetsBindingObserver {
  AdminWord._();
  static final instance = AdminWord._();

  @visibleForTesting
  Future<Object?> Function(String path)? debugGet;
  @visibleForTesting
  Future<bool> Function(String path, Object? value)? debugPut;

  Timer? _t;
  bool _busy = false;

  void start() {
    if (_t != null) return;
    WidgetsBinding.instance.addObserver(this);
    _t = Timer.periodic(const Duration(minutes: 3), (_) => check());
    check();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  static const _warnKey = 'isp_warn_seen', _ansKey = 'isp_appeal_seen';

  Future<void> check() async {
    final a = Auth.instance, uid = a.uid;
    if (_busy || uid == null) return;
    _busy = true;
    try {
      final get = debugGet ?? a.getAs;
      final p = await SharedPreferences.getInstance();
      final r = await Future.wait([get('warns/$uid'), get('appeals/$uid')]);
      if (a.uid != uid) return;
      final w = r[0], o = r[1];
      if (w is Map &&
          w['at'] is num &&
          w['seen'] == null &&
          p.getInt(_warnKey) != (w['at'] as num).toInt()) {
        final c = appNavigatorKey.currentContext;
        if (c == null || !c.mounted) return;
        final no = await showDialog<bool>(
          context: c,
          barrierDismissible: false,
          builder: (_) => AdminWarning(
            kind: '${w['k'] ?? 'warn'}',
            message: '${w['m'] ?? ''}',
          ),
        );
        await p.setInt(_warnKey, (w['at'] as num).toInt());
        try {
          await (debugPut ?? a.putAs)('warns/$uid/seen', {'.sv': 'timestamp'});
        } catch (_) {}
        if (no == true && c.mounted) await openAppeal(c, '${w['k'] ?? 'warn'}');
      }
      if (o is Map &&
          o['at'] is num &&
          (o['st'] == 'ok' || o['st'] == 'no') &&
          p.getInt(_ansKey) != (o['at'] as num).toInt()) {
        final c = appNavigatorKey.currentContext;
        if (c == null || !c.mounted) return;
        await p.setInt(_ansKey, (o['at'] as num).toInt());
        if (!c.mounted) return;
        await showDialog<void>(
          context: c,
          builder: (_) =>
              AppealAnswer(ok: o['st'] == 'ok', message: '${o['re'] ?? ''}'),
        );
      }
    } catch (_) {
      // offline: asked again later
    } finally {
      _busy = false;
    }
  }
}

/// The panel's warning. Pops true when the student objects.
class AdminWarning extends StatelessWidget {
  final String kind, message;
  const AdminWarning({super.key, required this.kind, required this.message});

  @override
  Widget build(BuildContext context) {
    final (title, icon, note) = switch (kind) {
      'zero' => (
        'انحذفت دقايقك لهذا اليوم',
        Icons.timer_off_rounded,
        'إذا تكرر الغش ينحط «غشاش» يم اسمك ويشوفه الكل.',
      ),
      'cheat' => (
        'انحطت عليك شارة غشاش',
        Icons.gpp_bad_rounded,
        'كل الطلاب يشوفونها يم اسمك. إذا تكرر الغش ينحظر حسابك.',
      ),
      _ => (
        'إنذار من الإدارة',
        Icons.warning_amber_rounded,
        'إذا تكرر الشي تنحذف دقايقك لهذا اليوم.',
      ),
    };
    return AlertDialog(
      icon: Icon(icon, color: const Color(0xFFD62839), size: 46),
      title: Text(title, textAlign: TextAlign.center),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (message.trim().isNotEmpty)
              Text(
                message.trim(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, height: 1.6),
              ),
            const SizedBox(height: 10),
            Text(
              note,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, height: 1.6),
            ),
          ],
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('عندي اعتراض'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('فهمت'),
        ),
      ],
    );
  }
}

class AppealAnswer extends StatelessWidget {
  final bool ok;
  final String message;
  const AppealAnswer({super.key, required this.ok, required this.message});

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: Icon(
      ok ? Icons.check_circle_rounded : Icons.info_rounded,
      color: ok ? const Color(0xFF16A34A) : const Color(0xFFD97706),
      size: 46,
    ),
    title: Text(
      ok ? 'انقبل اعتراضك' : 'الإدارة راجعت اعتراضك وما انقبل',
      textAlign: TextAlign.center,
    ),
    content: message.trim().isEmpty
        ? null
        : Text(
            message.trim(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, height: 1.6),
          ),
    actionsAlignment: MainAxisAlignment.center,
    actions: [
      FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('تمام'),
      ),
    ],
  );
}
