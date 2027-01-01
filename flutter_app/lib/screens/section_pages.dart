import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../widgets/gold_seal.dart';
import '../widgets/gift_stage.dart';
import 'gift_page.dart';
import 'vault_page.dart' show VaultMoreCard;
import '../widgets/premium_promo.dart' show premGold, premInk;
import '../widgets/ak_icon.dart';
import '../data/app_data.dart';
import '../data/models.dart';
import '../widgets/free_turn.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';
import '../widgets/screen_on.dart';
import '../widgets/subject_float.dart';
import 'city_pages.dart';
import 'backlog_page.dart';
import '../widgets/team_duel_art.dart';
import 'team_duel_page.dart';
import 'daily_pages.dart';
import 'extra_pages.dart';
import 'yt_study_page.dart';
import 'x3d_page.dart';
import 'mod_room_page.dart';
import '../data/mods.dart';
import '../data/auth.dart';
import 'account_pages.dart';
import 'leaderboard_page.dart';
import 'sessions_page.dart';
import 'calm_page.dart';
import 'compass_page.dart';
import 'cards_page.dart';
import 'chal_page.dart';
import 'chat_pages.dart';
import 'friends_page.dart';
import 'news_pages.dart';
import 'teachers_page.dart';
import 'dhikr_page.dart';
import 'garden_page.dart';
import '../data/reels.dart';
import '../data/usage.dart';
import 'gather_page.dart';
import 'grades_page.dart';
import 'gems_page.dart';
import 'ideas_page.dart';
import 'mistakes_page.dart';
import 'vent_page.dart';
import 'weekly_page.dart';
import 'wheel_page.dart';
import 'invite_page.dart';
import 'papers_page.dart';
import 'plan_page.dart';
import 'premai_page.dart';
import 'dreams_page.dart';
import 'dream_journey_page.dart';
import 'study_island_page.dart';
import 'duel_page.dart';
import 'flight_page.dart';
import 'food_page.dart';
import 'forum_page.dart';
import 'resources_page.dart';
import 'shop_page.dart';
import 'spots_page.dart';
import 'table_page.dart';
import 'uni_page.dart';
import 'forest_page.dart';
import 'govwar_page.dart';
import '../widgets/study_today_card.dart';
import 'hall_page.dart';
import 'moodmap_page.dart';
import 'notes_page.dart';
import 'rewards_page.dart';
import 'room_page.dart';
import 'ytroom_page.dart';
import 'money_page.dart';
import 'timer_page.dart';
import 'timers_page.dart';
import 'glow_page.dart';
import 'my_room_page.dart';
import 'baghdad_rain_page.dart';
import 'storm_window_page.dart';
import 'shan_page.dart';
import 'train_page.dart';
import 'tutor_page.dart';
import 'wallet_page.dart';

const resultsSiteUrl = 'https://results.mlazemna.com/ntbth/';

/// Wraps an inner page: as a tab (no back button) or pushed (with one).
/// دراسة اليوم: the day's goal and the streak (was on the home page).
class StudyTodayPage extends StatelessWidget {
  const StudyTodayPage({super.key});
  @override
  Widget build(BuildContext context) => _page(
    context,
    true,
    ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 0),
          child: Text(
            'دراسة اليوم',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: _ink,
            ),
          ),
        ),
        const StudyTodayCard(),
        // a visitor sees the exam countdown only: the goal and the streak
        // are kept on the account
        if (!Auth.instance.signedIn)
          Container(
            key: const Key('study-today-guest'),
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(16),
            decoration: _cardDec(),
            child: Column(
              children: [
                const Text(
                  'سجّل دخول حتى تحط هدفك اليومي وتشوف سلسلة أيامك',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w700, color: _ink),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const LoginPage()),
                  ),
                  child: const Text('سجّل دخول'),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

Widget _page(BuildContext context, bool pushed, Widget child) {
  final body = Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 600),
      child: child,
    ),
  );
  if (!pushed) return SafeArea(bottom: false, child: body);
  return Scaffold(
    appBar: AppBar(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.green,
      toolbarHeight: 44,
    ),
    body: body,
  );
}

const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

