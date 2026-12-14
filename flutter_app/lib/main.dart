import 'package:material_ui/material_ui.dart';

void main() => runApp(const AcademyApp());

/// ألوان التطبيق
class AppColors {
  static const bg = Color(0xFFF8F3EC);
  static const card = Color(0xFFFBF7F1);
  static const border = Color(0xFFEADFD1);
  static const green = Color(0xFF1C5B3A);
  static const greenDark = Color(0xFF154A2F);
  static const greenLight = Color(0xFFE3EEE5);
  static const copper = Color(0xFFB4622D);
  static const text = Color(0xFF2A2622);
  static const muted = Color(0xFF7D7268);
  static const alertBg = Color(0xFFF5E1D8);
  static const red = Color(0xFFD9573B);
}

class AcademyApp extends StatelessWidget {
  const AcademyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'أكاديمي',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Tajawal',
        scaffoldBackgroundColor: AppColors.bg,
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.green),
        useMaterial3: true,
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
      home: const HomeShell(),
    );
  }
}

// ---------------------------------------------------------------------------
// البيانات
// ---------------------------------------------------------------------------

class NewsItem {
  final String title;
  final String body;
  final String tag;
  final String image;
  final String time;
  const NewsItem(this.title, this.body, this.tag, this.image, this.time);
}

const latestNews = [
  NewsItem(
    'وزارة التربية تحدد موعد إعلان نتائج الدور الثاني للسادس الإعدادي',
    'أعلنت وزارة التربية عن تحديد موعد إعلان نتائج الدور الثاني لطلبة السادس الإعدادي، '
        'وستكون النتائج متاحة عبر الموقع الرسمي للوزارة وتطبيق أكاديمي السادس فور صدورها.',
    'أخبار الوزارة',
    'assets/images/news_ministry.png',
    'قبل ٥ ساعات',
  ),
  NewsItem(
    'تربية الكرخ الثانية توجه المدارس باستكمال متطلبات الفصل الثاني',
    'وجهت المديرية العامة لتربية بغداد الكرخ الثانية إدارات المدارس باستكمال جميع '
        'متطلبات الفصل الدراسي الثاني ومتابعة دوام الطلبة والالتزام بالخطة الدراسية.',
    'المدارس',
    'assets/images/news_school.png',
    'قبل ٣ ساعات',
  ),
];

const heroNews = NewsItem(
  'وزارة التربية تُعلن مستجدات العام الدراسي للطلبة في العراق',
  'تفاصيل جديدة حول سير الدراسة والتعليمات المحدثة للمدارس، تشمل مواعيد الامتحانات '
      'والعطل الرسمية وآلية الدوام في المحافظات خلال الفترة القادمة.',
  'تحديث اليوم',
  'assets/images/hero.png',
  'اليوم',
);

