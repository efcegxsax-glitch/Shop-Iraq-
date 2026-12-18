import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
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
import 'screens/auth_pages.dart';
import 'screens/news_pages.dart';
import 'screens/section_pages.dart';
import 'screens/table_page.dart';
import 'widgets/call_layer.dart';
import 'widgets/common.dart';
import 'widgets/mascot.dart';
import 'widgets/mascot_layer.dart';

/// Status bar and navigation bar of the phone: see-through at the top with
/// dark icons, white at the bottom like the app's own tab bar.
const appSystemBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: Colors.white,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarContrastEnforced: false,
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(appSystemBars);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }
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
      theme: appTheme(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: FitText(
          child: CallLayer(child: MascotLayer(child: child!)),
        ),
      ),
      home: const StartGate(child: HomeShell()),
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
    (Icons.article_rounded, Icons.article_outlined, 'الأخبار'),
    (
      Icons.insert_chart_rounded,
      Icons.insert_chart_outlined_rounded,
      'النتائج',
    ),
    (Icons.edit_note_rounded, Icons.edit_note_rounded, 'الامتحانات'),
    (Icons.grid_view_rounded, Icons.grid_view_rounded, 'المزيد'),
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
          border: const Border(top: BorderSide(color: Color(0x0F2A2622))),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 18,
              offset: const Offset(0, -6),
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
                padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // the selected tab gets a soft pill behind its icon
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: selected ? 58 : 40,
            height: 32,
            decoration: BoxDecoration(
              color: selected ? AppColors.greenLight : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.text : AppColors.muted,
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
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
  /// Phone apps read smaller than web pages: 0.92 on a big phone down to
  /// 0.8 on a small one, so a whole screen fits without scrolling.
  static double factorFor(double width) => width >= 412
      ? 0.92
      : width <= 340
      ? 0.8
      : 0.8 + (width - 340) / (412 - 340) * 0.12;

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

/// The look of the whole app: soft white cards, round corners, quiet bars
/// and iOS-style sliding pages.
ThemeData appTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.green,
    primary: AppColors.green,
    secondary: AppColors.copper,
    surface: AppColors.card,
  );
  final r14 = BorderRadius.circular(14);
  const font = TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700);
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Tajawal',
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    splashFactory: InkSparkle.constantTurbulenceSeedSplashFactory,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final p in TargetPlatform.values)
          p: const CupertinoPageTransitionsBuilder(),
      },
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: AppColors.text,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0x0F2A2622)),
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: r14),
      iconColor: AppColors.green,
      titleTextStyle: const TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.green,
        shape: RoundedRectangleBorder(borderRadius: r14),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: font,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: r14),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: font,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.green,
        side: const BorderSide(color: AppColors.border, width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: r14),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        textStyle: font,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.green,
        shape: RoundedRectangleBorder(borderRadius: r14),
        textStyle: font,
      ),
    ),
    // only a default frame: fields that draw their own box (border: none)
    // keep it, and a focused frame turns green by itself
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: const TextStyle(color: AppColors.muted),
      border: OutlineInputBorder(
        borderRadius: r14,
        borderSide: const BorderSide(color: AppColors.border),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.card,
      selectedColor: AppColors.greenLight,
      side: const BorderSide(color: AppColors.border),
      shape: const StadiumBorder(),
      labelStyle: const TextStyle(
        fontFamily: 'Tajawal',
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF23201C),
      shape: RoundedRectangleBorder(borderRadius: r14),
      contentTextStyle: const TextStyle(
        fontFamily: 'Tajawal',
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.green,
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border, space: 1),
  );
}