/// A section with a dark rounded top (title, drawing, extra widgets) and the
/// content under it. As a tab it has no back button; pushed it has one.
Widget _secPage(
  BuildContext context, {
  required bool pushed,
  required String title,
  required String sub,
  required IconData icon,
  required CustomPainter painter,
  Widget? trailing,
  Widget? extra,
  required Future<void> Function() refresh,
  required List<Widget> children,
}) {
  final top = Container(
    padding: EdgeInsets.fromLTRB(
      pushed ? 6 : 16,
      MediaQuery.paddingOf(context).top + (pushed ? 6 : 14),
      12,
      20,
    ),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [_ink, AppColors.greenDark, AppColors.green],
      ),
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
    ),
    child: Stack(
      children: [
        Positioned.fill(child: CustomPaint(painter: painter)),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (pushed)
                      IconButton(
                        tooltip: 'رجوع',
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                        ),
                      )
                    else
                      Container(
                        margin: const EdgeInsetsDirectional.only(end: 10),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _gold,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: AkIcon(icon, color: _ink, size: 22),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                if (extra != null) ...[
                  const SizedBox(height: 14),
                  Padding(
                    padding: EdgeInsetsDirectional.only(start: pushed ? 10 : 0),
                    child: extra,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
  final list = RefreshIndicator(
    color: AppColors.green,
    onRefresh: refresh,
    child: ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        top,
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      ],
    ),
  );
  if (!pushed) return list;
  return Scaffold(backgroundColor: AppColors.bg, body: list);
}

BoxDecoration _cardDec([double r = 20]) => BoxDecoration(
  color: AppColors.card,
  borderRadius: BorderRadius.circular(r),
  border: Border.all(color: AppColors.border),
  boxShadow: const [
    BoxShadow(color: Color(0x0F0E3522), blurRadius: 14, offset: Offset(0, 5)),
  ],
);

/// Calendar pages with a sun, for العطل.
class _CalSun extends CustomPainter {
  const _CalSun();
  @override
  void paint(Canvas c, Size s) {
    final f = Paint()..color = Colors.white.withValues(alpha: .07);
    final g = Paint()
      ..color = _gold.withValues(alpha: .3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final r = Rect.fromLTWH(s.width * .04, 10, 64, 60);
    c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(10)), f);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(r.left, r.top, r.width, 16),
        const Radius.circular(10),
      ),
      Paint()..color = _gold.withValues(alpha: .25),
    );
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 4; j++) {
        c.drawCircle(
          Offset(r.left + 12 + j * 13, r.top + 26 + i * 12),
          2.2,
          Paint()..color = Colors.white.withValues(alpha: .18),
        );
      }
    }
    final sun = Offset(s.width * .3, 26);
    c.drawCircle(sun, 10, Paint()..color = _gold.withValues(alpha: .35));
    for (var i = 0; i < 8; i++) {
      final a = i * 3.14159 / 4;
      c.drawLine(
        sun + Offset.fromDirection(a, 14),
        sun + Offset.fromDirection(a, 20),
        g,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

/// An exam sheet with ticks and a pencil, for الامتحانات.
class _Sheet extends CustomPainter {
  const _Sheet();
  @override
  void paint(Canvas c, Size s) {
    final x = s.width * .05, y = 12.0;
    c.save();
    c.translate(x + 30, y + 34);
    c.rotate(-.12);
    final r = Rect.fromCenter(center: Offset.zero, width: 58, height: 72);
    c.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(6)),
      Paint()..color = Colors.white.withValues(alpha: .08),
    );
    final l = Paint()
      ..color = _gold.withValues(alpha: .35)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 4; i++) {
      final yy = r.top + 14 + i * 14;
      c.drawPath(
        Path()
          ..moveTo(r.left + 8, yy)
          ..lineTo(r.left + 11, yy + 3)
          ..lineTo(r.left + 16, yy - 3),
        l,
      );
      c.drawLine(Offset(r.left + 22, yy), Offset(r.right - 8, yy), l);
    }
    c.restore();
    // pencil
    c.save();
    c.translate(x + 80, y + 20);
    c.rotate(.7);
    c.drawRect(
      const Rect.fromLTWH(0, 0, 8, 46),
      Paint()..color = _gold.withValues(alpha: .3),
    );
    c.drawPath(
      Path()
        ..moveTo(0, 46)
        ..lineTo(4, 56)
        ..lineTo(8, 46)
        ..close(),
      Paint()..color = Colors.white.withValues(alpha: .2),
    );
    c.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

/// Rising bars with a star on top, for النتائج.
class _Bars extends CustomPainter {
  const _Bars();
  @override
  void paint(Canvas c, Size s) {
    final x = s.width * .05, base = 78.0;
    for (var i = 0; i < 4; i++) {
      final h = 18.0 + i * 14;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + i * 17, base - h, 12, h),
          const Radius.circular(4),
        ),
        Paint()
          ..color = (i == 3 ? _gold : Colors.white).withValues(
            alpha: i == 3 ? .35 : .08,
          ),
      );
    }
    final st = Offset(x + 57, base - 74);
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? 8.0 : 3.5;
      final a = -3.14159 / 2 + i * 3.14159 / 5;
      final pt = st + Offset.fromDirection(a, r);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    c.drawPath(p..close(), Paint()..color = _gold.withValues(alpha: .6));
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

// ---------------------------------------------------------------------------
// Holidays: "school or holiday?" by governorate + holiday calendar
// ---------------------------------------------------------------------------

class HolidaysPage extends StatelessWidget {
  final bool pushed;
  const HolidaysPage({super.key, this.pushed = false});

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    return ListenableBuilder(
      listenable: data,
      builder: (context, _) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final days = [for (var i = 0; i < 7; i++) today.add(Duration(days: i))];
        final upcoming = data.upcomingHolidays;
        return _secPage(
          context,
          pushed: pushed,
          title: 'العطل والدوام',
          sub: 'دوام لو عطلة؟ حسب محافظتك',
          icon: Icons.event_outlined,
          painter: const _CalSun(),
          refresh: data.refresh,
          extra: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _GovernoratePicker(data: data),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _DayCard(label: 'اليوم', date: days[0]),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DayCard(label: 'باچر', date: days[1]),
                  ),
                ],
              ),
            ],
          ),
          children: [
            const _SubTitle('الأسبوع الجاي'),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: _cardDec(),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    for (final (i, d) in days.skip(2).indexed) ...[
                      if (i > 0)
                        const Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: AppColors.border,
                        ),
                      _DayRow(date: d),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            const _SubTitle('العطل الرسمية القادمة'),
            if (upcoming.isEmpty)
              const EmptyState(
                icon: Icons.event_available_outlined,
                text: 'ماكو عطل معلنة حالياً',
              )
            else
              for (final h in upcoming) _HolidayTile(h: h),
          ],
        );
      },
    );
  }
}

class _SubTitle extends StatelessWidget {
  final String text;
  const _SubTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
    child: Row(
      children: [
        Container(
          width: 5,
          height: 20,
          decoration: BoxDecoration(
            color: AppColors.copper,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: _ink,
            ),
          ),
        ),
      ],
    ),
  );
}