// ---------------------------------------------------------------------------
// الهيكل الرئيسي + شريط التنقل السفلي
// ---------------------------------------------------------------------------

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  static const _tabs = [
    (Icons.home_rounded, Icons.home_outlined, 'الرئيسية'),
    (Icons.newspaper, Icons.newspaper_outlined, 'الأخبار'),
    (Icons.bar_chart_rounded, Icons.bar_chart_outlined, 'النتائج'),
    (Icons.edit, Icons.edit_outlined, 'الامتحانات'),
    (Icons.more_horiz, Icons.more_horiz, 'المزيد'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: _tab == 0
              ? const HomePage()
              : _PlaceholderPage(title: _tabs[_tab].$3, icon: _tabs[_tab].$2),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Row(
                  children: [
                    for (var i = 0; i < _tabs.length; i++)
                      Expanded(
                        child: _NavItem(
                          icon: i == _tab ? _tabs[i].$1 : _tabs[i].$2,
                          label: _tabs[i].$3,
                          selected: i == _tab,
                          onTap: () => setState(() => _tab = i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.green : AppColors.muted;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.greenLight : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaceholderPage extends StatelessWidget {
  final String title;
  final IconData icon;
  const _PlaceholderPage({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: AppColors.green),
          const SizedBox(height: 12),
          Text(title,
              style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text)),
          const SizedBox(height: 6),
          const Text('قريباً...', style: TextStyle(color: AppColors.muted)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// الصفحة الرئيسية
// ---------------------------------------------------------------------------

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
        children: const [
          _Header(),
          SizedBox(height: 18),
          _CategoryChips(),
          SizedBox(height: 14),
          _HeroCarousel(),
          SizedBox(height: 10),
          _UrgentAlert(),
          SizedBox(height: 12),
          _ServicesGrid(),
          SizedBox(height: 12),
          _WeekAgenda(),
          SizedBox(height: 18),
          _SectionTitle(),
          SizedBox(height: 10),
          _LatestNews(),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// الرأس: الشعار + البحث + الإشعارات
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
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
            ),
            child: const Row(
              children: [
                Expanded(
                  child: TextField(
                    style: TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'ابحث عن خبر...',
                      hintStyle:
                          TextStyle(fontSize: 12.5, color: AppColors.muted),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                Icon(Icons.search, color: AppColors.text, size: 22),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Stack(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.card,
                border: Border.all(color: AppColors.border),
              ),
              child: const Icon(Icons.notifications_none_rounded,
                  color: AppColors.text),
            ),
            Positioned(
              top: 3,
              left: 5,
              child: Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                    color: AppColors.red, shape: BoxShape.circle),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// أزرار الأقسام
// ---------------------------------------------------------------------------

class _CategoryChips extends StatefulWidget {
  const _CategoryChips();

  @override
  State<_CategoryChips> createState() => _CategoryChipsState();
}

class _CategoryChipsState extends State<_CategoryChips> {
  int _selected = 0;

  static const _items = [
    (Icons.newspaper_outlined, 'الأخبار'),
    (Icons.edit_outlined, 'الامتحانات'),
    (Icons.bar_chart_rounded, 'النتائج'),
    (Icons.domain_outlined, 'المدارس'),
    (Icons.school_outlined, 'المنح'),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final selected = i == _selected;
          final fg = selected ? Colors.white : AppColors.text;
          return GestureDetector(
            onTap: () => setState(() => _selected = i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                color: selected ? AppColors.green : AppColors.card,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                    color: selected ? AppColors.green : AppColors.border),
              ),
              child: Row(
                children: [
                  Icon(_items[i].$1, color: fg, size: 21),
                  const SizedBox(width: 8),
                  Text(
                    _items[i].$2,
                    style: TextStyle(
                      color: fg,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// البانر الرئيسي (سلايدر)
// ---------------------------------------------------------------------------

class _HeroCarousel extends StatefulWidget {
  const _HeroCarousel();

  @override
  State<_HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<_HeroCarousel> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 2.55,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: 3,
              onPageChanged: (p) => setState(() => _page = p),
              itemBuilder: (_, _) => const _HeroSlide(item: heroNews),
            ),
            Positioned(
              left: 24,
              bottom: 12,
              child: Row(
                textDirection: TextDirection.ltr,
                children: List.generate(3, (i) {
                  // الترتيب من اليمين لليسار يطابق اتجاه السحب
                  final active = 2 - i == _page;
                  return Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: active
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.55),
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroSlide extends StatelessWidget {
  final NewsItem item;
  const _HeroSlide({required this.item});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      return Container(
        color: AppColors.green,
        child: Stack(
          children: [
            // الحافة النحاسية خلف الصورة
            Positioned.fill(
              child: ClipPath(
                clipper: _DiagonalClipper(top: 0.44, bottom: 0.53),
                child: Container(color: AppColors.copper),
              ),
            ),
            // الصورة
            Positioned.fill(
              child: ClipPath(
                clipper: _DiagonalClipper(top: 0.41, bottom: 0.505),
                child: Image.asset(
                  item.image,
                  fit: BoxFit.cover,
                  alignment: Alignment.centerLeft,
                ),
              ),
            ),
            // النص
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: w * 0.5,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 14, 12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    width: w * 0.5 - 18,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded,
                                  color: Color(0xFFF2B33D), size: 15),
                              const SizedBox(width: 4),
                              Text(item.tag,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 11)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'تفاصيل جديدة حول سير الدراسة والتعليمات المحدثة للمدارس...',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 11,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: () => openNews(context, item),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: AppColors.copper,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('اقرأ التفاصيل',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700)),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_back,
                                    color: Colors.white, size: 16),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}

/// يقص الجزء الأيسر بحافة مائلة ومنحنية قليلاً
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
// تنبيه عاجل
// ---------------------------------------------------------------------------

class _UrgentAlert extends StatelessWidget {
  const _UrgentAlert();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: AppColors.alertBg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.copper,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.campaign_outlined,
                color: Colors.white, size: 28),
          ),
          const SizedBox(width: 10),
          const Text(
            'تنبيه عاجل',
            style: TextStyle(
              color: AppColors.copper,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          Container(
            width: 1,
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: AppColors.copper.withValues(alpha: 0.4),
          ),
          const Expanded(
            child: Text(
              'تم تحويل عدد من المدارس إلى الدوام الإلكتروني بسبب الأحوال الجوية في بعض المحافظات.',
              style: TextStyle(fontSize: 12.5, color: AppColors.text, height: 1.4),
            ),
          ),
          const Icon(Icons.chevron_left, color: AppColors.copper),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// بطاقات الخدمات
// ---------------------------------------------------------------------------

class _ServicesGrid extends StatelessWidget {
  const _ServicesGrid();

  static const _items = [
    ('النتائج', 'نتائج الامتحانات فور صدورها', Icons.bar_chart_rounded,
        'assets/images/results.png'),
    ('الجداول', 'جداول الامتحانات والمواعيد', Icons.calendar_month_outlined,
        'assets/images/schedules.png'),
    ('العطل', 'العطل الرسمية وتعليمات الدوام', Icons.event_outlined,
        'assets/images/holidays.png'),
    ('القبول', 'إعلانات القبول والتقديم', Icons.school_outlined,
        'assets/images/admission.png'),
  ];

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 2.05,
      children: [
        for (final it in _items)
          _ServiceCard(
              title: it.$1, subtitle: it.$2, icon: it.$3, image: it.$4),
      ],
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final String image;
  const _ServiceCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.image,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {},
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 72,
                child: ShaderMask(
                  // تلاشي ناعم بين الصورة والبطاقة
                  shaderCallback: (r) => const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0, 0.7, 1],
                  ).createShader(r),
                  blendMode: BlendMode.dstIn,
                  child: Image.asset(image, fit: BoxFit.cover),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(60, 8, 10, 8),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.green,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(icon, color: Colors.white, size: 21),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(title,
                              style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.text)),
                          const SizedBox(height: 2),
                          Text(subtitle,
                              maxLines: 2,
                              style: const TextStyle(
                                  fontSize: 9.5,
                                  height: 1.3,
                                  color: AppColors.muted)),
                        ],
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

// ---------------------------------------------------------------------------
// أجندة الأسبوع
// ---------------------------------------------------------------------------

class _WeekAgenda extends StatefulWidget {
  const _WeekAgenda();

  @override
  State<_WeekAgenda> createState() => _WeekAgendaState();
}

class _WeekAgendaState extends State<_WeekAgenda> {
  static const _days = [
    ('السبت', '١٨'),
    ('الأحد', '١٩'),
    ('الاثنين', '٢٠'),
    ('الثلاثاء', '٢١'),
    ('الأربعاء', '٢٢'),
  ];
  int _selected = 2;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 112,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.calendar_month_outlined,
                        color: AppColors.copper, size: 20),
                    SizedBox(width: 4),
                    Flexible(
                      child: Text('أجندة الاسبوع',
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.green)),
                    ),
                  ],
                ),
                SizedBox(height: 4),
                Text('أهم المواعيد القادمة للطلبة',
                    style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
              ],
            ),
          ),
          Container(
            width: 1,
            height: 70,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: AppColors.copper.withValues(alpha: 0.5),
          ),
          _arrow(Icons.chevron_left, () {
            if (_selected > 0) setState(() => _selected--);
          }),
          Expanded(
            child: Row(
              children: [
                for (var i = 0; i < _days.length; i++)
                  Expanded(child: _dayTile(i)),
              ],
            ),
          ),
          _arrow(Icons.chevron_right, () {
            if (_selected < _days.length - 1) setState(() => _selected++);
          }),
        ],
      ),
    );
  }

  Widget _arrow(IconData icon, VoidCallback onTap) => InkResponse(
        onTap: onTap,
        radius: 18,
        child: Icon(icon, color: AppColors.text, size: 22),
      );

  Widget _dayTile(int i) {
    final sel = i == _selected;
    final fg = sel ? Colors.white : AppColors.text;
    return GestureDetector(
      onTap: () => setState(() => _selected = i),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
        decoration: BoxDecoration(
          color: sel ? AppColors.green : const Color(0xFFF3ECE2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            children: [
              Text(_days[i].$1,
                  style: TextStyle(
                      color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
              Text(_days[i].$2,
                  style: TextStyle(
                      color: fg, fontSize: 20, fontWeight: FontWeight.w800)),
              Text('كانون الثاني',
                  softWrap: false,
                  style: TextStyle(
                      color: sel ? Colors.white70 : AppColors.muted,
                      fontSize: 10)),
              const SizedBox(height: 3),
              Container(
                width: 14,
                height: 2.5,
                decoration: BoxDecoration(
                  color: sel ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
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
// آخر الأخبار
// ---------------------------------------------------------------------------

class _SectionTitle extends StatelessWidget {
  const _SectionTitle();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.newspaper_outlined, color: AppColors.copper, size: 26),
        const SizedBox(width: 6),
        const Text('آخر الأخبار',
            style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: AppColors.green)),
        const Spacer(),
        TextButton.icon(
          onPressed: () {},
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.arrow_forward, size: 18),
          label: const Text('عرض المزيد'),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.copper,
            textStyle:
                const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _LatestNews extends StatelessWidget {
  const _LatestNews();

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _NewsCard(item: latestNews[0])),
          const SizedBox(width: 10),
          Expanded(child: _NewsCard(item: latestNews[1])),
        ],
      ),
    );
  }
}

class _NewsCard extends StatefulWidget {
  final NewsItem item;
  const _NewsCard({required this.item});

  @override
  State<_NewsCard> createState() => _NewsCardState();
}

class _NewsCardState extends State<_NewsCard> {
  bool _saved = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openNews(context, item),
        child: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: AspectRatio(
                      aspectRatio: 2.6,
                      child: Image.asset(item.image,
                          fit: BoxFit.cover, width: double.infinity),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7E6D8),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(item.tag,
                          style: const TextStyle(
                              color: AppColors.copper,
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                    ),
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
                    const Icon(Icons.access_time,
                        size: 16, color: AppColors.muted),
                    const SizedBox(width: 4),
                    Text(item.time,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted)),
                    const Spacer(),
                    InkResponse(
                      onTap: () => setState(() => _saved = !_saved),
                      child: Icon(
                        _saved ? Icons.bookmark : Icons.bookmark_border,
                        size: 21,
                        color: _saved ? AppColors.copper : AppColors.muted,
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

// ---------------------------------------------------------------------------
// صفحة تفاصيل الخبر
// ---------------------------------------------------------------------------

void openNews(BuildContext context, NewsItem item) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => NewsDetailsPage(item: item)),
  );
}

class NewsDetailsPage extends StatelessWidget {
  final NewsItem item;
  const NewsDetailsPage({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
        title: const Text('تفاصيل الخبر',
            style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.asset(item.image, fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF7E6D8),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(item.tag,
                        style: const TextStyle(
                            color: AppColors.copper,
                            fontWeight: FontWeight.w700)),
                  ),
                  const Spacer(),
                  const Icon(Icons.access_time,
                      size: 16, color: AppColors.muted),
                  const SizedBox(width: 4),
                  Text(item.time,
                      style: const TextStyle(color: AppColors.muted)),
                ],
              ),
              const SizedBox(height: 12),
              Text(item.title,
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                      height: 1.4)),
              const SizedBox(height: 12),
              Text(item.body,
                  style: const TextStyle(
                      fontSize: 16, color: AppColors.text, height: 1.8)),
            ],
          ),
        ),
      ),
    );
  }
}
