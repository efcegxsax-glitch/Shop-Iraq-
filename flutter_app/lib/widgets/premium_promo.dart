import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/rtdb.dart';
import '../screens/gems_page.dart';
import 'common.dart';
import 'gold_seal.dart';

/// The Premium card that rises over home a moment after the app opens, for
/// a student who is not subscribed: it stays [stay] and goes by itself (or
/// with ✕), once each time the app is opened. Not shown when the panel has
/// no price set, or turned it off (premCfg/f/promo = false).
class PremiumPromo extends StatefulWidget {
  const PremiumPromo({super.key});

  static const stay = Duration(seconds: 6);

  /// Once per app run.
  static bool shown = false;

  /// Tests: say whether to show, instead of reading the database.
  @visibleForTesting
  static Future<bool> Function()? testShould;

  @override
  State<PremiumPromo> createState() => _PremiumPromoState();
}

/// Is the card for this student now? [cfg] is premCfg, [mine] their
/// premium/{uid} record (null when signed out or never subscribed).
bool promoWanted(Object? cfg, Object? mine, int now) {
  if (cfg is! Map) return false;
  final price = cfg['price'];
  if (price is! num || price <= 0) return false;
  final f = cfg['f'];
  if (f is Map && f['promo'] == false) return false;
  return !premActiveOf(mine, now);
}

class _PremiumPromoState extends State<PremiumPromo>
    with TickerProviderStateMixin {
  late final _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final _left = AnimationController(
    vsync: this,
    duration: PremiumPromo.stay,
  );
  Timer? _wait;
  bool _on = false;

  @override
  void initState() {
    super.initState();
    if (PremiumPromo.shown) return;
    PremiumPromo.shown = true;
    _wait = Timer(const Duration(milliseconds: 2500), _check);
  }

  Future<bool> _should() async {
    if (PremiumPromo.testShould case final f?) return f();
    final a = Auth.instance;
    // for students: a guest has nothing to subscribe with yet
    if (!a.signedIn) return false;
    final cfg = await Rtdb.instance.get('premCfg');
    final mine = await a.getAs('premium/${a.uid}');
    return promoWanted(cfg, mine, DateTime.now().millisecondsSinceEpoch);
  }

  Future<void> _check() async {
    bool ok;
    try {
      ok = await _should();
    } catch (_) {
      ok = false;
    }
    if (!ok || !mounted) return;
    // something over home (the daily gift, a page): wait until it's gone
    bool clear() => mounted && (ModalRoute.of(context)?.isCurrent ?? true);
    for (var i = 0; i < 120 && mounted && !clear(); i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!clear()) return;
    setState(() => _on = true);
    await _in.forward();
    if (!mounted) return;
    await _left.forward();
    if (mounted) _close();
  }

  Future<void> _close() async {
    _left.stop();
    await _in.reverse();
    if (mounted) setState(() => _on = false);
  }

  void _open() {
    _close();
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const PremiumPage()));
  }

  @override
  void dispose() {
    _wait?.cancel();
    _in.dispose();
    _left.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_on) return const SizedBox.shrink();
    final c = CurvedAnimation(parent: _in, curve: Curves.easeOutCubic);
    return SlideTransition(
      position: Tween(begin: const Offset(0, 1.3), end: Offset.zero).animate(c),
      child: FadeTransition(
        opacity: c,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: _card(),
        ),
      ),
    );
  }

  Widget _card() => Material(
    color: Colors.transparent,
    child: Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.green, AppColors.greenDark],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x59000000),
            blurRadius: 30,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: premGold,
                      ),
                      child: Image.asset('assets/icons/premium.webp'),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'اشترك بـ Premium',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'ميزات ذهبية لحسابك، وتقدر تلغيها وقت ما تريد',
                            style: TextStyle(
                              color: Color(0xD9FFFFFF),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 26),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _chip(const GoldSeal(size: 16), 'توثيق ذهبي'),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _chip(
                        Image.asset('assets/icons/timer.webp', width: 18),
                        'نقاط المؤقتات ×2',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: _open,
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: premGold,
                    ),
                    child: const Text(
                      'شوف الاشتراك',
                      style: TextStyle(
                        color: premInk,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          PositionedDirectional(
            top: 8,
            end: 8,
            child: Semantics(
              button: true,
              label: 'إغلاق',
              child: GestureDetector(
                onTap: _close,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: const BoxDecoration(
                    color: Color(0x26FFFFFF),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          // the time left before it goes by itself
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: AnimatedBuilder(
              animation: _left,
              builder: (_, _) => Align(
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: 1 - _left.value,
                  child: Container(height: 4, color: const Color(0xFFF3C75A)),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _chip(Widget icon, String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0x1AFFFFFF),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        icon,
        const SizedBox(width: 6),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              t,
              maxLines: 1,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The Premium gold, the same everywhere.
const premGold = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFF9E3A3), Color(0xFFE2B04A), Color(0xFFC48A22)],
  stops: [0, .45, 1],
);
const premInk = Color(0xFF3B2A06);

int _bonusAt = 0;

/// A short note when Premium doubled points from studying, at most once in
/// 10 minutes (the timers pay often).
void premiumBonusNote(int base, int got) {
  final t = DateTime.now().millisecondsSinceEpoch;
  if (got - base < 2 || t - _bonusAt < 600000) return;
  _bonusAt = t;
  appMessengerKey.currentState?.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF1F2A24),
      duration: const Duration(seconds: 3),
      content: Row(
        children: [
          const GoldSeal(size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Premium ×${(got / base).round()}: +$got نقطة (عادي +$base)',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}