class _GovernoratePicker extends StatelessWidget {
  final AppData data;
  const _GovernoratePicker({required this.data});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        const Icon(Icons.location_on_outlined, color: AppColors.copper),
        const SizedBox(width: 8),
        const Text('المحافظة:', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: data.governorate,
              isExpanded: true,
              style: const TextStyle(
                fontFamily: 'Tajawal',
                color: AppColors.text,
                fontSize: 15,
              ),
              items: [
                const DropdownMenuItem(value: '', child: Text('كل العراق')),
                for (final g in iraqGovernorates)
                  DropdownMenuItem(value: g, child: Text(g)),
              ],
              onChanged: (g) => data.setGovernorate(g ?? ''),
            ),
          ),
        ),
      ],
    ),
  );
}

(Color, Color, IconData, String) _statusLook(DayStatus s) {
  if (s.isPending) {
    return (
      const Color(0xFFFFF4DC),
      const Color(0xFFB7791F),
      Icons.hourglass_top_rounded,
      'بانتظار القرار',
    );
  }
  if (s.isOff) {
    return (
      AppColors.alertBg,
      AppColors.copper,
      Icons.beach_access_outlined,
      'عطلة',
    );
  }
  return (AppColors.greenLight, AppColors.green, Icons.school_outlined, 'دوام');
}

class _DayCard extends StatelessWidget {
  final String label;
  final DateTime date;
  const _DayCard({required this.label, required this.date});

