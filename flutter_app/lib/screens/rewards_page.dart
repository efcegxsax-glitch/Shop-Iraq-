import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  const RewardsPage({super.key, this.embedded = false});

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
      builder: (_) => _OrderSheet(item: x, points: points, onPic: _pic),
    );
    if (ok == true && mounted) {
      _toast(context, 'وصلنا طلبك 🎁 راح نتواصل وياك');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final guest = !Auth.instance.signedIn;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: widget.embedded
          ? null
          : AppBar(title: const Text('متجر الجوائز')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(
                  colors: [Color(0xFF14532D), Color(0xFF15803D)],
                ),
              ),
              child: Column(
                children: [
                  Text(
                    guest ? 'متجر الجوائز' : 'نقاطك',
                    style: const TextStyle(color: Colors.white70),
                  ),
                  Text.rich(
                    TextSpan(
                      text: guest ? 'بدّل نقاطك بجوائز حقيقية' : rwFmt(points),
                      children: [
                        if (!guest)
                          const TextSpan(
                            text: ' نقطة',
                            style: TextStyle(fontSize: 14),
                          ),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: guest ? 20 : 32,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    guest
                        ? 'اجمع نقاط من الدراسة والتحديات وعجلة الحظ، وبدّلها بجوائز توصلك لبيتك.'
                        : 'بدّل نقاطك بجوائز حقيقية توصلك لبيتك',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, height: 1.6),
                  ),
                  if (guest) ...[
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.green,
                      ),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LoginPage()),
                      ).then((_) => _load()),
                      icon: const Icon(Icons.login),
                      label: const Text('سجل دخول وابدي تجمع'),
                    ),
                  ],
                ],
              ),
            ),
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
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 16, 4, 8),
                child: Text(
                  'الجوائز',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
              ),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: .62,
                children: [for (final x in items) _item(x, guest)],
              ),
            ],
            if (orders.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 18, 4, 8),
                child: Text(
                  'طلباتي',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
              ),
              for (final o in orders.take(20)) _orderRow(o),
            ],
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _item(Map x, bool guest) {
    final pic = rwImg(x['img']), c = _n(x['c']);
    final wait = guest ? 0 : rwWait(x, mine[x['id']], Points.instance.now());
    final out = x['left'] != null && _n(x['left']) <= 0;
    final ready = !guest && points >= c && wait == 0 && !out;
    Widget foot(String s) => Text(
      s,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
    );
    return Container(
      decoration: cardDecoration(radius: 16).copyWith(
        border: Border.all(
          color: ready ? AppColors.green : AppColors.border,
          width: ready ? 1.6 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1.25,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (pic.isNotEmpty)
                  GestureDetector(
                    onTap: () => _pic(pic),
                    child: NetImage(
                      pic,
                      fallbackWidget: Container(color: AppColors.chip),
                    ),
                  )
                else
                  Container(
                    color: AppColors.chip,
                    child: const Icon(
                      Icons.card_giftcard,
                      size: 40,
                      color: AppColors.green,
                    ),
                  ),
                Positioned(
                  bottom: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${rwFmt(c)} نقطة',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${x['n']}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  if ('${x['d'] ?? ''}'.isNotEmpty)
                    Expanded(
                      child: Text(
                        '${x['d']}',
                        overflow: TextOverflow.fade,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  if (!guest) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: c > 0 ? math.min(1, points / c).toDouble() : 0,
                        minHeight: 5,
                        backgroundColor: AppColors.border,
                        color: AppColors.green,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  if (guest)
                    foot('سجل دخول حتى تطلب')
                  else if (out)
                    foot('خلصت الكمية')
                  else if (wait > 0)
                    foot('تكدر تطلبها بعد $wait يوم')
                  else if (points >= c)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 34),
                      ),
                      onPressed: () => _order(x),
                      icon: const Icon(Icons.card_giftcard, size: 18),
                      label: const Text('اطلبها'),
                    )
                  else
                    foot('باقيلك ${rwFmt(c - points)} نقطة'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _orderRow(Map o) {
    final st = rwStates[o['st']] ?? rwStates['new']!;
    final it = items.where((x) => x['id'] == o['it']).firstOrNull;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: cardDecoration(radius: 14),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: st.$3.withValues(alpha: .12),
            child: Icon(st.$2, color: st.$3),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  it != null ? '${it['n']}' : 'جائزة',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  '${st.$1} · ${rwFmt(_n(o['c']))} نقطة',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                if ('${o['msg'] ?? ''}'.isNotEmpty)
                  Text(
                    'ملاحظة من الإدارة: ${o['msg']}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.copper,
                    ),
                  ),
              ],
            ),
          ),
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
    InputDecoration dec(String l, IconData i, [String h = '']) =>
        InputDecoration(
          labelText: l,
          hintText: h,
          prefixIcon: Icon(i),
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: pic.isNotEmpty
                        ? GestureDetector(
                            onTap: () => widget.onPic(pic),
                            child: NetImage(pic),
                          )
                        : Container(
                            color: AppColors.chip,
                            child: const Icon(Icons.card_giftcard),
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${x['n']}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${rwFmt(c)} نقطة · يبقى عندك ${rwFmt(widget.points - c)}',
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
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: gov.isEmpty ? null : gov,
              key: ValueKey(gov),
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
            const SizedBox(height: 6),
            const Row(
              children: [
                Icon(Icons.local_shipping_outlined, size: 18),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'راح نتواصل وياك على رقمك حتى نوصلك الجائزة.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: busy ? null : _send,
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              label: Text(busy ? 'جاي يرسل...' : 'أكد الطلب'),
            ),
          ],
        ),
      ),
    );
  }
}
