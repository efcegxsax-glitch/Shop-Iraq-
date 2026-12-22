import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'data/wallet_ops.dart';
import 'data/app_data.dart';
import 'data/auth.dart';
import 'data/ban.dart';
import 'data/baghdad_clock.dart';
import 'data/calls.dart';
import 'data/mods.dart';
import 'data/models.dart';
import 'data/nutrition.dart';
import 'data/push.dart';
import 'data/reminders.dart';
import 'data/rtdb.dart';
import 'data/study_clock.dart';
import 'data/timetable.dart';
import 'screens/daily_pages.dart';
import 'screens/food_page.dart';
import 'screens/home_page.dart';
import 'screens/shan_page.dart';
import 'screens/auth_pages.dart';
import 'screens/chat_pages.dart';
import 'screens/resources_page.dart';
import 'screens/teachers_page.dart';
import 'screens/news_pages.dart';
import 'screens/section_pages.dart';
import 'screens/table_page.dart';
import 'widgets/ban_layer.dart';
import 'widgets/call_layer.dart';
import 'widgets/common.dart';
import 'widgets/tablet_scale.dart';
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
  // a friend's invite link opened on the web: remembered for the sign-up
  if (kIsWeb) Auth.rememberInviteRef(Uri.base);
  // a ban is checked once the saved session is back
  Auth.instance.restore().then((_) {
    BanWatch.instance.start();
    BaghdadClock.followAccount();
    // money a friend sent is added to the balance (also every few minutes)
    WalletOps.instance.onIncoming = (name, amount) =>
        appMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text('وصلك تحويل \$${amount.toStringAsFixed(2)} من $name'),
          ),
        );
    WalletOps.instance.start();
  });
  AppData.instance.start();
  StudyClock.instance.start();
  TimetableStore.instance.startReminders(_lectureNote);
  NutStore.instance.startReminders(_nutNote);
  Mascot.instance.start();
  ModStore.instance.start();
  Calls.instance.start();
  TaskStore.instance.startReminders(_taskNote);
  // phone notifications (OneSignal, like the website); a tapped one opens its page
  Push.instance.onOpen = _openFromPush;
  Push.instance.start();
  // lecture, meal and water reminders the phone shows by itself
  Reminders.instance.onOpen = _openFromReminder;
  Reminders.instance.start();
  runApp(const AkadmyApp());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Push.instance.ready();
    Reminders.instance.ready();
  });
}

/// A tapped reminder: جدولي, or غذائي ومائي on that meal.
void _openFromReminder(String go) {
  final nav = appNavigatorKey.currentState;
  if (nav == null) return;
  final page = go == 'table'
      ? const TablePage()
      : FoodPage(meal: go.startsWith('food:') ? go.substring(5) : null);
  nav.push(MaterialPageRoute(builder: (_) => page));
}

/// A tapped notification lands where it is about (the website's _pushOpen).
Future<void> _openFromPush(({String go, String id, String ch}) to) async {
  final nav = appNavigatorKey.currentState;
  if (nav == null) return;
  void open(Widget page) => nav.push(MaterialPageRoute(builder: (_) => page));
  switch (to.go) {
    case 'chat':
      open(ChatThreadPage(otherUid: to.id, otherName: to.ch, otherAvatar: ''));
    case 'tube':
      open(TeachersPage(playV: to.id, playCh: to.ch));
    case 'tg':
      open(TeachersPage(tgChannel: to.id));
    case 'res':
      open(const ResourcesPage());
    case 'holiday':
      open(const HolidaysPage(pushed: true));
    case 'table':
      open(const TablePage());
    case 'shan':
      open(const ShanPage());
    case 'news':
      var n = AppData.instance.newsById(to.id);
      if (n == null && RegExp(r'^\d{6,16}$').hasMatch(to.id)) {
        final v = await Rtdb.instance.get('news/${to.id}');
        if (v is Map) n = News.fromJson(to.id, v);
      }
      if (n != null) {
        open(NewsDetailsPage(item: n));
      } else {
        appMessengerKey.currentState?.showSnackBar(
          const SnackBar(content: Text('ما لكيت هذا الخبر')),
        );
      }
  }
}

