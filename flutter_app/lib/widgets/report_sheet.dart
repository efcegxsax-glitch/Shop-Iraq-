// إبلاغ للإدارة: one sheet for every kind of content (the website's
// reportContent / rpSend). reports/{id} is written by the reporter and read
// by the admin panel only; the reported student is not told.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth.dart';
import '../screens/chat_pages.dart' show MyProfile;
import 'common.dart';

const reportReasons = [
  ('abuse', 'شتائم وإساءة'),
  ('bully', 'تنمر أو تحرش'),
  ('inappropriate', 'محتوى غير لائق'),
  ('cheat', 'غش أو معلومات مضللة'),
  ('spam', 'إعلان أو إزعاج'),
  ('fake', 'انتحال شخصية'),
  ('other', 'سبب ثاني'),
];

/// [type] is one of user, message, thread, answer, dream, idea, vent, room.
Future<void> showReportSheet(
  BuildContext context, {
  required String type,
  String targetUid = '',
  String ref = '',
  String snippet = '',
}) async {
  void toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));
  final a = Auth.instance;
  if (!a.signedIn) return toast('سجّل دخولك حتى تبلّغ');
  if (targetUid.isNotEmpty && targetUid == a.uid) {
    return toast('هذا المحتوى مالتك');
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ReportBody(
      type: type,
      targetUid: targetUid.length > 80 ? targetUid.substring(0, 80) : targetUid,
      ref: ref.length > 120 ? ref.substring(0, 120) : ref,
      snippet: () {
        final s = snippet.replaceAll(RegExp(r'\s+'), ' ').trim();
        return s.length > 300 ? s.substring(0, 300) : s;
      }(),
    ),
  );
}

class _ReportBody extends StatefulWidget {
  const _ReportBody({
    required this.type,
    required this.targetUid,
    required this.ref,
    required this.snippet,
  });
  final String type, targetUid, ref, snippet;
  @override
  State<_ReportBody> createState() => _ReportBodyState();
}

class _ReportBodyState extends State<_ReportBody> {
  String reason = '';
  final note = TextEditingController();
  bool busy = false, sent = false;

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Future<void> _send() async {
    if (reason.isEmpty) return _toast('اختار نوع المشكلة');
    final p = await SharedPreferences.getInstance();
    List sentList = [];
    try {
      sentList = jsonDecode(p.getString('isp_rp_sent') ?? '[]') as List;
    } catch (_) {}
    final key =
        '${widget.type}|${widget.ref.isNotEmpty ? widget.ref : widget.targetUid}';
    if (!mounted) return;
    if (sentList.contains(key)) {
      _toast('بلّغت عن هذا من قبل، الإدارة راح تراجعه');
      Navigator.pop(context);
      return;
    }
    final last = int.tryParse(p.getString('isp_rp_at') ?? '') ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - last < 15000) return _toast('استنى شوية وبلّغ مرة ثانية');
    setState(() => busy = true);
    final me = await MyProfile.get();
    final name = '${me['fullName'] ?? 'طالب'}';
    final n = note.text.trim();
    final payload = <String, dynamic>{
      'id': now,
      'reporterUid': Auth.instance.uid,
      'reporterName': name.length > 60 ? name.substring(0, 60) : name,
      'type': widget.type,
      'reason': reportReasons.firstWhere((x) => x.$1 == reason).$2,
      'createdAt': now,
      'status': 'open',
      if (widget.targetUid.isNotEmpty) 'targetUid': widget.targetUid,
      if (RegExp(r'^[A-Za-z0-9_/-]{1,120}$').hasMatch(widget.ref))
        'ref': widget.ref,
      if (widget.snippet.isNotEmpty) 'snippet': widget.snippet,
      if (n.isNotEmpty) 'note': n.length > 300 ? n.substring(0, 300) : n,
    };
    final ok = await Auth.instance.putAs('reports/$now', payload);
    if (!mounted) return;
    if (!ok) {
      setState(() => busy = false);
      return _toast('تعذر إرسال البلاغ، حاول مرة ثانية');
    }
    sentList.add(key);
    final keep = sentList.length > 200
        ? sentList.sublist(sentList.length - 200)
        : sentList;
    await p.setString('isp_rp_sent', jsonEncode(keep));
    await p.setString('isp_rp_at', '${DateTime.now().millisecondsSinceEpoch}');
    if (mounted) setState(() => sent = true);
  }

  @override
  Widget build(BuildContext context) {
    final pad = EdgeInsets.fromLTRB(
      18,
      0,
      18,
      18 + MediaQuery.viewInsetsOf(context).bottom,
    );
    if (sent) {
      return Padding(
        padding: pad,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 28,
              backgroundColor: AppColors.green,
              child: Icon(Icons.check_rounded, color: Colors.white, size: 32),
            ),
            const SizedBox(height: 10),
            const Text(
              'وصل بلاغك، شكراً',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const Text(
              'الإدارة تراجعه وتتصرف.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('تمام'),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: pad,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.alertBg,
                child: Icon(Icons.flag_outlined, color: AppColors.red),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'إبلاغ للإدارة',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'ما يعرف الشخص إنك بلّغت',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (widget.snippet.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.chip,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                widget.snippet,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
            ),
          const SizedBox(height: 12),
          const Text(
            'شنو المشكلة؟',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (k, t) in reportReasons)
                ChoiceChip(
                  label: Text(t),
                  selected: reason == k,
                  onSelected: (_) => setState(() => reason = k),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: note,
            maxLines: 2,
            maxLength: 300,
            decoration: const InputDecoration(
              hintText: 'تفاصيل إضافية (اختياري)',
              border: OutlineInputBorder(),
            ),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: busy ? null : _send,
            icon: const Icon(Icons.send_rounded),
            label: const Text('أرسل البلاغ'),
          ),
          const SizedBox(height: 8),
          const Text(
            'الإدارة تراجع البلاغات وتحذف المحتوى المخالف وتحظر اللي يكرر الإساءة.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
