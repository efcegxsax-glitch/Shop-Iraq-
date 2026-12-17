import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/app_data.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import 'news_pages.dart';
import 'notifications_page.dart';
import 'section_pages.dart';
import 'extra_pages.dart';

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

class HomePage extends StatelessWidget {
  /// switches the bottom bar to the news tab
  final VoidCallback onShowAllNews;
  const HomePage({super.key, required this.onShowAllNews});

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: data,
        builder: (context, _) => RefreshIndicator(
          color: AppColors.green,
          onRefresh: data.refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
            children: [
              const _Header(),
              if (data.offline) ...[
                const SizedBox(height: 10),
                const _Notice(
                  icon: Icons.wifi_off_rounded,
                  text: 'بدون نت: تشوف آخر نسخة محفوظة',
                ),
              ],
              if (data.maintenance) ...[
                const SizedBox(height: 10),
                const _Notice(
                  icon: Icons.build_circle_outlined,
                  text: 'الموقع بصيانة حالياً، بعض الأشياء ممكن ما تشتغل',
                ),
              ],
              const SizedBox(height: 12),
              const _CategoryChips(),
              const SizedBox(height: 12),
              _HeroCarousel(stories: data.topStories),
              if (data.urgentLine != null) ...[
                const SizedBox(height: 10),
                _UrgentAlert(line: data.urgentLine!),
              ],
              const SizedBox(height: 12),
              const _ServicesGrid(),
              if (data.banners.isNotEmpty) ...[
                const SizedBox(height: 12),
                _Banners(banners: data.banners),
              ],
              const SizedBox(height: 12),
              const _WeekAgenda(),
              const HomePollCard(),
              const SizedBox(height: 18),
              _SectionTitle(onMore: onShowAllNews),
              const SizedBox(height: 10),
              _LatestNews(news: data.news.take(2).toList()),
            ],
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Notice({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: AppColors.chip,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: AppColors.muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Header: logo, search, notifications
// ---------------------------------------------------------------------------

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 62,
          height: 62,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.copper, width: 2),
            image: const DecorationImage(
              image: AssetImage('assets/images/logo.png'),
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(width: 8),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'أكاديمي',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppColors.green,
                height: 1.1,
              ),
            ),
            Text(
              'AKADMY',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.copper,
                letterSpacing: 6,
                height: 1.2,
              ),
            ),
            Text(
              'أخبار وزارة التربية أولاً بأول',
              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ],
        ),
        Container(
          width: 1,
          height: 46,
          margin: const EdgeInsets.symmetric(horizontal: 10),
          color: AppColors.border,
        ),
        Expanded(
          child: SearchBox(
            hint: 'ابحث عن خبر...',
            onSubmitted: (q) => _push(
              context,
              NewsPage(initialQuery: q.trim(), showBack: true),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => _push(context, const NotificationsPage()),
          child: Stack(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.card,
                  border: Border.all(color: AppColors.border),
                ),
                child: const Icon(
                  Icons.notifications_none_rounded,
                  color: AppColors.text,
                ),
              ),
              ListenableBuilder(
                listenable: AppData.instance,
                builder: (_, _) {
                  final n = AppData.instance.unreadNotifs;
                  if (n == 0) return const SizedBox.shrink();
                  return Positioned(
                    top: 0,
                    left: 0,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 18),
                      height: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.red,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: AppColors.bg, width: 1.5),
                      ),
                      child: Text(
                        n > 99 ? '+٩٩' : arabicDigits(n),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Category buttons
// ---------------------------------------------------------------------------

class _CategoryChips extends StatelessWidget {
  const _CategoryChips();

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, VoidCallback?)>[
      (Icons.newspaper_outlined, 'الأخبار', null),
      (
        Icons.edit_outlined,
        'الامتحانات',
        () => _push(context, const ExamsPage(pushed: true)),
      ),
      (
        Icons.bar_chart_rounded,
        'النتائج',
        () => _push(context, const ResultsPage(pushed: true)),
      ),
      (
        Icons.domain_outlined,
        'المدارس',
        () => _push(
          context,
          const NewsPage(initialCategory: 'schools', showBack: true),
        ),
      ),
      (
        Icons.school_outlined,
        'المنح',
        () => _push(
          context,
          const NewsPage(initialCategory: 'grants', showBack: true),
        ),
      ),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: GestureDetector(
              onTap: items[i].$3,
              child: Container(
                height: 58,
                padding: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: i == 0 ? AppColors.green : AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: i == 0 ? AppColors.green : AppColors.border,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      items[i].$1,
                      color: i == 0 ? Colors.white : AppColors.text,
                      size: 20,
                    ),
                    const SizedBox(height: 3),
                    FullText(
                      items[i].$2,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: i == 0 ? Colors.white : AppColors.text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Big slider with the top stories
// ---------------------------------------------------------------------------

class _HeroCarousel extends StatefulWidget {
  final List<News> stories;
  const _HeroCarousel({required this.stories});

  @override
  State<_HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<_HeroCarousel> {
  final _controller = PageController();
  int _page = 0;
  Timer? _auto;

  @override
  void initState() {
    super.initState();
    _auto = Timer.periodic(const Duration(seconds: 6), (_) {
      final n = widget.stories.length;
      if (n < 2 || !_controller.hasClients) return;
      _controller.animateToPage(
        (_page + 1) % n,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stories = widget.stories;
    // small phones (iPhone SE…) get a flatter slider so the whole first
    // screen, service cards included, fits above the bottom bar
    final short = MediaQuery.sizeOf(context).height < 740;
    return AspectRatio(
      aspectRatio: short ? 3.0 : 2.55,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: stories.isEmpty
            ? Container(
                color: AppColors.green,
                alignment: Alignment.center,
                child: const CircularProgressIndicator(color: Colors.white),
              )
            : Stack(
                children: [
                  PageView.builder(
                    controller: _controller,
                    itemCount: stories.length,
                    onPageChanged: (p) => setState(() => _page = p),
                    itemBuilder: (_, i) => _HeroSlide(item: stories[i]),
                  ),
                  Positioned(
                    left: 12,
                    top: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: List.generate(stories.length, (i) {
                          final active = i == _page;
                          return Container(
                            width: active ? 14 : 7,
                            height: 7,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              color: active
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.55),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _HeroSlide extends StatelessWidget {
  final News item;
  const _HeroSlide({required this.item});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        return GestureDetector(
          onTap: () => openNews(context, item),
          child: Container(
            color: AppColors.green,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipPath(
                    clipper: _DiagonalClipper(top: 0.44, bottom: 0.53),
                    child: Container(color: AppColors.copper),
                  ),
                ),
                Positioned.fill(
                  child: ClipPath(
                    clipper: _DiagonalClipper(top: 0.41, bottom: 0.505),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: w * 0.53,
                        height: double.infinity,
                        child: NetImage(
                          item.image,
                          fallbackAsset: 'assets/images/hero.png',
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: w * 0.5,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                item.isUrgent
                                    ? Icons.campaign_rounded
                                    : Icons.star_rounded,
                                color: const Color(0xFFF2B33D),
                                size: 15,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                item.isUrgent
                                    ? 'عاجل'
                                    : timeAgo(item.date) == 'الآن'
                                    ? 'تحديث اليوم'
                                    : timeAgo(item.date),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FullText(
                                item.title,
                                maxLines: 4,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.copper,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'اقرأ التفاصيل',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(width: 8),
                              Icon(
                                Icons.arrow_back,
                                color: Colors.white,
                                size: 16,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Clips the left part with a slanted, slightly curved edge
class _DiagonalClipper extends CustomClipper<Path> {
  final double top;
  final double bottom;
  _DiagonalClipper({required this.top, required this.bottom});

  @override
  Path getClip(Size s) {
    final xt = s.width * top;
    final xb = s.width * bottom;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(xt - 30, 0)
      ..quadraticBezierTo(xt, 0, xt + 8, s.height * 0.12)
      ..lineTo(xb, s.height)
      ..lineTo(0, s.height)
      ..close();
  }

  @override
  bool shouldReclip(_DiagonalClipper old) =>
      old.top != top || old.bottom != bottom;
}

// ---------------------------------------------------------------------------
// Urgent line
// ---------------------------------------------------------------------------

class _UrgentAlert extends StatelessWidget {
  final ({String text, News? news}) line;
  const _UrgentAlert({required this.line});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: line.news == null ? null : () => openNews(context, line.news!),
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: AppColors.alertBg,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.copper,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.campaign_outlined,
                color: Colors.white,
                size: 24,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'تنبيه عاجل',
              style: TextStyle(
                color: AppColors.copper,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            Container(
              width: 1,
              height: 30,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              color: AppColors.copper.withValues(alpha: 0.4),
            ),
            Expanded(
              child: Text(
                line.text,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.text,
                  height: 1.35,
                ),
              ),
            ),
            if (line.news != null)
              const Icon(Icons.chevron_left, color: AppColors.copper),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Admin banners (carousel)
// ---------------------------------------------------------------------------

class _Banners extends StatelessWidget {
  final List<PromoBanner> banners;
  const _Banners({required this.banners});

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 2.4,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: PageView(
        children: [
          for (final b in banners)
            GestureDetector(
              onTap: b.link.isEmpty
                  ? null
                  : () => openLink(context, b.link, title: b.title),
              child: NetImage(b.image),
            ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Service cards
// ---------------------------------------------------------------------------

class _ServicesGrid extends StatelessWidget {
  const _ServicesGrid();

  @override
  Widget build(BuildContext context) {
    final items = <(String, String, IconData, String, Widget)>[
      (
        'النتائج',
        'نتائج الامتحانات فور صدورها',
        Icons.bar_chart_rounded,
        'assets/images/results.png',
        const ResultsPage(pushed: true),
      ),
      (
        'الجداول',
        'جداول الامتحانات والمواعيد',
        Icons.calendar_month_outlined,
        'assets/images/schedules.png',
        const ExamsPage(pushed: true),
      ),
      (
        'العطل',
        'العطل الرسمية وتعليمات الدوام',
        Icons.event_outlined,
        'assets/images/holidays.png',
        const HolidaysPage(pushed: true),
      ),
      (
        'القبول',
        'إعلانات القبول والتقديم',
        Icons.school_outlined,
        'assets/images/admission.png',
        const NewsPage(initialCategory: 'admission', showBack: true),
      ),
    ];
    Widget card(int i) => _ServiceCard(
      title: items[i].$1,
      subtitle: items[i].$2,
      icon: items[i].$3,
      image: items[i].$4,
      onTap: () => _push(context, items[i].$5),
    );
    return Column(
      children: [
        for (var r = 0; r < items.length; r += 2) ...[
          if (r > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: card(r)),
                const SizedBox(width: 10),
                Expanded(child: card(r + 1)),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final String image;
  final VoidCallback onTap;
  const _ServiceCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.image,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < 740;
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: cardDecoration(),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 72,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(image, fit: BoxFit.cover, cacheWidth: 220),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [Color(0x00FFFFFF), AppColors.card],
                          stops: [0.55, 1],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  62,
                  short ? 7 : 10,
                  10,
                  short ? 7 : 10,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: short ? 50 : 66),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AppColors.green,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(icon, color: Colors.white, size: 18),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: FullText(
                              title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppColors.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11,
                          height: 1.3,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Week agenda: real dates, school/holiday status, exams
// ---------------------------------------------------------------------------

class _WeekAgenda extends StatefulWidget {
  const _WeekAgenda();

  @override
  State<_WeekAgenda> createState() => _WeekAgendaState();
}

class _WeekAgendaState extends State<_WeekAgenda> {
  /// first day shown = today - 2 + _offset
  int _offset = 0;
  late DateTime _selected = _today;

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    final first = _today.add(Duration(days: _offset - 2));
    final days = [for (var i = 0; i < 5; i++) first.add(Duration(days: i))];
    final status = data.statusOf(_selected);
    final exams = data.exams
        .where(
          (e) =>
              e.date.year == _selected.year &&
              e.date.month == _selected.month &&
              e.date.day == _selected.day,
        )
        .toList();
    final isToday = _selected == _today;
    final isTomorrow = _selected == _today.add(const Duration(days: 1));
    final dayName = isToday
        ? 'اليوم'
        : isTomorrow
        ? 'باچر'
        : arabicDays[_selected.weekday]!;
    final statusText = status.isPending
        ? '$dayName: بانتظار قرار الدوام'
        : status.isOff
        ? '$dayName عطلة${status.reason.isEmpty ? '' : ' · ${status.reason}'}'
        : '$dayName دوام عادي';

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: cardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(
                width: 112,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.calendar_month_outlined,
                          color: AppColors.copper,
                          size: 20,
                        ),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'أجندة الاسبوع',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.green,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Text(
                      'أهم المواعيد القادمة للطلبة',
                      style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: 70,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: AppColors.copper.withValues(alpha: 0.5),
              ),
              _arrow(Icons.chevron_left, () => setState(() => _offset -= 5)),
              Expanded(
                child: Row(
                  children: [
                    for (final d in days) Expanded(child: _dayTile(d, data)),
                  ],
                ),
              ),
              _arrow(Icons.chevron_right, () => setState(() => _offset += 5)),
            ],
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => _push(context, const HolidaysPage(pushed: true)),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: status.isOff
                    ? AppColors.alertBg
                    : status.isPending
                    ? const Color(0xFFFFF4DC)
                    : AppColors.greenLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        status.isOff
                            ? Icons.beach_access_outlined
                            : Icons.school_outlined,
                        size: 18,
                        color: status.isOff
                            ? AppColors.copper
                            : AppColors.green,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          statusText,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (data.governorate.isNotEmpty)
                        Text(
                          data.governorate,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                          ),
                        ),
                    ],
                  ),
                  for (final e in exams)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '📝 امتحان ${e.subject}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _arrow(IconData icon, VoidCallback onTap) => InkResponse(
    onTap: onTap,
    radius: 18,
    child: Icon(icon, color: AppColors.text, size: 22),
  );

  Widget _dayTile(DateTime d, AppData data) {
    final sel = d == _selected;
    final off = data.statusOf(d).isOff;
    final hasExam = data.exams.any(
      (e) =>
          e.date.year == d.year &&
          e.date.month == d.month &&
          e.date.day == d.day,
    );
    final fg = sel ? Colors.white : AppColors.text;
    return GestureDetector(
      onTap: () => setState(() => _selected = d),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
        decoration: BoxDecoration(
          color: sel ? AppColors.green : AppColors.chip,
          borderRadius: BorderRadius.circular(12),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            children: [
              Text(
                arabicDays[d.weekday]!,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                arabicDigits(d.day),
                style: TextStyle(
                  color: fg,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                iraqiMonths[d.month - 1],
                softWrap: false,
                style: TextStyle(
                  color: sel ? Colors.white70 : AppColors.muted,
                  fontSize: 10,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (off) _dot(sel ? Colors.white : AppColors.copper),
                  if (hasExam) _dot(sel ? Colors.white : AppColors.green),
                  if (!off && !hasExam) _dot(Colors.transparent),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(Color c) => Container(
    width: 6,
    height: 6,
    margin: const EdgeInsets.symmetric(horizontal: 1.5),
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );
}

// ---------------------------------------------------------------------------
// Latest news
// ---------------------------------------------------------------------------

class _SectionTitle extends StatelessWidget {
  final VoidCallback onMore;
  const _SectionTitle({required this.onMore});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.newspaper_outlined, color: AppColors.copper, size: 26),
        const SizedBox(width: 6),
        const Text(
          'آخر الأخبار',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: AppColors.green,
          ),
        ),
        const Spacer(),
        TextButton.icon(
          onPressed: onMore,
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.arrow_forward, size: 18),
          label: const Text('عرض المزيد'),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.copper,
            textStyle: const TextStyle(
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _LatestNews extends StatelessWidget {
  final List<News> news;
  const _LatestNews({required this.news});

  @override
  Widget build(BuildContext context) {
    if (news.isEmpty) {
      return const EmptyState(
        icon: Icons.hourglass_empty_rounded,
        text: 'جاري تحميل الأخبار...',
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < news.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: _NewsCard(item: news[i])),
          ],
          if (news.length == 1) const Expanded(child: SizedBox()),
        ],
      ),
    );
  }
}

class _NewsCard extends StatelessWidget {
  final News item;
  const _NewsCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openNews(context, item),
        child: Container(
          padding: const EdgeInsets.all(7),
          decoration: cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: AspectRatio(
                      aspectRatio: 2.6,
                      child: SizedBox(
                        width: double.infinity,
                        child: NetImage(
                          item.image,
                          fallbackAsset: categoryAsset(item.category),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Tag(categoryLabel(item.category)),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
                child: Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                    height: 1.45,
                  ),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Row(
                  children: [
                    const Icon(
                      Icons.access_time,
                      size: 16,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      timeAgo(item.date),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                    const Spacer(),
                    InkResponse(
                      onTap: () => data.toggleBookmark(item.id),
                      child: Icon(
                        data.isBookmarked(item.id)
                            ? Icons.bookmark
                            : Icons.bookmark_border,
                        size: 21,
                        color: data.isBookmarked(item.id)
                            ? AppColors.copper
                            : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
