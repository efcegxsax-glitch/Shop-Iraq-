import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// The phone's screen stays on while a timer page is open (a student
/// studying from the screen shouldn't see it go dark). Counted, because a
/// timer can open another on top, and وضع التركيز also holds it itself.
class ScreenOn {
  static final _holders = <Object>{};

  /// Open holders now (for tests).
  static int get count => _holders.length;

  static void hold(Object who) {
    if (_holders.add(who) && _holders.length == 1) _set(true);
  }

  static void release(Object who) {
    if (_holders.remove(who) && _holders.isEmpty) _set(false);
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
