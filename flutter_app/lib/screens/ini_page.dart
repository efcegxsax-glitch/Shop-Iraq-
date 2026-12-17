// المبادرات (website js/shop.js, _ini* and don*): free things delivered
// home. The real numbers live, my requests with their state and my place in
// the queue, a request with the address (shopInitReq + shopInitJoin in one
// write, as the rules want), cancelling while it is new, the Telegram
// channel check when the panel turns it on (the tutor server's tgcheck and
// tglink, the bot writes tgMember/{uid}), and donations (donations/{uid}).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/auth.dart';
import '../data/models.dart' show iraqGovernorates, normalizeGov;
import '../data/shop_store.dart';
import '../widgets/common.dart';
import 'chat_pages.dart' show MyProfile;
import 'ideas_page.dart' show shrinkToJpeg;
import 'shop_page.dart' show shopNeedLogin, shopToast;

int _n(Object? v) => v is num ? v.toInt() : (num.tryParse('$v') ?? 0).toInt();

/// Opens Telegram: the app when it is there (t.me is blocked on some
/// networks), else the website.
Future<void> openTelegram(String webUrl) async {
  final u = Uri.parse(webUrl);
  if (!kIsWeb && u.host == 't.me' && u.pathSegments.isNotEmpty) {
    final p = u.pathSegments.first;
    final tg = p.startsWith('+')
        ? Uri.parse('tg://join?invite=${p.substring(1)}')
        : Uri(
            scheme: 'tg',
            host: 'resolve',
            queryParameters: {'domain': p, ...u.queryParameters},
          );
    try {
      if (await launchUrl(tg, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
  }
  await launchUrl(
    u,
    mode: LaunchMode.externalApplication,
    webOnlyWindowName: '_blank',
  );
}

/// The tutor server (website _iniWorker). Throws an error code string.
Future<Map> iniWorker(String mode) async {
  final url = await Auth.instance.tutorUrl();
  if (url.isEmpty) throw 'no_bot';
  final token = await Auth.instance.token();
  if (token == null) throw 'signin';
  http.Response r;
  try {
    r = await http
        .post(
          Uri.parse(url),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'mode': mode, 'via': kIsWeb ? 'web' : 'app'}),
        )
        .timeout(const Duration(seconds: 12));
  } catch (_) {
    throw 'net';
  }
  Map j = const {};
  try {
    final v = jsonDecode(utf8.decode(r.bodyBytes));
    if (v is Map) j = v;
  } catch (_) {}
  if (r.statusCode != 200) throw '${j['error'] ?? 'http_${r.statusCode}'}';
  return j;
}

Widget contactButtons() => Wrap(
  alignment: WrapAlignment.center,
  spacing: 8,
  runSpacing: 6,
  children: [
    OutlinedButton.icon(
      onPressed: () =>
          launchUrl(Uri.parse(shopIgUrl), mode: LaunchMode.externalApplication),
      icon: const Icon(Icons.camera_alt_outlined, color: Color(0xFFE1306C)),
      label: const Text('انستكرام @x.hxw'),
    ),
    OutlinedButton.icon(
      onPressed: () => openTelegram(shopTgGroup),
      icon: const Icon(Icons.send_rounded, color: Color(0xFF229ED9)),
      label: const Text('مجموعتنا على التلكرام'),
    ),
  ],
);

Color _stColor(String k) => switch (k) {
  'ok' => const Color(0xFF16A34A),
  'go' => const Color(0xFF2563EB),
  'no' => AppColors.red,
  _ => const Color(0xFFB45309),
};

class IniTab extends StatefulWidget {
  const IniTab({super.key});
  @override
  State<IniTab> createState() => _IniTabState();
}

class _IniTabState extends State<IniTab> {
  final s = ShopStore.instance;
  Timer? _feed;
  int feedI = 0;

  @override
  void initState() {
    super.initState();
    s.addListener(_up);
    _feed = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) setState(() => feedI++);
    });
  }

  void _up() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    s.removeListener(_up);
    _feed?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!s.initsLoaded) return const Center(child: CircularProgressIndicator());
    final now = DateTime.now().millisecondsSinceEpoch, uid = Auth.instance.uid;
    final live = s.inits.where((x) => !iniOver(x, now)).toList();
    final done = s.inits.where((x) => iniOver(x, now)).toList();
    final mine = s.inits
        .where((x) => iniMine(s.joins, '${x['id']}', uid))
        .toList();
    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 30),
        children: [
          if (s.inits.isEmpty) ...[
            const SizedBox(height: 40),
            const EmptyState(
              icon: Icons.card_giftcard_rounded,
              text: 'ماكو مبادرات هسه\nأول ما ننزل شي مجاني راح تشوفه هنا وتكدر تطلبه.',
            ),
            const SizedBox(height: 16),
            _donLine(),
          ] else ...[
            const Text(
              'أشياء مجانية توصلك لباب البيت',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            _liveBox(now),
            _donLine(),
            _howBox(),
            if (mine.isNotEmpty) _mineBox(mine),
            for (final x in live) _card(x, now),
            if (done.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'مبادرات خلصت',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              for (final x in done) _card(x, now),
            ],
          ],
        ],
      ),
    );
  }

  Widget _liveBox(int now) {
    final n = iniNums(s.inits, s.joins, s.stats, s.extra, DateTime.now());
    if (n.asked == 0 && n.done == 0) return const SizedBox.shrink();
    final feed = <({int at, String g, String t})>[];
    for (final x in s.inits) {
      final j = s.joins['${x['id']}'];
      if (j is Map) {
        for (final v in j.values) {
          if (v is Map && _n(v['at']) > 0) {
            feed.add((at: _n(v['at']), g: '${v['g'] ?? ''}', t: '${x['t']}'));
          }
        }
      }
    }
    feed.sort((a, b) => b.at.compareTo(a.at));
    final f = feed.take(8).toList();
    Widget cell(int v, String l, IconData ic, Color c) => Expanded(
      child: Column(
        children: [
          Icon(ic, color: c, size: 20),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: v.toDouble()),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, t, _) => Text(
              shopFmt(t.round()),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: c,
              ),
            ),
          ),
          Text(
            l,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
    final cur = f.isEmpty ? null : f[feedI % f.length];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: cardDecoration(radius: 16),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.verified_user_outlined,
                color: AppColors.green,
                size: 18,
              ),
              const SizedBox(width: 4),
              const Text(
                'الأرقام الحقيقية',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              if (Auth.instance.signedIn)
                Text(
                  'اليوم ${shopFmt(n.today)} · آخر ساعة ${shopFmt(n.hour)}',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              const SizedBox(width: 6),
              const Icon(Icons.circle, color: AppColors.red, size: 8),
              const Text(' مباشر', style: TextStyle(fontSize: 11)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              cell(
                n.asked,
                'طلب',
                Icons.groups_outlined,
                const Color(0xFF2563EB),
              ),
              cell(
                n.done,
                'وصل لأصحابه',
                Icons.inventory_rounded,
                const Color(0xFF16A34A),
              ),
              cell(
                n.prog,
                'بالطريق والتجهيز',
                Icons.local_shipping_outlined,
                const Color(0xFFB45309),
              ),
            ],
          ),
          if (cur != null) ...[
            const Divider(height: 18),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              child: Row(
                key: ValueKey(cur.at),
                children: [
                  const Icon(
                    Icons.auto_awesome,
                    size: 16,
                    color: AppColors.copper,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'طالب ${cur.g.isNotEmpty ? 'من ${cur.g} ' : ''}طلب ${cur.t}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  Text(
                    iniAgo(cur.at, DateTime.now().millisecondsSinceEpoch),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _howBox() => Container(
    margin: const EdgeInsets.only(bottom: 10),
    decoration: cardDecoration(radius: 14),
    child: ExpansionTile(
      shape: const Border(),
      leading: const Icon(Icons.info_outline),
      title: const Text(
        'ليش ممكن يتأخر طلبك؟',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [
        const Text(
          'كل يوم يطلّع فريقنا الطلبات حسب قدرته: مرات 50 طلب، مرات 60، ومرات 100. الطلبات تمشي بالدور حسب وكت الطلب، فطبيعي ياخذ طلبك كم يوم حتى يوصل.',
          style: TextStyle(height: 1.6),
        ),
        if (s.note.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            s.note.trim(),
            style: const TextStyle(height: 1.6, color: AppColors.green),
          ),
        ],
      ],
    ),
  );

  Widget _donLine() {
    final k = donKinds(s.don);
    if (!k.books && !k.money) return const SizedBox.shrink();
    final t = k.books && k.money
        ? 'تريد تتبرع بملازم، كتب أو مبلغ؟'
        : k.books
        ? 'تريد تتبرع بملازم أو كتب؟'
        : 'تريد تتبرع بمبلغ؟';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(14),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          onTap: () => openDonations(context),
          leading: const Text('💚', style: TextStyle(fontSize: 22)),
          title: Text(
            t,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          trailing: const Text(
            'تبرّع ‹',
            style: TextStyle(
              color: AppColors.green,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }

  Widget _mineBox(List<Map> mine) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFF0FDF4),
      border: Border.all(color: const Color(0xFFBBF7D0)),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          mine.length > 1 ? 'طلباتك' : 'طلبك',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        for (final x in mine) _mineRow(x),
        const SizedBox(height: 6),
        const Text(
          'عندك استفسار؟',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        const SizedBox(height: 4),
        contactButtons(),
      ],
    ),
  );

  Widget _mineRow(Map x) {
    final id = '${x['id']}', r = s.req[id], st = iniStatus(r);
    final pos = iniPos(id, s.joins, r, Auth.instance.uid);
    return InkWell(
      onTap: () => openIni(context, id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            _thumb(x, 48),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${x['t']}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (pos > 0)
                    Text(
                      'دورك ${shopFmt(pos)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF2563EB),
                      ),
                    ),
                  Text(
                    st.$1,
                    style: TextStyle(fontSize: 12, color: _stColor(st.$2)),
                  ),
                  if ('${r?['msg'] ?? ''}'.isNotEmpty)
                    Text(
                      '${r!['msg']}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.copper,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_left),
          ],
        ),
      ),
    );
  }

  Widget _card(Map x, int now) {
    final id = '${x['id']}', uid = Auth.instance.uid;
    final mine = iniMine(s.joins, id, uid),
        over = iniOver(x, now),
        when = iniWhen(x, now);
    final left = iniLeft(x, s.joins), out = !mine && left != null && left <= 0;
    final k0 = s.stats[id] is Map ? s.stats[id] as Map : const {};
    final e = s.extra[id] is Map ? s.extra[id] as Map : const {};
    final dn = _n(k0['done']) + _n(e['done']);
    final asked =
        (iniCount(s.joins, id) > _n(k0['n'])
            ? iniCount(s.joins, id)
            : _n(k0['n'])) +
        _n(e['n']);
    final st = iniStatus(s.req[id]);
    Widget meta(IconData i, String t, [bool red = false]) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(i, size: 13, color: red ? AppColors.red : AppColors.muted),
        const SizedBox(width: 2),
        Text(
          t,
          style: TextStyle(
            fontSize: 11,
            color: red ? AppColors.red : AppColors.muted,
          ),
        ),
      ],
    );
    return Opacity(
      opacity: over ? .6 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: cardDecoration(radius: 16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openIni(context, id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: shopImg(x['img']).isEmpty
                        ? const ColoredBox(
                            color: Color(0xFFECFDF5),
                            child: Icon(
                              Icons.card_giftcard_rounded,
                              size: 48,
                              color: AppColors.green,
                            ),
                          )
                        : NetImage(shopImg(x['img']), fit: BoxFit.cover),
                  ),
                  PositionedDirectional(
                    top: 8,
                    start: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.green,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'مجاني · توصيل مجاني',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${x['t']}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    if ('${x['d'] ?? ''}'.isNotEmpty)
                      Text(
                        '${x['d']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        if (asked > 0 || dn > 0)
                          meta(Icons.groups_outlined, '${shopFmt(asked)} طلب'),
                        if (dn > 0)
                          meta(Icons.inventory_rounded, '${shopFmt(dn)} وصل'),
                        if (Auth.instance.signedIn && left != null)
                          meta(
                            Icons.inventory_2_outlined,
                            left > 0 ? 'باقي ${shopFmt(left)}' : 'خلصت',
                            left <= 5,
                          ),
                        if (when.isNotEmpty)
                          meta(Icons.schedule_rounded, when, over),
                        if ('${x['place'] ?? ''}'.isNotEmpty)
                          meta(Icons.place_outlined, '${x['place']}'),
                      ],
                    ),
                    if (!over) ...[
                      const SizedBox(height: 8),
                      if (mine)
                        Text(
                          st.$1,
                          style: TextStyle(
                            color: _stColor(st.$2),
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      else
                        FilledButton.icon(
                          onPressed: out ? null : () => iniRequest(context, id),
                          icon: Icon(
                            out
                                ? Icons.block_rounded
                                : Icons.card_giftcard_rounded,
                          ),
                          label: Text(out ? 'خلصت الكمية' : 'اطلبه مجاناً'),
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
  }
}

Widget _thumb(Map x, double size) => ClipRRect(
  borderRadius: BorderRadius.circular(10),
  child: SizedBox(
    width: size,
    height: size,
    child: shopImg(x['img']).isEmpty
        ? const ColoredBox(
            color: Color(0xFFECFDF5),
            child: Icon(Icons.card_giftcard_rounded, color: AppColors.green),
          )
        : NetImage(shopImg(x['img']), fit: BoxFit.cover),
  ),
);

// ---------------------------------------------------------------------------
// One giveaway
// ---------------------------------------------------------------------------

void openIni(BuildContext context, String id) =>
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => _IniDetail(id: id)));

class _IniDetail extends StatefulWidget {
  const _IniDetail({required this.id});
  final String id;
  @override
  State<_IniDetail> createState() => _IniDetailState();
}

class _IniDetailState extends State<_IniDetail> {
  final s = ShopStore.instance;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    s.addListener(_up);
  }

  void _up() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    s.removeListener(_up);
    super.dispose();
  }

  Future<void> _cancel(Map x) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تلغي طلبك؟'),
        content: Text('${x['t']}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('خليه'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('الغيه'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    final uid = Auth.instance.uid;
    final done = await Auth.instance.patchAs('', {
      'shopInitReq/${widget.id}/$uid': null,
      'shopInitJoin/${widget.id}/$uid': null,
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (done) {
      s.markLeft(widget.id);
      shopToast(context, 'انلغى طلبك');
    } else {
      shopToast(context, 'ما انلغى، يمكن الطلب صار بالطريق');
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = s.inits.where((y) => y['id'] == widget.id).firstOrNull;
    if (x == null) return Scaffold(appBar: AppBar());
    final now = DateTime.now().millisecondsSinceEpoch,
        uid = Auth.instance.uid,
        id = widget.id;
    final mine = iniMine(s.joins, id, uid),
        over = iniOver(x, now),
        left = iniLeft(x, s.joins);
    final r = s.req[id],
        st = iniStatus(r),
        pos = iniPos(id, s.joins, r, uid),
        link = shopHttps(x['link']);
    final when = iniWhen(x, now), end = _n(x['end']);
    final proof = [
      for (final p
          in (x['proof'] is Map ? (x['proof'] as Map).values : const []))
        if (shopImg(p).isNotEmpty) shopImg(p),
    ].take(8).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 30),
        children: [
          if (shopImg(x['img']).isNotEmpty)
            AspectRatio(
              aspectRatio: 16 / 10,
              child: NetImage(shopImg(x['img']), fit: BoxFit.cover),
            )
          else
            const SizedBox(
              height: 140,
              child: ColoredBox(
                color: Color(0xFFECFDF5),
                child: Center(
                  child: Icon(
                    Icons.card_giftcard_rounded,
                    size: 64,
                    color: AppColors.green,
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Wrap(
                  spacing: 6,
                  children: [
                    Chip(
                      avatar: Icon(Icons.card_giftcard_rounded, size: 16),
                      label: Text('مجاني'),
                    ),
                    Chip(
                      avatar: Icon(Icons.local_shipping_outlined, size: 16),
                      label: Text('توصيل مجاني'),
                    ),
                  ],
                ),
                Text(
                  '${x['t']}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 12,
                  children: [
                    if ('${x['place'] ?? ''}'.isNotEmpty)
                      Text(
                        '📍 ${x['place']}',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    if (end > 0)
                      Text(
                        '📅 ${_date(end)}${when.isNotEmpty ? ' · $when' : ''}',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                  ],
                ),
                if ('${x['d'] ?? ''}'.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('${x['d']}', style: const TextStyle(height: 1.6)),
                ],
                if (proof.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    '📷 صور من التوصيل',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 90,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final p in proof)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: GestureDetector(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => Scaffold(
                                    backgroundColor: Colors.black,
                                    appBar: AppBar(
                                      backgroundColor: Colors.black,
                                      foregroundColor: Colors.white,
                                    ),
                                    body: InteractiveViewer(
                                      child: Center(
                                        child: NetImage(p, fit: BoxFit.contain),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 90,
                                  height: 90,
                                  child: NetImage(p, fit: BoxFit.cover),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (Auth.instance.signedIn && left != null && !mine) ...[
                  Text(
                    left > 0
                        ? '${shopFmt(left)} باقي من أصل ${shopFmt(x['goal'])}'
                        : 'خلصت الكمية',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: (left / (_n(x['goal']) > 0 ? _n(x['goal']) : 1))
                        .clamp(0, 1)
                        .toDouble(),
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(height: 12),
                ],
                if (mine) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _stColor(st.$2).withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          st.$1,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: _stColor(st.$2),
                          ),
                        ),
                        if ('${r?['msg'] ?? ''}'.isNotEmpty)
                          Text(
                            'ملاحظة من الإدارة: ${r!['msg']}',
                            style: const TextStyle(color: AppColors.copper),
                          ),
                        if (r != null) ...[
                          Text(
                            '${r['gov'] ?? ''} · ${r['dist'] ?? ''} · ${r['near'] ?? ''}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          Text(
                            iniPhoneFmt(r['phone']),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (pos > 0) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: cardDecoration(radius: 14),
                      child: Row(
                        children: [
                          Column(
                            children: [
                              const Text(
                                'دورك',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                              Text(
                                shopFmt(pos),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 26,
                                  color: Color(0xFF2563EB),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              '${pos == 1 ? 'انت الأول بالدور! طلبك هو الجاي.' : 'قدامك ${shopFmt(pos - 1)} ${pos - 1 == 1 ? 'طلب' : 'طلبات'}.'}\n'
                              'الطلبات تطلع بالدور حسب وكت الطلب، والرقم ينزل وحده كل ما يطلع طلب.',
                              style: const TextStyle(fontSize: 12, height: 1.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (!RegExp(r'^(done|rejected|cancel)$')
                      .hasMatch('${r?['st'] ?? ''}')) ...[
                    const SizedBox(height: 10),
                    Text(
                      '⏳ ${s.waitNote}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                        height: 1.5,
                      ),
                    ),
                  ],
                  if (r != null && r['st'] == 'new') ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => _cancel(x),
                      icon: const Icon(Icons.undo_rounded),
                      label: const Text('الغي طلبي'),
                    ),
                  ],
                  if (link.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () =>
                          openLink(context, link, title: '${x['t']}'),
                      icon: const Icon(Icons.chat_bubble_outline_rounded),
                      label: const Text('رابط المبادرة'),
                    ),
                  const SizedBox(height: 12),
                  const Text(
                    'إذا عندك استفسار تواصل ويانا:',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  contactButtons(),
                ] else if (over)
                  const Text(
                    'هذي المبادرة خلصت. شكراً لكل اللي شاركوا.',
                    textAlign: TextAlign.center,
                  )
                else if (left != null && left <= 0)
                  const Text(
                    'خلصت الكمية. تابعنا، تنزل مبادرات ثانية قريب.',
                    textAlign: TextAlign.center,
                  )
                else
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: () => iniRequest(context, id),
                    icon: const Icon(Icons.card_giftcard_rounded),
                    label: const Text('اطلبه مجاناً'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _date(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.year}/${d.month}/${d.day}';
}

// ---------------------------------------------------------------------------
// Asking for one: login, the Telegram check, the address
// ---------------------------------------------------------------------------

Future<void> iniRequest(BuildContext context, String id) async {
  final s = ShopStore.instance;
  final x = s.inits.where((y) => y['id'] == id).firstOrNull;
  if (x == null) return;
  if (!await shopNeedLogin(context, 'سجّل دخولك حتى تطلب')) return;
  if (!context.mounted) return;
  if (s.joins.isEmpty) await s.loadJoins();
  if (!context.mounted) return;
  final now = DateTime.now().millisecondsSinceEpoch;
  if (iniOver(x, now)) return shopToast(context, 'هذي المبادرة خلصت');
  if (iniMine(s.joins, id, Auth.instance.uid)) {
    openIni(context, id);
    return;
  }
  final l = iniLeft(x, s.joins);
  if (l != null && l <= 0) return shopToast(context, 'خلصت الكمية');
  if (s.tgOn && now - s.tgOkAt >= 20 * 60000) {
    final m = s.tgMine;
    if (!(m != null && m['ok'] == true && _n(m['id']) > 0)) {
      final ok = await Navigator.of(context)
          .push<bool>(MaterialPageRoute(builder: (_) => TgGatePage(id: id)));
      if (ok != true || !context.mounted) return;
    }
  }
  await Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => _IniForm(id: id)));
}

class _IniForm extends StatefulWidget {
  const _IniForm({required this.id});
  final String id;
  @override
  State<_IniForm> createState() => _IniFormState();
}

class _IniFormState extends State<_IniForm> {
  final s = ShopStore.instance;
  final dist = TextEditingController(),
      near = TextEditingController(),
      phone = TextEditingController();
  String gov = '';
  // '' the form, busy, fail, done
  String stage = '';

  @override
  void initState() {
    super.initState();
    _fill();
    if (s.tgOn &&
        DateTime.now().millisecondsSinceEpoch - s.tgOkAt >= 20 * 60000) {
      _quiet();
    }
  }

  Future<void> _fill() async {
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
      phone.text = iniPhoneFmt(d['phone'] ?? u['phone'] ?? '');
    });
  }

  /// Behind the open form: only a student who left the channel sees anything.
  Future<void> _quiet() async {
    try {
      final r = await iniWorker('tgcheck');
      if (r['ok'] == true) {
        s.tgOkAt = DateTime.now().millisecondsSinceEpoch;
      } else if (r['linked'] == true && mounted && stage == '') {
        _toGate('no', {'u': r['u'], 'n': r['n'], 'left': true});
      }
    } catch (_) {}
  }

  void _toGate(String step, Map info) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            TgGatePage(id: widget.id, step: step, info: info, thenForm: true),
      ),
    );
  }

  @override
  void dispose() {
    for (final c in [dist, near, phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    final ph = iniPhone(phone.text),
        d = dist.text.trim(),
        nr = near.text.trim();
    if (gov.isEmpty) return shopToast(context, 'اختار محافظتك');
    if (d.length < 2) return shopToast(context, 'اكتب القضاء');
    if (nr.length < 3) return shopToast(context, 'اكتب أقرب نقطة دالة');
    if (!RegExp(r'^07\d{9}$').hasMatch(ph)) {
      return shopToast(context, 'رقم الهاتف لازم يكون 11 رقم ويبدي بـ 07');
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(
      'iniAddr',
      jsonEncode({'gov': gov, 'dist': d, 'near': nr, 'phone': ph}),
    );
    setState(() => stage = 'busy');
    final id = widget.id, uid = Auth.instance.uid!;
    if (s.tgOn &&
        DateTime.now().millisecondsSinceEpoch - s.tgOkAt >= 20 * 60000) {
      try {
        final c = await iniWorker('tgcheck');
        if (c['ok'] == true) {
          s.tgOkAt = DateTime.now().millisecondsSinceEpoch;
        } else if (c['linked'] == true) {
          if (mounted) _toGate('no', {'u': c['u'], 'n': c['n'], 'left': true});
          return;
        }
      } catch (_) {}
    }
    final name =
        '${(await MyProfile.get().catchError((_) => const {}))['fullName'] ?? 'طالب'}';
    final rec = {
      'at': {'.sv': 'timestamp'},
      'n': name.length > 60 ? name.substring(0, 60) : name,
      'phone': ph,
      'gov': gov,
      'dist': d.length > 60 ? d.substring(0, 60) : d,
      'near': nr.length > 150 ? nr.substring(0, 150) : nr,
      'st': 'new',
    };
    Future<int> write() => Auth.instance.patchCode('', {
      'shopInitReq/$id/$uid': rec,
      'shopInitJoin/$id/$uid': {
        'at': {'.sv': 'timestamp'},
        'g': gov,
      },
    });
    Future<Object> run() async {
      var c = await write();
      if (c == 200) return true;
      if ((c == 401 || c == 403) && s.tgOn) {
        // usually the channel check is older than 30 minutes: ask again
        try {
          final t = await iniWorker('tgcheck');
          if (t['ok'] != true) return t['linked'] == true ? 'left' : false;
          s.tgOkAt = DateTime.now().millisecondsSinceEpoch;
        } catch (_) {
          return false;
        }
        c = await write();
        return c == 200;
      }
      return false;
    }

    final res = await Future.wait([
      run().timeout(const Duration(seconds: 20), onTimeout: () => false),
      Future.delayed(const Duration(milliseconds: 1500)),
    ]);
    if (!mounted) return;
    if (res[0] == 'left') {
      s.tgOkAt = 0;
      return _toGate('no', {'left': true});
    }
    if (res[0] != true) return setState(() => stage = 'fail');
    s.markJoined(id, {
      'st': 'new',
      'gov': gov,
      'dist': d,
      'near': nr,
      'phone': ph,
    });
    HapticFeedback.mediumImpact();
    setState(() => stage = 'done');
  }

  @override
  Widget build(BuildContext context) {
    final x =
        s.inits.where((y) => y['id'] == widget.id).firstOrNull ?? const {};
    InputDecoration dec(String l, IconData i, [String h = '']) =>
        InputDecoration(
          labelText: l,
          hintText: h,
          prefixIcon: Icon(i),
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        );
    final body = switch (stage) {
      'busy' => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text(
              'جاري إرسال طلبك...',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            Text('لحظات بس', style: TextStyle(color: AppColors.muted)),
          ],
        ),
      ),
      'fail' => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cancel_rounded, color: AppColors.red, size: 64),
            const Text(
              'ما وصل طلبك',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            const Text(
              'تأكد من النت وحاول مرة ثانية',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => setState(() => stage = ''),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('حاول مرة ثانية'),
            ),
          ],
        ),
      ),
      'done' => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.elasticOut,
            builder: (_, t, c) => Transform.scale(scale: t, child: c),
            child: const Icon(
              Icons.check_circle_rounded,
              color: AppColors.green,
              size: 96,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'تم إرسال طلبك بنجاح',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
          ),
          const Text(
            'راح نتواصل وياك على رقمك ونوصلك الطلب مجاناً',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 10),
          Text(
            '⏳ ${s.waitNote}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('تمام'),
          ),
          const SizedBox(height: 14),
          const Text(
            'إذا عندك استفسار تواصل ويانا:',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          contactButtons(),
        ],
      ),
      _ => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              _thumb(x, 56),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${x['t'] ?? ''}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const Text(
                      '🚚 مجاني ويوصلك لباب البيت',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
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
          const SizedBox(height: 12),
          TextField(
            controller: dist,
            maxLength: 60,
            decoration: dec(
              'القضاء',
              Icons.location_city_outlined,
              'مثلاً: الكرخ، الزبير، المحمودية',
            ),
          ),
          TextField(
            controller: near,
            maxLength: 150,
            decoration: dec(
              'أقرب نقطة دالة',
              Icons.place_outlined,
              'مثلاً: قرب جامع الرحمن، مقابل مدرسة النور',
            ),
          ),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            maxLength: 13,
            onChanged: (v) {
              final f = iniPhoneFmt(v);
              if (f != v) {
                phone.value = TextEditingValue(
                  text: f,
                  selection: TextSelection.collapsed(offset: f.length),
                );
              }
              setState(() {});
            },
            decoration: dec('رقم الهاتف', Icons.phone_outlined, '07XX XXX XXXX')
                .copyWith(
                  suffixIcon:
                      RegExp(r'^07\d{9}$').hasMatch(iniPhone(phone.text))
                      ? const Icon(Icons.check_circle, color: AppColors.green)
                      : null,
                ),
          ),
          const Text(
            '🔒 معلوماتك تشوفها إدارة التطبيق بس، حتى نوصلك الطلب.',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: _send,
            icon: const Icon(Icons.send_rounded),
            label: const Text('إرسال'),
          ),
        ],
      ),
    };
    return PopScope(
      canPop: stage != 'busy',
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: const Text('معلومات التوصيل')),
        body: body,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The Telegram channel check
// ---------------------------------------------------------------------------

/// step: check (asking the server), join (no account linked yet), wait (the
/// bot was opened, waiting for Start), no (not in the channel), err.
/// Pops true once the student is found in the channel (or opens the form
/// with [thenForm]).
class TgGatePage extends StatefulWidget {
  const TgGatePage({
    super.key,
    required this.id,
    this.step = 'check',
    this.info = const {},
    this.thenForm = false,
  });
  final String id, step;
  final Map info;
  final bool thenForm;
  @override
  State<TgGatePage> createState() => _TgGatePageState();
}

class _TgGatePageState extends State<TgGatePage> {
  final s = ShopStore.instance;
  late String step = widget.step;
  late Map info = widget.info;
  ({String code, String bot, int got})? code;
  bool prepping = false, checking = false;
  Timer? _poll, _tm;
  String? _stamp;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onResume: () {
        if (step == 'wait' || step == 'join' || step == 'no') _run(quiet: true);
      },
    );
    _go(step, info);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tm?.cancel();
    _life.dispose();
    super.dispose();
  }

  bool get _needBot =>
      step == 'join' ||
      step == 'wait' ||
      (step == 'err' && info['relink'] == true);

  void _go(String st, [Map i = const {}]) {
    if (!mounted) return;
    setState(() {
      step = st;
      info = i;
    });
    if (st == 'check') _run();
    if (_needBot) {
      _listen();
      final ready =
          code != null &&
          DateTime.now().millisecondsSinceEpoch - code!.got < 10 * 60000;
      if (!ready) _prep();
    }
    if (st == 'wait') {
      _startPoll();
    } else {
      _poll?.cancel();
      _poll = null;
    }
  }

  String _errMsg(Object e) => switch ('$e') {
    'no_bot' => 'التحقق مو شغال هسه، حاول بعدين.',
    'slow_down' => 'انتظر دقيقة وحاول مرة ثانية.',
    'telegram' => 'التلكرام ما رد علينا هسه، حاول بعد دقيقة.',
    _ => 'ما كدرنا نتحقق، تأكد من النت وحاول مرة ثانية.',
  };

  Future<void> _run({bool quiet = false}) async {
    Map r;
    try {
      r = await iniWorker('tgcheck');
    } catch (e) {
      if (quiet || !mounted) return;
      _go('err', {
        'msg': _errMsg(e),
        'relink': step == 'join' || step == 'wait',
      });
      return;
    }
    if (!mounted) return;
    if (r['ok'] == true) return _passed();
    if (quiet) return;
    if (r['linked'] == true) {
      _go('no', {'u': r['u'], 'n': r['n']});
    } else {
      _go('join');
    }
  }

  void _passed() {
    _poll?.cancel();
    _tm?.cancel();
    s.tgOkAt = DateTime.now().millisecondsSinceEpoch;
    shopToast(context, 'تم التحقق، انت مشترك بالقناة');
    if (widget.thenForm) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => _IniForm(id: widget.id)),
      );
    } else {
      Navigator.pop(context, true);
    }
  }

  Future<void> _prep() async {
    if (prepping) return;
    prepping = true;
    try {
      final r = await iniWorker('tglink');
      code = (
        code: '${r['code']}',
        bot: '${r['bot'] ?? s.tg['bot'] ?? ''}',
        got: DateTime.now().millisecondsSinceEpoch,
      );
      prepping = false;
      if (mounted) _go(step == 'err' ? 'join' : step, info);
    } catch (e) {
      prepping = false;
      if (mounted) {
        _go('err', {
          'msg': '$e' == 'no_bot'
              ? 'التحقق مو شغال هسه، حاول بعدين.'
              : 'ما كدرنا نجهز رابط البوت، تأكد من النت وحاول مرة ثانية.',
        });
      }
    }
  }

  /// The bot writes tgMember/{uid}: any change after this screen opened is
  /// the answer.
  void _listen() {
    if (_tm != null) return;
    final uid = Auth.instance.uid;
    Future<void> read() async {
      Object? v;
      try {
        v = await Auth.instance.getAs('tgMember/$uid');
      } catch (_) {
        return;
      }
      final m = v is Map ? v : null;
      final st = m == null ? '' : '${m['at']}:${m['id']}:${m['ok']}';
      if (_stamp == null) {
        _stamp = st;
        return;
      }
      if (st == _stamp || m == null || !mounted) return;
      _stamp = st;
      s.tgMine = m;
      if (m['ok'] == true) {
        _passed();
      } else {
        _go('no', {'u': m['u'], 'n': m['n']});
      }
    }

    read();
    _tm = Timer.periodic(const Duration(seconds: 4), (_) => read());
  }

  void _startPoll() {
    if (_poll != null) return;
    final started = DateTime.now();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) {
      if (step != 'wait') return;
      if (DateTime.now().difference(started).inSeconds > 180) {
        _poll?.cancel();
        _poll = null;
        _go('wait', {'long': true});
        return;
      }
      _run(quiet: true);
    });
  }

  Future<void> _openBot() async {
    final c = code;
    if (c == null) return;
    await openTelegram(
      'https://t.me/${Uri.encodeComponent(c.bot)}?start=${Uri.encodeComponent(c.code)}',
    );
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted && step != 'wait') _go('wait');
    });
  }

  @override
  Widget build(BuildContext context) {
    final ch = '${s.tg['ch'] ?? ''}';
    final ready = code != null;
    Widget msg(IconData i, String t, [Color c = AppColors.muted]) => Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(i, color: c, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(height: 1.5))),
        ],
      ),
    );
    final who = '${info['u'] ?? ''}'.isNotEmpty
        ? '@${info['u']}'
        : '${info['n'] ?? ''}';
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('التحقق من الاشتراك')),
      body: step == 'check'
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 14),
                  Text(
                    'نتأكد من اشتراكك بالقناة...',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(18),
              children: [
                const Icon(
                  Icons.send_rounded,
                  size: 56,
                  color: Color(0xFF229ED9),
                ),
                const SizedBox(height: 8),
                Text(
                  _needBot
                      ? 'ضغطة وحدة وتطلب'
                      : 'لازم تكون مشترك بقناتنا على التلكرام',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _needBot
                      ? 'الأشياء المجانية لمشتركين قناة @$ch. اضغط الزر، ينفتح بوت القناة، اضغط Start وارجع. إذا انت مشترك من قبل لا تطلع ولا ترجع.'
                      : 'الأشياء المجانية لمشتركين قناة @$ch.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted, height: 1.5),
                ),
                if (step == 'no' && info['left'] == true)
                  msg(
                    Icons.cancel_outlined,
                    'يبين طلعت من القناة${who.isNotEmpty ? ' (حسابك $who)' : ''}. حتى تطلب لازم ترجع تشترك، وبعدها اضغط تحقق.',
                    AppColors.red,
                  ),
                if (step == 'no' && info['left'] != true)
                  msg(
                    Icons.cancel_outlined,
                    '${who.isNotEmpty ? 'حساب التلكرام $who مو مشترك بالقناة.' : 'حساب التلكرام اللي ربطته مو مشترك بالقناة.'} اشترك بالقناة بنفس هذا الحساب وارجع اضغط تحقق.\n'
                    '• إذا طلبت الانضمام وبعده ينتظر موافقة، انتظر لحد ما ينقبل.\n'
                    '• إذا مشترك بحساب تلكرام ثاني، اضغط "اربط حساب تلكرام ثاني" تحت.',
                    AppColors.red,
                  ),
                if (step == 'err')
                  msg(
                    Icons.wifi_off_rounded,
                    '${info['msg'] ?? 'ما كدرنا نتحقق هسه، حاول مرة ثانية.'}',
                    AppColors.red,
                  ),
                if (step == 'wait')
                  msg(
                    Icons.hourglass_top_rounded,
                    info['long'] == true
                        ? 'بعدنا ننتظر جواب البوت. تأكد ضغطت Start بالبوت، أو اضغط الزر مرة ثانية.'
                        : 'انفتح البوت بالتلكرام. اضغط Start (أو بدء) هناك وارجع هنا، التحقق يصير وحده.',
                  ),
                const SizedBox(height: 16),
                if (_needBot) ...[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                      backgroundColor: const Color(0xFF229ED9),
                    ),
                    onPressed: ready ? _openBot : null,
                    icon: ready
                        ? const Icon(Icons.verified_user_outlined)
                        : const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                    label: Text(
                      !ready
                          ? 'لحظة... نجهز رابط البوت'
                          : step == 'wait'
                          ? 'افتح البوت مرة ثانية'
                          : 'تحقق من اشتراكي',
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        openTelegram('https://t.me/${Uri.encodeComponent(ch)}'),
                    child: const Text('مو مشترك بعد؟ اشترك بالقناة'),
                  ),
                ] else ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: () =>
                        openTelegram('https://t.me/${Uri.encodeComponent(ch)}'),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: Text('1. اشترك بالقناة  t.me/$ch'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: checking
                        ? null
                        : () async {
                            setState(() => checking = true);
                            await _run();
                            if (mounted) setState(() => checking = false);
                          },
                    icon: const Icon(Icons.verified_user_outlined),
                    label: Text(
                      step == 'no'
                          ? '2. اشتركت، تحقق مرة ثانية'
                          : '2. تحقق من اشتراكي',
                    ),
                  ),
                ],
                if (step == 'no')
                  TextButton.icon(
                    onPressed: () {
                      code = null;
                      _go('join');
                    },
                    icon: const Icon(Icons.repeat_rounded),
                    label: const Text('اربط حساب تلكرام ثاني'),
                  ),
                const SizedBox(height: 10),
                const Text(
                  'ℹ️ هاي بس أول مرة. بعدها التحقق يصير وحده من التطبيق بدون ما تسوي شي.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Donations
// ---------------------------------------------------------------------------

typedef DonKinds = ({bool books, bool money, List<Map> pay});

DonKinds donKinds(Map c) {
  final pay = [
    for (final x
        in (c['pay'] is Map
            ? (c['pay'] as Map).values
            : c['pay'] is List
            ? c['pay'] as List
            : const []))
      if (x is Map &&
          '${x['n'] ?? ''}'.isNotEmpty &&
          '${x['v'] ?? ''}'.isNotEmpty)
        x,
  ];
  return (
    books: c['books'] != false,
    money: c['money'] == true && pay.isNotEmpty,
    pay: pay,
  );
}

Future<void> openDonations(BuildContext context) async {
  if (!await shopNeedLogin(context, 'سجّل دخولك حتى تتبرع')) return;
  if (!context.mounted) return;
  await Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const DonationsPage()));
}

