import 'dart:async';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/auth.dart';
import '../data/models.dart' show arabicNumber;
import '../data/vault.dart';
import '../widgets/common.dart';
import '../widgets/gold_seal.dart';
import '../widgets/premium_promo.dart' show premGold, premInk;
import 'gems_page.dart' show PremiumPage;

/// خزنة Premium: the strip of prizes runs and stops under the gold line on
/// what the Worker drew (lib/data/vault.dart).
const _ink = Color(0xFF3B2A06);
const _felt = RadialGradient(
  center: Alignment(0, -.2),
  radius: 1.1,
  colors: [Color(0xFF1F6B43), Color(0xFF0F3A24), Color(0xFF071A10)],
  stops: [0, .55, 1],
);

String _count(int n, String one, String two, String few, String many) => n == 1
    ? one
    : n == 2
    ? two
    : (n >= 3 && n <= 10 ? '$n $few' : '$n $many');

/// 1 بطاقة, بطاقتين, 3 بطاقات, 11 بطاقة.
String vaultTickets(int n) =>
    n == 0 ? 'ولا بطاقة' : _count(n, 'بطاقة', 'بطاقتين', 'بطاقات', 'بطاقة');
String _hours(int n) => _count(n, 'ساعة', 'ساعتين', 'ساعات', 'ساعة');
String _times(int n) => _count(n, 'مرة', 'مرتين', 'مرات', 'مرة');

/// A prize's photo: the panel's upload, else the app's own.
class VaultPhoto extends StatelessWidget {
  const VaultPhoto({
    super.key,
    required this.id,
    required this.a,
    this.size = 80,
  });
  final String id, a;
  final double size;

  @override
  Widget build(BuildContext context) {
    final b = Vault.instance.imgs[id];
    final img = b != null
        ? Image.memory(
            b,
            width: size,
            height: size,
            fit: BoxFit.contain,
            gaplessPlayback: true,
          )
        : Image.asset(
            'assets/vault/$a.webp',
            width: size,
            height: size,
            fit: BoxFit.contain,
          );
    return SizedBox(width: size, height: size, child: img);
  }
}

class VaultPage extends StatefulWidget {
  const VaultPage({super.key, this.loadOnOpen = true});
  final bool loadOnOpen;

