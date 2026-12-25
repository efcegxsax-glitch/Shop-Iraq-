import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'subject_chip.dart';

/// The phone's screen stays on while a timer page is open (a student
/// studying from the screen shouldn't see it go dark). Counted, because a
/// timer can open another on top, and وضع التركيز also holds it itself.
class ScreenOn {
  static final _holders = <Object>{};

  /// Open holders now (for tests).
  static int get count => _holders.length;

  static const _kOn = 'isp_screen_on';

  /// The student's switch (المؤقتات ← إعدادات المؤقتات); on by default.
  static bool enabled = true;

  /// Reads the switch (at start).
  static Future<void> init() async {
    try {
      enabled = (await SharedPreferences.getInstance()).getBool(_kOn) ?? true;
    } catch (_) {}
  }

  static Future<void> setEnabled(bool on) async {
    enabled = on;
    if (_holders.isNotEmpty) _set(on);
    try {
      await (await SharedPreferences.getInstance()).setBool(_kOn, on);
    } catch (_) {}
  }

  static void hold(Object who) {
    if (_holders.add(who) && _holders.length == 1 && enabled) _set(true);
  }

  static void release(Object who) {
    if (_holders.remove(who) && _holders.isEmpty && enabled) _set(false);
  }

  static void _set(bool on) {
    try {
      WakelockPlus.toggle(enable: on).catchError((_) {});
    } catch (_) {}
  }
}

/// Add to a timer page's State: the screen stays on while it is open.
mixin KeepScreenOn<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    ScreenOn.hold(this);
  }

  @override
  void dispose() {
    ScreenOn.release(this);
    super.dispose();
  }
}

/// إعدادات المؤقتات: the screen-on switch.
void showTimerSettings(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'إعدادات المؤقتات',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              const SubjectChip(),
              SwitchListTile(
                key: const Key('screen-on-switch'),
                value: ScreenOn.enabled,
                title: const Text('خلّي الشاشة شغالة'),
                subtitle: const Text(
                  'الشاشة ما تطفى وانت بأي مؤقت. طفّيه إذا تريد توفّر البطارية.',
                ),
                onChanged: (v) async {
                  await ScreenOn.setEnabled(v);
                  set(() {});
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
