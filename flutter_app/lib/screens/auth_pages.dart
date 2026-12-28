import 'package:flutter/foundation.dart' show kIsWeb;

import 'intro_page.dart';
import 'legal_page.dart';

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/stages.dart';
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

const _facebookWhite =
    '<svg viewBox="0 0 512 512"><path fill="#FFFFFF" d="M512 256C512 114.6 397.4 0 256 0S0 114.6 0 256C0 376 82.7 476.8 194.2 504.5V334.2H141.4V256h52.8V222.3c0-87.1 39.4-127.5 125-127.5c16.2 0 44.2 3.2 55.7 6.4V172c-6-.6-16.5-1-29.6-1c-42 0-58.2 15.9-58.2 55.2V256h83.6l-14.4 81.8H287V510.1C413.8 494.8 512 386.9 512 256h0z"/></svg>';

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
  /// Whether the first-run introduction was seen (null: still reading).
  bool? _introSeen;

  @override
  void initState() {
    super.initState();
    IntroSeen.get().then((v) {
      if (mounted) setState(() => _introSeen = v);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Auth.instance,
    builder: (context, _) {
      final a = Auth.instance;
      if (!a.ready || (!a.signedIn && _introSeen == null)) {
        return const Scaffold(backgroundColor: AppColors.bg);
      }
      if (a.signedIn || StartGate.guest) return widget.child;
      if (_introSeen == false) {
        return IntroPage(onDone: () => setState(() => _introSeen = true));
      }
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
    prefixIcon: AkIcon(icon, color: AppColors.muted, size: 20),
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
  final bool busy, light, trailingIcon;
  final IconData? icon;
  const _Btn(
    this.label,
    this.onTap, {
    this.busy = false,
    this.light = false,
    this.icon,
    this.trailingIcon = false,
    this.height = 52,
  });
  final double height;

  @override
  Widget build(BuildContext context) => Material(
    color: light ? Colors.transparent : AppColors.green,
    elevation: light ? 0 : 3,
    shadowColor: AppColors.green.withValues(alpha: .5),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: light
          ? const BorderSide(color: AppColors.green, width: 1.3)
          : BorderSide.none,
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: busy ? null : onTap,
      child: SizedBox(
        height: height,
        child: Center(
          child: busy
              ? SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: light ? AppColors.green : Colors.white,
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null && !trailingIcon) ...[
                      AkIcon(
                        icon,
                        size: 21,
                        color: light ? AppColors.green : Colors.white,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: light ? AppColors.green : Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (icon != null && trailingIcon) ...[
                      const SizedBox(width: 10),
                      AkIcon(
                        icon,
                        size: 16,
                        color: light ? AppColors.green : Colors.white,
                      ),
                    ],
                  ],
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

  /// One wide button per line (Apple black, Google white, Facebook blue)
  /// instead of three small ones side by side.
  final bool full;
  final double height, gap;
  const SocialButtons({
    super.key,
    this.onDone,
    this.full = false,
    this.height = 50,
    this.gap = 10,
  });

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
    if (r.error != null) {
      if (r.error!.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            content: Text(
              provider == 'google.com' && !kIsWeb
                  ? 'ما كمل الدخول بـ Google. إذا ما طلعتلك نافذة اختيار الحساب، دخول Google بعده يحتاج تفعيل للتطبيق بإعدادات Firebase، استخدم البريد هسه'
                  : 'انلغى الدخول، تكدر تحاول مرة ثانية',
            ),
          ),
        );
      } else {
        await showAuthProblem(context, r.error!);
      }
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
    if (widget.full) return _full();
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

  Widget _full() {
    const wa = '#FFFFFF';
    final items = [
      (
        'apple.com',
        'Apple',
        _appleSvg.replaceFirst('#000000', wa),
        Colors.black,
        Colors.white,
      ),
      ('google.com', 'Google', _googleSvg, Colors.white, AppColors.text),
      (
        'facebook.com',
        'Facebook',
        _facebookWhite,
        const Color(0xFF1877F2),
        Colors.white,
      ),
    ];
    return Column(
      children: [
        for (final (i, (id, name, svg, bg, fg)) in items.indexed) ...[
          if (i > 0) SizedBox(height: widget.gap),
          Material(
            color: bg,
            elevation: 2,
            shadowColor: const Color(0x33000000),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _go(id),
              child: SizedBox(
                height: widget.height,
                child: Row(
                  children: [
                    const SizedBox(width: 16),
                    SizedBox.square(
                      dimension: 24,
                      child: busy == id
                          ? CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: fg == Colors.white
                                  ? Colors.white
                                  : AppColors.green,
                            )
                          : SvgPicture.string(svg),
                    ),
                    Expanded(
                      child: Text(
                        'المتابعة مع $name',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: fg,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 40),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A problem the student must see: a clear box in the middle of the
/// screen, not a line that slips by. The one-account-per-device rule gets
/// its own title and a way to sign in instead.
Future<void> showAuthProblem(
  BuildContext context,
  String msg, {
  VoidCallback? onSignIn,
}) {
  final device = Auth.isDeviceLimit(msg);
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      icon: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: device ? AppColors.copperLight : AppColors.alertBg,
        ),
        child: Icon(
          device ? Icons.phonelink_lock_rounded : Icons.error_outline_rounded,
          color: device ? AppColors.copper : AppColors.red,
          size: 32,
        ),
      ),
      title: Text(
        device ? 'ما يصير تسوي حساب ثاني' : 'ما كملت العملية',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              msg,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, height: 1.6),
            ),
            if (device) const DeviceIdBox(),
          ],
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        if (device)
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.green),
            onPressed: () {
              Navigator.pop(c);
              if (onSignIn != null) {
                onSignIn();
              } else {
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const AuthPage()));
              }
            },
            child: const Text('أدخل بحسابي'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('تمام'),
        ),
      ],
    ),
  );
}

/// This phone's id with a copy button: the student sends it to the
/// platform, and the admin panel ("فك ربط جهاز برقمه") frees the phone.
class DeviceIdBox extends StatelessWidget {
  const DeviceIdBox({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: Auth.instance.deviceId(),
      builder: (context, snap) {
        final id = snap.data ?? '';
        return Container(
          key: const ValueKey('device-id-box'),
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              const Text(
                'رقم جهازك',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              const SizedBox(height: 6),
              SelectableText(
                id.isEmpty ? '...' : id,
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 14,
                  letterSpacing: .5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.green,
                    side: const BorderSide(color: AppColors.green),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: id.isEmpty
                      ? null
                      : () async {
                          await Clipboard.setData(ClipboardData(text: id));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'انسخ رقم الجهاز، دزه لإدارة المنصة حتى يفكون الربط',
                              ),
                            ),
                          );
                        },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('نسخ رقم الجهاز'),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'انسخه ودزه لإدارة المنصة، يفكون ربط جهازك وتكدر تسوي حساب جديد',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        );
      },
    );
  }
}

Widget orLine(String t, {double vertical = 14}) => Padding(
  padding: EdgeInsets.symmetric(vertical: vertical),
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

/// The app's logo in a white rounded tile.
Widget authLogo({double size = 92}) => Container(
  width: size,
  height: size,
  padding: EdgeInsets.all(size * .08),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(size * .26),
    boxShadow: const [
      BoxShadow(color: Color(0x40000000), blurRadius: 22, offset: Offset(0, 8)),
    ],
  ),
  child: Container(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      image: DecorationImage(
        image: AssetImage('assets/images/logo.png'),
        fit: BoxFit.cover,
      ),
    ),
  ),
);

const _heroDark = Color(0xFF0E3D25);
const _heroMid = Color(0xFF1C6B40);
const _gold = Color(0xFFD9B26A);

/// The cream wave at the bottom of the green top, with a gold line on it.
class _WavePainter extends CustomPainter {
  final double depth;
  const _WavePainter(this.depth);

  Path _curve(Size s, double lift) {
    final h = s.height;
    return Path()
      ..moveTo(0, h - depth * .12 - lift)
      ..cubicTo(
        s.width * .28,
        h - depth * .95 - lift,
        s.width * .62,
        h - depth * .78 - lift,
        s.width,
        h - depth * 1.05 - lift,
      );
  }

  @override
  void paint(Canvas canvas, Size s) {
    final gold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..shader = const LinearGradient(
        colors: [Color(0x00D9B26A), _gold, Color(0xFFF3DDAE)],
        stops: [0, .55, 1],
      ).createShader(Offset.zero & s);
    canvas.drawPath(_curve(s, 7), gold);
    final fill = _curve(s, 0)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..color = AppColors.bg
        ..maskFilter = null,
    );
  }

  @override
  bool shouldRepaint(_WavePainter o) => o.depth != depth;
}

/// The green top: gradient, a few soft shapes, the wave at the bottom.
class _GreenTop extends StatelessWidget {
  final Widget child;
  final double wave;
  const _GreenTop({required this.child, this.wave = 96});

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.hardEdge,
    alignment: Alignment.center,
    children: [
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        bottom: 2,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_heroMid, _heroDark],
            ),
          ),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              // a big soft arc on the left and books on the right
              PositionedDirectional(
                end: -120,
                top: -60,
                child: Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .07),
                      width: 26,
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                start: -18,
                top: 30,
                child: AkIcon(
                  Icons.local_library_rounded,
                  size: 150,
                  color: Colors.white.withValues(alpha: .05),
                ),
              ),
              PositionedDirectional(
                start: 30,
                bottom: wave + 10,
                child: Icon(
                  Icons.menu_book_rounded,
                  size: 70,
                  color: Colors.white.withValues(alpha: .05),
                ),
              ),
            ],
          ),
        ),
      ),
      Positioned.fill(
        child: IgnorePointer(child: CustomPaint(painter: _WavePainter(wave))),
      ),
      Padding(
        padding: EdgeInsets.only(bottom: wave * 1.2),
        child: child,
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Welcome
// ---------------------------------------------------------------------------

class WelcomePage extends StatefulWidget {
  final VoidCallback? onGuest;
  const WelcomePage({super.key, this.onGuest});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  bool register = false;

  bool checking = false;

  Future<void> _open(bool reg) async {
    if (reg) {
      // one account per device: say so now, before any form
      if (checking) return;
      setState(() => checking = true);
      String? no;
      try {
        no = await Auth.instance.canOpenNewAccount();
      } catch (_) {}
      if (!mounted) return;
      setState(() => checking = false);
      if (no != null) {
        await showAuthProblem(
          context,
          no,
          onSignIn: () => setState(() => register = false),
        );
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => AuthPage(register: reg)));
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    // every size follows the room there is, so it all fits with no scroll
    final avail = MediaQuery.sizeOf(context).height - pad.top - pad.bottom;
    final k = (avail / 860).clamp(.6, 1.0);
    double z(double v) => v * k;
    // a very small phone: the feature chips and one line of text step aside
    final tiny = k < .78;
    final white = Colors.white.withValues(alpha: .88);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppColors.bg,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: FitScreen(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _GreenTop(
                  wave: z(78),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(14, pad.top + z(10), 14, 0),
                    child: Column(
                      children: [
                        if (widget.onGuest != null)
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: _GuestPill(onTap: widget.onGuest!),
                          ),
                        Transform.translate(
                          offset: Offset(
                            0,
                            widget.onGuest != null ? -z(14) : 0,
                          ),
                          child: authLogo(size: z(86)),
                        ),
                        Text(
                          'أكاديمي',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: z(34),
                            fontWeight: FontWeight.w900,
                            height: 1.2,
                          ),
                        ),
                        Text(
                          'منصتك الدراسية، كل اللي تحتاجه بمكان واحد',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: white, fontSize: z(14)),
                        ),
                        if (!tiny) SizedBox(height: z(12)),
                        if (!tiny)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final (i, (ic, t)) in const [
                                (Icons.play_circle_rounded, 'محاضرات'),
                                (Icons.menu_book_rounded, 'امتحانات'),
                                (Icons.emoji_events_rounded, 'جوائز'),
                                (Icons.auto_awesome_rounded, 'معلم ذكي'),
                              ].indexed) ...[
                                if (i > 0) const SizedBox(width: 6),
                                Flexible(
                                  child: Container(
                                    height: z(32),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: .1),
                                      borderRadius: BorderRadius.circular(30),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: .35,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        AkIcon(
                                          ic,
                                          color: Colors.white,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              t,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 0, 20, pad.bottom + 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'ابدأ رحلتك الدراسية',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: z(23),
                            fontWeight: FontWeight.w900,
                            color: AppColors.text,
                            height: 1.2,
                          ),
                        ),
                        SizedBox(height: z(5)),
                        Center(
                          child: Container(
                            width: 36,
                            height: 3.5,
                            decoration: BoxDecoration(
                              color: AppColors.green,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                        SizedBox(height: z(5)),
                        if (!tiny)
                          Text(
                            register
                                ? 'سوّي حسابك بثواني وابدأ تدرس ويانا'
                                : 'سوّي حسابك بثواني، أو ادخل بحسابك القديم',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: z(13.5),
                            ),
                          ),
                        SizedBox(height: z(12)),
                        _ModeSwitch(
                          register: register,
                          height: z(48),
                          onPick: (r) => setState(() => register = r),
                        ),
                        SizedBox(height: z(12)),
                        SocialButtons(full: true, height: z(48), gap: z(9)),
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: z(8)),
                          child: orLine('أو', vertical: 0),
                        ),
                        _Btn(
                          register
                              ? 'التسجيل بواسطة البريد الإلكتروني'
                              : 'الدخول بواسطة البريد الإلكتروني',
                          () => _open(register),
                          light: true,
                          busy: checking,
                          height: z(48),
                          icon: Icons.mail_outline_rounded,
                        ),
                        SizedBox(height: z(12)),
                        _Btn(
                          register ? 'إنشاء حساب جديد' : 'تسجيل الدخول',
                          () => _open(register),
                          busy: checking,
                          height: z(50),
                          icon: Icons.arrow_forward_ios_rounded,
                          trailingIcon: true,
                        ),
                        SizedBox(height: z(10)),
                        const _Terms(),
                        const SizedBox(height: 2),
                        Text(
                          'الإصدار $appVersion',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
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

/// "Look around first", a small glass pill on the green.
class _GuestPill extends StatelessWidget {
  final VoidCallback onTap;
  const _GuestPill({required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: .12),
    shape: StadiumBorder(
      side: BorderSide(color: Colors.white.withValues(alpha: .25)),
    ),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: const Padding(
        padding: EdgeInsets.fromLTRB(12, 7, 10, 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'تصفّح بدون حساب',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(width: 3),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 11,
              color: Colors.white,
            ),
          ],
        ),
      ),
    ),
  );
}

/// تسجيل الدخول / تسجيل حساب جديد, with icons; the chosen side is green.
class _ModeSwitch extends StatelessWidget {
  final bool register;
  final double height;
  final void Function(bool) onPick;
  const _ModeSwitch({
    required this.register,
    required this.onPick,
    this.height = 50,
  });

  @override
  Widget build(BuildContext context) {
    Widget side(String t, IconData ic, bool r) {
      final on = r == register;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: () => onPick(r),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AkIcon(ic, size: 19, color: on ? Colors.white : AppColors.green),
              const SizedBox(width: 7),
              Flexible(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: on ? Colors.white : AppColors.text,
                  ),
                  child: Text(t, maxLines: 1, softWrap: false),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border, width: 1.2),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: register
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: .5,
              heightFactor: 1,
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_heroMid, AppColors.green],
                  ),
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.green.withValues(alpha: .3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Row(
              children: [
                side('تسجيل الدخول', Icons.login_rounded, false),
                side('تسجيل حساب جديد', Icons.person_add_alt_1_outlined, true),
              ],
            ),
          ),
        ],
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
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => LegalPage(privacy: page == 'privacy.html'),
        ),
      ),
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
// The page frame: the green top with the wave, then the form on cream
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
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppColors.bg,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: pad.bottom + 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _GreenTop(
                wave: short ? 30 : 60,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, pad.top + 8, 16, 0),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 44,
                        child: Row(
                          children: [
                            if (canPop)
                              Material(
                                color: Colors.white.withValues(alpha: .14),
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => Navigator.of(context).maybePop(),
                                  child: const SizedBox.square(
                                    dimension: 42,
                                    child: Icon(
                                      Icons.arrow_back_rounded,
                                      color: Colors.white,
                                      size: 21,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(0, -18),
                        child: Column(
                          children: [
                            // a short phone: no logo, the title is enough
                            if (!short) ...[
                              badge ?? authLogo(size: 68),
                              const SizedBox(height: 8),
                            ],
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 220),
                              child: Column(
                                key: ValueKey(title),
                                children: [
                                  Text(
                                    title,
                                    style: TextStyle(
                                      fontSize: short ? 23 : 26,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                      height: 1.2,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    sub,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: .85,
                                      ),
                                      fontSize: 13.5,
                                    ),
                                  ),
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
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: child,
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

/// The school year, from سادس ابتدائي to سادس إعدادي, picked from a sheet
/// grouped by school (ابتدائية، متوسطة، إعدادية).
class GradeField extends StatelessWidget {
  final String value;
  final void Function(String) onPick;
  const GradeField({super.key, required this.value, required this.onPick});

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
              maxHeight: MediaQuery.sizeOf(c).height * .8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'اختر مرحلتك الدراسية',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                    children: [
                      for (final grp in stageGroups) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 12, bottom: 8),
                          child: Row(
                            children: [
                              Container(
                                width: 4,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: AppColors.copper,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'المرحلة $grp',
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        GridView.count(
                          crossAxisCount: 2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 3.4,
                          children: [
                            for (final st in stages.where(
                              (x) => x.group == grp,
                            ))
                              Material(
                                color: st.id == value
                                    ? AppColors.green
                                    : _field,
                                borderRadius: BorderRadius.circular(14),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => Navigator.pop(c, st.id),
                                  child: Center(
                                    child: FullText(
                                      st.label,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: st.id == value
                                            ? Colors.white
                                            : AppColors.text,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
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
        'المرحلة الدراسية',
        Icons.school_outlined,
        suffix: const Icon(Icons.keyboard_arrow_down_rounded),
      ),
      isEmpty: value.isEmpty,
      child: Text(
        value.isEmpty ? '' : gradeLabel(value),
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
  String gov = '', grade = '';
  int step = 0;
  bool done = false;

  bool busy = false, hide = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _newPass.addListener(() => setState(() {}));
    if (register) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkDevice());
    }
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
    if (r) _checkDevice();
  }

  /// One account per device: tell the student at once, not after the form.
  Future<void> _checkDevice() async {
    final no = await Auth.instance.canOpenNewAccount();
    if (no == null || !mounted || !register) return;
    await showAuthProblem(context, no, onSignIn: () => _pick(false));
  }

  Future<void> _signIn() async {
    setState(() {
      busy = true;
      error = null;
    });
    var err = await Auth.instance.signIn(_id.text, _pass.text);
    if (!mounted) return;
    // an account without a name: its details first, then it is signed in
    if (err == Auth.needProfile && Auth.instance.pendingProfile != null) {
      setState(() => busy = false);
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) =>
              SocialProfilePage(pending: Auth.instance.pendingProfile!),
        ),
      );
      if (!mounted) return;
      Auth.instance.pendingProfile = null;
      if (ok != true) return;
      err = null;
    }
    final device = err != null && Auth.isDeviceLimit(err);
    setState(() {
      busy = false;
      error = device ? null : err;
    });
    if (device) {
      await showAuthProblem(context, err);
      return;
    }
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
    } else if (grade.isEmpty) {
      e = 'اختر مرحلتك الدراسية';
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
      grade: grade,
      phone: _phone.text,
      email: _email.text,
      password: _newPass.text,
    );
    if (!mounted) return;
    final device = e != null && Auth.isDeviceLimit(e);
    setState(() {
      busy = false;
      error = device ? null : e;
      done = e == null;
    });
    if (device) await showAuthProblem(context, e, onSignIn: () => _pick(false));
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
        GradeField(value: grade, onPick: (v) => setState(() => grade = v)),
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
      child: const AkIcon(
        Icons.check_rounded,
        color: AppColors.green,
        size: 32,
      ),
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
  String gov = '', grade = '';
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
      grade: grade,
      phone: _phone.text,
    );
    if (!mounted) return;
    final device = e != null && Auth.isDeviceLimit(e);
    setState(() {
      busy = false;
      error = device ? null : e;
    });
    if (device) {
      await showAuthProblem(context, e);
      if (mounted) Navigator.of(context).pop(false);
      return;
    }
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
                  child: AkIcon(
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
            GradeField(value: grade, onPick: (v) => setState(() => grade = v)),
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
