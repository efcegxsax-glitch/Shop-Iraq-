import 'package:material_ui/material_ui.dart';

import 'data/app_data.dart';
import 'data/auth.dart';
import 'data/calls.dart';
import 'data/mods.dart';
import 'data/nutrition.dart';
import 'data/study_clock.dart';
import 'data/timetable.dart';
import 'screens/daily_pages.dart';
import 'screens/food_page.dart';
import 'screens/home_page.dart';
import 'screens/news_pages.dart';
import 'screens/section_pages.dart';
import 'screens/table_page.dart';
import 'widgets/call_layer.dart';
import 'widgets/common.dart';
import 'widgets/mascot.dart';
import 'widgets/mascot_layer.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Auth.instance.restore();
  AppData.instance.start();
  StudyClock.instance.start();
  TimetableStore.instance.startReminders(_lectureNote);
  NutStore.instance.startReminders(_nutNote);
  Mascot.instance.start();
  ModStore.instance.start();
  Calls.instance.start();
  TaskStore.instance.startReminders(_taskNote);
  runApp(const AkadmyApp());
}

/// A lecture is about to start (جدولي's reminder, while the app is open).
void _lectureNote(String title, String body) {
  appMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 15),
        content: Text('$title\n$body'),
        action: SnackBarAction(
          label: 'جدولي',
          onPressed: () => appNavigatorKey.currentState?.push(
            MaterialPageRoute(builder: (_) => const TablePage()),
          ),
        ),
      ),
    );
}

/// An overdue task (مهامي اليومية), told once.
void _taskNote(String text) {
  appMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 12),
        content: Text('تذكير: $text — لسه ما خلّصتها'),
        action: SnackBarAction(
          label: 'مهامي',
          onPressed: () => appNavigatorKey.currentState?.push(
            MaterialPageRoute(builder: (_) => const TasksPage()),
          ),
        ),
      ),
    );
}

/// A meal is coming up, or time for water (غذائي ومائي, while the app is open).
void _nutNote(String kind, String? meal, String title, String body) {
  appMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 15),
        content: Text('$title\n$body'),
        action: SnackBarAction(
          label: kind == 'water' ? 'شربت كوب' : 'سجّل أكلي',
          onPressed: () {
            if (kind == 'water') {
              NutStore.instance.drink(1);
            } else {
              appNavigatorKey.currentState?.push(
                MaterialPageRoute(builder: (_) => FoodPage(meal: meal)),
              );
            }
          },
        ),
      ),
    );
}

class AkadmyApp extends StatelessWidget {
  const AkadmyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'أكاديمي',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: appMessengerKey,
      navigatorKey: appNavigatorKey,
      theme: ThemeData(
        fontFamily: 'Tajawal',
        scaffoldBackgroundColor: AppColors.bg,
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.green),
        useMaterial3: true,
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: FitText(
          child: CallLayer(child: MascotLayer(child: child!)),
        ),
      ),
      home: const HomeShell(),
    );
  }
}

/// Bottom bar + the five main tabs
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
    final pages = [
      HomePage(onShowAllNews: () => setState(() => _tab = 1)),
      const NewsPage(),
      const ResultsPage(),
      const ExamsPage(),
      const MorePage(),
    ];
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: IndexedStack(index: _tab, children: pages),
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

/// Keeps text in proportion to the phone: a bit smaller on narrow screens
/// (most iPhones) and never blown up past what the layouts can hold.
class FitText extends StatelessWidget {
  final Widget child;
  const FitText({super.key, required this.child});

  /// The factor for a screen this wide.
  static double factorFor(double width) => width >= 412
      ? 1
      : width <= 340
      ? 0.86
      : 0.86 + (width - 340) / (412 - 340) * 0.14;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final user = mq.textScaler.clamp(maxScaleFactor: 1.15);
    final f = factorFor(mq.size.width);
    return MediaQuery(
      data: mq.copyWith(
        textScaler: TextScaler.linear(user.scale(100) / 100 * f),
      ),
      child: child,
    );
  }
}
