import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/phoenix.dart';
import 'auth_pages.dart';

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
  const ProfilePage({super.key});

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
    _load();
  }

  Future<void> _load() async {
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

  @override
  Widget build(BuildContext context) {
    final u = _user ?? const {};
    final name = '${u['fullName'] ?? Auth.instance.email ?? ''}';
    final number = '${u['studentNumber'] ?? ''}';
    final phone = '${u['phone'] ?? ''}';
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
        title: const Text(
          'حسابي',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: RefreshIndicator(
            color: AppColors.green,
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(
                      child: CircularProgressIndicator(color: AppColors.green),
                    ),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.green, AppColors.greenDark],
                      ),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      children: [
                        PhxAvatar(
                          uid: Auth.instance.uid,
                          diameter: 92,
                          size: 'lg',
                          room: true,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              color: AppColors.copper,
                              shape: BoxShape.circle,
                            ),
                            child: Avatar(
                              src: '${u['avatar'] ?? ''}',
                              name: name,
                              size: 86,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          alignment: WrapAlignment.center,
                          children: [
                            if ('${u['governorate'] ?? ''}'.isNotEmpty)
                              _chip(
                                Icons.location_on_outlined,
                                '${u['governorate']}',
                              ),
                            _chip(
                              Icons.school_outlined,
                              gradeLabel('${u['grade'] ?? ''}'),
                            ),
                            if (number.isNotEmpty)
                              GestureDetector(
                                onTap: () {
                                  Clipboard.setData(
                                    ClipboardData(text: number),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('انسخ رقم الطالب'),
                                    ),
                                  );
                                },
                                child: _chip(Icons.tag, number),
                              ),
                          ],
                        ),
                        if (phone.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            phone,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _stat(
                        Icons.star_rounded,
                        const Color(0xFFF59E0B),
                        _num(u['points']),
                        'نقطة',
                      ),
                      _stat(
                        Icons.local_fire_department_rounded,
                        const Color(0xFFEF4444),
                        _num(u['loginStreak']),
                        'يوم متتالي',
                      ),
                      _stat(
                        Icons.timer_outlined,
                        const Color(0xFF8B5CF6),
                        _num(u['studySessions']),
                        'جلسة مذاكرة',
                      ),
                      _stat(
                        Icons.people_outline,
                        const Color(0xFFEC4899),
                        _friends,
                        'صديق',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _stat(
                        Icons.diamond_outlined,
                        const Color(0xFF0EA5E9),
                        _num(u['gems']),
                        'جوهرة',
                      ),
                      _stat(
                        Icons.account_balance_wallet_outlined,
                        AppColors.green,
                        _num(u['balance']),
                        'الرصيد',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    decoration: cardDecoration(),
                    child: Column(
                      children: [
                        _row(
                          Icons.bookmark_border,
                          'الأخبار المحفوظة',
                          '${AppData.instance.bookmarks.length}',
                          () {},
                        ),
                        _row(
                          Icons.edit_outlined,
                          'تعديل الملف الشخصي',
                          'من الموقع حالياً',
                          () => openLink(
                            context,
                            legacySiteUrl,
                            title: 'تعديل الحساب',
                          ),
                        ),
                        _row(
                          Icons.account_balance_wallet_outlined,
                          'المحفظة والمتجر',
                          'من الموقع حالياً',
                          () => openLink(
                            context,
                            legacySiteUrl,
                            title: 'المحفظة',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Auth.instance.signOut();
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('تسجيل خروج'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.red,
                    side: const BorderSide(color: AppColors.red),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    textStyle: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .15),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white, size: 15),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(color: Colors.white, fontSize: 12.5)),
      ],
    ),
  );

  Widget _stat(IconData icon, Color c, num v, String label) => Expanded(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: cardDecoration(radius: 16),
      child: Column(
        children: [
          Icon(icon, color: c),
          const SizedBox(height: 4),
          FittedBox(
            child: Text(
              arabicNumber(v),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    ),
  );

  Widget _row(IconData icon, String title, String sub, VoidCallback onTap) =>
      ListTile(
        onTap: onTap,
        leading: Icon(icon, color: AppColors.copper),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(sub),
        trailing: const Icon(Icons.chevron_left),
      );
}

// ---------------------------------------------------------------------------
// Leaderboard (المتقدمون) — public, same ranking as the website
// ---------------------------------------------------------------------------
