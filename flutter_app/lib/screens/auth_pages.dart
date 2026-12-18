import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'chat_pages.dart' show filterBadWords;

// The first screen for a visitor who is not signed in, and the pages behind
// it: make an account (email, Google, Apple, Facebook), sign in, and the
// short form a new Google / Apple / Facebook account fills once.

const _googleSvg =
    '<svg viewBox="0 0 48 48"><path fill="#EA4335" d="M24 9.5c3.5 0 6.6 1.2 9.1 3.6l6.8-6.8C35.8 2.4 30.3 0 24 0 14.6 0 6.5 5.4 2.6 13.3l7.9 6.1C12.4 13.6 17.7 9.5 24 9.5z"/><path fill="#4285F4" d="M46.5 24.5c0-1.6-.1-3.1-.4-4.5H24v8.5h12.7c-.6 3-2.3 5.5-4.8 7.2l7.6 5.9c4.4-4.1 7-10.1 7-17.1z"/><path fill="#FBBC05" d="M10.5 28.6c-.5-1.5-.8-3-.8-4.6s.3-3.1.8-4.6l-7.9-6.1C.9 16.5 0 20.1 0 24s.9 7.5 2.6 10.7l7.9-6.1z"/><path fill="#34A853" d="M24 48c6.5 0 11.9-2.1 15.9-5.8l-7.6-5.9c-2.1 1.4-4.9 2.3-8.3 2.3-6.3 0-11.6-4.1-13.5-9.9l-7.9 6.1C6.5 42.6 14.6 48 24 48z"/></svg>';
const _appleSvg =
    '<svg viewBox="0 0 384 512"><path fill="#FFFFFF" d="M318.7 268.7c-.2-36.7 16.4-64.4 50-84.8-18.8-26.9-47.2-41.7-84.7-44.6-35.5-2.8-74.3 20.7-88.5 20.7-15 0-49.4-19.7-76.4-19.7C63.3 141.2 4 184.8 4 273.5q0 39.3 14.4 81.2c12.8 36.7 59 126.7 107.2 125.2 25.2-.6 43-17.9 75.8-17.9 31.8 0 48.3 17.9 76.4 17.9 48.6-.7 90.4-82.5 102.6-119.3-65.2-30.7-61.7-90-61.7-91.9zm-56.6-164.2c27.3-32.4 24.8-61.9 24-72.5-24.1 1.4-52 16.4-67.9 34.9-17.5 19.8-27.8 44.3-25.6 71.9 26.1 2 49.9-11.4 69.5-34.3z"/></svg>';
const _facebookSvg =
    '<svg viewBox="0 0 512 512"><path fill="#FFFFFF" d="M512 256C512 114.6 397.4 0 256 0S0 114.6 0 256C0 376 82.7 476.8 194.2 504.5V334.2H141.4V256h52.8V222.3c0-87.1 39.4-127.5 125-127.5c16.2 0 44.2 3.2 55.7 6.4V172c-6-.6-16.5-1-29.6-1c-42 0-58.2 15.9-58.2 55.2V256h83.6l-14.4 81.8H287V510.1C413.8 494.8 512 386.9 512 256h0z"/></svg>';

const _fbBlue = Color(0xFF1877F2);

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

InputDecoration authDeco(String label, IconData icon, {Widget? suffix}) =>
    InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: AppColors.muted),
      suffixIcon: suffix,
      filled: true,
      fillColor: AppColors.card,
      contentPadding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
      isDense: true,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.green, width: 1.6),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    );

/// A wide sign-in button (Apple black, Google white, Facebook blue...).
class AuthButton extends StatelessWidget {
  final String label;
  final Widget? lead;
  final Color bg, fg;
  final Color? border;
  final VoidCallback? onTap;
  final bool busy;
  const AuthButton({
    super.key,
    required this.label,
    this.lead,
    required this.bg,
    required this.fg,
    this.border,
    this.onTap,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: bg,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: busy ? null : onTap,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: border == null ? null : Border.all(color: border!),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: busy
                  ? SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: fg,
                      ),
                    )
                  : lead,
            ),
            Expanded(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: fg,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 24),
          ],
        ),
      ),
    ),
  );
}

