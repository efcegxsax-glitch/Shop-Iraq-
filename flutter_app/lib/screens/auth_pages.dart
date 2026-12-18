import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../widgets/common.dart';
import 'chat_pages.dart' show filterBadWords;

// The first screen for a visitor who is not signed in, and the pages behind
// it: one page to sign in or make an account (email, Google, Apple,
// Facebook), and the short form a new Google / Apple / Facebook account
// fills once. Same look as the home page: cream, white cards, green.

const _googleSvg =
    '<svg viewBox="0 0 48 48"><path fill="#EA4335" d="M24 9.5c3.5 0 6.6 1.2 9.1 3.6l6.8-6.8C35.8 2.4 30.3 0 24 0 14.6 0 6.5 5.4 2.6 13.3l7.9 6.1C12.4 13.6 17.7 9.5 24 9.5z"/><path fill="#4285F4" d="M46.5 24.5c0-1.6-.1-3.1-.4-4.5H24v8.5h12.7c-.6 3-2.3 5.5-4.8 7.2l7.6 5.9c4.4-4.1 7-10.1 7-17.1z"/><path fill="#FBBC05" d="M10.5 28.6c-.5-1.5-.8-3-.8-4.6s.3-3.1.8-4.6l-7.9-6.1C.9 16.5 0 20.1 0 24s.9 7.5 2.6 10.7l7.9-6.1z"/><path fill="#34A853" d="M24 48c6.5 0 11.9-2.1 15.9-5.8l-7.6-5.9c-2.1 1.4-4.9 2.3-8.3 2.3-6.3 0-11.6-4.1-13.5-9.9l-7.9 6.1C6.5 42.6 14.6 48 24 48z"/></svg>';
const _appleSvg =
    '<svg viewBox="0 0 384 512"><path fill="#000000" d="M318.7 268.7c-.2-36.7 16.4-64.4 50-84.8-18.8-26.9-47.2-41.7-84.7-44.6-35.5-2.8-74.3 20.7-88.5 20.7-15 0-49.4-19.7-76.4-19.7C63.3 141.2 4 184.8 4 273.5q0 39.3 14.4 81.2c12.8 36.7 59 126.7 107.2 125.2 25.2-.6 43-17.9 75.8-17.9 31.8 0 48.3 17.9 76.4 17.9 48.6-.7 90.4-82.5 102.6-119.3-65.2-30.7-61.7-90-61.7-91.9zm-56.6-164.2c27.3-32.4 24.8-61.9 24-72.5-24.1 1.4-52 16.4-67.9 34.9-17.5 19.8-27.8 44.3-25.6 71.9 26.1 2 49.9-11.4 69.5-34.3z"/></svg>';
const _facebookSvg =
    '<svg viewBox="0 0 512 512"><circle cx="256" cy="256" r="240" fill="#FFFFFF"/><path fill="#1877F2" d="M512 256C512 114.6 397.4 0 256 0S0 114.6 0 256C0 376 82.7 476.8 194.2 504.5V334.2H141.4V256h52.8V222.3c0-87.1 39.4-127.5 125-127.5c16.2 0 44.2 3.2 55.7 6.4V172c-6-.6-16.5-1-29.6-1c-42 0-58.2 15.9-58.2 55.2V256h83.6l-14.4 81.8H287V510.1C413.8 494.8 512 386.9 512 256h0z"/></svg>';

/// The fields' fill: the page's cream, inside a white card.
const _field = AppColors.bg;

/// Shows the welcome screen until the student signs in (or chooses to look
/// around without an account, for this visit).
class StartGate extends StatefulWidget {
  final Widget child;
  const StartGate({super.key, required this.child});

  /// "Look around first": the welcome screen stays away until the app is
  /// opened again.
  static bool guest = false;

  @override
  State<StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<StartGate> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Auth.instance,
    builder: (context, _) {
      final a = Auth.instance;
      if (!a.ready) {
        return const Scaffold(backgroundColor: AppColors.bg);
      }
      if (a.signedIn || StartGate.guest) return widget.child;
      return WelcomePage(onGuest: () => setState(() => StartGate.guest = true));
    },
  );
}

