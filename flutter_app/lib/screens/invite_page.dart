import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/auth.dart';
import '../widgets/common.dart';
import '../widgets/share_card.dart';

/// ادعُ زملاءك (js/invite.js): the student's own invite link (the website,
/// with `?ref=<uid>`), ready-made messages, one-tap share buttons, a picture
/// for stories, and the friends who signed up through the link
/// (refJoin/{me}/{friend}, written by the new student on the website).

const inviteMiles = [
  (1, 'أول صديق', Icons.person_add_alt_1),
  (3, 'سفير', Icons.campaign),
  (5, 'نجم المدرسة', Icons.star),
  (10, 'قائد', Icons.workspace_premium),
  (25, 'أسطورة', Icons.local_fire_department),
  (50, 'بطل العراق', Icons.emoji_events),
];

final inviteMessages = <(String, String Function(String))>[
  (
    'ودّي',
    (u) =>
        'شباب وبنات الإعدادية، لكيت تطبيق يفيدكم هواي: أخبار وزارة التربية أولاً بأول، مؤقت دراسة بخلفيات حلوة، غرفة تدرسون بيها وياي أصدقائكم، وإدارة مصاريف ومحاضرات.. كله ببلاش \n$u',
  ),
  (
    'مختصر',
    (u) =>
        'جرّب تطبيق أكـادمي السادس للطلاب، أخبار ودراسة وتحدي ونقاط، ببلاش:\n$u',
  ),
  (
    'للمجموعات',
    (u) =>
        'إعلان للطلاب\nتطبيق "أكـادمي السادس" يجمع لك: أخبار وزارة التربية، مؤقت المذاكرة، جدول المحاضرات، غرفة دراسة جماعية، ومعلم ذكي يساعدك.\nسجّل هسه من هنا:\n$u',
  ),
  ('ستوري', (u) => 'دراستي صارت أحلى مع أكـادمي السادس، حمّله وادرس وياي:\n$u'),
];

const _palettes = [
  [Color(0xFF0F172A), Color(0xFF2563EB), Color(0xFF7C3AED)],
  [Color(0xFF052E2B), Color(0xFF0D9488), Color(0xFF34D399)],
  [Color(0xFF3B0764), Color(0xFFC026D3), Color(0xFFFB7185)],
  [Color(0xFF1C1917), Color(0xFFEA580C), Color(0xFFFBBF24)],
  [Color(0xFF0C1A3D), Color(0xFF0891B2), Color(0xFF60A5FA)],
];

String inviteLink(String? uid) =>
    legacySiteUrl + (uid != null && uid.isNotEmpty ? '?ref=$uid' : '');

/// The message with the link at its end (unless the student kept it inside).
String inviteFull(String text, String link) =>
    text.contains(link) ? text : '$text\n$link';

/// Progress towards the next title: (next or null, percent).
((int, String, IconData)?, int) inviteProgress(int n) {
  final next = inviteMiles.where((m) => m.$1 > n).firstOrNull;
  final prevs = inviteMiles.where((m) => m.$1 <= n);
  final prev = prevs.isEmpty ? 0 : prevs.last.$1;
  if (next == null) return (null, 100);
  return (next, ((n - prev) / (next.$1 - prev) * 100).round());
}

/// The website's share links for each channel.
Uri? inviteShareUri(String ch, String msg, String link) {
  final rest = msg.replaceFirst(link, '').trim();
  final e = Uri.encodeComponent;
  return switch (ch) {
    'wa' => Uri.parse('https://wa.me/?text=${e(msg)}'),
    'tg' => Uri.parse('https://t.me/share/url?url=${e(link)}&text=${e(rest)}'),
    'fb' => Uri.parse(
      'https://www.facebook.com/sharer/sharer.php?u=${e(link)}&quote=${e(rest)}',
    ),
    'x' => Uri.parse(
      'https://twitter.com/intent/tweet?text=${e(rest)}&url=${e(link)}',
    ),
    'sms' => Uri.parse('sms:?&body=${e(msg)}'),
    _ => null,
  };
}

class InvitePage extends StatefulWidget {
  const InvitePage({super.key});
  @override
  State<InvitePage> createState() => _InvitePageState();
}

class _InvitePageState extends State<InvitePage> {
  int? n;
  int style = 0, pal = 0;
  final text = TextEditingController();
  late final String link = inviteLink(
    Auth.instance.signedIn ? Auth.instance.uid : null,
  );