/// The three sign-in buttons. Signs in, or opens the short form of a new
/// account; [onDone] runs once the student is in.
class SocialButtons extends StatefulWidget {
  final VoidCallback? onDone;
  final bool compact;
  const SocialButtons({super.key, this.onDone, this.compact = false});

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
    final items = [
      (
        'apple.com',
        'المتابعة مع Apple',
        SvgPicture.string(_appleSvg, width: 20, height: 20),
        Colors.black,
        Colors.white,
        null,
      ),
      (
        'google.com',
        'المتابعة مع Google',
        SvgPicture.string(_googleSvg, width: 20, height: 20),
        AppColors.card,
        AppColors.text,
        AppColors.border,
      ),
      (
        'facebook.com',
        'المتابعة مع Facebook',
        SvgPicture.string(_facebookSvg, width: 21, height: 21),
        _fbBlue,
        Colors.white,
        null,
      ),
    ];
    if (widget.compact) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final (id, label, logo, bg, _, border) in items)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Tooltip(
                message: label,
                child: Material(
                  color: bg,
                  shape: CircleBorder(
                    side: border == null
                        ? BorderSide.none
                        : BorderSide(color: border),
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _go(id),
                    child: SizedBox.square(
                      dimension: 50,
                      child: Center(
                        child: busy == id
                            ? SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: id == 'google.com'
                                      ? AppColors.green
                                      : Colors.white,
                                ),
                              )
                            : SizedBox.square(dimension: 24, child: logo),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return Column(
      children: [
        for (final (id, label, logo, bg, fg, border) in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AuthButton(
              label: label,
              lead: logo,
              bg: bg,
              fg: fg,
              border: border,
              busy: busy == id,
              onTap: () => _go(id),
            ),
          ),
      ],
    );
  }
}

Widget orLine(String t) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 10),
  child: Row(
    children: [
      const Expanded(child: Divider()),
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
      const Expanded(child: Divider()),
    ],
  ),
);

Widget _bubble(double d, double a) => Container(
  width: d,
  height: d,
  decoration: BoxDecoration(
    shape: BoxShape.circle,
    color: Colors.white.withValues(alpha: a),
  ),
);

/// The app's logo in a white rounded square.
Widget authLogo({double size = 92}) => Container(
  width: size,
  height: size,
  padding: EdgeInsets.all(size * .08),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(size * .3),
    boxShadow: const [
      BoxShadow(
        color: Color(0x33000000),
        blurRadius: 24,
        offset: Offset(0, 10),
      ),
    ],
  ),
  child: ClipRRect(
    borderRadius: BorderRadius.circular(size * .24),
    child: Image.asset('assets/images/logo.png', fit: BoxFit.cover),
  ),
);

// ---------------------------------------------------------------------------
// Welcome
// ---------------------------------------------------------------------------

