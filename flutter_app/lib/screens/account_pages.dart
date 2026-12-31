import 'change_password_page.dart';
import 'delete_account_page.dart';
import 'legal_page.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/gold_seal.dart';
import '../widgets/ak_icon.dart';
import '../data/stages.dart';

export '../data/stages.dart' show gradeLabel;
import '../data/app_data.dart';
import '../data/profile_media.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/phoenix.dart';
import '../widgets/honor_art.dart';
import 'student_profile.dart';
import 'auth_pages.dart';
import 'edit_profile_page.dart';
import 'friends_page.dart';
import 'gems_page.dart';
import 'news_pages.dart';
import 'shop_page.dart';
import 'timer_page.dart';
import 'wallet_page.dart';

num _num(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;

/// Round picture of a student: their photo, or the first letter of their name
class Avatar extends StatelessWidget {
  final String src;
  final String? uid;
  final String name;
  final double size;
  const Avatar({
    super.key,
    required this.src,
    this.uid,
    required this.name,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    if (uid == null || uid!.isEmpty) return _portrait(context, null);
    return ValueListenableBuilder<ProfileMedia?>(
      valueListenable: ProfileMediaStore.instance.watch(uid!),
      builder: (context, profile, _) => _portrait(context, profile?.avatar),
    );
  }

  Widget _portrait(BuildContext context, PublishedPhoto? photo) {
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
        child: photo != null
            ? RepaintBoundary(
                child: Image.network(
                  photo.url,
                  fit: BoxFit.cover,
                  cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                      .ceil()
                      .clamp(64, 640),
                  errorBuilder: (_, _, _) => initial,
                ),
              )
            : src.startsWith('data:image') || src.startsWith('http')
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

  static const _gold = Color(0xFFE9C987);

  @override
  Widget build(BuildContext context) {
    final u = _user ?? const {};
    final name = '${u['fullName'] ?? Auth.instance.email ?? ''}'.trim();
    final uid = Auth.instance.uid;
    void visit() {
      if (uid == null) return;
      openStudent(
        context,
        uid: uid,
        name: '${u['fullName'] ?? 'طالب'}',
        avatar: '${u['avatar'] ?? ''}',
        grade: '${u['grade'] ?? ''}',
      );
    }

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
          padding: EdgeInsets.fromLTRB(0, top + 6, 0, 24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _bar(),
                      const SizedBox(height: 12),
                      GestureDetector(
                        onTap: uid == null ? null : visit,
                        child: _idCard(
                          name,
                          gov,
                          '${u['grade'] ?? ''}',
                          '${u['avatar'] ?? ''}',
                          number,
                        ),
                      ),
                      if (uid != null) ...[
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          onPressed: visit,
                          icon: Image.asset(
                            'assets/honors/medal4.webp',
                            width: 37,
                            height: 37,
                          ),
                          label: const Text(
                            'ملفي ومعرض الشارات',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.greenLight,
                            foregroundColor: AppColors.greenDark,
                            minimumSize: const Size(0, 52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(17),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.only(top: 40),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: AppColors.green,
                            ),
                          ),
                        )
                      else ...[
                        _pointsCard(
                          _num(u['points']),
                          _num(u['loginStreak']).toInt(),
                        ),
                        const SizedBox(height: 14),
                        _strip([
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
                        _menuRow(
                          Icons.bookmark_outline_rounded,
                          AppColors.copper,
                          'الأخبار المحفوظة',
                          'الأخبار اللي حفظتها ترجعلها بأي وقت',
                          () => _open(
                            const NewsPage(showBack: true, savedOnly: true),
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
                          phone.isEmpty
                              ? 'الاسم والصورة والمحافظة'
                              : 'رقمك: $phone',
                          () async {
                            final saved = await Navigator.of(context)
                                .push<bool>(
                                  MaterialPageRoute(
                                    builder: (_) => EditProfilePage(user: u),
                                  ),
                                );
                            if (saved == true) _load();
                          },
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _signOut,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.red,
                            backgroundColor: AppColors.card,
                            side: BorderSide(
                              color: AppColors.red.withValues(alpha: .35),
                              width: 1.3,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                            textStyle: const TextStyle(
                              fontFamily: 'Tajawal',
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          icon: const Icon(Icons.logout_rounded, size: 20),
                          label: const Text('تسجيل خروج'),
                        ),
                        TextButton.icon(
                          key: const Key('change-password'),
                          onPressed: () => _open(const ChangePasswordPage()),
                          icon: const Icon(Icons.key_rounded, size: 19),
                          label: const Text('غيّر كلمة السر'),
                        ),
                        TextButton.icon(
                          key: const Key('delete-account'),
                          onPressed: () => _open(const DeleteAccountPage()),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.red,
                          ),
                          icon: const Icon(
                            Icons.person_remove_outlined,
                            size: 19,
                          ),
                          label: const Text('حذف حسابي'),
                        ),
                        Wrap(
                          key: const Key('legal-links'),
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TextButton(
                              key: const Key('open-privacy'),
                              onPressed: () =>
                                  _open(const LegalPage(privacy: true)),
                              child: const Text('سياسة الخصوصية'),
                            ),
                            const Text(
                              '·',
                              style: TextStyle(color: AppColors.muted),
                            ),
                            TextButton(
                              key: const Key('open-terms'),
                              onPressed: () => _open(const LegalPage()),
                              child: const Text('شروط الاستخدام'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Image.asset(
                              'assets/images/logo.png',
                              width: 18,
                              height: 18,
                              errorBuilder: (_, _, _) => const SizedBox(),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'أكادمي · الإصدار $appVersion',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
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

  // Back, title and refresh on the cream page.
  Widget _bar() => Row(
    children: [
      _squareButton(
        Icons.arrow_back_rounded,
        'رجوع',
        () => Navigator.of(context).maybePop(),
      ),
      const Expanded(
        child: Text(
          'حسابي',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.green,
            fontSize: 19,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
      _squareButton(Icons.refresh_rounded, 'تحديث', () {
        HapticFeedback.selectionClick();
        _load();
      }),
    ],
  );

  Widget _squareButton(IconData icon, String tip, VoidCallback onTap) =>
      Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border),
        ),
        child: IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: AkIcon(icon, color: AppColors.green, size: 22),
        ),
      );

  // The student card: dark green with a gold chip, the photo, name,
  // stage and province, and the student number on a barcode strip.
  Widget _idCard(
    String name,
    String gov,
    String grade,
    String av,
    String number,
  ) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF0F3523), AppColors.greenDark, AppColors.green],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x401C5B3A),
            blurRadius: 24,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _Guilloche())),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _cardChip(),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FullText(
                            'بطاقة طالب',
                            style: TextStyle(
                              color: _gold,
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                            ),
                          ),
                          FullText(
                            'أكادمي · AKADMY',
                            style: TextStyle(
                              color: Color(0xB3FFFFFF),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: .5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.verified_rounded,
                      color: _gold.withValues(alpha: .9),
                      size: 22,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    PhxAvatar(
                      uid: Auth.instance.uid,
                      diameter: 86,
                      size: 'lg',
                      room: true,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [_gold, AppColors.copper],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Color(0xFF0F3523),
                            shape: BoxShape.circle,
                          ),
                          child: Avatar(
                            uid: Auth.instance.uid,
                            src: av,
                            name: name,
                            size: 76,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: FullText(
                                  name.isEmpty ? 'طالب' : name,
                                  maxLines: 2,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              PremiumMark(uid: Auth.instance.uid, size: 24),
                              HonorMark(uid: Auth.instance.uid, width: 54),
                            ],
                          ),
                          const SizedBox(height: 6),
                          _line(Icons.school_rounded, gradeLabel(grade)),
                          if (gov.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            _line(Icons.location_on_rounded, gov),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (number.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Material(
                    color: Colors.white.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _copy(number, 'انسخ رقم الطالب'),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                        child: Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 28,
                                child: CustomPaint(painter: _Barcode(number)),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              number,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                color: _gold,
                                fontWeight: FontWeight.w900,
                                fontSize: 19,
                                letterSpacing: 2,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Tooltip(
                              message: 'انسخ',
                              child: Icon(
                                Icons.copy_rounded,
                                color: Colors.white.withValues(alpha: .75),
                                size: 17,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cardChip() => Container(
    width: 36,
    height: 27,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(6),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF3DDA6), _gold, Color(0xFFC9A25B)],
      ),
    ),
    child: CustomPaint(painter: _ChipLines()),
  );

  Widget _line(IconData icon, String text) => Row(
    children: [
      AkIcon(icon, color: _gold, size: 15),
      const SizedBox(width: 5),
      Expanded(
        child: FullText(
          text,
          style: TextStyle(
            color: Colors.white.withValues(alpha: .85),
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ],
  );

  // Points, big, and the week's streak as a path of seven stops.
  Widget _pointsCard(num points, int streak) {
    final lit = streak.clamp(0, 7);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A2A2622),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.star_rounded,
                          color: Color(0xFFE59A1F),
                          size: 18,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'نقاطك',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: GoldPoints(
                        child: Text(
                          arabicNumber(points),
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            color: AppColors.green,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFDECE7), AppColors.copperLight],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const AkIcon(
                          Icons.local_fire_department_rounded,
                          color: Color(0xFFE0533A),
                          size: 18,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${arabicNumber(streak)} يوم',
                          style: const TextStyle(
                            color: Color(0xFFC2412B),
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                    const Text(
                      'سلسلة الدخول',
                      style: TextStyle(
                        color: AppColors.copper,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 34,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 14,
                  right: 14,
                  child: LayoutBuilder(
                    builder: (c, box) => Row(
                      textDirection: Directionality.of(context),
                      children: [
                        Container(
                          height: 4,
                          width: lit <= 1
                              ? 0
                              : box.maxWidth * ((lit - 1) / 6).clamp(0, 1),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFE0533A), AppColors.copper],
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        Expanded(
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: AppColors.chip,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 7; i++)
                      Container(
                        width: i == 6 ? 34 : 28,
                        height: i == 6 ? 34 : 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: i < lit
                              ? const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xFFF08A5D),
                                    Color(0xFFE0533A),
                                  ],
                                )
                              : null,
                          color: i < lit ? null : AppColors.card,
                          border: Border.all(
                            color: i < lit
                                ? Colors.white
                                : i == 6
                                ? _gold
                                : AppColors.border,
                            width: i < lit ? 2 : 1.5,
                          ),
                        ),
                        child: i < lit
                            ? const AkIcon(
                                Icons.local_fire_department_rounded,
                                size: 15,
                                color: Colors.white,
                              )
                            : i == 6
                            ? const AkIcon(
                                Icons.emoji_events_rounded,
                                size: 16,
                                color: Color(0xFFC9A25B),
                              )
                            : Center(
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            streak <= 0
                ? 'ادخل كل يوم حتى تبدي سلسلتك'
                : streak >= 7
                ? 'أسبوع كامل بدون انقطاع، استمر'
                : 'باقي ${arabicNumber(7 - streak)} يوم وتكمل أسبوع كامل',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // Four numbers on one strip, split by thin lines.
  Widget _strip(List<_Tile> tiles) => Container(
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) Container(width: 1, height: 52, color: AppColors.border),
          Expanded(child: _tile(tiles[i])),
        ],
      ],
    ),
  );

  Widget _tile(_Tile t) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: t.onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
        child: Column(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: t.color.withValues(alpha: .12),
                shape: BoxShape.circle,
              ),
              child: AkIcon(t.icon, color: t.color, size: 20),
            ),
            const SizedBox(height: 6),
            FullText(
              t.value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: AppColors.text,
              ),
            ),
            FullText(
              t.label,
              style: const TextStyle(color: AppColors.muted, fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _sectionTitle(String t) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4, bottom: 10),
    child: Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: const BoxDecoration(
            color: AppColors.copper,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Text(
          t,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
        ),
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
  }) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: AkIcon(icon, color: color, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: AppColors.text,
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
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
              Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(
                  color: AppColors.chip,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.green,
                  size: 20,
                ),
              ),
            ],
          ),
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

/// Faint gold rings and lines on the student card, like a printed card.
class _Guilloche extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFFE9C987).withValues(alpha: .09);
    final c = Offset(s.width * .08, -s.height * .15);
    for (var r = 70.0; r < s.width * 1.2; r += 26) {
      canvas.drawCircle(c, r, p);
    }
    final q = Paint()
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: .035);
    for (var x = -s.height; x < s.width; x += 14) {
      canvas.drawLine(Offset(x, s.height), Offset(x + s.height, 0), q);
    }
  }

  @override
  bool shouldRepaint(_Guilloche old) => false;
}

/// The little lines on the card's gold chip.
class _ChipLines extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF8A6A2E).withValues(alpha: .55);
    canvas.drawLine(
      Offset(s.width * .33, 0),
      Offset(s.width * .33, s.height),
      p,
    );
    canvas.drawLine(
      Offset(s.width * .67, 0),
      Offset(s.width * .67, s.height),
      p,
    );
    canvas.drawLine(
      Offset(0, s.height / 2),
      Offset(s.width * .33, s.height / 2),
      p,
    );
    canvas.drawLine(
      Offset(s.width * .67, s.height / 2),
      Offset(s.width, s.height / 2),
      p,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: s.center(Offset.zero),
          width: s.width * .3,
          height: s.height * .45,
        ),
        const Radius.circular(2),
      ),
      p,
    );
  }

  @override
  bool shouldRepaint(_ChipLines old) => false;
}

/// A barcode drawn from the student number (decoration, not scannable).
class _Barcode extends CustomPainter {
  _Barcode(this.code);
  final String code;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = Colors.white.withValues(alpha: .55);
    final digits = code.codeUnits;
    var x = 0.0;
    var i = 0;
    while (x < s.width) {
      final d = digits.isEmpty ? 3 : digits[i % digits.length] % 10;
      final w = 1.0 + (d % 3);
      canvas.drawRect(Rect.fromLTWH(x, 0, w, s.height), p);
      x += w + 1.5 + ((d * 7 + i) % 4);
      i++;
    }
  }

  @override
  bool shouldRepaint(_Barcode old) => old.code != code;
}

// ---------------------------------------------------------------------------
// Leaderboard (المتقدمون) — public, same ranking as the website
// ---------------------------------------------------------------------------