  @override
  void initState() {
    super.initState();
    text.text = inviteMessages[0].$2(link);
    _count();
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _count() async {
    final a = Auth.instance;
    if (!a.signedIn) {
      setState(() => n = 0);
      return;
    }
    try {
      final v = await a.getAs('refJoin/${a.uid}');
      if (mounted) setState(() => n = v is Map ? v.length : 0);
    } catch (_) {
      if (mounted) setState(() => n = 0);
    }
  }

  String get _msg {
    final t = text.text.trim();
    return inviteFull(t.isEmpty ? inviteMessages[style].$2(link) : t, link);
  }

  void _toast(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _copy(bool justLink) async {
    try {
      await Clipboard.setData(ClipboardData(text: justLink ? link : _msg));
      _toast(justLink ? 'اننسخ رابطك' : 'اننسخت الرسالة، الصقها وين ما تريد');
    } catch (_) {
      _toast('تعذر النسخ');
    }
  }

  Future<void> _share(String ch) async {
    final m = _msg;
    final u = inviteShareUri(ch, m, link);
    if (u != null) {
      try {
        await launchUrl(
          u,
          mode: LaunchMode.externalApplication,
          webOnlyWindowName: ch == 'sms' ? '_self' : '_blank',
        );
      } catch (_) {
        _toast('تعذرت المشاركة');
      }
      return;
    }
    try {
      final r = await SharePlus.instance.share(
        ShareParams(
          title: 'أكـادمي السادس',
          text: m.replaceFirst(link, '').trim(),
          uri: Uri.parse(link),
        ),
      );
      if (r.status == ShareResultStatus.unavailable) await _copy(false);
    } catch (_) {
      await _copy(false);
    }
  }

  Future<void> _image(bool share) async {
    final png = await paintPng(
      1080,
      1920,
      (c, s) => paintInviteCard(c, s, _palettes[pal % _palettes.length]),
    );
    if (png == null) {
      _toast('تعذر تجهيز الصورة');
      return;
    }
    final ok = await sharePng(
      png,
      'academy6-invite.png',
      text: share ? _msg : null,
    );
    if (!ok) _toast('تعذر تجهيز الصورة');
  }

  Widget _box(String label, List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.green,
          ),
        ),
        const SizedBox(height: 10),
        ...children,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final count = n ?? 0;
    final (next, pct) = inviteProgress(count);
    const chans = [
      ('wa', 'واتساب', Color(0xFF25D366), Icons.chat),
      ('tg', 'تلغرام', Color(0xFF229ED9), Icons.send),
      ('fb', 'فيسبوك', Color(0xFF1877F2), Icons.facebook),
      ('x', 'إكس', Color(0xFF111827), Icons.close),
      ('sms', 'رسالة', Color(0xFF16A34A), Icons.sms_outlined),
      ('sh', 'تطبيقات ثانية', Color(0xFF7C3AED), Icons.share),
    ];
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
        title: const Text(
          'ادعُ زملاءك',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.green, AppColors.greenDark],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                const Icon(Icons.campaign, color: Colors.white, size: 34),
                const SizedBox(height: 6),
                const Text(
                  'خلّي زملاءك يدرسون وياك',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'كل ما يدخل صديق من رابطك يزيد عدد المسجلين عن طريقك، وتحصل على ألقاب.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 12),
                n == null
                    ? const SizedBox(
                        height: 34,
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      )
                    : Text(
                        '$count',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                const Text(
                  'صديق دخل من رابطك',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: pct / 100,
                    minHeight: 8,
                    color: AppColors.copper,
                    backgroundColor: Colors.white24,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  next != null
                      ? 'باقي ${next.$1 - count} لتصير "${next.$2}"'
                      : 'وصلت لأعلى لقب، شكراً لك',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ],
            ),
          ),
          _box('رابطك الخاص', [
            Row(
              children: [
                Expanded(
                  child: Text(
                    link,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => _copy(true),
                  child: const Text('نسخ'),
                ),
              ],
            ),
            if (!Auth.instance.signedIn)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'سجّل دخول حتى ينحسبون الأصدقاء اللي يدخلون من رابطك.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ),
          ]),
          _box('اختار أسلوب الرسالة', [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < inviteMessages.length; i++)
                  ChoiceChip(
                    label: Text(inviteMessages[i].$1),
                    selected: style == i,
                    onSelected: (_) => setState(() {
                      style = i;
                      text.text = inviteMessages[i].$2(link);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: text,
              minLines: 4,
              maxLines: 7,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'تكدر تعدل الرسالة قبل ما ترسلها',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: .9,
              children: [
                for (final c in chans)
                  _chan(c.$2, c.$3, c.$4, () => _share(c.$1)),
                _chan(
                  'نسخ الرسالة',
                  const Color(0xFF475569),
                  Icons.copy,
                  () => _copy(false),
                ),
              ],
            ),
          ]),
          _box('صورة للستوري', [
            const Text(
              'صورة جاهزة تنزلها على انستغرام أو تيك توك أو سناب، وبيها رابطك.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Center(
              child: SizedBox(
                width: 180,
                height: 320,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: CustomPaint(
                    painter: _CardPreview(_palettes[pal % _palettes.length]),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => pal++),
                    child: const Text('غيّر الألوان'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    onPressed: () => _image(true),
                    child: const FittedBox(child: Text('شارك الصورة')),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _image(false),
                    child: const Text('حفظ'),
                  ),
                ),
              ],
            ),
          ]),
          _box('الألقاب', [
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.05,
              children: [
                for (final m in inviteMiles)
                  Container(
                    decoration: BoxDecoration(
                      color: count >= m.$1
                          ? AppColors.greenLight
                          : AppColors.chip,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          m.$3,
                          color: count >= m.$1
                              ? AppColors.green
                              : AppColors.muted,
                        ),
                        Text(
                          m.$2,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          '${m.$1} صديق',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ]),
        ],
      ),
    );
  }

  Widget _chan(String label, Color c, IconData icon, VoidCallback onTap) =>
      InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: c,
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      );
}

