import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import '../widgets/phoenix.dart';
import '../widgets/mascot.dart';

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

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with McHold<LoginPage> {
  @override
  String get mcHold => 'busy';

  final _id = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _id.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await Auth.instance.signIn(_id.text, _pass.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
    if (err == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم تسجيل الدخول بنجاح')));
      Navigator.of(context).pop();
    }
  }

  InputDecoration _deco(String label, IconData icon, {Widget? suffix}) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppColors.copper),
        suffixIcon: suffix,
        filled: true,
        fillColor: AppColors.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.copper, width: 2),
                    image: const DecorationImage(
                      image: AssetImage('assets/images/logo.png'),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'تسجيل الدخول',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.green,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'بنفس حسابك بالموقع',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _id,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: _deco(
                  'البريد الإلكتروني أو رقم الهاتف',
                  Icons.person_outline,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _pass,
                obscureText: _hide,
                textDirection: TextDirection.ltr,
                onSubmitted: (_) => _busy ? null : _submit(),
                decoration: _deco(
                  'كلمة المرور',
                  Icons.lock_outline,
                  suffix: IconButton(
                    onPressed: () => setState(() => _hide = !_hide),
                    icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.alertBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: AppColors.copper,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.green,
                    textStyle: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Text('دخول'),
                ),
              ),
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 8),
              const Text(
                'ما عندك حساب؟ أو تدخل بحساب Google؟\nهذني بعدها من الموقع لحد ما نحولها:',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.6),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () =>
                    openLink(context, legacySiteUrl, title: 'حساب جديد'),
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: const Text('سوّي حساب جديد أو ادخل بـ Google'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.copper,
                  side: const BorderSide(color: AppColors.copper),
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
    );
  }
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

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key});

  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LbEntry {
  final String uid;
  final String name;
  final String avatar;
  final String grade;
  final num points;
  final Map wm;
  final Map sm;
  num v = 0;
  _LbEntry(
    this.uid,
    this.name,
    this.avatar,
    this.grade,
    this.points,
    this.wm,
    this.sm,
  );
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  List<_LbEntry> _all = [];
  bool _loading = true;
  String _stage = 'all';
  String _sort = 'points'; // points | week | month | hours

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await Rtdb.instance.get('leaderboard');
    final list = <_LbEntry>[];
    if (d is Map) {
      d.forEach((k, v) {
        if (v is Map) {
          list.add(
            _LbEntry(
              '$k',
              '${v['name'] ?? ''}'.isEmpty ? 'طالب' : '${v['name']}',
              '${v['avatar'] ?? ''}',
              '${v['grade'] ?? 'scientific'}',
              _num(v['points']),
              v['wm'] is Map ? v['wm'] as Map : const {},
              v['sm'] is Map ? v['sm'] as Map : const {},
            ),
          );
        }
      });
    }
    if (!mounted) return;
    setState(() {
      _all = list;
      _loading = false;
    });
  }

  /// the week starts on Saturday, like the website
  String get _weekKey {
    final n = DateTime.now();
    final d = DateTime(n.year, n.month, n.day);
    final back = (d.weekday % 7 + 1) % 7; // Sat=0 ... Fri=6
    return dateKey(d.subtract(Duration(days: back)));
  }

  String get _seasonKey {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}';
  }

  String _fmtMin(num m) {
    final mm = m.round().clamp(0, 1 << 31);
    final h = mm ~/ 60, r = mm % 60;
    return h > 0
        ? '${arabicDigits(h)} س${r > 0 ? ' ${arabicDigits(r)} د' : ''}'
        : '${arabicDigits(r)} د';
  }

  @override
  Widget build(BuildContext context) {
    final myUid = Auth.instance.uid;
    var list = _stage == 'all'
        ? List.of(_all)
        : _all.where((e) => e.grade == _stage).toList();
    for (final e in list) {
      e.v = switch (_sort) {
        'week' => _num(e.wm[_weekKey]),
        'month' => _num(e.sm[_seasonKey]),
        'hours' => e.sm.values.fold<num>(0, (a, x) => a + _num(x)),
        _ => e.points,
      };
    }
    list.sort((a, b) {
      final c = b.v.compareTo(a.v);
      if (c != 0) return c;
      final p = b.points.compareTo(a.points);
      return p != 0 ? p : a.name.compareTo(b.name);
    });
    final mine = list.indexWhere((e) => e.uid == myUid);

    String value(_LbEntry e) =>
        _sort == 'points' ? '${arabicNumber(e.points)} نقطة' : _fmtMin(e.v);

    Widget seg(String label, String key, String cur, void Function(String) on) {
      final sel = key == cur;
      return Padding(
        padding: const EdgeInsets.only(left: 6),
        child: ChoiceChip(
          label: Text(label),
          selected: sel,
          showCheckmark: false,
          onSelected: (_) => setState(() => on(key)),
          selectedColor: AppColors.green,
          backgroundColor: AppColors.card,
          side: BorderSide(color: sel ? AppColors.green : AppColors.border),
          shape: const StadiumBorder(),
          labelStyle: TextStyle(
            fontFamily: 'Tajawal',
            color: sel ? Colors.white : AppColors.text,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
        title: const Text(
          'المتقدمون',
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
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      seg('الكل', 'all', _stage, (k) => _stage = k),
                      seg('سادس علمي', 'scientific', _stage, (k) => _stage = k),
                      seg('سادس أدبي', 'literary', _stage, (k) => _stage = k),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      seg('النقاط', 'points', _sort, (k) => _sort = k),
                      seg('دراسة هذا الأسبوع', 'week', _sort, (k) => _sort = k),
                      seg('دراسة هذا الشهر', 'month', _sort, (k) => _sort = k),
                      seg('دراسة من البداية', 'hours', _sort, (k) => _sort = k),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(
                      child: CircularProgressIndicator(color: AppColors.green),
                    ),
                  )
                else ...[
                  if (mine >= 0)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.greenLight,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        'ترتيبك: ${arabicDigits(mine + 1)} من ${arabicDigits(list.length)} · ${value(list[mine])}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.green,
                        ),
                      ),
                    ),
                  for (var i = 0; i < list.length && i < 100; i++)
                    _lbRow(
                      i + 1,
                      list[i],
                      value(list[i]),
                      list[i].uid == myUid,
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _lbRow(int rank, _LbEntry e, String value, bool me) {
    final medal = switch (rank) {
      1 => const Color(0xFFF2B33D),
      2 => const Color(0xFFB8BEC6),
      3 => const Color(0xFFCD8A55),
      _ => null,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: me ? AppColors.greenLight : AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: me ? AppColors.green : AppColors.border),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: medal != null
                ? Icon(Icons.emoji_events, color: medal, size: 26)
                : Text(
                    arabicDigits(rank),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.muted,
                    ),
                  ),
          ),
          const SizedBox(width: 6),
          PhxAvatar(
            uid: e.uid,
            diameter: 40,
            child: Avatar(src: e.avatar, name: e.name, size: 40),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  gradeLabel(e.grade),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.copper,
            ),
          ),
        ],
      ),
    );
  }
}
