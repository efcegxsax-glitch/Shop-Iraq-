import 'package:material_ui/material_ui.dart';

import '../data/app_data.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';
import 'daily_pages.dart';
import 'extra_pages.dart';
import 'yt_study_page.dart';
import 'x3d_page.dart';
import 'mod_room_page.dart';
import '../data/mods.dart';
import '../data/auth.dart';
import 'account_pages.dart';
import 'calm_page.dart';
import 'cards_page.dart';
import 'chal_page.dart';
import 'chat_pages.dart';
import 'friends_page.dart';
import 'news_pages.dart';
import 'teachers_page.dart';
import 'dhikr_page.dart';
import 'garden_page.dart';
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
import 'hall_page.dart';
import 'moodmap_page.dart';
import 'notes_page.dart';
import 'rewards_page.dart';
import 'room_page.dart';
import 'ytroom_page.dart';
import 'money_page.dart';
import 'timer_page.dart';
import 'tutor_page.dart';
import 'wallet_page.dart';

const resultsSiteUrl = 'https://results.mlazemna.com/ntbth/';

/// Wraps an inner page: as a tab (no back button) or pushed (with one).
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

// ---------------------------------------------------------------------------
// Holidays: "school or holiday?" by governorate + holiday calendar
// ---------------------------------------------------------------------------

