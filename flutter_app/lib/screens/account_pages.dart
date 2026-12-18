import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/phoenix.dart';
import 'auth_pages.dart';
import 'friends_page.dart';
import 'gems_page.dart';
import 'news_pages.dart';
import 'shop_page.dart';
import 'timer_page.dart';
import 'wallet_page.dart';

String gradeLabel(String g) => g == 'literary' ? 'سادس أدبي' : 'سادس علمي';

num _num(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;

/// Round picture of a student: their photo, or the first letter of their name
class Avatar extends StatelessWidget {
  final String src;
  final String name;
  final double size;
  const Avatar({
    super.key,
    required this.src,
    required this.name,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '؟' : name.trim().characters.first;
    final initial = Container(
      color: AppColors.green,
      alignment: Alignment.center,
      child: Text(
        letter,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * .42,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: src.startsWith('data:image') || src.startsWith('http')
            ? Stack(
                fit: StackFit.expand,
                children: [
                  initial,
                  NetImage(src, fallbackAsset: 'assets/images/logo.png'),
                ],
              )
            : initial,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sign in
// ---------------------------------------------------------------------------

/// Sign in (the page also makes new accounts: see auth_pages.dart).
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) => const AuthPage();
}

// ---------------------------------------------------------------------------
// My account
// ---------------------------------------------------------------------------

class ProfilePage extends StatefulWidget {
  /// For tests and screenshots: show this account instead of loading.
  final Map? sampleUser;
  final int sampleFriends;
  const ProfilePage({super.key, this.sampleUser, this.sampleFriends = 0});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map? _user;
  int _friends = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.sampleUser != null) {
      _user = widget.sampleUser;
      _friends = widget.sampleFriends;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    if (widget.sampleUser != null) return;
    final auth = Auth.instance;
    final r = await Future.wait([
      auth.readMine('users/${auth.uid}'),
      auth.readMine('friends/${auth.uid}'),
    ]);
    if (!mounted) return;
    setState(() {
      _user = r[0] is Map ? r[0] as Map : null;
      _friends = r[1] is Map ? (r[1] as Map).length : 0;
      _loading = false;
    });
  }

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  void _copy(String text, String note) {
    Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(note)));
  }

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: const Icon(Icons.logout_rounded, color: AppColors.red, size: 34),
        title: const Text(
          'تطلع من حسابك؟',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        content: const Text(
          'نقاطك ومعلوماتك تبقى محفوظة، وترجع تلكاها من تدخل مرة ثانية.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, height: 1.6),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('تسجيل خروج'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('بقى'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await Auth.instance.signOut();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final u = _user ?? const {};
    final name = '${u['fullName'] ?? Auth.instance.email ?? ''}'.trim();
    final number = '${u['studentNumber'] ?? ''}';
    final phone = '${u['phone'] ?? ''}';
    final gov = '${u['governorate'] ?? ''}';
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        color: AppColors.green,
        edgeOffset: top,
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            _hero(
              top,
              name,
              gov,
              '${u['grade'] ?? ''}',
              '${u['avatar'] ?? ''}',
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Transform.translate(
                  offset: const Offset(0, -34),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _loading
                        ? const Padding(
                            padding: EdgeInsets.only(top: 70),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: AppColors.green,
                              ),
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _idCard(number, phone),
                              const SizedBox(height: 14),
                              _pointsCard(
                                _num(u['points']),
                                _num(u['loginStreak']).toInt(),
                              ),
                              const SizedBox(height: 14),
                              _grid([
                                _Tile(
                                  Icons.timer_outlined,
                                  const Color(0xFF7C5CD6),
                                  arabicNumber(_num(u['studySessions'])),
                                  'جلسة مذاكرة',
                                  () => _open(const TimerPage()),
                                ),
                                _Tile(
                                  Icons.people_alt_outlined,
                                  const Color(0xFFD9488F),
                                  arabicNumber(_friends),
                                  'صديق',
                                  () => _open(const FriendsPage()),
                                ),
                                _Tile(
                                  Icons.diamond_outlined,
                                  const Color(0xFF1C8FC7),
                                  arabicNumber(_num(u['gems'])),
                                  'جوهرة',
                                  () => _open(const GemsPage()),
                                ),
                                _Tile(
                                  Icons.account_balance_wallet_outlined,
                                  AppColors.green,
                                  _iqd(_num(u['balance'])),
                                  'الرصيد',
                                  () => _open(const WalletPage()),
                                ),
                              ]),
                              const SizedBox(height: 22),
                              _sectionTitle('حسابي'),
                              _menu([
                                _menuRow(
                                  Icons.bookmark_outline_rounded,
                                  AppColors.copper,
                                  'الأخبار المحفوظة',
                                  'الأخبار اللي حفظتها ترجعلها بأي وقت',
                                  () => _open(
                                    const NewsPage(
                                      showBack: true,
                                      savedOnly: true,
                                    ),
                                  ),
                                  badge: AppData.instance.bookmarks.length,
                                ),
                                _menuRow(
                                  Icons.storefront_outlined,
                                  AppColors.green,
                                  'المتجر والمكافآت',
                                  'بدّل نقاطك بجوائز',
                                  () => _open(const ShopPage()),
                                ),
                                _menuRow(
                                  Icons.manage_accounts_outlined,
                                  const Color(0xFF1C8FC7),
                                  'تعديل معلوماتي',
                                  'الاسم والصورة والمحافظة',
                                  () => openLink(
                                    context,
                                    legacySiteUrl,
                                    title: 'تعديل الحساب',
                                  ),
                                ),
                              ]),
                              const SizedBox(height: 14),
                              _menu([
                                _menuRow(
                                  Icons.logout_rounded,
                                  AppColors.red,
                                  'تسجيل خروج',
                                  '',
                                  _signOut,
                                  danger: true,
                                ),
                              ]),
                              const SizedBox(height: 14),
                              Text(
                                'أكاديمي · الإصدار $appVersion',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 11.5,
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
      ),
    );
  }

  String _iqd(num dollars) {
    final d = (dollars * 1325).round();
    if (d >= 1000000) return '${arabicNumber((d / 100000).round() / 10)}م';
    if (d >= 10000) return '${arabicNumber((d / 1000).round())} ألف';
    return arabicNumber(d);
  }

  // The green top: back, title, the student's picture, name and chips.
  Widget _hero(double top, String name, String gov, String grade, String av) {
    return ClipPath(
      clipper: _HeroCurve(),
      child: Container(
        padding: EdgeInsets.fromLTRB(16, top + 8, 16, 62),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF2A7A50), AppColors.green, AppColors.greenDark],
          ),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            PositionedDirectional(top: -60, start: -70, child: _ring(200)),
            PositionedDirectional(bottom: -30, end: -50, child: _ring(150)),
            Column(
              children: [
                Row(
                  children: [
                    _glassButton(
                      Icons.arrow_forward_rounded,
                      'رجوع',
                      () => Navigator.of(context).maybePop(),
                    ),
                    const Expanded(
                      child: Text(
                        'حسابي',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _glassButton(Icons.refresh_rounded, 'تحديث', () {
                      HapticFeedback.selectionClick();
                      _load();
                    }),
                  ],
                ),
                const SizedBox(height: 14),
                PhxAvatar(
                  uid: Auth.instance.uid,
                  diameter: 104,
                  size: 'lg',
                  room: true,
                  child: Container(
                    padding: const EdgeInsets.all(3.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE9C987), AppColors.copper],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .25),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(2.5),
                      decoration: const BoxDecoration(
                        color: AppColors.green,
                        shape: BoxShape.circle,
                      ),
                      child: Avatar(src: av, name: name, size: 92),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  name.isEmpty ? 'طالب' : name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    if (gov.isNotEmpty) _chip(Icons.location_on_outlined, gov),
                    _chip(Icons.school_outlined, gradeLabel(grade)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _ring(double d) => IgnorePointer(
    child: Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: .08),
          width: 22,
        ),
      ),
    ),
  );

  Widget _glassButton(IconData icon, String tip, VoidCallback onTap) =>
      Material(
        color: Colors.white.withValues(alpha: .14),
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(icon, color: Colors.white, size: 22),
        ),
      );

  Widget _chip(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .13),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: .18)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: const Color(0xFFE9C987), size: 16),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  // Student number and phone, like an ID card, each with a copy button.
  Widget _idCard(String number, String phone) {
    Widget line(IconData icon, String label, String value, String note) =>
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: value.isEmpty ? null : () => _copy(value, note),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.greenLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: AppColors.green, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        value.isEmpty ? '—' : value,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .8,
                        ),
                      ),
                    ],
                  ),
                ),
                if (value.isNotEmpty)
                  const Icon(
                    Icons.copy_rounded,
                    color: AppColors.muted,
                    size: 19,
                  ),
              ],
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: cardDecoration(radius: 22).copyWith(
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A1C5B3A),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          line(Icons.badge_outlined, 'رقم الطالب', number, 'انسخ رقم الطالب'),
          if (phone.isNotEmpty) ...[
            const Divider(height: 1, indent: 58, color: AppColors.border),
            line(Icons.phone_iphone_rounded, 'رقم الهاتف', phone, 'انسخ رقمك'),
          ],
        ],
      ),
    );
  }

  // Points, big, and this week's streak as seven flames.
  Widget _pointsCard(num points, int streak) {
    final lit = streak.clamp(0, 7);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: cardDecoration(radius: 22),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF6C453), Color(0xFFE59A1F)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x40E59A1F),
                      blurRadius: 12,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.star_rounded,
                  color: Colors.white,
                  size: 32,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'نقاطك',
                      style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        arabicNumber(points),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDECE7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.local_fire_department_rounded,
                      color: Color(0xFFE0533A),
                      size: 18,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${arabicNumber(streak)} يوم',
                      style: const TextStyle(
                        color: Color(0xFFC2412B),
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 7; i++)
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < lit
                              ? const Color(0xFFFDE3DC)
                              : AppColors.card,
                          border: Border.all(
                            color: i < lit
                                ? const Color(0xFFF2A08F)
                                : AppColors.border,
                          ),
                        ),
                        child: Icon(
                          Icons.local_fire_department_rounded,
                          size: 17,
                          color: i < lit
                              ? const Color(0xFFE0533A)
                              : const Color(0xFFD5CEC5),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  streak <= 0
                      ? 'ادخل كل يوم حتى تبدي سلسلتك'
                      : streak >= 7
                      ? 'أسبوع كامل بدون انقطاع، استمر 💪'
                      : 'باقي ${arabicNumber(7 - streak)} يوم وتكمل أسبوع كامل',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _grid(List<_Tile> tiles) => Column(
    children: [
      for (var i = 0; i < tiles.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _tile(tiles[i])),
            const SizedBox(width: 12),
            Expanded(
              child: i + 1 < tiles.length
                  ? _tile(tiles[i + 1])
                  : const SizedBox(),
            ),
          ],
        ),
      ],
    ],
  );

  Widget _tile(_Tile t) => DecoratedBox(
    decoration: cardDecoration(radius: 20),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: t.onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: t.color.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(t.icon, color: t.color, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        t.value,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    Text(
                      t.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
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

  Widget _sectionTitle(String t) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 6, bottom: 8),
    child: Text(
      t,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    ),
  );

  Widget _menu(List<Widget> rows) => Container(
    decoration: cardDecoration(radius: 22),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0)
            const Divider(height: 1, indent: 68, color: AppColors.border),
          rows[i],
        ],
      ],
    ),
  );

  Widget _menuRow(
    IconData icon,
    Color color,
    String title,
    String sub,
    VoidCallback onTap, {
    int badge = 0,
    bool danger = false,
  }) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: danger ? AppColors.red : AppColors.text,
                    ),
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            if (badge > 0)
              Container(
                margin: const EdgeInsetsDirectional.only(end: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.copperLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  arabicNumber(badge),
                  style: const TextStyle(
                    color: AppColors.copper,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            if (!danger)
              const Icon(
                Icons.chevron_left_rounded,
                color: AppColors.muted,
                size: 22,
              ),
          ],
        ),
      ),
    ),
  );
}

class _Tile {
  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final VoidCallback onTap;
  const _Tile(this.icon, this.color, this.value, this.label, this.onTap);
}

/// The green top ends in a soft curve.
class _HeroCurve extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..lineTo(0, s.height - 40)
    ..quadraticBezierTo(s.width / 2, s.height + 10, s.width, s.height - 40)
    ..lineTo(s.width, 0)
    ..close();

  @override
  bool shouldReclip(_HeroCurve oldClipper) => false;
}

// ---------------------------------------------------------------------------
// Leaderboard (المتقدمون) — public, same ranking as the website
// ---------------------------------------------------------------------------
