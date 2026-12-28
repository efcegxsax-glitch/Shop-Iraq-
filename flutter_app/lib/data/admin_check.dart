// Is the signed-in account the admin? The same test as the database rules:
// the panel's own account, or admins/{uid} set to true (any signed-in
// account may read that node). Used to keep admin-only things out of
// students' sight, like the live numbers box in المبادرات.
import 'auth.dart';

const panelAdminEmail = 'panel.admin@iraqi-student-platform.app';

bool adminFrom(String? email, dynamic adminsVal) =>
    email == panelAdminEmail || adminsVal == true;

class AdminCheck {
  AdminCheck._();
  static String? _uid;
  static Future<bool>? _f;

  /// Tests set this to skip the network.
  static bool? debugValue;

  /// True for the admin; false for everyone else, signed out, or offline.
  static Future<bool> mine() {
    if (debugValue != null) return Future.value(debugValue);
    final a = Auth.instance, uid = a.uid;
    if (!a.signedIn || uid == null) return Future.value(false);
    if (_uid == uid && _f != null) return _f!;
    _uid = uid;
    return _f = () async {
      if (adminFrom(a.email, null)) return true;
      try {
        return adminFrom(a.email, await a.getAs('admins/$uid'));
      } catch (_) {
        _f = null; // try again next time
        return false;
      }
    }();
  }
}