class HolidaysPage extends StatelessWidget {
  final bool pushed;
  const HolidaysPage({super.key, this.pushed = false});

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    return _page(
      context,
      pushed,
      ListenableBuilder(
        listenable: data,
        builder: (context, _) {
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final days = [
            for (var i = 0; i < 7; i++) today.add(Duration(days: i)),
          ];
          final upcoming = data.upcomingHolidays;
          return RefreshIndicator(
            color: AppColors.green,
            onRefresh: data.refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                const PageHeader(
                  title: 'العطل والدوام',
                  icon: Icons.event_outlined,
                ),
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
                const SizedBox(height: 16),
                const _SubTitle('الأسبوع الجاي'),
                Container(
                  decoration: cardDecoration(),
                  child: Column(
                    children: [for (final d in days.skip(2)) _DayRow(date: d)],
                  ),
                ),
                const SizedBox(height: 16),
                const _SubTitle('العطل الرسمية القادمة'),
                if (upcoming.isEmpty)
                  const EmptyState(
                    icon: Icons.event_available_outlined,
                    text: 'ماكو عطل معلنة حالياً',
                  )
                else
                  for (final h in upcoming) _HolidayTile(h: h),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SubTitle extends StatelessWidget {
  final String text;
  const _SubTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: AppColors.text,
      ),
    ),
  );
}

class _GovernoratePicker extends StatelessWidget {
  final AppData data;
  const _GovernoratePicker({required this.data});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: cardDecoration(radius: 14),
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
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label · ${arabicDays[date.weekday]}',
            style: TextStyle(color: fg, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(icon, color: fg, size: 28),
              const SizedBox(width: 8),
              Text(
                word,
                style: TextStyle(
                  color: fg,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (s.reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              s.reason,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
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
        child: Icon(icon, color: fg, size: 20),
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
      decoration: cardDecoration(radius: 16),
      child: Row(
        children: [
          Container(
            width: 52,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.green,
              borderRadius: BorderRadius.circular(12),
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
    return _page(
      context,
      pushed,
      ListenableBuilder(
        listenable: data,
        builder: (context, _) {
          final exams = data.upcomingExams;
          final news = data.newsIn('exams');
          final today = DateTime.now();
          final t0 = DateTime(today.year, today.month, today.day);
          return RefreshIndicator(
            color: AppColors.green,
            onRefresh: data.refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                PageHeader(
                  title: 'الامتحانات',
                  icon: Icons.edit_outlined,
                  trailing: TextButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute(builder: (_) => const CalmPage())),
                    child: const Text('استعد ›'),
                  ),
                ),
                Material(
                  color: AppColors.green,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    leading: const Icon(
                      Icons.assignment_outlined,
                      color: Colors.white,
                      size: 30,
                    ),
                    title: const Text(
                      'ورقة الأسئلة',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: const Text(
                      'امتحانات من الملازم بنمط الوزاري، وأسئلة وزارية سابقة، وامتحن نفسك بالوقت',
                      style: TextStyle(color: Colors.white70),
                    ),
                    trailing: const Icon(
                      Icons.chevron_left,
                      color: Colors.white,
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PapersPage()),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const _SubTitle('جدول الامتحانات'),
                if (exams.isEmpty)
                  Container(
                    decoration: cardDecoration(),
                    child: const EmptyState(
                      icon: Icons.calendar_month_outlined,
                      text: 'ما انضاف جدول امتحانات بعد\nأول ما ينزل يطلع هنا',
                    ),
                  )
                else
                  for (final e in exams)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: cardDecoration(radius: 14),
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.greenLight,
                          child: Icon(
                            Icons.menu_book_outlined,
                            color: AppColors.green,
                          ),
                        ),
                        title: Text(
                          e.subject,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          '${arabicDays[e.date.weekday]} ${arabicDigits(e.date.day)} ${iraqiMonths[e.date.month - 1]}',
                        ),
                        trailing: Tag(() {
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
                        }()),
                      ),
                    ),
                const SizedBox(height: 12),
                const _SubTitle('أخبار الامتحانات'),
                if (news.isEmpty)
                  const EmptyState(
                    icon: Icons.inbox_outlined,
                    text: 'ماكو أخبار حالياً',
                  )
                else
                  for (final n in news) NewsTile(item: n),
              ],
            ),
          );
        },
      ),
    );
  }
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
    return _page(
      context,
      pushed,
      ListenableBuilder(
        listenable: data,
        builder: (context, _) {
          final news = data.newsIn('results');
          return RefreshIndicator(
            color: AppColors.green,
            onRefresh: data.refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                const PageHeader(
                  title: 'النتائج',
                  icon: Icons.bar_chart_rounded,
                ),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.green,
                    borderRadius: BorderRadius.circular(20),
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
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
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
                              onPressed: () => openLink(
                                context,
                                resultsSiteUrl,
                                title: 'النتائج',
                              ),
                              icon: const Icon(Icons.open_in_new, size: 18),
                              label: const Text('عرض النتائج'),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.copper,
                                textStyle: const TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.asset(
                          'assets/images/results.png',
                          width: 90,
                          height: 90,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const _SubTitle('أخبار النتائج'),
                if (news.isEmpty)
                  const EmptyState(
                    icon: Icons.inbox_outlined,
                    text: 'ماكو أخبار حالياً',
                  )
                else
                  for (final n in news) NewsTile(item: n),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// More: everything else from the website. These still open the website
// (inside the app on phones) until each one is converted to Flutter.
// ---------------------------------------------------------------------------

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  /// Still on the website (opened inside the app on phones)
  static const _features = <(IconData, String, String)>[];

  @override
  Widget build(BuildContext context) {
    return _page(
      context,
      false,
      ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          const PageHeader(title: 'المزيد', icon: Icons.apps_rounded),
          const _AccountCard(),
          const SizedBox(height: 10),
          Material(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              shape: RoundedRectangleBorder(
                side: const BorderSide(color: AppColors.border),
                borderRadius: BorderRadius.circular(16),
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LeaderboardPage()),
              ),
              leading: const CircleAvatar(
                backgroundColor: AppColors.green,
                child: Icon(Icons.emoji_events_outlined, color: Colors.white),
              ),
              title: const Text(
                'المتقدمون',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: const Text('ترتيب الطلاب بالنقاط وساعات الدراسة'),
              trailing: const Icon(Icons.chevron_left),
            ),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.auto_awesome_outlined,
            title: 'المعلم الذكي',
            subtitle: 'اسأله بأي مادة، صوّر السؤال، واختبار مفاجئ',
            page: TutorPage(),
          ),
          const SizedBox(height: 10),
          _NativeTile(
            icon: Icons.chat_bubble_outline,
            title: 'الرسائل',
            subtitle: 'محادثاتك ويا أصدقائك',
            needsLogin: true,
            page: const ChatListPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.people_outline,
            title: 'الأصدقاء',
            subtitle: 'الطلبات، الإضافة برقم الطالب، المحظورون',
            needsLogin: true,
            page: FriendsPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.timer_outlined,
            title: 'المؤقت',
            subtitle: 'بومودورو، عد تنازلي، ساعة توقيت وإحصائيات',
            page: TimerPage(),
          ),
          const SizedBox(height: 10),
          // غرفة المشرفين: only for a moderator who holds the room permission
          // while the admin's switch is on
          ListenableBuilder(
            listenable: ModStore.instance,
            builder: (_, _) => ModStore.instance.roomOk
                ? const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: _NativeTile(
                      icon: Icons.verified_user_outlined,
                      title: 'غرفة المشرفين',
                      subtitle: 'صوت ودردشة للمشرفين بس',
                      page: ModRoomPage(),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const _NativeTile(
            icon: Icons.smart_display_outlined,
            title: 'قنوات المدرسين',
            subtitle: 'فيديوهات يوتيوب ومنشورات تلكرام الأساتذة',
            page: TeachersPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.account_balance_wallet_outlined,
            title: 'رصيدي',
            subtitle: 'رصيدك ونقاطك وماسك وسجل المعاملات',
            needsLogin: true,
            page: WalletPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.diamond_outlined,
            title: 'متجر الماس',
            subtitle: 'التوثيق الأزرق، الايدي المميز، وشحن الماس بالكود',
            needsLogin: true,
            page: GemsPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.savings_outlined,
            title: 'مصاريفي',
            subtitle: 'محافظك وميزانيتك وأهدافك، والمعلم يراقب',
            page: MoneyPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.park_outlined,
            title: 'شجرتي',
            subtitle: 'ازرع بذرة وادرس، تكبر شجرتك وتكسب نقاط',
            needsLogin: true,
            page: GardenPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.brightness_3_outlined,
            title: 'روحانيات',
            subtitle: 'المسبحة، الأدعية، أعمال تريح النفس، ورمضان',
            page: DhikrPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.edit_note,
            title: 'دفتر الغلطات',
            subtitle: 'غلطاتك ترجعلك بعد يوم و3 أيام وأسبوع لحد ما تتقنها',
            page: MistakesPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.event_note_outlined,
            title: 'خطة الأسبوع',
            subtitle: 'المعلم يكتبلك شنو تدرس كل يوم من الأسبوع',
            page: PlanPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.lightbulb_outline,
            title: 'صندوق الأفكار',
            subtitle: 'اقترح وصوّت، وبلّغ عن مشكلة أو شكوى',
            needsLogin: true,
            page: IdeasPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.edit_note_outlined,
            title: 'فضفضة',
            subtitle: 'اكتب اللي بقلبك بدون اسم، والطلاب يدعمونك',
            needsLogin: true,
            page: VentPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.edit_note_rounded,
            title: 'دفتر الملاحظات',
            subtitle: 'اكتب ورسم بالقلم، خرائط ذهنية وأوراق لاصقة',
            page: NotesPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.bolt_rounded,
            title: 'تحدي مباشر',
            subtitle: 'سباق أسئلة لحظة بلحظة ويا صديقك',
            page: DuelPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.style_outlined,
            title: 'بطاقات المراجعة',
            subtitle: 'سؤال بوجه وجواب بالثاني، ترجعلك بوقتها',
            page: CardsPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.forest_outlined,
            title: 'غابة العراق',
            subtitle: 'ادرس وازرع شجرة بمحافظتك',
            page: ForestPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.shield_outlined,
            title: 'حرب المحافظات',
            subtitle: 'محافظتك ضد العراق كله: كل دقيقة دراسة تنحسب',
            page: GovWarPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.forum_outlined,
            title: 'المنتدى',
            subtitle: 'اسأل، جاوب، وشارك اللي يفيد زملاءك',
            page: ForumPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.calendar_view_week_rounded,
            title: 'جدولي',
            subtitle: 'جدول محاضراتك بالأسبوع، يتوزع وحده وينبهك قبل المحاضرة',
            page: TablePage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.quiz_outlined,
            title: 'امتحان من ملزمتي',
            subtitle: 'ارفع ملزمتك ويطلعلك امتحان يصححه المعلم',
            page: PmExamPage(),
            part: 'exam',
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.auto_awesome,
            title: 'ملخص ذكي',
            subtitle: 'ملخص وأسئلة مراجعة لملزمة أو محاضرة',
            page: PmSummaryPage(),
            part: 'summary',
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.phonelink_erase,
            title: 'وضع التركيز',
            subtitle: 'لا تلمس الهاتف: كمّل الجلسة واكسب نقاطها',
            page: FocusPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.checklist,
            title: 'مهامي اليومية',
            subtitle: 'اكتب مهام اليوم ووقتها، ونذكّرك إذا تأخرت',
            needsLogin: true,
            page: TasksPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.calendar_month_outlined,
            title: 'التقويم الشهري',
            subtitle: 'نشاطك ونقاطك بكل يوم من الشهر',
            needsLogin: true,
            page: CalendarPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.hourglass_bottom,
            title: 'الوقت الضايع',
            subtitle: 'شكد يروح وقتك على الهاتف، وشكد تكدر تدرس بيه',
            page: WastePage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.groups_2_outlined,
            title: 'غرفة المذاكرة',
            subtitle: 'منو يذاكر هسه من طلاب العراق',
            page: StudyRoomPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.people_alt_outlined,
            title: 'توأم المذاكرة',
            subtitle: 'طالب بمرحلتك من محافظة ثانية، تتابعون وتشجعون بعض',
            page: TwinPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.gavel,
            title: 'مزاد النقاط',
            subtitle: 'زايد بنقاطك على جائزة الأسبوع',
            page: AuctionPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.how_to_vote_outlined,
            title: 'الاستطلاعات',
            subtitle: 'صوّت وشوف النتيجة',
            page: PollsPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.smart_display_outlined,
            title: 'يوتيوب دراسة',
            subtitle: 'ذاكر من فيديو وأكّد حضورك وخذ نقاط',
            page: YtStudyPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.biotech_outlined,
            title: 'رسومات الأحياء 3D',
            subtitle: 'رسومات السادس مجسّمة بأسمائها',
            page: X3dPage(kind: 'bio'),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.science_outlined,
            title: 'الفيزياء التفاعلية 3D',
            subtitle: 'محاكاة وقوانين ونشاطات السادس',
            page: X3dPage(kind: 'phys'),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.emoji_nature_outlined,
            title: 'أبو الهمّة',
            subtitle: 'مرشد يحثك على الدراسة، يمزح ويزعل ويفاجئك بحركات',
            page: SizedBox(),
            open: showMascotSettings,
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.groups_outlined,
            title: 'تجمع دراسي',
            subtitle: 'غرفة ثلاثية الأبعاد ويّا أصدقائك برقم ورمز، مؤقت ودردشة',
            page: GatherPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.local_library_outlined,
            title: 'أماكن الدراسة',
            subtitle: 'مكتبات ومقاهي هادئة وقاعات دراسة بمحافظتك، على الخارطة',
            page: SpotsPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.nights_stay_outlined,
            title: 'سما الأحلام',
            subtitle: 'أحلام طلاب العراق، أطلق حلمك وكول آمين لغيرك',
            page: DreamsPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.apple,
            title: 'غذائي ومائي',
            subtitle: 'أكل يقوي ذاكرتك وتذكير بالماي',
            page: FoodPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.school_outlined,
            title: 'حاسبة القبول',
            subtitle: 'اكتب معدلك وشوف وين تنقبل، حكومي وأهلي',
            page: UniPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.workspace_premium_outlined,
            title: 'الاشتراك المميز',
            subtitle: 'نقاطك تتضاعف باشتراك شهري',
            page: PremiumPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.storefront_outlined,
            title: 'المتجر',
            subtitle: 'منتجات، أشياء مجانية توصلك، تبرعات، والجوائز',
            page: ShopPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.menu_book_outlined,
            title: 'الملازم',
            subtitle: 'ملازم كل المواد، واحفظها تقراها بدون نت',
            page: ResourcesPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.flight_takeoff_rounded,
            title: 'رحلة الطالب الجوية',
            subtitle: 'اختار من وين لوين، وطيارتك تطير وانت تدرس',
            page: FlightPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.map_outlined,
            title: 'خارطة الطلاب',
            subtitle: 'مزاج طلاب العراق وتفاعلاتهم هسه',
            page: MoodMapPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.card_giftcard_rounded,
            title: 'متجر الجوائز',
            subtitle: 'بدّل نقاطك بجوائز حقيقية توصلك لبيتك',
            page: RewardsPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.live_tv_rounded,
            title: 'غرفة يوتيوب جماعية',
            subtitle: 'ادرسوا سوا من يوتيوب وكل واحد بسرعته',
            page: YtRoomsPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.local_fire_department_outlined,
            title: 'قاعة الهمّة',
            subtitle: 'ادخل وشوف طلاب العراق ويّاك',
            page: HallPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.meeting_room_outlined,
            title: 'غرفتنا',
            subtitle: 'ادرس ويا أصدقائك بغرفة وحدة وشخصيات أنمي تدرس معاكم',
            page: RoomsPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.emoji_events_outlined,
            title: 'التحديات',
            subtitle: 'ادرس بالتطبيق واربح جوائز حقيقية توصلك للبيت',
            page: ChalPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.casino_outlined,
            title: 'عجلة الحظ',
            subtitle: 'ادرس ساعة باليوم ولف العجلة: نقاط أو كارت رصيد',
            page: WheelPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.self_improvement,
            title: 'قبل الامتحان',
            subtitle: 'مزاجك اليوم، تنفّس ودعاء وتجهيز',
            page: CalmPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.insights,
            title: 'تطور درجاتي',
            subtitle: 'سجّل درجاتك وشوف تطورك خلال السنة',
            page: GradesPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.family_restroom,
            title: 'ملخص الأسبوع للأهل',
            subtitle: 'دراستك بالأسبوع برسالة أو صورة تدزها لأهلك',
            needsLogin: true,
            page: WeeklyPage(),
          ),
          const SizedBox(height: 10),
          const _NativeTile(
            icon: Icons.campaign_outlined,
            title: 'ادعُ زملاءك',
            subtitle: 'رابطك الخاص ورسائل جاهزة وصورة للستوري',
            page: InvitePage(),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.copperLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: AppColors.copper),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'هذني الأقسام تنفتح من الموقع، بنفس حسابك وبياناتك، لحد ما نحولها للتطبيق الجديد.',
                    style: TextStyle(fontSize: 12.5, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.05,
            children: [
              for (final f in _features)
                Material(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () =>
                        openLink(context, '$legacySiteUrl${f.$3}', title: f.$2),
                    child: Container(
                      decoration: cardDecoration(radius: 16),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: AppColors.green,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(f.$1, color: Colors.white),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            f.$2,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => openLink(context, legacySiteUrl, title: 'أكاديمي'),
            icon: const Icon(Icons.public),
            label: const Text('فتح الموقع الكامل'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.green,
              side: const BorderSide(color: AppColors.green),
              padding: const EdgeInsets.symmetric(vertical: 12),
              textStyle: const TextStyle(
                fontFamily: 'Tajawal',
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard();

  @override
  Widget build(BuildContext context) {
    final auth = Auth.instance;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) => Material(
        color: AppColors.green,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  auth.signedIn ? const ProfilePage() : const LoginPage(),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.copper,
                  child: Icon(Icons.person, color: Colors.white),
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
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        auth.signedIn
                            ? (auth.email ?? '')
                            : 'بنفس حسابك بالموقع، وشوف نقاطك وترتيبك',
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
                const Icon(Icons.chevron_left, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row for a section that is already converted to Flutter
class _NativeTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool needsLogin;
  final Widget page;

  /// A tutor part (premai): opened through its gate (sign-in, panel switch).
  final String? part;

  /// Opens something other than a page (the mascot's settings sheet).
  final void Function(BuildContext)? open;
  const _NativeTile({
    this.open,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.page,
    this.needsLogin = false,
    this.part,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.card,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: AppColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      onTap: () => open != null
          ? open!(context)
          : part != null
          ? pmOpen(context, part!)
          : Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => needsLogin && !Auth.instance.signedIn
                    ? const LoginPage()
                    : page,
              ),
            ),
      leading: CircleAvatar(
        backgroundColor: AppColors.green,
        child: Icon(icon, color: Colors.white),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_left),
    ),
  );
}
