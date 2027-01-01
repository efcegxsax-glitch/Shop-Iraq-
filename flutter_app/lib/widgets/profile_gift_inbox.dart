import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/profile_gifts.dart';
import '../screens/profile_gift_gallery.dart';
import 'common.dart';

bool _presenting = false;
(String, String)? _dismissed;

/// A push carries only identifiers. Fetch all personal content under the
/// active account, and don't interrupt another screen with automatic delivery.
Future<void> openProfileGift({
  String? id,
  String? recipient,
  bool Function()? homeVisible,
}) async {
  final uid = Auth.instance.uid;
  final nav = appNavigatorKey.currentState;
  if (uid == null ||
      nav == null ||
      recipient != null && recipient != uid ||
      _presenting) {
    return;
  }
  bool visible() =>
      nav.mounted &&
      Auth.instance.uid == uid &&
      (id != null ||
          (!nav.canPop() &&
              homeVisible?.call() == true &&
              WidgetsBinding.instance.lifecycleState ==
                  AppLifecycleState.resumed));
  if (!visible()) return;
  _presenting = true;
  final gifts = ProfileGifts(uid);
  try {
    final gift = await gifts.inbox(id: id);
    if (!visible()) return;
    if (gift == null) {
      if (id != null) {
        appMessengerKey.currentState?.showSnackBar(
          const SnackBar(content: Text('الهدية غير متاحة')),
        );
      }
      return;
    }
    if (id == null && _dismissed == (uid, gift.id)) return;
    final changed = await nav.push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ProfileGiftView(gifts: gifts, gift: gift, owner: true),
      ),
    );
    if (changed != true && gifts.active) _dismissed = (uid, gift.id);
  } on GiftIssue catch (e) {
    if (id != null && visible()) {
      appMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(e.text)),
      );
    }
  } finally {
    _presenting = false;
  }
}

/// Mounted on the home tab only. Checking the inbox is optional, so a
/// missing Worker deployment never blocks app startup or profile loading.
class ProfileGiftInbox extends StatefulWidget {
  const ProfileGiftInbox({super.key});
  @override
  State<ProfileGiftInbox> createState() => _InboxState();
}

class _InboxState extends State<ProfileGiftInbox> {
  Timer? _check;
  late final AppLifecycleListener _lifecycle;
  @override
  void initState() {
    super.initState();
    Auth.instance.addListener(_schedule);
    _lifecycle = AppLifecycleListener(onResume: _schedule, onPause: _cancel);
    _schedule();
  }

  void _cancel() => _check?.cancel();
  void _schedule() {
    _cancel();
    if (Auth.instance.signedIn) {
      _check = Timer(const Duration(seconds: 5), _poll);
    }
  }

  void _poll() {
    if (!mounted || !Auth.instance.signedIn) return;
    _check = Timer(const Duration(minutes: 2), _poll);
    unawaited(openProfileGift(homeVisible: () => mounted));
  }

  @override
  void dispose() {
    _cancel();
    _lifecycle.dispose();
    Auth.instance.removeListener(_schedule);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