class WelcomePage extends StatelessWidget {
  final VoidCallback? onGuest;
  const WelcomePage({super.key, this.onGuest});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    ButtonStyle big(bool filled) =>
        (filled
                ? FilledButton.styleFrom(backgroundColor: AppColors.green)
                : OutlinedButton.styleFrom(
                    foregroundColor: AppColors.green,
                    side: const BorderSide(color: AppColors.green, width: 1.3),
                  ))
            .copyWith(
              minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              textStyle: const WidgetStatePropertyAll(
                TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: FitScreen(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // the green top with the logo: takes the room that is left
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [Color(0xFF2A7A50), AppColors.greenDark],
                    ),
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(34),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      PositionedDirectional(
                        end: -60,
                        top: -50,
                        child: _bubble(180, .07),
                      ),
                      PositionedDirectional(
                        start: -40,
                        bottom: -70,
                        child: _bubble(150, .06),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(20, top + 18, 20, 22),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            authLogo(size: 76),
                            const SizedBox(height: 10),
                            const Text(
                              'أكاديمي',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                height: 1.1,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'منصتك الدراسية، كل اللي تحتاجه بمكان واحد',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .85),
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final (ic, t) in [
                                  (Icons.play_circle_rounded, 'محاضرات'),
                                  (Icons.quiz_rounded, 'امتحانات'),
                                  (Icons.emoji_events_rounded, 'جوائز'),
                                  (Icons.auto_awesome_rounded, 'معلم ذكي'),
                                ])
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: .14,
                                      ),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(ic, color: Colors.white, size: 13),
                                        const SizedBox(width: 4),
                                        Text(
                                          t,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(18, 16, 18, bottom + 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'ابدأ رحلتك الدراسية',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'سوّي حسابك بثواني، أو ادخل بحسابك القديم',
                      style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                    ),
                    const SizedBox(height: 10),
                    const SocialButtons(),
                    orLine('أو'),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const RegisterPage(),
                              ),
                            ),
                            style: big(true),
                            child: const Text('حساب جديد'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const LoginPage(),
                              ),
                            ),
                            style: big(false),
                            child: const Text('تسجيل الدخول'),
                          ),
                        ),
                      ],
                    ),
                    if (onGuest != null)
                      TextButton(
                        onPressed: onGuest,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.muted,
                        ),
                        child: const Text(
                          'تصفّح بدون حساب',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      )
                    else
                      const SizedBox(height: 10),
                    const _Terms(),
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

class _Terms extends StatelessWidget {
  const _Terms();

  @override
  Widget build(BuildContext context) {
    Widget link(String t, String page) => GestureDetector(
      onTap: () => openLink(context, '$legacySiteUrl$page', title: t),
      child: Text(
        t,
        style: const TextStyle(
          color: AppColors.green,
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        const Text(
          'بالمتابعة توافق على',
          style: TextStyle(color: AppColors.muted, fontSize: 11.5),
        ),
        link('شروط الاستخدام', 'terms.html'),
        const Text(
          'و',
          style: TextStyle(color: AppColors.muted, fontSize: 11.5),
        ),
        link('سياسة الخصوصية', 'privacy.html'),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Shared form bits
// ---------------------------------------------------------------------------

class _FormHead extends StatelessWidget {
  final String title, sub;
  const _FormHead(this.title, this.sub);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w900,
          height: 1.2,
        ),
      ),
      const SizedBox(height: 4),
      Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 13.5)),
    ],
  );
}

Widget authError(String? e) => e == null
    ? const SizedBox.shrink()
    : Container(
        margin: const EdgeInsets.only(top: 14),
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
                style: const TextStyle(color: AppColors.red, height: 1.5),
              ),
            ),
          ],
        ),
      );

Widget authSubmit(String label, bool busy, VoidCallback onTap) => SizedBox(
  height: 48,
  child: FilledButton(
    onPressed: busy ? null : onTap,
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.green,
      disabledBackgroundColor: AppColors.green.withValues(alpha: .6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: const TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 16,
        fontWeight: FontWeight.w900,
      ),
    ),
    child: busy
        ? const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: Colors.white,
            ),
          )
        : Text(label),
  ),
);

/// The governorate, chosen from a sheet.
class GovField extends StatelessWidget {
  final String value;
  final void Function(String) onPick;
  const GovField({super.key, required this.value, required this.onPick});

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () async {
      final v = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(c).height * .75,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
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
                          color: g == value ? AppColors.green : AppColors.chip,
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

// ---------------------------------------------------------------------------
// New account with an email
// ---------------------------------------------------------------------------

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  String gov = '';
  bool busy = false, hide = true, done = false;
  String? error;

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final name = filterBadWords(_name.text.trim()).clean;
    setState(() {
      busy = true;
      error = null;
    });
    final e = await Auth.instance.register(
      fullName: name,
      governorate: gov,
      phone: _phone.text,
      email: _email.text,
      password: _pass.text,
    );
    if (!mounted) return;
    setState(() {
      busy = false;
      error = e;
      done = e == null;
    });
  }