  @override
  State<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends State<VaultPage> with TickerProviderStateMixin {
  final _strip = GlobalKey<VaultStripState>();
  late final AnimationController _bulbs = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.loadOnOpen) unawaited(Vault.instance.load());
  }

  @override
  void dispose() {
    _bulbs.dispose();
    super.dispose();
  }

  void _note(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t, textAlign: TextAlign.right)));
  }

  Future<void> _open() async {
    final v = Vault.instance;
    if (_busy) return;
    if (!v.canOpen) {
      if (v.wk > 0 && v.used >= v.wk) {
        _note('فتحت الخزنة ${_times(v.wk)} هالأسبوع، ترجع تنفتح يوم السبت');
      } else {
        _note('تحتاج ${vaultTickets(v.cost)} حتى تفتح الخزنة');
      }
      return;
    }
    setState(() => _busy = true);
    HapticFeedback.mediumImpact();
    _bulbs.duration = const Duration(milliseconds: 400);
    _bulbs.repeat();
    final (w, why) = await v.open();
    if (!mounted) return;
    if (w == null) {
      _bulbs.duration = const Duration(seconds: 2);
      _bulbs.repeat();
      setState(() => _busy = false);
      _note(switch (why) {
        'tickets' => 'تحتاج ${vaultTickets(v.cost)} حتى تفتح الخزنة',
        'week' => 'فتحت الخزنة ${_times(v.wk)} هالأسبوع، ترجع تنفتح يوم السبت',
        'prem' => 'الخزنة للمشتركين بـ Premium',
        'off' => 'الخزنة مسكّرة هسه',
        'busy' => 'لحظة، جرّب بعد شوية',
        _ => 'ما انفتحت، تأكد من الإنترنت وجرّب مرة ثانية',
      });
      return;
    }
    await _strip.currentState?.spin(v.prizeOf(w));
    if (!mounted) return;
    _bulbs.duration = const Duration(seconds: 2);
    _bulbs.repeat();
    HapticFeedback.heavyImpact();
    var claimed = w.c;
    if (w.isPts) claimed = await v.claim(w);
    if (!mounted) return;
    setState(() => _busy = false);
    await showVaultWin(context, w, claimed: claimed);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Vault.instance,
          builder: (context, _) {
            final v = Vault.instance;
            final locked = !v.signedIn || !v.premium;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                _header(context),
                const SizedBox(height: 10),
                if (!locked) ...[_premStrip(), const SizedBox(height: 12)],
                _stage(v, locked),
                const SizedBox(height: 14),
                if (locked)
                  _lockedButtons(context)
                else ...[
                  _DayCard(v: v),
                  const SizedBox(height: 12),
                  _TicketsCard(v: v),
                  if (v.opens.any((o) => !o.isPts)) ...[
                    const SizedBox(height: 18),
                    _MyPrizes(v: v),
                  ],
                ],
                const SizedBox(height: 18),
                _PrizeList(v: v),
                if (v.winners.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  _Winners(v: v),
                ],
                const SizedBox(height: 16),
                _fair(),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _header(BuildContext context) => Row(
    children: [
      _RoundBtn(
        icon: Icons.arrow_forward_rounded,
        label: 'رجوع',
        onTap: () => Navigator.maybePop(context),
      ),
      const Expanded(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                'خزنة Premium',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
            SizedBox(width: 6),
            GoldSeal(size: 20),
          ],
        ),
      ),
      const SizedBox(width: 42),
    ],
  );

  Widget _premStrip() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      gradient: premGold,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Image.asset('assets/icons/premium.webp', width: 24, height: 24),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'خاص بمشتركي Premium',
            style: TextStyle(
              color: premInk,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _stage(Vault v, bool locked) {
    final stage = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: _felt,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0x73F6C957), width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66071A10),
            blurRadius: 30,
            offset: Offset(0, 16),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 16),
      child: Column(
        children: [
          _BulbRow(a: _bulbs),
          const SizedBox(height: 8),
          const Text(
            'PREMIUM VAULT',
            style: TextStyle(
              color: Color(0xFFF6D27A),
              fontSize: 12,
              letterSpacing: 2,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Text(
            'خزنة الحظ',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: VaultStrip(key: _strip),
          ),
          const SizedBox(height: 12),
          const _RarityRow(),
          if (!locked) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: _OpenButton(v: v, busy: _busy, onTap: _open),
            ),
          ],
          const SizedBox(height: 12),
          _BulbRow(a: _bulbs, shift: 1),
        ],
      ),
    );
    if (!locked) return stage;
    return Stack(
      alignment: Alignment.center,
      children: [
        ColorFiltered(
          colorFilter: const ColorFilter.matrix([
            .45,
            .35,
            .1,
            0,
            -20,
            .2,
            .55,
            .1,
            0,
            -20,
            .2,
            .35,
            .3,
            0,
            -20,
            0,
            0,
            0,
            1,
            0,
          ]),
          child: stage,
        ),
        Container(
          width: 290,
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          decoration: BoxDecoration(
            color: const Color(0xF5FFFFFF),
            borderRadius: BorderRadius.circular(26),
            boxShadow: const [
              BoxShadow(
                color: Color(0x55000000),
                blurRadius: 30,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: premGold,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(Icons.lock_rounded, color: _ink, size: 32),
              ),
              const SizedBox(height: 10),
              const Text(
                'الخزنة للمشتركين بس',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'اشترك بـ Premium، وكل يوم تدرس بيه ${_hours(v.hrs)} تاخذ بطاقة. '
                'بـ ${vaultTickets(v.cost)} تفتح الخزنة وتربح موبايل أو سماعة أو كارت رصيد.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.muted,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _lockedButtons(BuildContext context) => Column(
    children: [
      _GoldButton(
        label: 'اشترك بـ Premium',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PremiumPage()),
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'ووياه التوثيق الذهبي ونقاط ×2 من كل المؤقتات',
        style: TextStyle(fontSize: 12.5, color: AppColors.muted),
      ),
    ],
  );

  Widget _fair() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.greenLight,
      borderRadius: BorderRadius.circular(20),
    ),
    child: const Row(
      children: [
        Icon(Icons.verified_user_rounded, color: AppColors.green, size: 22),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'النتيجة يحددها السيرفر قبل ما تفتح، والساعات تنحسب بس من المؤقتات اللي التطبيق يتأكد منها.',
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.greenDark,
              height: 1.5,
            ),
          ),
        ),
      ],
    ),
  );
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Icon(icon, size: 22),
      ),
    ),
  );
}