class _CardPreview extends CustomPainter {
  final List<Color> p;
  _CardPreview(this.p);
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 1080);
    paintInviteCard(c, const Size(1080, 1920), p);
  }

  @override
  bool shouldRepaint(_CardPreview o) => o.p != p;
}

/// The story picture, as js/invite.js draws it (1080×1920).
void paintInviteCard(Canvas c, Size s, List<Color> p) {
  final w = s.width, h = s.height;
  c.drawRect(
    Offset.zero & s,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: const Alignment(-0.2, 1),
        colors: p,
        stops: const [0, .55, 1],
      ).createShader(Offset.zero & s),
  );
  for (final b in const [
    [0.85, 0.12, 420.0, 0.16],
    [0.1, 0.45, 360.0, 0.1],
    [0.9, 0.82, 460.0, 0.14],
  ]) {
    final o = Offset(w * b[0], h * b[1]);
    c.drawCircle(
      o,
      b[2],
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: b[3]),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: o, radius: b[2])),
    );
  }
  var seed = 7;
  double r() {
    seed = (seed * 16807) % 2147483647;
    return seed / 2147483647;
  }

  for (var i = 0; i < 70; i++) {
    final a = 0.15 + r() * 0.5;
    final x = r() * w, y = r() * h * 0.6, rad = 1.5 + r() * 3;
    c.drawCircle(
      Offset(x, y),
      rad,
      Paint()..color = Colors.white.withValues(alpha: a),
    );
  }
  c.drawCircle(
    Offset(w / 2, 360),
    140,
    Paint()..color = Colors.white.withValues(alpha: .22),
  );
  paintText(c, '6', w / 2, 410, size: 150, weight: FontWeight.w900);
  paintText(c, 'أكـادمي السادس', w / 2, 640, size: 96, weight: FontWeight.w900);
  paintText(
    c,
    'تطبيق طلاب العراق',
    w / 2,
    715,
    size: 46,
    weight: FontWeight.w600,
    color: Colors.white.withValues(alpha: .88),
  );
  const items = [
    'أخبار وزارة التربية أولاً بأول',
    'مؤقت دراسة بـ40 خلفية',
    'غرفة دراسة وياي أصدقائك',
    'معلم ذكي ومصاريف وجدول',
    'مجاني بالكامل',
  ];
  for (var i = 0; i < items.length; i++) {
    final y = 880.0 + i * 130;
    c.drawRRect(
      RRect.fromLTRBR(110, y - 62, w - 110, y + 38, const Radius.circular(50)),
      Paint()..color = Colors.white.withValues(alpha: .16),
    );
    c.drawCircle(Offset(w - 170, y - 12), 22, Paint()..color = Colors.white);
    c.drawPath(
      Path()
        ..moveTo(w - 181, y - 12)
        ..lineTo(w - 173, y - 3)
        ..lineTo(w - 158, y - 22),
      Paint()
        ..color = p[1]
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    paintText(c, items[i], w - 215, y + 2, size: 48, align: TextAlign.right);
  }
  c.drawRRect(
    RRect.fromLTRBR(120, 1590, w - 120, 1720, const Radius.circular(65)),
    Paint()..color = Colors.white.withValues(alpha: .95),
  );
  paintText(
    c,
    'حمّله وادرس وياي',
    w / 2,
    1672,
    size: 52,
    weight: FontWeight.w900,
    color: p[0],
  );
  paintText(
    c,
    legacySiteUrl.replaceFirst('https://', ''),
    w / 2,
    1790,
    size: 30,
    weight: FontWeight.w600,
    color: Colors.white.withValues(alpha: .9),
    dir: TextDirection.ltr,
  );
}
