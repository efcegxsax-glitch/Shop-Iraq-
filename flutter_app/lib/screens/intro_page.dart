import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../widgets/common.dart';

// The first-run introduction: three short pages before the welcome screen,
// shown once on a phone that has never signed in. Each page is one idea,
// three pictures from the app and two lines of text.

const _dark = Color(0xFF0E3D25);
const _mid = Color(0xFF1C6B40);
const _gold = Color(0xFFE9C987);

/// Whether the introduction was already shown on this phone.
class IntroSeen {
  static const key = 'ak/intro';
  static Future<bool> get() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(key) ?? false;
    } catch (_) {
      return true; // storage broken: never block the app on it
    }
  }

  static Future<void> set() async {
    try {
      await (await SharedPreferences.getInstance()).setBool(key, true);
    } catch (_) {}
  }
}

class IntroSlide {
  final List<AkArt> art;
  final String title, text;
  const IntroSlide(this.art, this.title, this.text);
}

const introSlides = [
  IntroSlide(
    [AkArt.train, AkArt.lightUp, AkArt.baghdadRain],
    'ادرس بتركيز، وكل دقيقة تنحسبلك',
    '15 مؤقت دراسة، تجمع بيها نقاط وتصعد بترتيب طلاب العراق',
  ),
  IntroSlide(
    [AkArt.tutor, AkArt.summary, AkArt.quiz],
    'معلمك الذكي بجيبك',
    'اسأله أي سؤال، يلخصلك الدرس، ويسويلك امتحان من ملزمتك',
  ),
  IntroSlide(
    [AkArt.exams, AkArt.results, AkArt.gift],
    'كل دراستك بمكان واحد',
    'الامتحانات، النتائج، أخبار الوزارة، وهدايا وجوائز كل يوم',
  ),
];

class IntroPage extends StatefulWidget {
  final VoidCallback onDone;
  const IntroPage({super.key, required this.onDone});