class _BulbRow extends StatelessWidget {
  const _BulbRow({required this.a, this.shift = 0});
  final Animation<double> a;
  final int shift;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: a,
    builder: (context, _) {
      final ph = (a.value * 6).floor();
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < 16; i++)
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (i + ph + shift) % 3 == 0
                      ? const Color(0xFFFFF3C4)
                      : const Color(0xFF7A5A20),
                  boxShadow: (i + ph + shift) % 3 == 0
                      ? const [
                          BoxShadow(
                            color: Color(0xCCFFD76A),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _RarityRow extends StatelessWidget {
  const _RarityRow();
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final r in vaultRarity)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0x14FFFFFF),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: r.color,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: r.color, blurRadius: 6)],
                ),
              ),
              const SizedBox(width: 5),
              Text(
                r.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

class _GoldButton extends StatelessWidget {
  const _GoldButton({
    required this.label,
    this.sub,
    this.onTap,
    this.dim = false,
  });
  final String label;
  final String? sub;
  final VoidCallback? onTap;
  final bool dim;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: dim ? .6 : 1,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            gradient: premGold,
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [
              BoxShadow(
                color: Color(0x80DE9F2A),
                blurRadius: 22,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (sub != null)
                Text(
                  sub!,
                  style: const TextStyle(
                    color: Color(0xCC3B2A06),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _OpenButton extends StatelessWidget {
  const _OpenButton({required this.v, required this.busy, required this.onTap});
  final Vault v;
  final bool busy;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final weekDone = v.wk > 0 && v.used >= v.wk;
    final sub = weekDone
        ? 'فتحت ${_times(v.wk)} هالأسبوع، ترجع يوم السبت'
        : 'تحتاج ${vaultTickets(v.cost)} · عندك ${v.tickets}';
    return _GoldButton(
      label: busy ? 'الخزنة تنفتح...' : 'افتح الخزنة',
      sub: sub,
      dim: !v.canOpen && !busy,
      onTap: busy ? null : onTap,
    );
  }
}

/// The strip: the prizes side by side, run fast and slowed down until the
/// drawn one stops under the gold line.
class VaultStrip extends StatefulWidget {
  const VaultStrip({super.key});
  @override
  State<VaultStrip> createState() => VaultStripState();
}

class VaultStripState extends State<VaultStrip>
    with SingleTickerProviderStateMixin {
  static const tileW = 104.0,
      gap = 8.0,
      step = tileW + gap,
      len = 44,
      winAt = 34;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4600),
  );
  List<VaultPrize> _tiles = const [];
  int _seed = DateTime.now().millisecondsSinceEpoch, _lastTile = -1;
  double _jitter = 0;
  bool _won = false;
  double _w = 330;

  @override
  void initState() {
    super.initState();
    _tiles = Vault.instance.strip(len, winAt, null, _seed);
    Vault.instance.addListener(_onVault);
    _c.addListener(_tick);
  }

  void _onVault() {
    if (!_c.isAnimating && !_won && mounted) {
      setState(() => _tiles = Vault.instance.strip(len, winAt, null, _seed));
    }
  }

  @override
  void dispose() {
    Vault.instance.removeListener(_onVault);
    _c.dispose();
    super.dispose();
  }

  double _x(int i, double jitter) => -(i * step + tileW / 2 - _w / 2 + jitter);
  double get _x0 => _x(4, 0);
  double get _x1 => _x(winAt, _jitter);
  static double ease(double t) => 1 - pow(1 - t, 4.2).toDouble();

  void _tick() {
    final x = _x0 + (_x1 - _x0) * ease(_c.value);
    final tile = ((-x + _w / 2) / step).floor();
    if (tile != _lastTile) {
      _lastTile = tile;
      HapticFeedback.selectionClick();
    }
  }

  /// Run the strip to [win]; done when it has stopped.
  Future<void> spin(VaultPrize win) async {
    _seed = DateTime.now().millisecondsSinceEpoch;
    _jitter = (Random(_seed).nextDouble() - .5) * (tileW * .6);
    setState(() {
      _won = false;
      // the tiles in view stay where they are when it starts
      final next = Vault.instance.strip(len, winAt, win, _seed);
      _tiles = [..._tiles.take(9), ...next.skip(9)];
    });
    await _c.forward(from: 0);
    if (mounted) setState(() => _won = true);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 176,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFF1BF),
            Color(0xFFF6C957),
            Color(0xFFA86A0C),
            Color(0xFFF6D27A),
          ],
          stops: [0, .35, .7, 1],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Container(
          color: const Color(0xFF07150D),
          child: LayoutBuilder(
            builder: (context, box) {
              _w = box.maxWidth;
              return AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final t = _c.value;
                  final x = _x0 + (_x1 - _x0) * ease(t);
                  final speed = _c.isAnimating ? 4.2 * pow(1 - t, 3.2) : 0.0;
                  Widget row = Directionality(
                    textDirection: TextDirection.ltr,
                    child: OverflowBox(
                      alignment: Alignment.centerLeft,
                      minWidth: 0,
                      maxWidth: double.infinity,
                      child: Transform.translate(
                        offset: Offset(x, 0),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < _tiles.length; i++) ...[
                              _Tile(p: _tiles[i], lit: _won && i == winAt),
                              const SizedBox(width: gap),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                  if (speed > .3) {
                    final s = min(5.0, speed * 1.3);
                    row = ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: s, sigmaY: 0),
                      child: row,
                    );
                  }
                  return Stack(
                    children: [
                      Positioned.fill(top: 12, bottom: 12, child: row),
                      const Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: 50,
                        child: _Fade(left: true),
                      ),
                      const Positioned(
                        right: 0,
                        top: 0,
                        bottom: 0,
                        width: 50,
                        child: _Fade(left: false),
                      ),
                      const Positioned.fill(child: _Marker()),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Fade extends StatelessWidget {
  const _Fade({required this.left});
  final bool left;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: left ? Alignment.centerLeft : Alignment.centerRight,
          end: left ? Alignment.centerRight : Alignment.centerLeft,
          colors: const [Color(0xFF07150D), Color(0x0007150D)],
        ),
      ),
    ),
  );
}

class _Marker extends StatelessWidget {
  const _Marker();
  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: CustomPaint(painter: _MarkerPainter()));
}

class _MarkerPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final x = s.width / 2;
    final glow = Paint()
      ..color = const Color(0xB3F6C957)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    c.drawRect(Rect.fromLTWH(x - 2, 0, 4, s.height), glow);
    c.drawRect(
      Rect.fromLTWH(x - 1.5, 0, 3, s.height),
      Paint()..color = const Color(0xFFF6D27A),
    );
    final g = Paint()..color = const Color(0xFFF6C957);
    c.drawPath(
      Path()
        ..moveTo(x - 11, 0)
        ..lineTo(x + 11, 0)
        ..lineTo(x, 14)
        ..close(),
      g,
    );
    c.drawPath(
      Path()
        ..moveTo(x - 11, s.height)
        ..lineTo(x + 11, s.height)
        ..lineTo(x, s.height - 14)
        ..close(),
      g,
    );
  }

  @override
  bool shouldRepaint(_MarkerPainter old) => false;
}

class _Tile extends StatelessWidget {
  const _Tile({required this.p, this.lit = false});
  final VaultPrize p;
  final bool lit;
  @override
  Widget build(BuildContext context) {
    final col = vaultRarity[p.r].color;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: VaultStripState.tileW,
      height: 146,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: RadialGradient(
          center: const Alignment(0, -.25),
          radius: .9,
          colors: lit
              ? [col.withValues(alpha: .5), col.withValues(alpha: .08)]
              : const [Color(0x29FFFFFF), Color(0x08FFFFFF)],
        ),
        border: Border.all(
          color: lit ? col : const Color(0x14FFFFFF),
          width: lit ? 2 : 1,
        ),
        boxShadow: lit
            ? [
                BoxShadow(
                  color: col.withValues(alpha: .7),
                  blurRadius: 24,
                  spreadRadius: 4,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 60,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      col.withValues(alpha: .35),
                      col.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              top: 8,
              child: Center(
                child: VaultPhoto(id: p.id, a: p.a, size: 86),
              ),
            ),
            Positioned(
              left: 4,
              right: 4,
              bottom: 13,
              child: Text(
                p.n,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: col,
                  boxShadow: [BoxShadow(color: col, blurRadius: 10)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

BoxDecoration _cardDeco() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(24),
  border: Border.all(color: AppColors.border),
);

class _DayCard extends StatelessWidget {
  const _DayCard({required this.v});
  final Vault v;
  @override
  Widget build(BuildContext context) {
    final need = v.need, m = min(v.dm, need), done = v.today || m >= need;
    final hrs = m / 60;
    final left = need - m;
    final hm = left >= 60
        ? '${_hours(left ~/ 60)}${left % 60 > 0 ? ' و${left % 60} دقيقة' : ''}'
        : '$left دقيقة';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco(),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 104,
                height: 104,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: done ? 1 : m / need,
                        strokeWidth: 10,
                        backgroundColor: AppColors.greenLight,
                        color: AppColors.green,
                        strokeCap: StrokeCap.round,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          done
                              ? '${v.hrs}'
                              : (hrs == hrs.floorToDouble()
                                    ? '${hrs.toInt()}'
                                    : hrs.toStringAsFixed(1)),
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: AppColors.greenDark,
                          ),
                        ),
                        Text(
                          'من ${v.hrs} ساعات',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'دراسة اليوم',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.copper,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      done
                          ? 'كمّلت ${_hours(v.hrs)}، أخذت بطاقة اليوم'
                          : 'باقي $hm وتاخذ بطاقة اليوم',
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'كل ${_hours(v.hrs)} دراسة باليوم = بطاقة',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                for (var i = 0; i < v.hrs; i++) ...[
                  if (i > 0) const SizedBox(width: 3),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: done
                            ? 1
                            : ((m - i * 60) / 60).clamp(0, 1).toDouble(),
                        minHeight: 8,
                        backgroundColor: AppColors.greenLight,
                        color: AppColors.green,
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
}

class _TicketsCard extends StatelessWidget {
  const _TicketsCard({required this.v});
  final Vault v;
  @override
  Widget build(BuildContext context) {
    final show = min(v.tickets, 5);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'بطاقاتك: ${v.tickets}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  v.wk > 0
                      ? 'كل فتحة ${vaultTickets(v.cost)} · فتحت ${v.used} من ${v.wk} هالأسبوع'
                      : 'كل فتحة ${vaultTickets(v.cost)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
          for (var i = 0; i < max(show, v.cost); i++) ...[
            const SizedBox(width: 6),
            _TicketChip(on: i < v.tickets),
          ],
          if (v.tickets > 5)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(
                '+${v.tickets - 5}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.copper,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TicketChip extends StatelessWidget {
  const _TicketChip({required this.on});
  final bool on;
  @override
  Widget build(BuildContext context) => Container(
    width: 34,
    height: 24,
    decoration: BoxDecoration(
      gradient: on ? premGold : null,
      color: on ? null : AppColors.chip,
      borderRadius: BorderRadius.circular(6),
      border: on
          ? null
          : Border.all(color: const Color(0xFFDDD3C6), width: 1.5),
      boxShadow: on
          ? const [
              BoxShadow(
                color: Color(0x40B4622D),
                blurRadius: 6,
                offset: Offset(0, 3),
              ),
            ]
          : null,
    ),
    child: Icon(
      Icons.confirmation_number_rounded,
      size: 15,
      color: on ? _ink : const Color(0xFFC9BFB2),
    ),
  );
}

class _PrizeList extends StatelessWidget {
  const _PrizeList({required this.v});
  final Vault v;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'جوائز الخزنة',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 10),
      for (final p in v.prizes)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: const RadialGradient(
                    colors: [Colors.white, Color(0xFFF3EAD9)],
                  ),
                ),
                child: Center(
                  child: VaultPhoto(id: p.id, a: p.a, size: 52),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.n,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: vaultRarity[p.r].color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            [
                              vaultRarity[p.r].name,
                              ?p.v,
                              if (p.k == 'ship') 'توصيل للبيت',
                              if (p.k == 'card') 'كارت رصيد',
                            ].join(' · '),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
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
                  color: const Color(0xFFFFF3E6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  p.isPts ? 'دائماً' : (p.left > 0 ? 'باقي ${p.left}' : 'خلصت'),
                  style: const TextStyle(
                    color: AppColors.copper,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

class _MyPrizes extends StatelessWidget {
  const _MyPrizes({required this.v});
  final Vault v;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'جوائزي',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 10),
      for (final w in v.opens.where((o) => !o.isPts))
        Semantics(
          button: w.st == null,
          child: GestureDetector(
            onTap: w.st == null
                ? () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => VaultRequestPage(w: w)),
                  )
                : null,
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: w.st == null ? const Color(0xFFFFF8E8) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: w.st == null
                      ? const Color(0xFFF0D9A0)
                      : AppColors.border,
                ),
              ),
              child: Row(
                children: [
                  VaultPhoto(id: w.p, a: w.a, size: 50),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          w.n,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          vaultStateText(w.st),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (w.st == null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        gradient: premGold,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'اطلبها',
                        style: TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    )
                  else
                    Icon(
                      w.st == 'done'
                          ? Icons.check_circle_rounded
                          : Icons.local_shipping_rounded,
                      color: w.st == 'done'
                          ? AppColors.green
                          : AppColors.copper,
                    ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

class _Winners extends StatelessWidget {
  const _Winners({required this.v});
  final Vault v;
  static const _av = [
    AppColors.green,
    AppColors.copper,
    Color(0xFF6D28D9),
    Color(0xFF0E7490),
  ];
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'آخر الرابحين',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 128,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: v.winners.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, i) {
            final w = v.winners[i];
            return Container(
              width: 112,
              padding: const EdgeInsets.all(10),
              decoration: _cardDeco(),
              child: Column(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _av[i % 4],
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [
                        BoxShadow(color: Color(0xFFE2B04A), spreadRadius: 2),
                      ],
                    ),
                    child: Text(
                      w.nm.isEmpty ? '?' : w.nm.characters.first,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 19,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    w.nm,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    w.p,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ],
  );
}

/// The prize, shown when the strip stops.
Future<void> showVaultWin(
  BuildContext context,
  VaultWin w, {
  bool claimed = false,
}) => showGeneralDialog(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'إغلاق',
  barrierColor: const Color(0xB8050F0A),
  transitionDuration: const Duration(milliseconds: 450),
  pageBuilder: (context, _, _) => _WinCard(w: w, claimed: claimed),
  transitionBuilder: (context, a, _, child) => ScaleTransition(
    scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
    child: FadeTransition(opacity: a, child: child),
  ),
);

class _WinCard extends StatefulWidget {
  const _WinCard({required this.w, required this.claimed});
  final VaultWin w;
  final bool claimed;
  @override
  State<_WinCard> createState() => _WinCardState();
}

class _WinCardState extends State<_WinCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..forward();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.w, col = vaultRarity[w.r].color;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(child: CustomPaint(painter: _Confetti(_c))),
        ),
        Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: 340,
              margin: const EdgeInsets.symmetric(horizontal: 20),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Color(0xFFFBF1DC)],
                ),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: const Color(0xFFF6C957), width: 3),
              ),
              child: Stack(
                children: [
                  Positioned.fill(child: CustomPaint(painter: _Rays(col))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.green,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                color: Color(0xFFF6C957),
                                size: 15,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                w.isPts ? 'ربحت نقاط' : 'مبروك يا بطل',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        VaultPhoto(id: w.p, a: w.a, size: 180),
                        Text(
                          'ربحت · ${vaultRarity[w.r].name}',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color.lerp(col, Colors.black, .35),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          w.n,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            color: AppColors.greenDark,
                          ),
                        ),
                        Text(
                          w.isPts
                              ? (widget.claimed
                                    ? 'انضافت لنقاطك'
                                    : 'تنضاف لنقاطك من يرجع الإنترنت')
                              : (w.k == 'card'
                                    ? 'كارت رصيد يوصلك بالتطبيق'
                                    : 'نوصلها لباب البيت مجاناً'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _GoldButton(
                          label: w.isPts ? 'تمام' : 'اطلب جائزتك',
                          onTap: () {
                            Navigator.pop(context);
                            if (!w.isPts) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => VaultRequestPage(w: w),
                                ),
                              );
                            }
                          },
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'باقيلك ${vaultTickets(Vault.instance.tickets)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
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
      ],
    );
  }
}

class _Rays extends CustomPainter {
  _Rays(this.col);
  final Color col;
  @override
  void paint(Canvas c, Size s) {
    final o = Offset(s.width / 2, 120), r = s.longestSide;
    final p = Paint()
      ..shader = RadialGradient(
        colors: [col.withValues(alpha: .28), col.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: o, radius: r * .6));
    for (var i = 0; i < 20; i++) {
      final a0 = i * pi / 10, a1 = a0 + pi / 26;
      c.drawPath(
        Path()
          ..moveTo(o.dx, o.dy)
          ..lineTo(o.dx + r * cos(a0), o.dy + r * sin(a0))
          ..lineTo(o.dx + r * cos(a1), o.dy + r * sin(a1))
          ..close(),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_Rays old) => old.col != col;
}

class _Confetti extends CustomPainter {
  _Confetti(this.a) : super(repaint: a);
  final Animation<double> a;
  static const _cols = [
    Color(0xFFF3C75A),
    Color(0xFFE2B04A),
    Colors.white,
    Color(0xFF34D399),
    Color(0xFFFF7A59),
    Color(0xFF7FD3FF),
  ];
  @override
  void paint(Canvas c, Size s) {
    final r = Random(7), t = a.value;
    for (var i = 0; i < 80; i++) {
      final x0 = r.nextDouble() * s.width,
          d = r.nextDouble() * .3,
          sp = .7 + r.nextDouble() * .6;
      final k = ((t - d) / (1 - d)).clamp(0.0, 1.0);
      if (k <= 0 || k >= 1) continue;
      final y = -20 + k * sp * (s.height + 40), x = x0 + sin(k * 8 + i) * 20;
      c.save();
      c.translate(x, y);
      c.rotate(k * 12 + i);
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-4, -7, 8, 14),
          const Radius.circular(2),
        ),
        Paint()..color = _cols[i % 6].withValues(alpha: 1 - max(0, k - .8) * 5),
      );
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => false;
}

/// A winner's request: the address for a prize sent home, or the network for
/// a credit card.
class VaultRequestPage extends StatefulWidget {
  const VaultRequestPage({super.key, required this.w});
  final VaultWin w;
  @override
  State<VaultRequestPage> createState() => _VaultRequestPageState();
}

class _VaultRequestPageState extends State<VaultRequestPage> {
  final _nm = TextEditingController(),
      _ph = TextEditingController(),
      _gov = TextEditingController(),
      _addr = TextEditingController();
  String? _net, _err;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_nm, _ph, _gov, _addr]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    final w = widget.w;
    final ph = _ph.text.replaceAll(RegExp('[^0-9]'), '');
    String? e;
    if (_nm.text.trim().length < 3) {
      e = 'اكتب اسمك الكامل';
    } else if (!RegExp(r'^07[0-9]{9}$').hasMatch(ph)) {
      e = 'رقم الموبايل لازم يبدي بـ 07 ويكون 11 رقم';
    } else if (w.k == 'ship' &&
        (_gov.text.trim().isEmpty || _addr.text.trim().length < 4)) {
      e = 'اكتب المحافظة والعنوان';
    } else if (w.k == 'card' && _net == null) {
      e = 'اختار شبكة الكارت';
    }
    if (e != null) {
      setState(() => _err = e);
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    final why = await Vault.instance.request(w, {
      'nm': _nm.text.trim(),
      'ph': ph,
      if (w.k == 'ship') 'gov': _gov.text.trim(),
      if (w.k == 'ship') 'addr': _addr.text.trim(),
      if (w.k == 'card') 'net': _net!,
    });
    if (!mounted) return;
    if (why == null || why == 'done') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'انرسل طلبك، نتواصل وياك قريب',
            textAlign: TextAlign.right,
          ),
        ),
      );
      Navigator.pop(context);
      return;
    }
    setState(() {
      _busy = false;
      _err = why == 'bad'
          ? 'تأكد من المعلومات'
          : 'ما انرسل، تأكد من الإنترنت وجرّب مرة ثانية';
    });
  }

  InputDecoration _deco(String hint) => InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.border, width: 1.5),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.green, width: 1.5),
    ),
  );

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Text(
      t,
      style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final w = widget.w;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Row(
              children: [
                _RoundBtn(
                  icon: Icons.arrow_forward_rounded,
                  label: 'رجوع',
                  onTap: () => Navigator.maybePop(context),
                ),
                const Expanded(
                  child: Text(
                    'اطلب جائزتك',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 42),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E8),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFF0D9A0)),
              ),
              child: Row(
                children: [
                  VaultPhoto(id: w.p, a: w.a, size: 64),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          w.n,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.greenDark,
                          ),
                        ),
                        Text(
                          w.k == 'card'
                              ? 'كارت رصيد يوصلك بالتطبيق'
                              : 'خزنة Premium · توصيل مجاني',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _label('الاسم الكامل'),
            TextField(
              controller: _nm,
              decoration: _deco('مثلاً: علي حسن محمد'),
            ),
            _label('رقم الموبايل'),
            TextField(
              controller: _ph,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              decoration: _deco('07XX XXX XXXX'),
            ),
            if (w.k == 'ship') ...[
              _label('المحافظة'),
              TextField(controller: _gov, decoration: _deco('مثلاً: بغداد')),
              _label('العنوان (منطقة، أقرب نقطة دالة)'),
              TextField(
                controller: _addr,
                minLines: 2,
                maxLines: 3,
                decoration: _deco('مثلاً: الكرادة، قرب جامع...'),
              ),
            ],
            if (w.k == 'card') ...[
              _label('شبكة الكارت'),
              Row(
                children: [
                  for (final (k, t) in const [
                    ('asiacell', 'آسياسيل'),
                    ('zain', 'زين'),
                    ('korek', 'كورك'),
                  ]) ...[
                    if (k != 'asiacell') const SizedBox(width: 6),
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: _net == k,
                        child: GestureDetector(
                          onTap: () => setState(() => _net = k),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _net == k
                                  ? AppColors.greenLight
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _net == k
                                    ? AppColors.green
                                    : AppColors.border,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              t,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _net == k
                                    ? AppColors.green
                                    : AppColors.text,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 10),
            const Text(
              'معلوماتك تشوفها الإدارة بس حتى توصلك الجائزة',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            if (_err != null) ...[
              const SizedBox(height: 8),
              Text(
                _err!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.red,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Semantics(
              button: true,
              label: 'أرسل الطلب',
              child: GestureDetector(
                onTap: _busy ? null : _send,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.green,
                    borderRadius: BorderRadius.circular(16),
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
                      : const Text(
                          'أرسل الطلب',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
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
}

/// The card in «المزيد», under «الاشتراكات».
class VaultMoreCard extends StatelessWidget {
  const VaultMoreCard({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Vault.instance,
    builder: (context, _) {
      final v = Vault.instance;
      if (!v.on) return const SizedBox.shrink();
      final mine = v.signedIn && v.premium;
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Semantics(
          button: true,
          label: 'خزنة Premium',
          child: GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const VaultPage()),
            ),
            child: Container(
              height: 84,
              padding: const EdgeInsets.fromLTRB(14, 0, 12, 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const RadialGradient(
                  center: Alignment.topRight,
                  radius: 1.6,
                  colors: [
                    Color(0xFF2F8A5A),
                    Color(0xFF1C5B3A),
                    Color(0xFF0F3A24),
                  ],
                  stops: [0, .45, 1],
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x660F3A24),
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [Color(0x59F6C957), Color(0x00F6C957)],
                      ),
                    ),
                    child: const VaultPhoto(id: '', a: 'phone', size: 60),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Flexible(
                              child: Text(
                                'خزنة Premium',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            SizedBox(width: 6),
                            GoldSeal(size: 18),
                          ],
                        ),
                        Text(
                          'ادرس ${_hours(v.hrs)} باليوم = بطاقة',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xD9FFFFFF),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      gradient: premGold,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: mine
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${v.tickets}',
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  height: 1.1,
                                ),
                              ),
                              const Text(
                                'بطاقات',
                                style: TextStyle(color: _ink, fontSize: 10.5),
                              ),
                            ],
                          )
                        : const Icon(Icons.lock_rounded, color: _ink, size: 22),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Used by tests: the strip's tile numbers.
@visibleForTesting
const vaultStripWinAt = VaultStripState.winAt;

/// Auth is imported for the request page's sign-in check in tests.
@visibleForTesting
bool vaultSignedIn() => Auth.instance.signedIn;

/// Kept for the numbers on the page.
String vaultNum(num n) => arabicNumber(n);
