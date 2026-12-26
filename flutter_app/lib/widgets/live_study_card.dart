import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/live_study.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import '../screens/moodmap_page.dart' show IraqGeo;
import 'common.dart';
import 'iraq_map.dart';

/// عقول شغّالة: one slim line on the home page with the students studying
/// right now (real ones only) and a little map of Iraq, lit where they are.
class LiveStudyCard extends StatefulWidget {
  final VoidCallback onStudy;

  /// For tests: a fixed answer, no network.
  final LiveNow? sample;
  const LiveStudyCard({super.key, required this.onStudy, this.sample});

  @override
  State<LiveStudyCard> createState() => _LiveStudyCardState();
}

class _LiveStudyCardState extends State<LiveStudyCard>
    with WidgetsBindingObserver {
  /// null until the first answer (and while there is no internet).
  LiveNow? live;
  IraqGeo? geo;
  Timer? _t;
  int _misses = 0;

  @override
  void initState() {
    super.initState();
    live = widget.sample;
    loadIraqGeo().then((g) {
      if (mounted) setState(() => geo = g);
    }, onError: (_) {});
    if (widget.sample != null) return;
    WidgetsBinding.instance.addObserver(this);
    _load();
    _t = Timer.periodic(const Duration(seconds: 45), (_) {
      // nothing is fetched while another page or tab covers the home page
      final s = WidgetsBinding.instance.lifecycleState;
      final shown = s == null || s == AppLifecycleState.resumed;
      final top = ModalRoute.of(context)?.isCurrent ?? true;
      if (shown && top && TickerMode.valuesOf(context).enabled) _load();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final r = await Rtdb.instance.read('focusLive');
    if (!mounted) return;
    if (r.ok) {
      _misses = 0;
      setState(() => live = liveNow(r.v, Points.instance.now()));
    } else if (++_misses >= 3 && live != null) {
      // too old to call it «هسه»
      setState(() => live = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = live?.total;
    const soft = TextStyle(fontSize: 12.5, color: Color(0xFFCFE3D6));
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        key: const Key('live-study'),
        color: AppColors.greenDark,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onStudy,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: CustomPaint(
                      size: const Size(66, 58),
                      painter: LiveMapPainter(geo, live?.govs ?? const {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FullText(
                          'عقول شغّالة',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 15.5,
                            height: 1.3,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        if (n == null || n == 0)
                          FullText(
                            n == null
                                ? 'ادرس وضوّي محافظتك'
                                : 'كون أول واحد يدرس هسه',
                            maxLines: 1,
                            style: soft,
                          )
                        else
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '$n',
                                    style: const TextStyle(
                                      fontSize: 23,
                                      height: 1.15,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  TextSpan(
                                    text: n == 1
                                        ? '  يدرس هسه'
                                        : '  يدرسون هسه',
                                    style: soft,
                                  ),
                                ],
                              ),
                              key: const Key('live-count'),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Text(
                      n == null || n == 0 ? 'ابدأ' : 'ادرس وياهم',
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        fontWeight: FontWeight.w800,
                        color: AppColors.greenDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Iraq and its governorates, with a warm light on each of [lit].
class LiveMapPainter extends CustomPainter {
  final IraqGeo? geo;
  final Set<String> lit;
  LiveMapPainter(this.geo, this.lit);

  @override
  void paint(Canvas c, Size s) {
    final g = geo;
    if (g == null) return;
    final all = Path();
    for (final k in g.g.keys) {
      all.addPath(g.path(k), Offset.zero);
    }
    final b = all.getBounds();
    if (b.isEmpty) return;
    final k = math.min(s.width / b.width, s.height / b.height);
    c.translate(
      (s.width - b.width * k) / 2 - b.left * k,
      (s.height - b.height * k) / 2 - b.top * k,
    );
    c.scale(k);
    c.drawPath(all, Paint()..color = const Color(0xFF2B7650));
    c.drawPath(
      all,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .5 / k
        ..color = const Color(0xFF4E9C74),
    );
    for (final name in lit) {
      final v = g.g[name];
      if (v == null) continue;
      final o = g.px(v.c[0], v.c[1]);
      c.drawCircle(o, 4.6 / k, Paint()..color = const Color(0x40FFC65C));
      c.drawCircle(o, 2.1 / k, Paint()..color = const Color(0xFFFFD98A));
    }
  }

  @override
  bool shouldRepaint(LiveMapPainter o) =>
      o.geo != geo || o.lit.length != lit.length || !o.lit.containsAll(lit);
}