  @override
  State<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<IntroPage> {
  final _pc = PageController();
  double _page = 0;

  @override
  void initState() {
    super.initState();
    _pc.addListener(() => setState(() => _page = _pc.page ?? 0));
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _done() {
    IntroSeen.set();
    widget.onDone();
  }

  void _next() {
    final i = _page.round();
    if (i >= introSlides.length - 1) return _done();
    _pc.animateToPage(
      i + 1,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    final k = ((size.height - pad.top - pad.bottom) / 820).clamp(.62, 1.0);
    final last = _page.round() == introSlides.length - 1;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppColors.bg,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        key: const Key('intro'),
        backgroundColor: AppColors.bg,
        body: Column(
          children: [
            // the green top with the pictures, moving with the swipe
            Expanded(
              flex: 11,
              child: ClipPath(
                clipper: _Wave(),
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [_mid, _dark],
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -90 + _page * 30,
                        top: -70,
                        child: _ring(260, .07),
                      ),
                      Positioned(
                        left: -60 - _page * 30,
                        bottom: 10,
                        child: _ring(190, .06),
                      ),
                      PageView.builder(
                        controller: _pc,
                        itemCount: introSlides.length,
                        itemBuilder: (_, i) => _Art(
                          slide: introSlides[i],
                          shift: (_page - i).clamp(-1.0, 1.0),
                          k: k,
                        ),
                      ),
                      PositionedDirectional(
                        top: pad.top + 8,
                        end: 10,
                        child: AnimatedOpacity(
                          opacity: last ? 0 : 1,
                          duration: const Duration(milliseconds: 200),
                          child: TextButton(
                            key: const Key('intro-skip'),
                            onPressed: last ? null : _done,
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                            ),
                            child: const Text(
                              'تخطي',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // the words and the buttons
            Expanded(
              flex: 6,
              child: Padding(
                padding: EdgeInsets.fromLTRB(26, 6, 26, pad.bottom + 18),
                child: Column(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          for (final (i, s) in introSlides.indexed)
                            _Words(
                              slide: s,
                              t: (1 - (_page - i).abs()).clamp(0.0, 1.0),
                              k: k,
                            ),
                        ],
                      ),
                    ),
                    _Dots(page: _page),
                    SizedBox(height: 18 * k),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton(
                        key: const Key('intro-next'),
                        onPressed: _next,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.green,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          textStyle: const TextStyle(
                            fontFamily: 'Tajawal',
                            fontWeight: FontWeight.w900,
                            fontSize: 17,
                          ),
                        ),
                        child: Text(last ? 'يلا نبدي' : 'التالي'),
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

  Widget _ring(double s, double a) => Container(
    width: s,
    height: s,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white.withValues(alpha: a), width: 26),
    ),
  );
}

/// Three pictures: a big one in the middle, two smaller ones behind it,
/// each sliding at its own speed with the swipe.
class _Art extends StatelessWidget {
  final IntroSlide slide;
  final double shift, k;
  const _Art({required this.slide, required this.shift, required this.k});

  @override
  Widget build(BuildContext context) {
    Widget tile(AkArt a, double s, double r) => Container(
      width: s,
      height: s,
      padding: EdgeInsets.all(s * .16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(s * .28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 26,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Image.asset(a.asset, fit: BoxFit.contain),
    ).rotated(r);
    final big = 150 * k, small = 96 * k;
    return LayoutBuilder(
      builder: (_, c) {
        final cx = c.maxWidth / 2, cy = c.maxHeight / 2 + 14 * k;
        Widget at(double dx, double dy, double speed, Widget w, double s) =>
            Positioned(
              left: cx + dx - s / 2 - shift * c.maxWidth * speed,
              top: cy + dy - s / 2,
              child: w,
            );
        return Stack(
          children: [
            at(-110 * k, -78 * k, .25, tile(slide.art[1], small, -.12), small),
            at(112 * k, 70 * k, .4, tile(slide.art[2], small, .12), small),
            at(0, 0, 0, _Glow(size: big * 1.9), big * 1.9),
            at(0, 0, .1, tile(slide.art[0], big, 0), big),
          ],
        );
      },
    );
  }
}

extension on Widget {
  Widget rotated(double r) =>
      r == 0 ? this : Transform.rotate(angle: r, child: this);
}

class _Glow extends StatelessWidget {
  final double size;
  const _Glow({required this.size});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        colors: [_gold.withValues(alpha: .28), _gold.withValues(alpha: 0)],
      ),
    ),
  );
}

class _Words extends StatelessWidget {
  final IntroSlide slide;
  final double t, k;
  const _Words({required this.slide, required this.t, required this.k});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: t < .5,
    child: Opacity(
      opacity: Curves.easeOut.transform(t),
      child: Transform.translate(
        offset: Offset(0, (1 - t) * 18),
        child: Align(
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 10 * k),
              Text(
                slide.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.text,
                  fontSize: 26 * math.max(k, .8),
                  fontWeight: FontWeight.w900,
                  height: 1.3,
                ),
              ),
              SizedBox(height: 12 * k),
              Text(
                slide.text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 16.5 * math.max(k, .85),
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Dots extends StatelessWidget {
  final double page;
  const _Dots({required this.page});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < introSlides.length; i++)
        Builder(
          builder: (_) {
            final on = (1 - (page - i).abs()).clamp(0.0, 1.0);
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: 8 + 20 * on,
              height: 8,
              decoration: BoxDecoration(
                color: Color.lerp(AppColors.border, AppColors.green, on),
                borderRadius: BorderRadius.circular(8),
              ),
            );
          },
        ),
    ],
  );
}

class _Wave extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..lineTo(0, s.height - 40)
    ..quadraticBezierTo(s.width * .25, s.height, s.width * .5, s.height - 22)
    ..quadraticBezierTo(s.width * .78, s.height - 46, s.width, s.height - 14)
    ..lineTo(s.width, 0)
    ..close();
  @override
  bool shouldReclip(_) => false;
}
