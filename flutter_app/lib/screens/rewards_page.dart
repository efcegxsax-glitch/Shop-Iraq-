import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'chal_page.dart' show chalPhone;
import 'chat_pages.dart' show MyProfile;

/// متجر الجوائز (js/rewards.js): prizes bought with the student's points.
/// An order takes its price from users/{uid}/points in the same write
/// (spend `w:<order>`), and the database accepts the order only when
/// exactly that was paid. rwItems/{id} are the admin's prizes,
/// rwOrders/{uid}/{id} the student's requests, rwMine/{uid}/{it} when they
/// last took each prize.

const rwStates = {
  'new': ('وصلنا طلبك', Icons.schedule, Color(0xFFD97706)),
  'prep': ('يتجهز', Icons.inventory_2_outlined, Color(0xFFD97706)),
  'sent': ('بالطريق إلك', Icons.local_shipping_outlined, Color(0xFF2563EB)),
  'done': ('وصلتك', Icons.check_circle_outline, Color(0xFF16A34A)),
  'rejected': (
    'انرفض ورجعتلك النقاط',
    Icons.cancel_outlined,
    Color(0xFFDC2626),
  ),
};

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

/// 12,345
String rwFmt(num n) {
  final s = math.max(0, n.round()).toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// A picture the page may show: a data image or an https link.
String rwImg(Object? u) {
  final s = '${u ?? ''}';
  if (RegExp(r'^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$')
      .hasMatch(s)) {
    return s;
  }
  return RegExp(r'''^https://[^\s"'<>]+$''').hasMatch(s) ? s : '';
}

/// The visible prizes, in the admin's order then by price.
List<Map> rwItems(Object? v) =>
    [
      if (v is Map)
        for (final e in v.entries)
          if (e.value is Map &&
              '${(e.value as Map)['n'] ?? ''}'.isNotEmpty &&
              (e.value as Map)['h'] != true)
            {...e.value as Map, 'id': '${e.key}'},
    ]..sort((a, b) {
      final o = _n(a['o']).compareTo(_n(b['o']));
      return o != 0 ? o : _n(a['c']).compareTo(_n(b['c']));
    });

/// Days until the same prize can be taken again (0 = now).
int rwWait(Map item, Object? lastAt, int now) {
  final at = _n(lastAt), gap = _n(item['gap']);
  if (at == 0 || gap == 0) return 0;
  return math.max(0, ((at + gap * 86400000 - now) / 86400000).ceil());
}

class RewardsPage extends StatefulWidget {
  const RewardsPage({
    super.key,
    this.embedded = false,
    @visibleForTesting this.seed,
  });

  /// Tests only: {items, orders, mine, points} instead of the database.
  final Map? seed;

  /// Shown as a tab of the shop (no title bar of its own).
  final bool embedded;
  @override
  State<RewardsPage> createState() => _RewardsPageState();
}

class _RewardsPageState extends State<RewardsPage> {
  List<Map> items = [], orders = [];
  Map mine = {};
  int points = 0;
  bool loaded = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    final sd = widget.seed;
    if (sd != null) {
      items = rwItems(sd['items']);
      orders = [...(sd['orders'] as List? ?? const [])];
      mine = sd['mine'] as Map? ?? {};
      points = _n(sd['points']).round();
      loaded = true;
      return;
    }
    _load();
    _t = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      items = rwItems(await Rtdb.instance.get('rwItems'));
    } catch (_) {}
    final a = Auth.instance;
    if (a.signedIn) {
      try {
        final r = await Future.wait([
          a.getAs('users/${a.uid}/points'),
          a.getAs('rwOrders/${a.uid}'),
          a.getAs('rwMine/${a.uid}'),
        ]);
        points = _n(r[0]).round();
        orders = [
          if (r[1] is Map)
            for (final e in (r[1] as Map).entries)
              if (e.value is Map) {...e.value as Map, 'id': '${e.key}'},
        ]..sort((x, y) => _n(y['at']).compareTo(_n(x['at'])));
        mine = r[2] is Map ? r[2] as Map : {};
      } catch (_) {}
    }
    if (mounted) setState(() => loaded = true);
  }

  void _pic(String src) => showDialog(
    context: context,
    builder: (c) => GestureDetector(
      onTap: () => Navigator.pop(c),
      child: InteractiveViewer(
        maxScale: 5,
        child: Center(child: NetImage(src, fit: BoxFit.contain)),
      ),
    ),
  );

  Future<void> _order(Map x) async {
    if (points < _n(x['c'])) return _toast(context, 'نقاطك ما تكفي بعد');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.bg,
      builder: (_) => _OrderSheet(item: x, points: points, onPic: _pic),
    );
    if (ok == true && mounted) {
      _toast(context, 'وصلنا طلبك 🎁 راح نتواصل وياك');
      _load();
    }
  }

  static const _gold = Color(0xFFE9C987);
  bool onlyReady = false;

  bool _ready(Map x, bool guest) {
    if (guest) return false;
    final c = _n(x['c']);
    final wait = rwWait(x, mine[x['id']], Points.instance.now());
    final out = x['left'] != null && _n(x['left']) <= 0;
    return points >= c && wait == 0 && !out;
  }

  @override
  Widget build(BuildContext context) {
    final guest = !Auth.instance.signedIn;
    final ladder = [...items]..sort((a, b) => _n(a['c']).compareTo(_n(b['c'])));
    final readyN = ladder.where((x) => _ready(x, guest)).length;
    final shown = onlyReady
        ? ladder.where((x) => _ready(x, guest)).toList()
        : ladder;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: widget.embedded
          ? null
          : AppBar(
              title: const Text('متجر الجوائز'),
              backgroundColor: AppColors.bg,
              surfaceTintColor: Colors.transparent,
            ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
          children: [
            _wallet(guest, ladder, readyN),
            const SizedBox(height: 12),
            _earn(),
            if (!loaded)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 20),
                child: EmptyState(
                  icon: Icons.card_giftcard,
                  text: 'الجوائز تنزل قريباً\nاجمع نقاطك من هسه، وأول ما تنزل تكدر تطلب',
                ),
              )
            else ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.copperLight,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.route_rounded,
                      color: AppColors.copper,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'طريق الجوائز',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 17,
                          ),
                        ),
                        Text(
                          'كل ما تجمع نقاط أكثر، توصل لجائزة أكبر',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (!guest) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    _filter('كل الجوائز', ladder.length, !onlyReady, false),
                    const SizedBox(width: 8),
                    _filter('جاهزة إلك', readyN, onlyReady, true),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              if (shown.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: cardDecoration(radius: 20),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.hourglass_top_rounded,
                        color: AppColors.copper,
                        size: 34,
                      ),
                      SizedBox(height: 6),
                      Text(
                        'بعدك ما وصلت لجائزة، كمّل تجميع وراح توصل',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.muted),
                      ),
                    ],
                  ),
                )
              else
                for (var i = 0; i < shown.length; i++)
                  _rung(shown[i], guest, i == 0, i == shown.length - 1),
            ],
            if (orders.isNotEmpty) ...[
              const SizedBox(height: 22),
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.greenLight,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.local_shipping_outlined,
                      color: AppColors.green,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'طلباتي',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.greenLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${orders.length}',
                      style: const TextStyle(
                        color: AppColors.green,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (final o in orders.take(20)) _orderRow(o),
            ],
          ],
        ),
      ),
    );
  }

  Widget _filter(String t, int n, bool on, bool ready) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => setState(() => onlyReady = ready),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: on ? AppColors.green : AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? AppColors.green : AppColors.border),
        ),
        child: Row(
          children: [
            Icon(
              ready ? Icons.redeem_rounded : Icons.grid_view_rounded,
              size: 17,
              color: on ? _gold : AppColors.green,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                t,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: on ? Colors.white : AppColors.text,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                color: on
                    ? Colors.white.withValues(alpha: .18)
                    : AppColors.chip,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$n',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: on ? Colors.white : AppColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _wallet(bool guest, List<Map> ladder, int readyN) {
    final next = guest
        ? null
        : ladder.where((x) => _n(x['c']) > points).firstOrNull;
    final glass = Colors.white.withValues(alpha: .1);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF0F3523), AppColors.greenDark, AppColors.green],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.greenDark.withValues(alpha: .35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            top: -60,
            start: -40,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: _gold.withValues(alpha: .14),
                  width: 22,
                ),
              ),
            ),
          ),
          PositionedDirectional(
            bottom: -30,
            end: -20,
            child: AkIcon(
              Icons.emoji_events_rounded,
              size: 150,
              color: Colors.white.withValues(alpha: .035),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AkIcon(
                      Icons.workspace_premium_rounded,
                      color: _gold,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'محفظة الجوائز',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _gold,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Container(
                      width: 38,
                      height: 28,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(7),
                        gradient: const LinearGradient(
                          colors: [Color(0xFFF3DDA6), Color(0xFFC9A05A)],
                        ),
                      ),
                      child: const Icon(
                        Icons.memory_rounded,
                        size: 18,
                        color: Color(0x88654A1C),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (guest) ...[
                  const Text(
                    'بدّل نقاطك بجوائز حقيقية',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'اجمع نقاط من الدراسة والتحديات وعجلة الحظ، وبدّلها بجوائز توصلك لبيتك.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .8),
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: AppColors.greenDark,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginPage()),
                    ).then((_) => _load()),
                    icon: const Icon(Icons.login),
                    label: const Text('سجل دخول وابدي تجمع'),
                  ),
                ] else ...[
                  Text(
                    'رصيدك',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .7),
                      fontSize: 12,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text.rich(
                      TextSpan(
                        text: rwFmt(points),
                        children: const [
                          TextSpan(
                            text: '  نقطة',
                            style: TextStyle(
                              fontSize: 15,
                              color: _gold,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        fontWeight: FontWeight.w900,
                        height: 1.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (next != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: glass,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .12),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.flag_rounded,
                                color: _gold,
                                size: 17,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'الجائزة الجاية: ${next['n']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: math
                                  .min(1, points / _n(next['c']))
                                  .toDouble(),
                              minHeight: 8,
                              backgroundColor: Colors.white.withValues(
                                alpha: .15,
                              ),
                              color: _gold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'باقيلك ${rwFmt(_n(next['c']) - points)} نقطة وتصير إلك',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .75),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (items.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: glass,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.celebration_rounded, color: _gold),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'نقاطك توصل لكل الجوائز! اختار اللي يعجبك',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _stat(Icons.redeem_rounded, '$readyN', 'جاهزة إلك'),
                      const SizedBox(width: 8),
                      _stat(
                        Icons.inventory_2_outlined,
                        '${orders.length}',
                        'طلب سويته',
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(IconData ic, String v, String t) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          AkIcon(ic, color: _gold, size: 18),
          const SizedBox(width: 6),
          Text(
            v,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 16,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              t,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .7),
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _earn() {
    Widget chip(IconData ic, String t, Color c) => Container(
      margin: const EdgeInsetsDirectional.only(end: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AkIcon(ic, size: 16, color: c),
          const SizedBox(width: 6),
          Text(
            t,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          chip(Icons.bolt_rounded, 'منين أجمع نقاط؟', AppColors.copper),
          chip(Icons.menu_book_rounded, 'الدراسة', AppColors.green),
          chip(Icons.sports_esports_rounded, 'التحديات', AppColors.green),
          chip(Icons.casino_rounded, 'عجلة الحظ', AppColors.green),
        ],
      ),
    );
  }

  Widget _rung(Map x, bool guest, bool first, bool last) {
    final pic = rwImg(x['img']), c = _n(x['c']);
    final wait = guest ? 0 : rwWait(x, mine[x['id']], Points.instance.now());
    final out = x['left'] != null && _n(x['left']) <= 0;
    final reach = !guest && points >= c;
    final ready = _ready(x, guest);
    final line = reach ? _gold : AppColors.border;
    final sz = MediaQuery.sizeOf(context).width < 360 ? 66.0 : 84.0;
    Widget foot(String s, [Color col = AppColors.muted]) => Text(
      s,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 11.5, color: col, fontWeight: FontWeight.w700),
    );
    return Stack(
      children: [
        if (!(first && last))
          PositionedDirectional(
            start: 15,
            top: first ? 34 : 0,
            bottom: last ? null : 0,
            height: last ? 34 : null,
            child: Container(
              width: 4,
              decoration: BoxDecoration(
                color: line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        PositionedDirectional(
          start: 2,
          top: 20,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: reach ? AppColors.green : AppColors.card,
              border: Border.all(
                color: reach ? _gold : AppColors.border,
                width: 2.5,
              ),
            ),
            child: AkIcon(
              reach ? Icons.check_rounded : Icons.lock_outline_rounded,
              size: 15,
              color: reach ? _gold : AppColors.muted,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 42, bottom: 12),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: ready ? _gold : AppColors.border,
                width: ready ? 2 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: ready
                      ? _gold.withValues(alpha: .35)
                      : const Color(0x0F000000),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: pic.isEmpty ? null : () => _pic(pic),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      width: sz,
                      height: sz,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          pic.isNotEmpty
                              ? NetImage(
                                  pic,
                                  fallbackWidget: Container(
                                    color: AppColors.chip,
                                  ),
                                )
                              : Container(
                                  color: AppColors.copperLight,
                                  child: const AkIcon(
                                    Icons.card_giftcard,
                                    size: 36,
                                    color: AppColors.copper,
                                  ),
                                ),
                          if (ready)
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 3,
                                ),
                                color: _gold,
                                child: const Text(
                                  'جاهزة ✦',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.greenDark,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              '${x['n']}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if ('${x['d'] ?? ''}'.isNotEmpty)
                        Text(
                          '${x['d']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.stars_rounded,
                            size: 16,
                            color: AppColors.copper,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              '${rwFmt(c)} نقطة',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: AppColors.copper,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!guest) ...[
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: c > 0
                                ? math.min(1, points / c).toDouble()
                                : 0,
                            minHeight: 6,
                            backgroundColor: AppColors.chip,
                            color: reach ? AppColors.green : AppColors.copper,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      if (guest)
                        foot('سجل دخول حتى تطلب')
                      else if (out)
                        foot('خلصت الكمية', AppColors.red)
                      else if (wait > 0)
                        foot('تكدر تطلبها بعد $wait يوم')
                      else if (points >= c)
                        SizedBox(
                          height: 36,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => _order(x),
                            icon: const AkIcon(Icons.card_giftcard, size: 18),
                            label: const Text('اطلبها'),
                          ),
                        )
                      else
                        foot('باقيلك ${rwFmt(c - points)} نقطة'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _orderRow(Map o) {
    final st = rwStates[o['st']] ?? rwStates['new']!;
    final it = items.where((x) => x['id'] == o['it']).firstOrNull;
    const stages = ['new', 'prep', 'sent', 'done'];
    final si = stages.indexOf('${o['st'] ?? 'new'}');
    final pic = it == null ? '' : rwImg(it['img']);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: cardDecoration(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: pic.isNotEmpty
                      ? NetImage(pic)
                      : Container(
                          color: st.$3.withValues(alpha: .12),
                          child: Icon(st.$2, color: st.$3),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      it != null ? '${it['n']}' : 'جائزة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${rwFmt(_n(o['c']))} نقطة',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.copper,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: st.$3.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(st.$2, size: 14, color: st.$3),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          st.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: st.$3,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (si >= 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 0; i < 4; i++)
                  Expanded(
                    child: Container(
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: i <= si ? st.$3 : AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if ('${o['msg'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.copperLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'ملاحظة من الإدارة: ${o['msg']}',
                style: const TextStyle(fontSize: 12, color: AppColors.copper),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

void _toast(BuildContext context, String s) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(s)));

class _OrderSheet extends StatefulWidget {
  final Map item;
  final int points;
  final void Function(String) onPic;
  const _OrderSheet({
    required this.item,
    required this.points,
    required this.onPic,
  });
  @override
  State<_OrderSheet> createState() => _OrderSheetState();
}

class _OrderSheetState extends State<_OrderSheet> {
  final dist = TextEditingController(),
      near = TextEditingController(),
      phone = TextEditingController();
  String gov = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _addr();
  }

  @override
  void dispose() {
    dist.dispose();
    near.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> _addr() async {
    final p = await SharedPreferences.getInstance();
    Map d = {};
    try {
      final v = jsonDecode(p.getString('iniAddr') ?? '{}');
      if (v is Map) d = v;
    } catch (_) {}
    Map u = {};
    try {
      u = await MyProfile.get();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      final g = normalizeGov('${d['gov'] ?? u['governorate'] ?? ''}');
      gov = iraqGovernorates.contains(g) ? g : '';
      dist.text = '${d['dist'] ?? ''}';
      near.text = '${d['near'] ?? ''}';
      phone.text = '${d['phone'] ?? u['phone'] ?? ''}';
    });
  }

  Future<void> _send() async {
    final x = widget.item, ph = chalPhone(phone.text);
    final ds = dist.text.trim(), nr = near.text.trim();
    if (gov.isEmpty) return _toast(context, 'اختار محافظتك');
    if (ds.length < 2) return _toast(context, 'اكتب القضاء أو المنطقة');
    if (nr.length < 3) return _toast(context, 'اكتب أقرب نقطة دالة');
    if (ph.isEmpty) {
      return _toast(context, 'رقم الهاتف لازم يكون 11 رقم ويبدي بـ 07');
    }
    final p = await SharedPreferences.getInstance();
    Map o = {};
    try {
      o = jsonDecode(p.getString('iniAddr') ?? '{}') as Map;
    } catch (_) {}
    await p.setString(
      'iniAddr',
      jsonEncode({...o, 'gov': gov, 'dist': ds, 'near': nr, 'phone': ph}),
    );
    final c = _n(x['c']).toInt();
    if (widget.points < c) {
      if (mounted) _toast(context, 'نقاطك ما تكفي بعد');
      return;
    }
    setState(() => busy = true);
    final a = Auth.instance, uid = a.uid!;
    const abc = '0123456789abcdefghijklmnopqrstuvwxyz';
    final r = math.Random();
    final oid =
        'o${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}'
        '${List.generate(4, (_) => abc[r.nextInt(36)]).join()}';
    final u = await MyProfile.get();
    final n = '${u['fullName'] ?? ''}'.trim();
    const sv = {'.sv': 'timestamp'};
    final upd = <String, dynamic>{
      'rwOrders/$uid/$oid': {
        'it': x['id'],
        'c': c,
        'n': (n.isEmpty ? 'طالب' : n).characters.take(60).toString(),
        'phone': ph,
        'gov': gov,
        'dist': ds.characters.take(60).toString(),
        'near': nr.characters.take(150).toString(),
        'st': 'new',
        'at': sv,
      },
      'rwMine/$uid/${x['id']}': sv,
      if (x['left'] != null) 'rwItems/${x['id']}/left': _n(x['left']) - 1,
    };
    // the price leaves the points in the same write as the order
    final after = await Points.instance.add(
      -c,
      reject: true,
      spend: 'w:$oid',
      extra: upd,
    );
    if (!mounted) return;
    if (after == null) {
      setState(() => busy = false);
      return _toast(
        context,
        'ما انرسل. يمكن الكمية خلصت أو نقاطك تغيرت، ارجع جرب',
      );
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.item, pic = rwImg(x['img']), c = _n(x['c']);
    const gold = Color(0xFFE9C987);
    InputDecoration dec(String l, IconData i, [String h = '']) =>
        InputDecoration(
          labelText: l,
          hintText: h,
          prefixIcon: AkIcon(i, color: AppColors.green, size: 20),
          isDense: true,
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
    Widget bal(String t, String v, bool hi) => Expanded(
      child: Column(
        children: [
          Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .7),
              fontSize: 11,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              v,
              style: TextStyle(
                color: hi ? gold : Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 17,
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'طلب الجائزة',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                  colors: [Color(0xFF0F3523), AppColors.green],
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(13),
                          child: SizedBox(
                            width: 68,
                            height: 68,
                            child: pic.isNotEmpty
                                ? GestureDetector(
                                    onTap: () => widget.onPic(pic),
                                    child: NetImage(pic),
                                  )
                                : Container(
                                    color: AppColors.copperLight,
                                    child: const AkIcon(
                                      Icons.card_giftcard,
                                      color: AppColors.copper,
                                    ),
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
                              '${x['n']}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${rwFmt(c)} نقطة',
                              style: const TextStyle(
                                color: gold,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        bal('رصيدك هسه', rwFmt(widget.points), false),
                        Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white.withValues(alpha: .6),
                          size: 18,
                        ),
                        bal('يبقى عندك', rwFmt(widget.points - c), true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  color: AppColors.copper,
                  size: 19,
                ),
                SizedBox(width: 6),
                Text(
                  'وين نوصلك الجائزة؟',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: gov.isEmpty ? null : gov,
              key: ValueKey(gov),
              isExpanded: true,
              decoration: dec('المحافظة', Icons.map_outlined),
              hint: const Text('اختار محافظتك'),
              items: [
                for (final g in iraqGovernorates)
                  DropdownMenuItem(value: g, child: Text(g)),
              ],
              onChanged: (v) => setState(() => gov = v ?? ''),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: dist,
              maxLength: 60,
              decoration: dec(
                'القضاء أو المنطقة',
                Icons.location_city,
                'مثلاً: الكرخ، الزبير',
              ).copyWith(counterText: ''),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: near,
              maxLength: 150,
              decoration: dec(
                'أقرب نقطة دالة',
                Icons.place_outlined,
                'مثلاً: قرب جامع الرحمن',
              ).copyWith(counterText: ''),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              maxLength: 13,
              decoration: dec(
                'رقم الهاتف',
                Icons.phone,
                '07XX XXX XXXX',
              ).copyWith(counterText: ''),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.greenLight,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.local_shipping_outlined,
                    size: 18,
                    color: AppColors.green,
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'راح نتواصل وياك على رقمك حتى نوصلك الجائزة.',
                      style: TextStyle(fontSize: 12, color: AppColors.green),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: busy ? null : _send,
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const AkIcon(Icons.send),
              label: Text(busy ? 'جاي يرسل...' : 'أكد الطلب'),
            ),
          ],
        ),
      ),
    );
  }
}
