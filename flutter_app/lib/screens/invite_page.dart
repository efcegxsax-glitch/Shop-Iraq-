import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/rtdb.dart';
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
    appSiteUrl + (uid != null && uid.isNotEmpty ? '?ref=$uid' : '');

/// The message with the link at its end (unless the student kept it inside).
String inviteFull(String text, String link) =>
    text.contains(link) ? text : '$text\n$link';

/// A friend counts once he studied [inviteHours] hours, so made-up accounts
/// bring no title. [sm]: leaderboard/{friend}/sm, minutes by month.
const inviteHours = 3;
bool inviteStudied(Object? sm) =>
    sm is Map &&
    sm.values.fold<num>(0, (t, v) => t + (v is num ? v : 0)) >=
        inviteHours * 60;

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
  int? n; // friends who joined and really studied
  int waiting = 0; // joined, not studied enough yet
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
      final ids = v is Map ? [for (final k in v.keys) '$k'] : <String>[];
      var ok = 0;
      for (var i = 0; i < ids.length && i < 200; i += 10) {
        final rows = await Future.wait([
          for (final f in ids.skip(i).take(10))
            Rtdb.instance.get('leaderboard/$f/sm'),
        ]);
        ok += rows.where(inviteStudied).length;
      }
      if (mounted) {
        setState(() {
          n = ok;
          waiting = ids.length - ok;
        });
      }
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

  static const _gold = Color(0xFFE9C987);

  Widget _title(IconData icon, String label, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(bottom: 10, top: 6),
    child: Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: AppColors.green,
            borderRadius: BorderRadius.circular(10),
          ),
          child: AkIcon(icon, color: _gold, size: 17),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        ?trailing,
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
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _hero(count, next, pct),
          Transform.translate(
            offset: const Offset(0, -30),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ticket(),
                      const SizedBox(height: 12),
                      _title(Icons.military_tech_rounded, 'الألقاب'),
                      _miles(count),
                      const SizedBox(height: 18),
                      _title(Icons.edit_note_rounded, 'اختار أسلوب الرسالة'),
                      _styles(),
                      const SizedBox(height: 10),
                      _bubble(),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 82,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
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
                      ),
                      const SizedBox(height: 18),
                      _title(Icons.auto_awesome_rounded, 'صورة للستوري'),
                      _story(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // the dark top: a megaphone, the count in a gold ring
  Widget _hero(int count, (int, String, IconData)? next, int pct) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [AppColors.green, AppColors.greenDark, Color(0xFF0E3522)],
      ),
    ),
    child: SafeArea(
      bottom: false,
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _Waves())),
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'رجوع',
                      color: Colors.white,
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const Expanded(
                      child: Text(
                        'ادعُ زملاءك',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: AkIcon(Icons.campaign_rounded, color: _gold),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 50),
                child: Row(
                  children: [
                    SizedBox(
                      width: 112,
                      height: 112,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox.expand(
                            child: CircularProgressIndicator(
                              value: pct / 100,
                              strokeWidth: 7,
                              color: _gold,
                              backgroundColor: Colors.white12,
                              strokeCap: StrokeCap.round,
                            ),
                          ),
                          n == null
                              ? const SizedBox(
                                  width: 26,
                                  height: 26,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '$count',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 36,
                                        fontWeight: FontWeight.w900,
                                        height: 1.1,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.group_rounded,
                                      color: _gold,
                                      size: 18,
                                    ),
                                  ],
                                ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'خلّي زملاءك يدرسون وياك',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            waiting == 0
                                ? 'صديق دخل من رابطك ودرس'
                                : 'صديق درس، و$waiting بعدهم ما كمّلوا $inviteHours ساعات دراسة',
                            style: TextStyle(
                              color: _gold,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'كل ما يدخل صديق من رابطك يزيد عدد المسجلين عن طريقك، وتحصل على ألقاب.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              next != null
                                  ? 'باقي ${next.$1 - count} لتصير "${next.$2}"'
                                  : 'وصلت لأعلى لقب، شكراً لك',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  // the link as a ticket with a torn edge
  Widget _ticket() => PhysicalShape(
    clipper: const _TicketClip(),
    color: AppColors.card,
    elevation: 6,
    shadowColor: const Color(0x55154A2F),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.link_rounded, color: AppColors.copper, size: 20),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'رابطك الخاص',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.green,
                  ),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.green,
                  foregroundColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: () => _copy(true),
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('نسخ'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // a dashed line, like the cut of a ticket
          LayoutBuilder(
            builder: (_, c) => Row(
              children: [
                for (var i = 0; i < c.maxWidth ~/ 9; i++)
                  Container(
                    width: 5,
                    height: 1.5,
                    margin: const EdgeInsets.only(left: 4),
                    color: AppColors.border,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.chip,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              link,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.greenDark,
              ),
            ),
          ),
          if (!Auth.instance.signedIn)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'سجّل دخول حتى ينحسبون الأصدقاء اللي يدخلون من رابطك.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
        ],
      ),
    ),
  );

  // the titles as a road of medals
  Widget _miles(int count) => SizedBox(
    height: 112,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: inviteMiles.length,
      separatorBuilder: (_, i) => Center(
        child: Container(
          width: 16,
          height: 3,
          margin: const EdgeInsets.only(bottom: 34),
          color: count >= inviteMiles[i + 1].$1
              ? AppColors.green
              : AppColors.border,
        ),
      ),
      itemBuilder: (_, i) {
        final m = inviteMiles[i];
        final got = count >= m.$1;
        return SizedBox(
          width: 82,
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: got
                      ? const LinearGradient(
                          colors: [AppColors.green, AppColors.greenDark],
                        )
                      : null,
                  color: got ? null : AppColors.chip,
                  border: Border.all(
                    color: got ? _gold : AppColors.border,
                    width: 2,
                  ),
                ),
                child: Icon(
                  got ? m.$3 : Icons.lock_outline_rounded,
                  color: got ? _gold : AppColors.muted,
                  size: 24,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                m.$2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  color: got ? AppColors.green : AppColors.text,
                ),
              ),
              Text(
                '${m.$1} صديق',
                style: const TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ],
          ),
        );
      },
    ),
  );

  Widget _styles() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: AppColors.chip,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        for (var i = 0; i < inviteMessages.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() {
                style = i;
                text.text = inviteMessages[i].$2(link);
              }),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: style == i ? AppColors.green : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  inviteMessages[i].$1,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: style == i ? Colors.white : AppColors.text,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  // the message, shown as the chat bubble the friend will get
  Widget _bubble() => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFE8E2D6),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          decoration: const BoxDecoration(
            color: Color(0xFFDDF4D3),
            borderRadius: BorderRadiusDirectional.only(
              topStart: Radius.circular(18),
              topEnd: Radius.circular(4),
              bottomStart: Radius.circular(18),
              bottomEnd: Radius.circular(18),
            ),
          ),
          child: TextField(
            controller: text,
            minLines: 4,
            maxLines: 7,
            style: const TextStyle(fontSize: 13.5, height: 1.5),
            decoration: const InputDecoration(
              border: InputBorder.none,
              isCollapsed: true,
              contentPadding: EdgeInsets.symmetric(vertical: 6),
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Row(
          children: [
            AkIcon(Icons.edit_rounded, size: 13, color: AppColors.muted),
            SizedBox(width: 4),
            Expanded(
              child: Text(
                'تكدر تعدل الرسالة قبل ما ترسلها',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _story() => Container(
    padding: const EdgeInsets.all(12),
    decoration: cardDecoration(radius: 22),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 118,
          height: 210,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: CustomPaint(
              painter: _CardPreview(_palettes[pal % _palettes.length]),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'صورة جاهزة تنزلها على انستغرام أو تيك توك أو سناب، وبيها رابطك.',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (var i = 0; i < _palettes.length; i++)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => pal = i),
                        child: Container(
                          height: 22,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: _palettes[i]),
                            border: Border.all(
                              color: pal % _palettes.length == i
                                  ? AppColors.text
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.green,
                  side: const BorderSide(color: AppColors.border),
                ),
                onPressed: () => setState(() => pal++),
                icon: const Icon(Icons.palette_outlined, size: 18),
                label: const FittedBox(child: Text('غيّر الألوان')),
              ),
              const SizedBox(height: 6),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () => _image(true),
                icon: const AkIcon(Icons.ios_share_rounded, size: 18),
                label: const FittedBox(child: Text('شارك الصورة')),
              ),
              const SizedBox(height: 6),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: AppColors.copper),
                onPressed: () => _image(false),
                icon: const AkIcon(Icons.download_rounded, size: 18),
                label: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _chan(String label, Color c, IconData icon, VoidCallback onTap) =>
      SizedBox(
        width: 70,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: c.withValues(alpha: .3),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: AkIcon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(height: 6),
              FullText(
                label,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
}

// soft sound waves out of the megaphone
class _Waves extends CustomPainter {
  const _Waves();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final c = Offset(size.width * .08, size.height * .2);
    for (var i = 1; i <= 6; i++) {
      p.color = const Color(0xFFE9C987).withValues(alpha: .12 - i * .015);
      canvas.drawCircle(c, i * 46.0, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// a card with two half-circle bites on its sides
class _TicketClip extends CustomClipper<Path> {
  const _TicketClip();
  @override
  Path getClip(Size s) {
    const r = 18.0, bite = 10.0;
    final y = 56.0.clamp(bite, s.height - bite);
    final card = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(r)),
      );
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(0, y), radius: bite))
      ..addOval(Rect.fromCircle(center: Offset(s.width, y), radius: bite));
    return Path.combine(PathOperation.difference, card, holes);
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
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
    appSiteUrl.replaceFirst('https://', ''),
    w / 2,
    1790,
    size: 30,
    weight: FontWeight.w600,
    color: Colors.white.withValues(alpha: .9),
    dir: TextDirection.ltr,
  );
}