class DonationsPage extends StatefulWidget {
  const DonationsPage({super.key});
  @override
  State<DonationsPage> createState() => _DonationsPageState();
}

class _DonationsPageState extends State<DonationsPage> {
  final s = ShopStore.instance;
  List<Map>? mine;
  // menu, book, money, thanks
  String view = 'menu', sent = '';
  bool busy = false;
  // the form
  String what = 'm',
      stage = 'السادس العلمي',
      cond = 'used',
      how = 'pick',
      gov = '';
  String amt = '10000', payN = '';
  bool anon = false;
  String img = '', imgNote = '';
  final d = TextEditingController(),
      ph = TextEditingController(),
      nm = TextEditingController();
  final amtO = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [d, ph, nm, amtO]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final a = Auth.instance;
    final out = <Map>[];
    try {
      final v = await a.getAs('donations/${a.uid}');
      if (v is Map) {
        v.forEach((k, e) {
          if (e is Map) out.add({...e, 'id': '$k'});
        });
      }
    } catch (_) {}
    out.sort((x, y) => _n(y['at']).compareTo(_n(x['at'])));
    final p = await SharedPreferences.getInstance();
    Map addr = {};
    try {
      final v = jsonDecode(p.getString('iniAddr') ?? '{}');
      if (v is Map) addr = v;
    } catch (_) {}
    Map u = {};
    try {
      u = await MyProfile.get();
    } catch (_) {}
    if (!mounted) return;
    final k = donKinds(s.don);
    setState(() {
      mine = out;
      final g = normalizeGov('${addr['gov'] ?? u['governorate'] ?? ''}');
      gov = iraqGovernorates.contains(g) ? g : '';
      ph.text = iniPhoneFmt(addr['phone'] ?? u['phone'] ?? '');
      nm.text = '${u['fullName'] ?? ''}';
      payN = k.pay.isNotEmpty ? '${k.pay.first['n']}' : '';
      if (out.isEmpty && !(k.books && k.money)) {
        view = k.books ? 'book' : 'money';
      }
    });
  }

  Future<void> _pic() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (f == null) return;
      final out = shrinkToJpeg(await f.readAsBytes());
      setState(() {
        img = out ?? '';
        imgNote = out == null
            ? 'الصورة كبيرة، جرّب لقطة شاشة'
            : '✓ انضافت الصورة';
      });
    } catch (_) {
      setState(() => imgNote = 'ما كدرت أقرا الصورة');
    }
  }

  Future<void> _send(String kind) async {
    if (busy) return;
    final phone = iniPhone(ph.text);
    if (!RegExp(r'^07\d{9}$').hasMatch(phone)) {
      return shopToast(context, 'رقم الهاتف لازم يكون 11 رقم ويبدي بـ 07');
    }
    Map<String, dynamic> rec;
    if (kind == 'book') {
      final dd = d.text.trim();
      if (dd.length < 3) return shopToast(context, 'اكتب شنو تتبرع بالضبط');
      if (gov.isEmpty) return shopToast(context, 'اختار محافظتك');
      final u = await MyProfile.get().catchError((_) => const {});
      final n = '${u['fullName'] ?? 'طالب'}';
      rec = {
        'at': {'.sv': 'timestamp'},
        'k': 'book',
        'n': n.length > 60 ? n.substring(0, 60) : n,
        'phone': phone,
        'gov': gov,
        'what': what,
        'stage': stage,
        'd': dd.length > 300 ? dd.substring(0, 300) : dd,
        'cond': cond,
        'how': how,
        'st': 'new',
      };
      final p = await SharedPreferences.getInstance();
      Map o = {};
      try {
        final v = jsonDecode(p.getString('iniAddr') ?? '{}');
        if (v is Map) o = v;
      } catch (_) {}
      await p.setString(
        'iniAddr',
        jsonEncode({...o, 'gov': gov, 'phone': phone}),
      );
    } else {
      final a = amt == 'o' ? _n(iniDigits(amtO.text)) : _n(amt);
      if (a < 250) return shopToast(context, 'اكتب المبلغ');
      final n = anon
          ? 'فاعل خير'
          : (nm.text.trim().isEmpty ? 'فاعل خير' : nm.text.trim());
      rec = {
        'at': {'.sv': 'timestamp'},
        'k': 'money',
        'n': n.length > 60 ? n.substring(0, 60) : n,
        'phone': phone,
        'amt': a > 100000000 ? 100000000 : a,
        'pay': payN.length > 30 ? payN.substring(0, 30) : payN,
        'st': 'new',
        if (img.isNotEmpty) 'img': img,
      };
    }
    setState(() => busy = true);
    final ok = await Auth.instance.putAs(
      'donations/${Auth.instance.uid}/${shopNewId()}',
      rec,
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      return shopToast(
        context,
        'ما وصل، تأكد من النت وحاول (أو التبرع متوقف هسه)',
      );
    }
    HapticFeedback.mediumImpact();
    setState(() {
      sent = kind;
      view = 'thanks';
    });
  }

  Future<void> _cancel(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تلغي هذا التبرع؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('خليه'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('الغيه'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final done = await Auth.instance.putAs(
      'donations/${Auth.instance.uid}/$id',
      null,
    );
    if (!mounted) return;
    shopToast(context, done ? 'انلغى' : 'ما صار، حاول مرة ثانية');
    if (done) _load();
  }

  Widget _chips(
    List<(String, String)> opts,
    String cur,
    void Function(String) on,
  ) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final (v, t) in opts)
        ChoiceChip(
          label: Text(t),
          selected: v == cur,
          onSelected: (_) => setState(() => on(v)),
        ),
    ],
  );

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
  );

  InputDecoration _dec([String h = '']) => InputDecoration(
    hintText: h,
    isDense: true,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
  );

  @override
  Widget build(BuildContext context) {
    final k = donKinds(s.don);
    final title = switch (view) {
      'book' => '📚 تبرع ملازم وكتب',
      'money' => '💵 تبرع بمبلغ',
      'thanks' => 'شكراً إلك',
      _ => 'شلون تريد تتبرع؟',
    };
    return PopScope(
      canPop:
          view == 'menu' ||
          view == 'thanks' ||
          !(k.books && k.money) && (mine ?? const []).isEmpty,
      onPopInvokedWithResult: (did, _) {
        if (!did) setState(() => view = 'menu');
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: Text(title)),
        body: mine == null
            ? const Center(child: CircularProgressIndicator())
            : switch (view) {
                'book' => _book(),
                'money' => _money(k),
                'thanks' => _thanks(),
                _ => _menu(k),
              },
      ),
    );
  }

  Widget _thanks() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const Text(
        '💚',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 64),
      ),
      const Text(
        'شكراً إلك!',
        textAlign: TextAlign.center,
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
      ),
      const SizedBox(height: 8),
      Text(
        sent == 'book'
            ? 'وصلنا تبرعك. راح نتواصل وياك على رقمك حتى نرتب الاستلام، وتوصل لطالب يحتاجها.'
            : 'وصلنا خبرك. نأكد وصول المبلغ ونشكرك برسالة.',
        textAlign: TextAlign.center,
        style: const TextStyle(height: 1.6),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('تمام'),
      ),
    ],
  );

  Widget _menu(DonKinds k) {
    const st = {
      'new': ('وصلنا، ننتظر نراجعه', Color(0xFFB45309)),
      'got': ('استلمناه، شكراً إلك 💚', Color(0xFF047857)),
      'done': ('وصل لطالب يحتاجه 💚', Color(0xFF047857)),
      'rejected': ('انلغى', Color(0xFFB91C1C)),
    };
    Widget opt(String e, Color bg, String t, String sub, String go) => Card(
      child: ListTile(
        onTap: () => setState(() => view = go),
        leading: CircleAvatar(backgroundColor: bg, child: Text(e)),
        title: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(sub),
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (k.books)
          opt(
            '📚',
            const Color(0xFFD1FAE5),
            'تبرع ملازم وكتب',
            'ملازم أو كتب مستعملة أو جديدة. نجي ناخذها منك أو تسلّمها، وتوصل لطالب يحتاجها.',
            'book',
          ),
        if (k.money)
          opt(
            '💵',
            const Color(0xFFE0F2FE),
            'تبرع بمبلغ',
            'أي مبلغ يساعدنا نطبع ملازم ونوصل أشياء مجانية للطلاب.',
            'money',
          ),
        if (mine!.isNotEmpty) ...[
          _label('تبرعاتي'),
          for (final x in mine!.take(8))
            Card(
              child: ListTile(
                leading: Text(
                  x['k'] == 'money' ? '💵' : '📚',
                  style: const TextStyle(fontSize: 22),
                ),
                title: Text(
                  x['k'] == 'money'
                      ? '${shopFmt(x['amt'])} د.ع'
                      : '${x['d'] ?? 'ملازم وكتب'}',
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (st[x['st']] ?? st['new']!).$1,
                      style: TextStyle(color: (st[x['st']] ?? st['new']!).$2),
                    ),
                    if ('${x['msg'] ?? ''}'.isNotEmpty) Text('${x['msg']}'),
                  ],
                ),
                trailing: x['st'] == 'new'
                    ? TextButton(
                        onPressed: () => _cancel('${x['id']}'),
                        child: const Text('إلغاء'),
                      )
                    : null,
              ),
            ),
        ],
      ],
    );
  }

  Widget _book() => ListView(
    padding: const EdgeInsets.all(14),
    children: [
      _label('شنو تتبرع؟'),
      _chips(
        [('m', 'ملازم'), ('b', 'كتب'), ('mb', 'الاثنين')],
        what,
        (v) => what = v,
      ),
      _label('المرحلة'),
      _chips(
        [
          ('السادس العلمي', 'السادس العلمي'),
          ('السادس الأدبي', 'السادس الأدبي'),
          ('غيرها', 'غيرها'),
        ],
        stage,
        (v) => stage = v,
      ),
      _label('شنو هي بالضبط؟ (المواد، كم وحدة)'),
      TextField(
        controller: d,
        maxLength: 300,
        decoration: _dec('مثلاً: ملزمة فيزياء + كيمياء، 3 كتب'),
      ),
      _label('حالتها'),
      _chips(
        [
          ('new', 'جديدة'),
          ('used', 'مستعملة ونظيفة'),
          ('written', 'بيها كتابة'),
        ],
        cond,
        (v) => cond = v,
      ),
      _label('المحافظة'),
      DropdownButtonFormField<String>(
        initialValue: gov.isEmpty ? null : gov,
        decoration: _dec(),
        hint: const Text('اختار محافظتك'),
        items: [
          for (final g in iraqGovernorates)
            DropdownMenuItem(value: g, child: Text(g)),
        ],
        onChanged: (v) => setState(() => gov = v ?? ''),
      ),
      _label('رقم الهاتف'),
      TextField(
        controller: ph,
        keyboardType: TextInputType.phone,
        textDirection: TextDirection.ltr,
        maxLength: 20,
        decoration: _dec('07XX XXX XXXX'),
      ),
      _label('شلون توصلنا؟'),
      _chips(
        [('pick', 'تعالوا خذوها مني'), ('drop', 'أسلّمها بنفسي')],
        how,
        (v) => how = v,
      ),
      const SizedBox(height: 16),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: busy ? null : () => _send('book'),
        child: Text(busy ? 'جاي يرسل...' : 'إرسال التبرع 💚'),
      ),
      const Text(
        'نتواصل وياك على رقمك حتى نرتب الاستلام.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: AppColors.muted),
      ),
    ],
  );

  Widget _money(DonKinds k) => ListView(
    padding: const EdgeInsets.all(14),
    children: [
      _label('المبلغ (دينار)'),
      _chips(
        [
          ('5000', '5,000'),
          ('10000', '10,000'),
          ('25000', '25,000'),
          ('50000', '50,000'),
          ('o', 'مبلغ ثاني'),
        ],
        amt,
        (v) => amt = v,
      ),
      if (amt == 'o') ...[
        const SizedBox(height: 8),
        TextField(
          controller: amtO,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          maxLength: 12,
          decoration: _dec('اكتب المبلغ'),
        ),
      ],
      _label('حوّل على وحدة من هذني'),
      for (final x in k.pay)
        Card(
          child: ListTile(
            title: Text(
              '${x['n']}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: SelectableText(
              '${x['v']}',
              textDirection: TextDirection.ltr,
            ),
            trailing: TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: '${x['v']}'));
                if (mounted) shopToast(context, 'انسخ الرقم');
              },
              child: const Text('نسخ'),
            ),
          ),
        ),
      _label('حوّلت على'),
      _chips(
        [for (final x in k.pay) ('${x['n']}', '${x['n']}')],
        payN,
        (v) => payN = v,
      ),
      _label('اسمك'),
      TextField(controller: nm, maxLength: 60, decoration: _dec()),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        value: anon,
        onChanged: (v) => setState(() => anon = v ?? false),
        title: const Text('اخفي اسمي (فاعل خير)'),
      ),
      _label('رقم الهاتف'),
      TextField(
        controller: ph,
        keyboardType: TextInputType.phone,
        textDirection: TextDirection.ltr,
        maxLength: 20,
        decoration: _dec('07XX XXX XXXX'),
      ),
      _label('صورة الحوالة (اختياري)'),
      OutlinedButton.icon(
        onPressed: _pic,
        icon: const Icon(Icons.image_outlined),
        label: const Text('اختار صورة'),
      ),
      if (imgNote.isNotEmpty)
        Text(
          imgNote,
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      const SizedBox(height: 16),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        onPressed: busy ? null : () => _send('money'),
        child: Text(busy ? 'جاي يرسل...' : 'حوّلت المبلغ ✅'),
      ),
      const Text(
        'نأكد وصول المبلغ ونشكرك برسالة.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: AppColors.muted),
      ),
    ],
  );
}
