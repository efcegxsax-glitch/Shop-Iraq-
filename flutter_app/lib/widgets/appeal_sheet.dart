import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/rtdb.dart';

/// The student's objection: appeals/{uid}, or appeals/{device} from the ban
/// screen, where the account is signed out. One a day.
/// [kind]: stop | warn | zero | cheat | ban.
Future<void> openAppeal(BuildContext context, String kind) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AppealSheet(kind: kind),
    );

/// Tests: takes the row instead of the database.
@visibleForTesting
Future<bool> Function(String kind, String text)? debugAppeal;

Future<bool> sendAppeal(String kind, String text) async {
  if (debugAppeal != null) return debugAppeal!(kind, text);
  final a = Auth.instance;
  const ts = {'.sv': 'timestamp'};
  Map<String, Object?> row(String uid) => {
    'uid': uid,
    'at': ts,
    'k': kind,
    't': text,
    'st': 'new',
  };
  try {
    if (a.signedIn) return await a.putAs('appeals/${a.uid}', row(a.uid!));
    // banned: the phone writes for the account that was banned on it
    final id = await a.deviceId();
    final b = await http
        .get(Uri.parse('${Rtdb.baseUrl}/bannedDevices/$id/uid.json'))
        .timeout(const Duration(seconds: 10));
    final uid = jsonDecode(b.body);
    if (b.statusCode != 200 || uid is! String) return false;
    final r = await http
        .put(
          Uri.parse('${Rtdb.baseUrl}/appeals/$id.json'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(row(uid)),
        )
        .timeout(const Duration(seconds: 10));
    return r.statusCode == 200;
  } catch (_) {
    return false;
  }
}

class AppealSheet extends StatefulWidget {
  final String kind;

  /// Where there is no page to go back from (the ban screen).
  final VoidCallback? onClose;
  const AppealSheet({super.key, required this.kind, this.onClose});
  @override
  State<AppealSheet> createState() => _AppealSheetState();
}

class _AppealSheetState extends State<AppealSheet> {
  final _text = TextEditingController();
  bool _busy = false, _sent = false;
  String _err = '';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _close() =>
      widget.onClose != null ? widget.onClose!() : Navigator.of(context).pop();

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.length < 10) {
      setState(() => _err = 'اكتب شنو صار بجملة على الأقل');
      return;
    }
    setState(() {
      _busy = true;
      _err = '';
    });
    final ok = await sendAppeal(widget.kind, t);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _sent = ok;
      if (!ok) {
        _err = 'ما انرسل. تأكد من النت، وإذا راسل اعتراض اليوم انتظر لباچر.';
      }
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        22,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _sent
            ? [
                const Icon(
                  Icons.mark_email_read_rounded,
                  color: Color(0xFF16A34A),
                  size: 48,
                ),
                const SizedBox(height: 10),
                const Text(
                  'وصل اعتراضك للإدارة. الجواب يطلعلك هنا بالتطبيق.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, height: 1.6),
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: _close, child: const Text('تمام')),
              ]
            : [
                const Text(
                  'اعتراض للإدارة',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                const Text(
                  'إذا انظلمت اكتب شنو صار بالضبط. اعتراض واحد باليوم.',
                  style: TextStyle(fontSize: 13.5, height: 1.6),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _text,
                  maxLength: 500,
                  minLines: 4,
                  maxLines: 7,
                  enabled: !_busy,
                  decoration: InputDecoration(
                    hintText: 'مثلاً: چنت أدرس وفصل النت...',
                    errorText: _err.isEmpty ? null : _err,
                    errorMaxLines: 3,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: _busy ? null : _send,
                  child: Text(_busy ? 'جاي ينرسل...' : 'أرسل'),
                ),
                TextButton(
                  onPressed: _busy ? null : _close,
                  child: const Text('رجوع'),
                ),
              ],
      ),
    ),
  );
}