/// A lecture is about to start (جدولي's reminder, while the app is open).
void _lectureNote(String title, String body) {
  // the phone shows this one itself (lib/data/reminders.dart)
  if (Reminders.instance.active) return;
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
  // the phone shows this one itself (lib/data/reminders.dart)
  if (Reminders.instance.active) return;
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
      builder: (context, child) => TabletScale(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: FitText(
            child: BanLayer(
              child: CallLayer(child: MascotLayer(child: child!)),
            ),
          ),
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
  /// Which page shows (0 home, 1 news, 2 results, 3 exams, 4 more).
  int _tab = 0;
  int _allNewsRequest = 0;

  void _showAllNews() {
    FocusManager.instance.primaryFocus?.unfocus();
    // The news tab normally keeps its filters. An explicit request for
    // all news from Home must not land on an old search or saved-only list.
    setState(() {
      _allNewsRequest++;
      _tab = 1;
    });
  }

  /// The bar, right to left: home sits in the middle.
  static const _tabs = [
    (1, _NavIcon.news, 'الأخبار'),
    (2, _NavIcon.results, 'النتائج'),
    (0, _NavIcon.home, 'الرئيسية'),
    (3, _NavIcon.exams, 'الامتحانات'),
    (4, _NavIcon.more, 'المزيد'),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(onShowAllNews: _showAllNews),
      NewsPage(key: ValueKey(_allNewsRequest)),
      const ResultsPage(),
      const ExamsPage(),
      const MorePage(),
    ];
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: IndexedStack(index: _tab, children: pages),
        ),
      ),
      bottomNavigationBar: ColoredBox(
        color: AppColors.bg,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, 4, 12, bottom > 0 ? bottom : 10),
              child: _NavBar(
                children: [
                  for (final (i, (page, icon, label)) in _tabs.indexed)
                    _NavItem(
                      icon: icon,
                      label: label,
                      selected: page == _tab,
                      // a thin line between two tabs that are not chosen
                      line: i > 0 && page != _tab && _tabs[i - 1].$1 != _tab,
                      onTap: () {
                        if (page != _tab) HapticFeedback.selectionClick();
                        setState(() => _tab = page);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The floating white pill with a soft green glow under it.
class _NavBar extends StatelessWidget {
  final List<Widget> children;
  const _NavBar({required this.children});

  @override
  Widget build(BuildContext context) => Container(
    height: 66,
    padding: const EdgeInsets.all(5),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(33),
      border: Border.all(color: const Color(0xFFF0F1F1)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x2E2E9E62),
          blurRadius: 26,
          offset: Offset(0, 10),
        ),
        BoxShadow(
          color: Color(0x0F000000),
          blurRadius: 10,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Row(children: [for (final c in children) Expanded(child: c)]),
  );
}

/// The bar's own icons, drawn line by line: a soft rounded outline, and
/// when the tab is chosen its shapes fill with a light tint of the colour.
class _NavIcon extends StatelessWidget {
  /// Each icon: (path, fills when chosen).
  final List<(String, bool)> paths;
  final Color color;
  final bool selected;
  const _NavIcon(this.paths, this.color, this.selected);

  static const home = [
    (
      'M9.02 2.84 3.63 7.04C2.73 7.74 2 9.23 2 10.36v7.41C2 20.09 3.89 22 6.21 22h11.58C20.11 22 22 20.09 22 17.78V10.5c0-1.21-.81-2.76-1.8-3.45l-6.18-4.33c-1.4-.98-3.65-.93-5 .12Z',
      true,
    ),
    ('M12 17.99v-3', false),
  ];
  static const news = [
    (
      'M21 7v10c0 3-1.5 5-5 5H8c-3.5 0-5-2-5-5V7c0-3 1.5-5 5-5h8c3.5 0 5 2 5 5Z',
      true,
    ),
    ('M14.5 4.5v2c0 1.1.9 2 2 2h2', false),
    ('M8 13h4', false),
    ('M8 17h8', false),
  ];
  static const results = [
    ('M2 22h20', false),
    ('M9.75 4v18h4.5V4c0-1.1-.45-2-1.8-2h-.9c-1.35 0-1.8.9-1.8 2Z', true),
    ('M3 10v12h4V10c0-1.1-.4-2-1.6-2h-.8C3.4 8 3 8.9 3 10Z', true),
    ('M17 15v7h4v-7c0-1.1-.4-2-1.6-2h-.8c-1.2 0-1.6.9-1.6 2Z', true),
  ];
  static const exams = [
    ('M9 22h6c5 0 7-2 7-7V9c0-5-2-7-7-7H9C4 2 2 4 2 9v6c0 5 2 7 7 7Z', true),
    ('M12.37 8.88h5.25', false),
    ('M6.38 8.88l.75.75 2.25-2.25', false),
    ('M12.37 15.88h5.25', false),
    ('M6.38 15.88l.75.75 2.25-2.25', false),
  ];
  static const more = [
    ('M5 10h2c2 0 3-1 3-3V5c0-2-1-3-3-3H5C3 2 2 3 2 5v2c0 2 1 3 3 3Z', true),
    (
      'M17 10h2c2 0 3-1 3-3V5c0-2-1-3-3-3h-2c-2 0-3 1-3 3v2c0 2 1 3 3 3Z',
      false,
    ),
    (
      'M17 22h2c2 0 3-1 3-3v-2c0-2-1-3-3-3h-2c-2 0-3 1-3 3v2c0 2 1 3 3 3Z',
      true,
    ),
    ('M5 22h2c2 0 3-1 3-3v-2c0-2-1-3-3-3H5c-2 0-3 1-3 3v2c0 2 1 3 3 3Z', false),
  ];

  @override
  Widget build(BuildContext context) {
    final hex =
        '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    final b = StringBuffer('<svg viewBox="0 0 24 24">');
    for (final (d, fills) in paths) {
      final fill = selected && fills
          ? 'fill="$hex" fill-opacity=".22"'
          : 'fill="none"';
      b.write(
        '<path d="$d" $fill stroke="$hex" '
        'stroke-width="${selected ? 1.9 : 1.6}" '
        'stroke-linecap="round" stroke-linejoin="round"/>',
      );
    }
    b.write('</svg>');
    return SvgPicture.string(b.toString(), width: 24, height: 24);
  }
}

class _NavItem extends StatelessWidget {
  final List<(String, bool)> icon;
  final String label;
  final bool selected, line;
  final VoidCallback onTap;
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.line = false,
  });

  static const _ink = Color(0xFF4A5058);
  static const _deep = Color(0xFF145A3A);

  @override
  Widget build(BuildContext context) {
    final color = selected ? _deep : _ink;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          children: [
            if (line)
              PositionedDirectional(
                start: 0,
                top: 14,
                bottom: 14,
                child: Container(width: 1, color: const Color(0xFFE3E6E8)),
              ),
            Positioned.fill(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: selected
                      ? const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFEAF8F0), Color(0xFFCDEFDC)],
                        )
                      : null,
                  border: Border.all(
                    color: selected
                        ? const Color(0xFFA9E2C3)
                        : Colors.transparent,
                    width: 1.3,
                  ),
                  boxShadow: selected
                      ? const [
                          BoxShadow(
                            color: Color(0x3348C285),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedScale(
                      scale: selected ? 1.12 : 1,
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutBack,
                      child: _NavIcon(icon, color, selected),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          color: color,
                          fontSize: 12,
                          fontWeight: selected
                              ? FontWeight.w900
                              : FontWeight.w700,
                        ),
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