// ---------------------------------------------------------------------------
// Shared bits
// ---------------------------------------------------------------------------

InputDecoration authDeco(String label, IconData icon, {Widget? suffix}) {
  OutlineInputBorder b(Color c, double w) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c, width: w),
  );
  return InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: AppColors.muted, fontSize: 14),
    floatingLabelStyle: const TextStyle(
      color: AppColors.green,
      fontWeight: FontWeight.w800,
    ),
    prefixIcon: Icon(icon, color: AppColors.muted, size: 20),
    suffixIcon: suffix,
    filled: true,
    fillColor: _field,
    contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
    isDense: true,
    enabledBorder: b(AppColors.border, 1),
    focusedBorder: b(AppColors.green, 1.5),
    errorBorder: b(AppColors.red, 1.2),
    border: b(AppColors.border, 1),
  );
}

/// The app's solid green button, or a white one with a border.
class _Btn extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool busy, light;
  const _Btn(this.label, this.onTap, {this.busy = false, this.light = false});

  @override
  Widget build(BuildContext context) => Material(
    color: light ? AppColors.card : AppColors.green,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: light
          ? const BorderSide(color: AppColors.border, width: 1.2)
          : BorderSide.none,
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: busy ? null : onTap,
      child: SizedBox(
        height: 52,
        child: Center(
          child: busy
              ? const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  style: TextStyle(
                    color: light ? AppColors.green : Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
      ),
    ),
  );
}

/// The three sign-in buttons side by side, white like the home page's
/// tiles. Signs in, or opens the short form of a new account; [onDone] runs
/// once the student is in.
class SocialButtons extends StatefulWidget {
  final VoidCallback? onDone;
  const SocialButtons({super.key, this.onDone});

  @override
  State<SocialButtons> createState() => _SocialButtonsState();
}

class _SocialButtonsState extends State<SocialButtons> {
  String busy = '';