  void _toRoot() => Navigator.of(context).popUntil((r) => r.isFirst);

  @override
  Widget build(BuildContext context) {
    if (done) return _sent();
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.text,
        toolbarHeight: 48,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              const _FormHead('إنشاء حساب', 'خطوة وحدة وتصير ويانا'),
              const SizedBox(height: 14),
              SocialButtons(compact: true, onDone: _toRoot),
              orLine('أو بالبريد الإلكتروني'),
              TextField(
                controller: _name,
                textInputAction: TextInputAction.next,
                decoration: authDeco(
                  'الاسم الثلاثي',
                  Icons.person_outline_rounded,
                ),
              ),
              const SizedBox(height: 10),
              GovField(value: gov, onPick: (v) => setState(() => gov = v)),
              const SizedBox(height: 10),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                textInputAction: TextInputAction.next,
                decoration: authDeco(
                  'رقم الهاتف (07...)',
                  Icons.phone_iphone_rounded,
                ),
              ),
              const SizedBox(height: 10),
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
              const SizedBox(height: 10),
              TextField(
                controller: _pass,
                obscureText: hide,
                textDirection: TextDirection.ltr,
                onSubmitted: (_) => busy ? null : _submit(),
                decoration: authDeco(
                  'كلمة المرور (6 أحرف أو أكثر)',
                  Icons.lock_outline_rounded,
                  suffix: IconButton(
                    onPressed: () => setState(() => hide = !hide),
                    icon: Icon(
                      hide
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                    ),
                  ),
                ),
              ),
              authError(error),
              const SizedBox(height: 14),
              authSubmit('إنشاء الحساب', busy, _submit),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'عندك حساب؟',
                    style: TextStyle(color: AppColors.muted),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const LoginPage()),
                    ),
                    child: const Text(
                      'سجّل دخول',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              const _Terms(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sent() => Scaffold(
    backgroundColor: AppColors.bg,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: const BoxDecoration(
                    color: AppColors.greenLight,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.mark_email_unread_rounded,
                    color: AppColors.green,
                    size: 54,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'انعمل حسابك! بقت خطوة',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              Text(
                'دزّينا رابط تأكيد على ${_email.text.trim()}\nافتح بريدك (وشوف مجلد Spam) واضغط الرابط، بعدين سجّل دخول.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, height: 1.7),
              ),
              const SizedBox(height: 24),
              authSubmit(
                'سجّل دخول',
                false,
                () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                ),
              ),
            ],
          ),
        ),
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
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.text,
        toolbarHeight: 48,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: cardDecoration(radius: 22),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: AppColors.greenLight,
                      child: ClipOval(
                        child: SizedBox.square(
                          dimension: 56,
                          child: p.photo.startsWith('https://')
                              ? NetImage(p.photo)
                              : const Icon(
                                  Icons.person_rounded,
                                  color: AppColors.green,
                                  size: 30,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name.isEmpty ? 'أهلاً بيك' : 'أهلاً ${p.name}',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          if (p.email.isNotEmpty)
                            Text(
                              p.email,
                              textDirection: TextDirection.ltr,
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
              const SizedBox(height: 20),
              const _FormHead(
                'كمّل بياناتك',
                'مرة وحدة بس، حتى نرتب حسابك ونطلعك بالمتقدمين',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _name,
                decoration: authDeco(
                  'الاسم الثلاثي',
                  Icons.person_outline_rounded,
                ),
              ),
              const SizedBox(height: 10),
              GovField(value: gov, onPick: (v) => setState(() => gov = v)),
              const SizedBox(height: 10),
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
              const SizedBox(height: 14),
              authSubmit('إنشاء الحساب', busy, _submit),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                child: const Text('إلغاء'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