  @override
  Widget build(BuildContext context) {
    final s = AppData.instance.statusOf(date);
    final (bg, fg, icon, word) = _statusLook(s);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withValues(alpha: .25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label · ${arabicDays[date.weekday]}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: fg, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              AkIcon(icon, color: fg, size: 28),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    word,
                    style: TextStyle(
                      color: fg,
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (s.reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              s.reason,
              style: const TextStyle(fontSize: 12.5, color: AppColors.text),
            ),
          ],
        ],
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  final DateTime date;
  const _DayRow({required this.date});

  @override
  Widget build(BuildContext context) {
    final s = AppData.instance.statusOf(date);
    final (bg, fg, icon, word) = _statusLook(s);
    return ListTile(
      dense: true,
      leading: CircleAvatar(
        backgroundColor: bg,
        child: AkIcon(icon, color: fg, size: 20),
      ),
      title: Text(
        '${arabicDays[date.weekday]} ${arabicDigits(date.day)} ${iraqiMonths[date.month - 1]}',
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
      subtitle: s.reason.isEmpty ? null : Text(s.reason),
      trailing: Text(
        word,
        style: TextStyle(color: fg, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _HolidayTile extends StatelessWidget {
  final Holiday h;
  const _HolidayTile({required this.h});

  @override
  Widget build(BuildContext context) {
    final sameDay =
        h.start.year == h.end.year &&
        h.start.month == h.end.month &&
        h.start.day == h.end.day;
    String fmt(DateTime d) =>
        '${arabicDays[d.weekday]} ${arabicDigits(d.day)} ${iraqiMonths[d.month - 1]}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: _cardDec(18),
      child: Row(
        children: [
          Container(
            width: 54,
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.green, _ink],
              ),
              borderRadius: BorderRadius.circular(14),
              border: const Border(top: BorderSide(color: _gold, width: 4)),
            ),
            child: Column(
              children: [
                Text(
                  arabicDigits(h.start.day),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  iraqiMonths[h.start.month - 1],
                  style: const TextStyle(color: Colors.white70, fontSize: 9),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  h.title,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  sameDay
                      ? fmt(h.start)
                      : 'من ${fmt(h.start)} إلى ${fmt(h.end)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          Tag(h.governorate.isEmpty ? 'كل العراق' : h.governorate),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Exams: the schedule + exam news
// ---------------------------------------------------------------------------

class ExamsPage extends StatelessWidget {
  final bool pushed;
  const ExamsPage({super.key, this.pushed = false});

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    return ListenableBuilder(
      listenable: data,
      builder: (context, _) {
        final exams = data.upcomingExams;
        final news = data.newsIn('exams');
        final today = DateTime.now();
        final t0 = DateTime(today.year, today.month, today.day);
        return _secPage(
          context,
          pushed: pushed,
          title: 'الامتحانات',
          sub: 'الجدول، ورقة الأسئلة، والأخبار',
          icon: Icons.edit_outlined,
          painter: const _Sheet(),
          refresh: data.refresh,
          trailing: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: _ink,
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(
                fontFamily: 'Tajawal',
                fontWeight: FontWeight.w900,
              ),
            ),
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const CalmPage())),
            child: const Text('استعد ›'),
          ),
          extra: Material(
            color: const Color(0xFFFFFCF4),
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              leading: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.copper,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.assignment_outlined,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              title: const Text(
                'ورقة الأسئلة',
                style: TextStyle(color: _ink, fontWeight: FontWeight.w900),
              ),
              subtitle: const Text(
                'امتحانات من الملازم بنمط الوزاري، وأسئلة وزارية سابقة، وامتحن نفسك بالوقت',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
              trailing: const Icon(Icons.chevron_left, color: _ink),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const PapersPage())),
            ),
          ),
          children: [
            const _SubTitle('جدول الامتحانات'),
            if (exams.isEmpty)
              Container(
                decoration: _cardDec(),
                child: const EmptyState(
                  icon: Icons.calendar_month_outlined,
                  text: 'ما انضاف جدول امتحانات بعد\nأول ما ينزل يطلع هنا',
                ),
              )
            else
              for (final (i, e) in exams.indexed)
                _ExamRow(
                  subject: e.subject,
                  date: e.date,
                  first: i == 0,
                  left: () {
                    final d = DateTime(
                      e.date.year,
                      e.date.month,
                      e.date.day,
                    ).difference(t0).inDays;
                    return d == 0
                        ? 'اليوم'
                        : d == 1
                        ? 'باچر'
                        : 'بعد ${arabicDigits(d)} يوم';
                  }(),
                ),
            const SizedBox(height: 14),
            const _SubTitle('أخبار الامتحانات'),
            if (news.isEmpty)
              const EmptyState(
                icon: Icons.inbox_outlined,
                text: 'ماكو أخبار حالياً',
              )
            else
              for (final n in news) NewsTile(item: n),
          ],
        );
      },
    );
  }
}

/// One exam: a date block, the subject and how long is left.
class _ExamRow extends StatelessWidget {
  final String subject, left;
  final DateTime date;
  final bool first;
  const _ExamRow({
    required this.subject,
    required this.date,
    required this.left,
    required this.first,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(10),
    decoration: first
        ? BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(20))
        : _cardDec(),
    child: Row(
      children: [
        Container(
          width: 54,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: first ? _gold : AppColors.greenLight,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Text(
                arabicDigits(date.day),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: first ? _ink : AppColors.green,
                ),
              ),
              Text(
                iraqiMonths[date.month - 1],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  color: first ? _ink : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                subject,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: first ? Colors.white : AppColors.text,
                ),
              ),
              Text(
                '${arabicDays[date.weekday]} ${arabicDigits(date.day)} ${iraqiMonths[date.month - 1]}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: first ? Colors.white70 : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: first ? _gold : AppColors.copperLight,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            left,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: first ? _ink : AppColors.copper,
            ),
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Results: the results site + results news
// ---------------------------------------------------------------------------

class ResultsPage extends StatelessWidget {
  final bool pushed;
  const ResultsPage({super.key, this.pushed = false});

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    return ListenableBuilder(
      listenable: data,
      builder: (context, _) {
        final news = data.newsIn('results');
        return _secPage(
          context,
          pushed: pushed,
          title: 'النتائج',
          sub: 'نتيجتك وأخبار النتائج',
          icon: Icons.bar_chart_rounded,
          painter: const _Bars(),
          refresh: data.refresh,
          extra: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white24),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'شوف نتيجتك',
                        style: TextStyle(
                          color: _gold,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'موقع النتائج الرسمي، بالرقم الامتحاني',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .85),
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () =>
                            openLink(context, resultsSiteUrl, title: 'النتائج'),
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: const Text('عرض النتائج'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _gold,
                          foregroundColor: _ink,
                          textStyle: const TextStyle(
                            fontFamily: 'Tajawal',
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: _gold,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: Image.asset(
                      'assets/images/results.png',
                      width: 84,
                      height: 84,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ],
            ),
          ),
          children: [
            const _SubTitle('أخبار النتائج'),
            if (news.isEmpty)
              const EmptyState(
                icon: Icons.inbox_outlined,
                text: 'ماكو أخبار حالياً',
              )
            else
              for (final n in news) NewsTile(item: n),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// More: everything else from the website. These still open the website
// (inside the app on phones) until each one is converted to Flutter.
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// المزيد: every section of the app, grouped, with search
// ---------------------------------------------------------------------------

/// One entry on the More page.
/// The timers whose minutes go to جلساتي get the subject button (المؤقت has
/// its own under the clock).
const subjectTimers = {
  'قطار الدراسة', 'ضوّي العراق', 'شناشيل', 'غرفتي', 'مطر بغداد',
  'شباك العاصفة', 'ساعة الحصاد', 'بوصلة الدراسة', 'وضع التركيز', 'شجرتي',
  'غابة العراق', 'حرب المحافظات', 'الرحلة الجوية', 'تجمع دراسي', 'غرفتنا', //
};

class MoreItem {
  final AkArt artwork;
  final String title;
  final String subtitle;
  final Widget? page;
  final bool needsLogin;

  /// A tutor part (premai): opened through its gate (sign-in, panel switch).
  final String? part;

  /// Opens something other than a page (the mascot's settings sheet).
  final void Function(BuildContext)? open;

  /// A timer: the phone may turn sideways while it is open.
  final bool turns;

  Widget _withSubject(Widget p) =>
      subjectTimers.contains(title) ? SubjectFloat(child: p) : p;
  const MoreItem(
    this.artwork,
    this.title,
    this.subtitle, {
    this.page,
    this.needsLogin = false,
    this.part,
    this.open,
    this.turns = false,
  });

  void go(BuildContext context) {
    unawaited(Usage.instance.section(title));
    if (open != null) return open!(context);
    // the panel's reels can show on any section, or any of a group
    final hub = ReelHub.instance;
    hub.enter(title, groupOf(title));
    if (part != null) {
      pmOpen(context, part!).whenComplete(() => hub.leave(title));
      return;
    }
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => needsLogin && !Auth.instance.signedIn
                ? const LoginPage()
                : _withSubject(turns ? FreeTurn(child: page!) : page!),
          ),
        )
        .whenComplete(() => hub.leave(title));
  }

  /// The group of the More page a section is in.
  static String? groupOf(String title) {
    for (final s in moreSections) {
      if (s.$3.any((i) => i.title == title)) return s.$1;
    }
    return null;
  }
}

const _giftItem = MoreItem(
  AkArt.giftQr,
  'باركود هدية',
  'امسح الرمز بالكاميرا أو من الاستوديو واستلم نقاطك',
  page: GiftPage(),
  needsLogin: true,
);

final List<(String, IconData, List<MoreItem>)> moreSections = [
  (
    'دراستي',
    Icons.menu_book_rounded,
    [
      const MoreItem(
        AkArt.mySchedule,
        'جدولي',
        'جدول محاضراتك بالأسبوع، ينبهك قبل المحاضرة',
        page: TablePage(),
      ),
      const MoreItem(
        AkArt.weekPlan,
        'خطة الأسبوع',
        'المعلم يكتبلك شنو تدرس كل يوم',
        page: PlanPage(),
      ),
      const MoreItem(
        AkArt.tasks,
        'مهامي اليومية',
        'مهام اليوم ووقتها، ونذكّرك إذا تأخرت',
        page: TasksPage(),
        needsLogin: true,
      ),
      const MoreItem(
        AkArt.books,
        'الملازم',
        'ملازم كل المواد، وتقراها بدون نت',
        page: ResourcesPage(),
      ),
      const MoreItem(
        AkArt.notes,
        'دفتر الملاحظات',
        'كتابة ورسم بالقلم، خرائط ذهنية وأوراق لاصقة',
        page: NotesPage(),
      ),
      const MoreItem(
        AkArt.mistakes,
        'دفتر الغلطات',
        'غلطاتك ترجعلك لحد ما تتقنها',
        page: MistakesPage(),
      ),
      const MoreItem(
        AkArt.flashcards,
        'بطاقات المراجعة',
        'سؤال بوجه وجواب بالثاني',
        page: CardsPage(),
      ),
      const MoreItem(
        AkArt.island,
        'جزيرتي الدراسية',
        'ابنِ بيتك بدراستك، زيّن جزيرتك وزُر أصدقاءك',
        page: StudyIslandPage(),
        needsLogin: true,
      ),
      const MoreItem(
        AkArt.admission,
        'رحلة الحلم',
        'اختار كليّتك وتقدّم بدراستك ودرجاتك من محطة لمحطة',
        page: DreamJourneyPage(),
        needsLogin: true,
      ),
      const MoreItem(
        AkArt.progress,
        'تطور درجاتي',
        'سجّل درجاتك وشوف تطورك',
        page: GradesPage(),
      ),
      const MoreItem(
        AkArt.results,
        'دراسة اليوم',
        'هدفك اليومي وسلسلة أيامك، وكم درست اليوم',
        page: StudyTodayPage(),
      ),
      const MoreItem(
        AkArt.backlog,
        'تراكماتي',
        'دروسك المتراكمة وخطة توزعها على الأيام لحد ما تخلصها',
        page: BacklogPage(),
      ),
      const MoreItem(
        AkArt.rescue,
        'أنقذني',
        'امتحانك باچر؟ رتّب الفصول والمراجعة على وقتك',
        page: RescuePage(),
      ),
      const MoreItem(
        AkArt.agenda,
        'جلساتي',
        'كل جلسة درستها بأي مؤقت، بوقتها ودقايقها',
        page: SessionsPage(),
      ),
      const MoreItem(
        AkArt.month,
        'التقويم الشهري',
        'نشاطك ونقاطك بكل يوم من الشهر',
        page: CalendarPage(),
        needsLogin: true,
      ),
      const MoreItem(
        AkArt.admissionCalculator,
        'حاسبة القبول',
        'اكتب معدلك وشوف وين تنقبل',
        page: UniPage(),
      ),
      const MoreItem(
        AkArt.calm,
        'قبل الامتحان',
        'مزاجك اليوم، تنفّس ودعاء وتجهيز',
        page: CalmPage(),
      ),
    ],
  ),
  (
    'المؤقتات',
    Icons.timer_rounded,
    [
      const MoreItem(
        AkArt.train,
        'قطار الدراسة',
        'اركبوا قطار وحد: يمشي بس لما كلكم تدرسون',
        page: TrainPage(),
        turns: true,
      ),
      const MoreItem(
        AkArt.lightUp,
        'ضوّي العراق',
        'خارطة العراق بالليل: كل واحد يدرس يضوّي محافظته',
        page: GlowPage(),
        turns: true,
      ),
      const MoreItem(
        AkArt.shanasheel,
        'شناشيل',
        'ادرس وابني بيتك البغدادي طابوقة طابوقة',
        page: ShanPage(),
        turns: true,
      ),
      const MoreItem(
        AkArt.myRoom,
        'غرفتي',
        'غرفة هادئة: مطر على الشباك وبزونة نايمة وانت تدرس',
        page: MyRoomPage(),
        turns: true,
      ),
      const MoreItem(
        AkArt.baghdadRain,
        'مطر بغداد',
        'شباك على دجلة، مطر ورعد ونقطة كل 10 دقايق دراسة',
        page: BaghdadRainPage(),
        turns: true,
      ),
      const MoreItem(
        AkArt.stormWindow,
        'شباك العاصفة',
        'عدّاد تصاعدي ونقطة كل 20 دقيقة، مع رمل ومطر ورعد',
        page: StormWindowPage(),
        turns: true,
      ),
      const MoreItem(
        AkArt.harvest,
        'ساعة الحصاد',
        'اختار شكد تدرس، وكل 20 دقيقة تحصد نقطة',
        page: HarvestPage(),
        turns: true,
      ),
      const MoreItem(
        AkArt.compass,
        'بوصلة الدراسة',
        'بوصلة نحاسية 3D: كل 20 دقيقة نجمة ونقطة',
        page: CompassPage(),
        turns: true,
      ),
      const MoreItem(
        AkArt.timer,
        'المؤقت',
        'بومودورو، عد تنازلي، ساعة توقيت وإحصائيات',
        page: TimerPage(),
        turns: true,
      ),
      const MoreItem(
        AkArt.focus,
        'وضع التركيز',
        'لا تلمس الهاتف: كمّل الجلسة واكسب نقاطها',
        page: FocusPage(),
        turns: true,
      ),
      const MoreItem(
        AkArt.city,
        'بغداد تنوّر بدراستك',
        'نوّر شبّاكك بدراستك ويا طلاب بغداد',
        page: CityTimerPage(),
      ),
      const MoreItem(
        AkArt.settings,
        'إعدادات المؤقتات',
        'خلّي الشاشة شغالة وانت تدرس، أو طفّيها لتوفير البطارية',
        open: showTimerSettings,
      ),
    ],
  ),
  (
    'الذكاء والفيديو',
    Icons.auto_awesome_rounded,
    [
      const MoreItem(
        AkArt.tutor,
        'المعلم الذكي',
        'اسأله بأي مادة، صوّر السؤال، واختبار مفاجئ',
        page: TutorPage(),
      ),
      const MoreItem(
        AkArt.quiz,
        'امتحان من ملزمتي',
        'ارفع ملزمتك ويطلعلك امتحان يصححه المعلم',
        part: 'exam',
      ),
      const MoreItem(
        AkArt.summary,
        'ملخص ذكي',
        'ملخص وأسئلة مراجعة لملزمة أو محاضرة',
        part: 'summary',
      ),
      const MoreItem(
        AkArt.teachers,
        'قنوات المدرسين',
        'يوتيوب وتلكرام الأساتذة',
        page: TeachersPage(),
      ),
      const MoreItem(
        AkArt.video,
        'يوتيوب دراسة',
        'ذاكر من فيديو وأكّد حضورك وخذ نقاط',
        page: YtStudyPage(),
      ),
      const MoreItem(
        AkArt.biology,
        'الأحياء 3D',
        'رسومات السادس مجسّمة بأسمائها',
        page: X3dPage(kind: 'bio'),
      ),
      const MoreItem(
        AkArt.physics,
        'الفيزياء 3D',
        'محاكاة وقوانين ونشاطات السادس',
        page: X3dPage(kind: 'phys'),
      ),
    ],
  ),
  (
    'ادرس ويا غيرك',
    Icons.groups_rounded,
    [
      const MoreItem(
        AkArt.studyRoom,
        'غرفة المذاكرة',
        'منو يذاكر هسه من طلاب العراق',
        page: StudyRoomPage(),
      ),
      const MoreItem(
        AkArt.twin,
        'توأم المذاكرة',
        'طالب بمرحلتك من محافظة ثانية',
        page: TwinPage(),
      ),
      const MoreItem(
        AkArt.gathering,
        'تجمع دراسي',
        'غرفة 3D ويّا أصدقائك، مؤقت ودردشة',
        page: GatherPage(),
      ),
      const MoreItem(
        AkArt.rooms,
        'غرفتنا',
        'ادرس ويا أصدقائك بغرفة وحدة',
        page: RoomsPage(),
      ),
      const MoreItem(
        AkArt.watchTogether,
        'يوتيوب جماعي',
        'ادرسوا سوا من يوتيوب',
        page: YtRoomsPage(),
      ),
      const MoreItem(
        AkArt.hall,
        'قاعة الهمّة',
        'ادخل وشوف طلاب العراق ويّاك',
        page: HallPage(),
      ),
      const MoreItem(
        AkArt.duel,
        'تحدي مباشر',
        'سباق أسئلة لحظة بلحظة ويا صديقك',
        page: DuelPage(),
      ),
      const MoreItem(
        AkArt.studyPlaces,
        'أماكن الدراسة',
        'مكتبات ومقاهي هادئة بمحافظتك',
        page: SpotsPage(),
      ),
    ],
  ),
  (
    'المجتمع',
    Icons.forum_rounded,
    [
      const MoreItem(
        AkArt.messages,
        'الرسائل',
        'محادثاتك ويا أصدقائك',
        page: ChatListPage(),
        needsLogin: true,
      ),
      const MoreItem(
        AkArt.friends,
        'الأصدقاء',
        'الطلبات، الإضافة برقم الطالب، المحظورون',
        page: FriendsPage(),
        needsLogin: true,
      ),
      const MoreItem(
        AkArt.forum,
        'المنتدى',
        'اسأل، جاوب، وشارك اللي يفيد زملاءك',
        page: ForumPage(),
      ),
      const MoreItem(
        AkArt.vent,
        'فضفضة',
        'اكتب اللي بقلبك بدون اسم',
        page: VentPage(),
        needsLogin: true,
      ),
      const MoreItem(
        AkArt.ideas,
        'صندوق الأفكار',
        'اقترح وصوّت، وبلّغ عن مشكلة',
        page: IdeasPage(),
        needsLogin: true,
      ),
      const MoreItem(
        AkArt.polls,
        'الاستطلاعات',
        'صوّت وشوف النتيجة',
        page: PollsPage(),
      ),
      const MoreItem(
        AkArt.studentMap,
        'خارطة الطلاب',
        'مزاج طلاب العراق وتفاعلاتهم هسه',
        page: MoodMapPage(),
      ),
      const MoreItem(
        AkArt.dreams,
        'سما الأحلام',
        'أطلق حلمك وكول آمين لغيرك',
        page: DreamsPage(),
      ),
      const MoreItem(
        AkArt.invite,
        'ادعُ زملاءك',
        'رابطك الخاص وصورة للستوري',
        page: InvitePage(),
      ),
    ],
  ),
  (
    'تحفيز وجوائز',
    Icons.emoji_events_rounded,
    [
      const MoreItem(
        AkArt.podium,
        'الأوائل',
        'ترتيب الطلاب بالنقاط وساعات الدراسة',
        page: LeaderboardPage(),
      ),
      const MoreItem(
        AkArt.challenges,
        'التحديات',
        'ادرس واربح جوائز حقيقية',
        page: ChalPage(),
      ),
      const MoreItem(
        AkArt.teamDuel,
        'تحدي الأصدقاء',
        'تحدّي الأصدقاء فريق ضد فريق، رمز دعوة ومكافأة شهرية',
        open: openTeamDuel,
      ),
      const MoreItem(
        AkArt.wheel,
        'عجلة الحظ',
        'ادرس ساعة ولف العجلة',
        page: WheelPage(),
      ),
      const MoreItem(
        AkArt.auction,
        'مزاد النقاط',
        'زايد بنقاطك على جائزة الأسبوع',
        page: AuctionPage(),
      ),
      const MoreItem(
        AkArt.seedling,
        'شجرتي',
        'ازرع بذرة وادرس، تكبر شجرتك',
        page: GardenPage(),
        needsLogin: true,
      ),
      const MoreItem(
        AkArt.forest,
        'غابة العراق',
        'ادرس وازرع شجرة بمحافظتك',
        page: ForestPage(),
      ),
      const MoreItem(
        AkArt.teams,
        'حرب المحافظات',
        'كل دقيقة دراسة تنحسب لمحافظتك',
        page: GovWarPage(),
      ),
      const MoreItem(
        AkArt.flight,
        'الرحلة الجوية',
        'طيارتك تطير وانت تدرس',
        page: FlightPage(),
      ),
      const MoreItem(
        AkArt.mascot,
        'أبو الهمّة',
        'مرشد يحثك على الدراسة ويمزح',
        open: showMascotSettings,
      ),
    ],
  ),
  (
    'نقاطي والمتجر',
    Icons.account_balance_wallet_rounded,
    [
      const MoreItem(
        AkArt.wallet,
        'رصيدي',
        'نقاطك وماسك وسجل المعاملات',
        page: WalletPage(),
        needsLogin: true,
      ),
      const MoreItem(
        AkArt.gem,
        'متجر الماس',
        'التوثيق، الايدي المميز، وشحن الماس',
        page: GemsPage(),
        needsLogin: true,
      ),
      const MoreItem(
        AkArt.chest,
        'صندوق اليوم',
        'هدية بعد إكمال هدف الدراسة وخلفيات وأصوات بغداد',
        page: ChestPage(),
      ),
      const MoreItem(
        AkArt.gift,
        'متجر الجوائز',
        'بدّل نقاطك بجوائز توصلك',
        page: RewardsPage(),
      ),
      const MoreItem(
        AkArt.store,
        'المتجر',
        'منتجات، أشياء مجانية، تبرعات',
        page: ShopPage(),
      ),
      const MoreItem(
        AkArt.premium,
        'الاشتراك المميز',
        'نقاطك تتضاعف باشتراك شهري',
        page: PremiumPage(),
      ),
      const MoreItem(
        AkArt.expenses,
        'مصاريفي',
        'محافظك وميزانيتك وأهدافك',
        page: MoneyPage(),
      ),
    ],
  ),
  (
    'صحتي وأهلي',
    Icons.spa_rounded,
    [
      const MoreItem(
        AkArt.faith,
        'روحانيات',
        'المسبحة، الأدعية، ورمضان',
        page: DhikrPage(),
      ),
      const MoreItem(
        AkArt.nutrition,
        'غذائي ومائي',
        'أكل يقوي ذاكرتك وتذكير بالماي',
        page: FoodPage(),
      ),
      const MoreItem(
        AkArt.timeSpent,
        'الوقت الضايع',
        'شكد يروح وقتك على الهاتف',
        page: WastePage(),
      ),
      const MoreItem(
        AkArt.family,
        'ملخص للأهل',
        'دراستك بالأسبوع برسالة لأهلك',
        page: WeeklyPage(),
        needsLogin: true,
      ),
    ],
  ),
  ('الهدايا', Icons.qr_code_scanner_rounded, [_giftItem]),
];

const _modItem = MoreItem(
  AkArt.moderator,
  'غرفة المشرفين',
  'صوت ودردشة للمشرفين بس',
  page: ModRoomPage(),
);

class MorePage extends StatefulWidget {
  const MorePage({super.key});

  @override
  State<MorePage> createState() => _MorePageState();
}

class _MorePageState extends State<MorePage> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _match(MoreItem it) =>
      _q.isEmpty ||
      it.title.contains(_q) ||
      it.subtitle.contains(_q) ||
      (it == _giftItem &&
          (_q.toLowerCase() == 'qr' || 'باركود هديه'.contains(_q)));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ModStore.instance,
      builder: (context, _) {
        final sections = [
          for (final s in moreSections)
            (
              s.$1,
              s.$2,
              [
                ...s.$3,
                if (s.$1 == 'المجتمع' && ModStore.instance.roomOk) _modItem,
              ],
            ),
        ];
        final found = [
          for (final s in sections) (s.$1, s.$2, s.$3.where(_match).toList()),
        ].where((s) => s.$3.isNotEmpty).toList();
        return _page(
          context,
          false,
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              const Row(
                children: [
                  Text(
                    'المزيد',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: AppColors.text,
                      height: 1.1,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: FullText(
                      'كل أقسام أكادمي بمكان واحد',
                      textAlign: TextAlign.end,
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const _AccountCard(),
              const SizedBox(height: 12),
              const _SubsCard(),
              const VaultMoreCard(),
              const SizedBox(height: 14),
              TextField(
                controller: _search,
                onChanged: (v) => setState(() => _q = v.trim()),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.card,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(
                      color: AppColors.green,
                      width: 1.6,
                    ),
                  ),
                  hintText: 'دوّر على قسم...',
                  prefixIcon: const AkIcon(Icons.search_rounded),
                  suffixIcon: _q.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'امسح',
                          icon: const AkIcon(Icons.close_rounded),
                          onPressed: () => setState(() {
                            _search.clear();
                            _q = '';
                          }),
                        ),
                ),
              ),
              if (_q.isEmpty) ...[
                const SizedBox(height: 16),
                const TeamDuelBanner(onOpen: openTeamDuel),
                const SizedBox(height: 14),
                const _QuickRow(),
              ],
              for (final s in found)
                if (s.$3.singleOrNull == _giftItem) ...[
                  const SizedBox(height: 22),
                  GiftBanner(onTap: () => _giftItem.go(context)),
                ] else ...[
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Text(
                        s.$1,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFE7DD),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        child: Text(
                          '${s.$3.length}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.copper,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _Grid(items: s.$3),
                ],
              if (found.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 30),
                  child: EmptyState(
                    icon: Icons.search_off_rounded,
                    text: 'ماكو قسم بهذا الاسم',
                  ),
                ),
              const SizedBox(height: 26),
            ],
          ),
        );
      },
    );
  }
}

/// The four sections students open the most, big and up front.
class _QuickRow extends StatelessWidget {
  const _QuickRow();

  static final _picks = [
    for (final t in ['المعلم الذكي', 'المؤقت', 'الرسائل', 'التحديات'])
      moreSections.expand((s) => s.$3).firstWhere((i) => i.title == t),
  ];

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < _picks.length; i++) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(child: _QuickCard(item: _picks[i])),
      ],
    ],
  );
}

class _QuickCard extends StatelessWidget {
  final MoreItem item;
  const _QuickCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(17),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => item.go(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 3),
          child: Column(
            children: [
              AkIcon.art(item.artwork, size: 34),
              const SizedBox(height: 8),
              FullText(
                item.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.green,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Four destinations per row with the full tile as a touch target.
class _Grid extends StatelessWidget {
  final List<MoreItem> items;
  const _Grid({required this.items});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
    decoration: cardDecoration(radius: 22),
    child: LayoutBuilder(
      builder: (context, box) {
        const cols = 4;
        final w = box.maxWidth / cols;
        return Wrap(
          children: [
            for (final it in items)
              SizedBox(
                width: w,
                child: _Tile(item: it),
              ),
          ],
        );
      },
    ),
  );
}

class _Tile extends StatelessWidget {
  final MoreItem item;
  const _Tile({required this.item});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: item.subtitle,
    triggerMode: TooltipTriggerMode.longPress,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => item.go(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
        child: Column(
          children: [
            SizedBox.square(
              dimension: 48,
              child: Center(child: AkIcon.art(item.artwork, size: 37)),
            ),
            const SizedBox(height: 7),
            Text(
              item.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// الاشتراكات: Premium's gold card under the account, to its page. Says
/// how many days are left once subscribed.
class _SubsCard extends StatelessWidget {
  const _SubsCard();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ModStore.instance,
    builder: (context, _) {
      final uid = Auth.instance.uid;
      final p = uid == null ? null : ModStore.instance.prem[uid];
      final on =
          ModStore.instance.isPremium(uid) ||
          (p is Map && premActiveOf(p, DateTime.now().millisecondsSinceEpoch));
      final u = p is Map ? p['until'] : null;
      final left = u is num
          ? ((u - DateTime.now().millisecondsSinceEpoch) / 86400000).ceil()
          : 0;
      return Semantics(
        button: true,
        label: 'الاشتراكات',
        child: GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PremiumPage()),
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: premGold,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x4DC48A22),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0x73FFFFFF),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Image.asset('assets/icons/premium.webp'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'الاشتراكات',
                        style: TextStyle(
                          color: premInk,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        on
                            ? (u is num
                                  ? 'مشترك بـ Premium، باقي ${arabicDigits(left)} يوم'
                                  : 'مشترك بـ Premium دائماً')
                            : 'توثيق ذهبي ونقاط ×2 من كل المؤقتات',
                        style: const TextStyle(
                          color: Color(0xCC3B2A06),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (on)
                  const GoldSeal(size: 30)
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.green,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Text(
                      'اشترك',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _AccountCard extends StatelessWidget {
  const _AccountCard();

  @override
  Widget build(BuildContext context) {
    final auth = Auth.instance;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) => Material(
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        color: AppColors.green,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  auth.signedIn ? const ProfilePage() : const LoginPage(),
            ),
          ),
          child: Ink(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF2A7A50), AppColors.greenDark],
              ),
            ),
            child: Stack(
              children: [
                // soft circles for depth
                PositionedDirectional(
                  end: -30,
                  top: -40,
                  child: _bubble(130, .07),
                ),
                PositionedDirectional(
                  end: 60,
                  bottom: -50,
                  child: _bubble(90, .05),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 23,
                        backgroundColor: Colors.white,
                        child: AkIcon.art(AkArt.profile, size: 29),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              auth.signedIn ? 'حسابي' : 'سجّل دخولك',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              auth.signedIn
                                  ? (auth.email ?? '')
                                  : 'بنفس حسابك بالموقع، وشوف نقاطك وترتيبك',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .8),
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.arrow_forward_ios_rounded,
                        color: Colors.white,
                        size: 15,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _bubble(double d, double a) => Container(
    width: d,
    height: d,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: a),
    ),
  );
}