  Future<void> _go(String provider) async {
    if (busy.isNotEmpty) return;
    setState(() => busy = provider);
    final r = await Auth.instance.socialSignIn(provider);
    if (!mounted) return;
    setState(() => busy = '');
    if (r.error != null && r.error!.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(r.error!)));
      return;
    }
    if (r.pending != null) {
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => SocialProfilePage(pending: r.pending!),
        ),
      );
      if (ok != true || !mounted) return;
    }
    if (Auth.instance.signedIn) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('أهلاً بيك، تم الدخول')));
      widget.onDone?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    const items = [
      ('google.com', 'Google', _googleSvg),
      ('apple.com', 'Apple', _appleSvg),
      ('facebook.com', 'Facebook', _facebookSvg),
    ];
    return Row(
      children: [
        for (final (i, (id, name, svg)) in items.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: Tooltip(
              message: 'المتابعة مع $name',
              child: Material(
                color: AppColors.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: AppColors.border, width: 1.2),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _go(id),
                  child: SizedBox(
                    height: 50,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox.square(
                          dimension: 20,
                          child: busy == id
                              ? const CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: AppColors.green,
                                )
                              : SvgPicture.string(svg),
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.fade,
                            softWrap: false,
                            style: const TextStyle(
                              color: AppColors.text,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

Widget orLine(String t) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 14),
  child: Row(
    children: [
      const Expanded(child: Divider(color: AppColors.border, height: 1)),
      Flexible(
        flex: 4,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            t,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      const Expanded(child: Divider(color: AppColors.border, height: 1)),
    ],
  ),
);

/// The app's logo: round, with the copper ring of the home page.
Widget authLogo({double size = 92}) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(
    shape: BoxShape.circle,
    border: Border.all(color: AppColors.copper, width: size > 70 ? 3 : 2),
    image: const DecorationImage(
      image: AssetImage('assets/images/logo.png'),
      fit: BoxFit.cover,
    ),
  ),
);

/// أكاديمي / AKADMY, as on the home page.
Widget _brand({double size = 30}) => Column(
  children: [
    Text(
      'أكاديمي',
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w800,
        color: AppColors.green,
        height: 1.15,
      ),
    ),
    Text(
      'AKADMY',
      style: TextStyle(
        fontSize: size * .4,
        fontWeight: FontWeight.w700,
        color: AppColors.copper,
        letterSpacing: size * .22,
        height: 1.3,
      ),
    ),
  ],
);

// ---------------------------------------------------------------------------
// Welcome
// ---------------------------------------------------------------------------

class WelcomePage extends StatelessWidget {
  final VoidCallback? onGuest;
  const WelcomePage({super.key, this.onGuest});

  void _open(BuildContext context, bool register) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => AuthPage(register: register)));

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final short = MediaQuery.sizeOf(context).height < 700;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppColors.bg,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: FitScreen(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, pad.top + 12, 20, pad.bottom + 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      authLogo(size: short ? 92 : 120),
                      SizedBox(height: short ? 10 : 16),
                      _brand(size: short ? 28 : 34),
                      const SizedBox(height: 10),
                      const Text(
                        'منصتك الدراسية: محاضرات، امتحانات، وجوائز',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: cardDecoration(radius: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Btn('إنشاء حساب جديد', () => _open(context, true)),
                      const SizedBox(height: 10),
                      _Btn(
                        'تسجيل الدخول',
                        () => _open(context, false),
                        light: true,
                      ),
                      orLine('أو تابع باستخدام'),
                      const SocialButtons(),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                if (onGuest != null)
                  TextButton(
                    onPressed: onGuest,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.muted,
                    ),
                    child: const Text(
                      'تصفّح بدون حساب',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 8),
                const _Terms(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Terms extends StatelessWidget {
  const _Terms();

  @override
  Widget build(BuildContext context) {
    const mute = TextStyle(color: AppColors.muted, fontSize: 11);
    Widget link(String t, String page) => GestureDetector(
      onTap: () => openLink(context, '$legacySiteUrl$page', title: t),
      child: Text(
        t,
        style: const TextStyle(
          color: AppColors.green,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        const Text('بالمتابعة توافق على', style: mute),
        link('شروط الاستخدام', 'terms.html'),
        const Text('و', style: mute),
        link('سياسة الخصوصية', 'privacy.html'),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// The page frame: back button, logo and title, then the form in a white card
// ---------------------------------------------------------------------------

class _AuthFrame extends StatelessWidget {
  final String title, sub;
  final Widget child;
  final Widget? badge;
  const _AuthFrame({
    required this.title,
    required this.sub,
    required this.child,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final canPop = Navigator.of(context).canPop();
    final short = MediaQuery.sizeOf(context).height < 700;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppColors.bg,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(18, pad.top + 8, 18, pad.bottom + 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: short ? 50 : 64,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        badge ?? authLogo(size: short ? 50 : 64),
                        if (canPop)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Material(
                              color: AppColors.card,
                              shape: const CircleBorder(
                                side: BorderSide(color: AppColors.border),
                              ),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => Navigator.of(context).maybePop(),
                                child: const SizedBox.square(
                                  dimension: 44,
                                  child: Icon(
                                    Icons.arrow_back_rounded,
                                    color: AppColors.text,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(height: short ? 10 : 18),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Column(
                      key: ValueKey(title),
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: short ? 23 : 27,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          sub,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: short ? 12 : 18),
                  child,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A white card around the form, like the home page's cards.
Widget _card(Widget child) => Container(
  padding: const EdgeInsets.all(16),
  decoration: cardDecoration(radius: 24),
  child: child,
);

Widget authError(String? e) => AnimatedSize(
  duration: const Duration(milliseconds: 200),
  child: e == null
      ? const SizedBox(width: double.infinity)
      : Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.alertBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: AppColors.red,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  e,
                  style: const TextStyle(
                    color: AppColors.red,
                    height: 1.5,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
);

Widget authSubmit(String label, bool busy, VoidCallback onTap) =>
    _Btn(label, onTap, busy: busy);

/// Sign in / New account: the selected side is green, like the home page's
/// selected tile.
class _Switch extends StatelessWidget {
  final bool right;
  final void Function(bool register) onPick;
  const _Switch({required this.right, required this.onPick});

  @override
  Widget build(BuildContext context) {
    Widget tab(String t, bool register) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onPick(register),
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: (register == right) ? Colors.white : AppColors.muted,
            ),
            child: Text(t),
          ),
        ),
      ),
    );
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _field,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: right
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: .5,
              heightFactor: 1,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.green,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          Row(children: [tab('تسجيل الدخول', false), tab('حساب جديد', true)]),
        ],
      ),
    );
  }
}

/// The governorate, chosen from a sheet.
class GovField extends StatelessWidget {
  final String value;
  final void Function(String) onPick;
  const GovField({super.key, required this.value, required this.onPick});

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () async {
      FocusScope.of(context).unfocus();
      final v = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: AppColors.card,
        builder: (c) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(c).height * .75,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    'اختر محافظتك',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                ),
                Flexible(
                  child: GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.3,
                    children: [
                      for (final g in Auth.governorates)
                        Material(
                          color: g == value ? AppColors.green : _field,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => Navigator.pop(c, g),
                            child: Center(
                              child: FullText(
                                g,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: g == value
                                      ? Colors.white
                                      : AppColors.text,
                                ),
                              ),
                            ),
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
      if (v != null) onPick(v);
    },
    child: InputDecorator(
      decoration: authDeco(
        'المحافظة',
        Icons.location_on_outlined,
        suffix: const Icon(Icons.keyboard_arrow_down_rounded),
      ),
      isEmpty: value.isEmpty,
      child: Text(
        value,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

Widget _gap([double h = 12]) => SizedBox(height: h);

// ---------------------------------------------------------------------------
// Sign in and new account, on one page
// ---------------------------------------------------------------------------

/// The new account page (the old name, kept for the links to it).
class RegisterPage extends StatelessWidget {
  const RegisterPage({super.key});

  @override
  Widget build(BuildContext context) => const AuthPage(register: true);
}

class AuthPage extends StatefulWidget {
  final bool register;
  const AuthPage({super.key, this.register = false});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  late bool register = widget.register;

  // sign in
  final _id = TextEditingController();
  final _pass = TextEditingController();

  // new account
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _newPass = TextEditingController();
  String gov = '';
  int step = 0;
  bool done = false;

  bool busy = false, hide = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _newPass.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_id, _pass, _name, _phone, _email, _newPass]) {
      c.dispose();
    }
    super.dispose();
  }

  void _toRoot() => Navigator.of(context).popUntil((r) => r.isFirst);

  void _pick(bool r) {
    if (r == register) return;
    FocusScope.of(context).unfocus();
    setState(() {
      register = r;
      error = null;
    });
  }

  Future<void> _signIn() async {
    setState(() {
      busy = true;
      error = null;
    });
    final err = await Auth.instance.signIn(_id.text, _pass.text);
    if (!mounted) return;
    setState(() {
      busy = false;
      error = err;
    });
    if (err == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('أهلاً بعودتك، تم الدخول')));
      _toRoot();
    }
  }

  Future<void> _forgot() async {
    final e = await Auth.instance.resetPassword(_id.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          e ??
              'دزّينا رابط تغيير كلمة المرور على بريدك، افتحه (وشوف مجلد Spam)',
        ),
      ),
    );
  }

  void _next() {
    String? e;
    if (_name.text.trim().isEmpty) {
      e = 'اكتب اسمك الثلاثي';
    } else if (gov.isEmpty) {
      e = 'اختر محافظتك';
    } else if (Auth.regPhone(_phone.text).isEmpty) {
      e = 'اكتب رقم هاتفك الصحيح (11 رقم يبدي بـ 07)';
    }
    FocusScope.of(context).unfocus();
    setState(() {
      error = e;
      if (e == null) step = 1;
    });
  }

  Future<void> _create() async {
    setState(() {
      busy = true;
      error = null;
    });
    final e = await Auth.instance.register(
      fullName: filterBadWords(_name.text.trim()).clean,
      governorate: gov,
      phone: _phone.text,
      email: _email.text,
      password: _newPass.text,
    );
    if (!mounted) return;
    setState(() {
      busy = false;
      error = e;
      done = e == null;
    });
  }

  Widget _passEye() => IconButton(
    onPressed: () => setState(() => hide = !hide),
    icon: Icon(
      hide ? Icons.visibility_rounded : Icons.visibility_off_rounded,
      color: AppColors.muted,
      size: 21,
    ),
  );

  Widget _signInForm() => Column(
    key: const ValueKey('in'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _id,
        keyboardType: TextInputType.emailAddress,
        textDirection: TextDirection.ltr,
        textInputAction: TextInputAction.next,
        decoration: authDeco(
          'البريد الإلكتروني أو رقم الهاتف',
          Icons.person_outline_rounded,
        ),
      ),
      _gap(),
      TextField(
        controller: _pass,
        obscureText: hide,
        textDirection: TextDirection.ltr,
        onSubmitted: (_) => busy ? null : _signIn(),
        decoration: authDeco(
          'كلمة المرور',
          Icons.lock_outline_rounded,
          suffix: _passEye(),
        ),
      ),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton(
          onPressed: _forgot,
          style: TextButton.styleFrom(foregroundColor: AppColors.green),
          child: const Text(
            'نسيت كلمة المرور؟',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
        ),
      ),
      authError(error),
      _gap(8),
      authSubmit('دخول', busy, _signIn),
      orLine('أو ادخل باستخدام'),
      SocialButtons(onDone: _toRoot),
    ],
  );

  Widget _steps() => Row(
    children: [
      for (var i = 0; i < 2; i++) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            height: 5,
            decoration: BoxDecoration(
              color: i <= step ? AppColors.green : _field,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      ],
      const SizedBox(width: 10),
      Text(
        'الخطوة ${step + 1} من 2',
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );

  /// How strong the new password is, as a short bar under it.
  Widget _strength() {
    final p = _newPass.text;
    if (p.isEmpty) return const SizedBox.shrink();
    var s = 0;
    if (p.length >= 6) s++;
    if (p.length >= 10) s++;
    if (RegExp(r'\d').hasMatch(p) && RegExp(r'[^\d]').hasMatch(p)) s++;
    final (label, c) = switch (s) {
      0 => ('قصيرة', AppColors.red),
      1 => ('مقبولة', AppColors.copper),
      2 => ('جيدة', const Color(0xFF2E8B5A)),
      _ => ('قوية', AppColors.green),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: i <= s ? c : _field,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ],
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              color: c,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _registerForm() => Column(
    key: ValueKey('new$step'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _steps(),
      _gap(16),
      if (step == 0) ...[
        TextField(
          controller: _name,
          textInputAction: TextInputAction.next,
          decoration: authDeco('الاسم الثلاثي', Icons.person_outline_rounded),
        ),
        _gap(),
        GovField(value: gov, onPick: (v) => setState(() => gov = v)),
        _gap(),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          onSubmitted: (_) => _next(),
          decoration: authDeco(
            'رقم الهاتف (07...)',
            Icons.phone_iphone_rounded,
          ),
        ),
        authError(error),
        _gap(16),
        authSubmit('التالي', false, _next),
        orLine('أو سجّل بسرعة باستخدام'),
        SocialButtons(onDone: _toRoot),
      ] else ...[
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          textInputAction: TextInputAction.next,
          decoration: authDeco(
            'البريد الإلكتروني',
            Icons.alternate_email_rounded,
          ),
        ),
        _gap(),
        TextField(
          controller: _newPass,
          obscureText: hide,
          textDirection: TextDirection.ltr,
          onSubmitted: (_) => busy ? null : _create(),
          decoration: authDeco(
            'كلمة المرور (6 أحرف أو أكثر)',
            Icons.lock_outline_rounded,
            suffix: _passEye(),
          ),
        ),
        _strength(),
        _gap(10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.greenLight.withValues(alpha: .6),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.mark_email_read_outlined,
                color: AppColors.green,
                size: 20,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'راح نرسل رابط تأكيد لبريدك، افتحه حتى يتفعّل حسابك',
                  style: TextStyle(
                    color: AppColors.greenDark,
                    fontSize: 12.5,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        authError(error),
        _gap(16),
        authSubmit('إنشاء الحساب', busy, _create),
        _gap(4),
        TextButton.icon(
          onPressed: busy
              ? null
              : () => setState(() {
                  step = 0;
                  error = null;
                }),
          style: TextButton.styleFrom(foregroundColor: AppColors.muted),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text(
            'رجوع',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (done) return _sent();
    return _AuthFrame(
      title: register ? 'أنشئ حسابك' : 'أهلاً بعودتك',
      sub: register ? 'خطوتين بس وتصير ويانا' : 'سجّل دخول بنفس حسابك بالموقع',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Switch(right: register, onPick: _pick),
                _gap(16),
                AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: register ? _registerForm() : _signInForm(),
                  ),
                ),
              ],
            ),
          ),
          _gap(14),
          const _Terms(),
        ],
      ),
    );
  }

  Widget _sent() => _AuthFrame(
    title: 'انعمل حسابك!',
    sub: 'بقت خطوة وحدة',
    badge: Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.greenLight,
        border: Border.all(color: AppColors.green.withValues(alpha: .3)),
      ),
      child: const Icon(Icons.check_rounded, color: AppColors.green, size: 32),
    ),
    child: _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _gap(8),
          Center(
            child: Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(
                color: AppColors.greenLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mark_email_unread_rounded,
                color: AppColors.green,
                size: 46,
              ),
            ),
          ),
          _gap(18),
          const Text(
            'أكّد بريدك الإلكتروني',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
          ),
          _gap(8),
          Text(
            'دزّينا رابط تأكيد على\n${_email.text.trim()}\nافتح بريدك (وشوف مجلد Spam) واضغط الرابط، بعدين سجّل دخول.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, height: 1.7),
          ),
          _gap(24),
          authSubmit(
            'سجّل دخول',
            false,
            () => setState(() {
              done = false;
              register = false;
              step = 0;
              _id.text = _email.text.trim();
              error = null;
            }),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// A new Google / Apple / Facebook account: the few things we still need
// ---------------------------------------------------------------------------

class SocialProfilePage extends StatefulWidget {
  final SocialPending pending;
  const SocialProfilePage({super.key, required this.pending});

  @override
  State<SocialProfilePage> createState() => _SocialProfilePageState();
}

class _SocialProfilePageState extends State<SocialProfilePage> {
  late final _name = TextEditingController(text: widget.pending.name);
  final _phone = TextEditingController();
  String gov = '';
  bool busy = false;
  String? error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    final e = await Auth.instance.finishSocial(
      widget.pending,
      fullName: filterBadWords(_name.text.trim()).clean,
      governorate: gov,
      phone: _phone.text,
    );
    if (!mounted) return;
    setState(() {
      busy = false;
      error = e;
    });
    if (e == null) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pending;
    return _AuthFrame(
      title: p.name.isEmpty ? 'أهلاً بيك' : 'أهلاً ${p.name.split(' ').first}',
      sub: 'كمّل بياناتك مرة وحدة بس',
      badge: Container(
        width: 58,
        height: 58,
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.copper,
        ),
        child: ClipOval(
          child: p.photo.startsWith('https://')
              ? NetImage(p.photo)
              : const ColoredBox(
                  color: AppColors.greenLight,
                  child: Icon(
                    Icons.person_rounded,
                    color: AppColors.green,
                    size: 30,
                  ),
                ),
        ),
      ),
      child: _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (p.email.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: _field,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.verified_rounded,
                      color: AppColors.green,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        p.email,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _gap(16),
            ],
            const Text(
              'حتى نرتب حسابك ونطلعك بالمتقدمين',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            _gap(),
            TextField(
              controller: _name,
              decoration: authDeco(
                'الاسم الثلاثي',
                Icons.person_outline_rounded,
              ),
            ),
            _gap(),
            GovField(value: gov, onPick: (v) => setState(() => gov = v)),
            _gap(),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              onSubmitted: (_) => busy ? null : _submit(),
              decoration: authDeco(
                'رقم الهاتف (07...)',
                Icons.phone_iphone_rounded,
              ),
            ),
            authError(error),
            _gap(16),
            authSubmit('إنشاء الحساب', busy, _submit),
            _gap(4),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              style: TextButton.styleFrom(foregroundColor: AppColors.muted),
              child: const Text('إلغاء'),
            ),
          ],
        ),
      ),
    );
  }
}
