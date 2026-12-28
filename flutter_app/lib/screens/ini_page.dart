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

import '../widgets/ak_icon.dart';
import '../data/admin_check.dart';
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
      icon: const AkIcon(Icons.camera_alt_outlined, color: Color(0xFFE1306C)),
      label: const Text('انستكرام @x.hxw'),
    ),
    OutlinedButton.icon(
      onPressed: () => openTelegram(shopTgGroup),
      icon: const AkIcon(Icons.send_rounded, color: Color(0xFF229ED9)),
      label: const Text('مجموعتنا على التلكرام'),
    ),
  ],
);

Color _stColor(String k) => switch (k) {
  'ok' => AppColors.green,
  'go' => AppColors.copper,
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
  bool _admin = false;

  @override
  void initState() {
    super.initState();
    s.addListener(_up);
    AdminCheck.mine().then((v) {
      if (mounted && v) setState(() => _admin = true);
    });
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

  static const _gold = Color(0xFFE9C987);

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
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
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
            if (_admin) _liveBox(now),
            if (mine.isNotEmpty) _mineBox(mine),
            if (live.isNotEmpty) ...[
              _head(
                Icons.redeem_rounded,
                'هدايا مفتوحة هسه',
                'أشياء مجانية توصلك لباب البيت',
                live.length,
              ),
              for (final x in live) _card(x, now),
            ],
            _donLine(),
            _howBox(),
            if (done.isNotEmpty) ...[
              const SizedBox(height: 6),
              _head(
                Icons.history_rounded,
                'مبادرات خلصت',
                'شكراً لكل اللي شاركوا',
                done.length,
              ),
              for (final x in done) _doneRow(x),
            ],
          ],
        ],
      ),
    );
  }

  Widget _head(IconData ic, String t, String sub, int n) => Padding(
    padding: const EdgeInsets.only(bottom: 10, top: 4),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.copperLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: AkIcon(ic, color: AppColors.copper, size: 19),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.greenLight,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '$n',
            style: const TextStyle(
              color: AppColors.green,
              fontWeight: FontWeight.w900,
              fontSize: 12,
            ),
          ),
        ),
      ],
    ),
  );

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
    Widget cell(int v, String l, IconData ic) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: .1)),
        ),
        child: Column(
          children: [
            AkIcon(ic, color: _gold, size: 18),
            const SizedBox(height: 2),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: v.toDouble()),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, t, _) => FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  shopFmt(t.round()),
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            Text(
              l,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.white.withValues(alpha: .7),
              ),
            ),
          ],
        ),
      ),
    );
    final cur = f.isEmpty ? null : f[feedI % f.length];
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
            color: AppColors.greenDark.withValues(alpha: .3),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            top: -30,
            end: -24,
            child: Icon(
              Icons.volunteer_activism_rounded,
              size: 150,
              color: Colors.white.withValues(alpha: .05),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.red,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, color: Colors.white, size: 7),
                          SizedBox(width: 4),
                          Text(
                            'مباشر',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'الأرقام الحقيقية',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _gold,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    if (Auth.instance.signedIn)
                      Flexible(
                        child: Text(
                          'اليوم ${shopFmt(n.today)} · آخر ساعة ${shopFmt(n.hour)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: .7),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text.rich(
                  TextSpan(
                    text: 'وصّلنا ',
                    children: [
                      TextSpan(
                        text: shopFmt(n.done),
                        style: const TextStyle(color: _gold, fontSize: 30),
                      ),
                      const TextSpan(text: ' هدية لأصحابها'),
                    ],
                  ),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    cell(n.asked, 'طلب', Icons.groups_outlined),
                    const SizedBox(width: 8),
                    cell(n.done, 'وصل لأصحابه', Icons.inventory_rounded),
                    const SizedBox(width: 8),
                    cell(
                      n.prog,
                      'بالطريق والتجهيز',
                      Icons.local_shipping_outlined,
                    ),
                  ],
                ),
                if (cur != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 400),
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, .5),
                            end: Offset.zero,
                          ).animate(a),
                          child: c,
                        ),
                      ),
                      child: Row(
                        key: ValueKey(cur.at),
                        children: [
                          const Icon(
                            Icons.auto_awesome,
                            size: 15,
                            color: _gold,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'طالب ${cur.g.isNotEmpty ? 'من ${cur.g} ' : ''}طلب ${cur.t}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            iniAgo(
                              cur.at,
                              DateTime.now().millisecondsSinceEpoch,
                            ),
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.white.withValues(alpha: .6),
                            ),
                          ),
                        ],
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

  Widget _howBox() => Container(
    margin: const EdgeInsets.only(bottom: 14),
    decoration: cardDecoration(radius: 20),
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: AppColors.greenLight,
          borderRadius: BorderRadius.circular(11),
        ),
        child: const Icon(
          Icons.hourglass_top_rounded,
          color: AppColors.green,
          size: 18,
        ),
      ),
      title: const Text(
        'ليش ممكن يتأخر طلبك؟',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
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
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => openDonations(context),
          child: Ink(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [AppColors.copper, Color(0xFFD08A4E)],
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.volunteer_activism_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        'تبرعك يوصل لطالب محتاج',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .8),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'تبرّع ‹',
                    style: TextStyle(
                      color: AppColors.copper,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mineBox(List<Map> mine) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: _gold, width: 1.5),
      boxShadow: [
        BoxShadow(
          color: _gold.withValues(alpha: .25),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.confirmation_number_rounded,
              color: AppColors.copper,
              size: 20,
            ),
            const SizedBox(width: 6),
            Text(
              mine.length > 1 ? 'طلباتك' : 'طلبك',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
          ],
        ),
        const SizedBox(height: 4),
        for (final x in mine) _mineRow(x),
        const Divider(height: 18),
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
    final c = _stColor(st.$2);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => openIni(context, id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            _thumb(x, 52),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${x['t']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          st.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: c,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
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
            if (pos > 0)
              Container(
                width: 56,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.green,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    const Text(
                      'دورك',
                      style: TextStyle(color: _gold, fontSize: 10),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        shopFmt(pos),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              const Icon(Icons.chevron_left, color: AppColors.muted),
          ],
        ),
      ),
    );
  }

  Widget _doneRow(Map x) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    decoration: cardDecoration(radius: 18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => openIni(context, '${x['id']}'),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            ColorFiltered(
              colorFilter: const ColorFilter.matrix([
                .33, .33, .33, 0, 0, //
                .33, .33, .33, 0, 0, //
                .33, .33, .33, 0, 0, //
                0, 0, 0, 1, 0,
              ]),
              child: _thumb(x, 48),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${x['t']}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.chip,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'خلصت',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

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
    final goal = _n(x['goal']);
    Widget meta(IconData i, String t, [bool red = false]) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: red ? AppColors.alertBg : AppColors.chip,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AkIcon(i, size: 13, color: red ? AppColors.red : AppColors.green),
          const SizedBox(width: 3),
          Text(
            t,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: red ? AppColors.red : AppColors.text,
            ),
          ),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: () => openIni(context, id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (shopImg(x['img']).isEmpty)
                        const ColoredBox(
                          color: AppColors.greenLight,
                          child: AkIcon(
                            Icons.card_giftcard_rounded,
                            size: 56,
                            color: AppColors.green,
                          ),
                        )
                      else
                        NetImage(shopImg(x['img']), fit: BoxFit.cover),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [.45, 1],
                            colors: [Colors.transparent, Color(0xCC0F3523)],
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        top: 12,
                        start: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _gold,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AkIcon(
                                Icons.card_giftcard_rounded,
                                size: 14,
                                color: AppColors.greenDark,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'مجاني · توصيل مجاني',
                                style: TextStyle(
                                  color: AppColors.greenDark,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (when.isNotEmpty)
                        PositionedDirectional(
                          top: 12,
                          end: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: .5),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  when,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      PositionedDirectional(
                        start: 14,
                        end: 14,
                        bottom: 12,
                        child: Text(
                          '${x['t']}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                            height: 1.3,
                            shadows: [
                              Shadow(color: Color(0x66000000), blurRadius: 8),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: 20,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      left: 18,
                      right: 18,
                      child: CustomPaint(painter: _Perf()),
                    ),
                    for (final l in [true, false])
                      Positioned(
                        top: 0,
                        left: l ? -10 : null,
                        right: l ? null : -10,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: const BoxDecoration(
                            color: AppColors.bg,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if ('${x['d'] ?? ''}'.isNotEmpty) ...[
                      Text(
                        '${x['d']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (asked > 0 || dn > 0)
                          meta(Icons.groups_outlined, '${shopFmt(asked)} طلب'),
                        if (dn > 0)
                          meta(Icons.inventory_rounded, '${shopFmt(dn)} وصل'),
                        if ('${x['place'] ?? ''}'.isNotEmpty)
                          meta(Icons.place_outlined, '${x['place']}'),
                      ],
                    ),
                    if (Auth.instance.signedIn && left != null && goal > 0) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              left > 0 ? 'باقي ${shopFmt(left)}' : 'خلصت',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: left <= 5
                                    ? AppColors.red
                                    : AppColors.green,
                              ),
                            ),
                          ),
                          Text(
                            'من ${shopFmt(goal)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (left / goal).clamp(0, 1).toDouble(),
                          minHeight: 7,
                          backgroundColor: AppColors.chip,
                          color: left <= 5 ? AppColors.red : AppColors.copper,
                        ),
                      ),
                    ],
                    if (!over) ...[
                      const SizedBox(height: 12),
                      if (mine)
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _stColor(st.$2).withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                color: _stColor(st.$2),
                                size: 18,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  st.$1,
                                  style: TextStyle(
                                    color: _stColor(st.$2),
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: out ? null : () => iniRequest(context, id),
                          icon: AkIcon(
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

class _Perf extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1.6;
    final y = s.height / 2;
    for (var x = 0.0; x < s.width; x += 10) {
      c.drawLine(Offset(x, y), Offset(x + 5, y), p);
    }
  }

  @override
  bool shouldRepaint(_Perf old) => false;
}

Widget _thumb(Map x, double size) => ClipRRect(
  borderRadius: BorderRadius.circular(14),
  child: SizedBox(
    width: size,
    height: size,
    child: shopImg(x['img']).isEmpty
        ? const ColoredBox(
            color: AppColors.greenLight,
            child: AkIcon(Icons.card_giftcard_rounded, color: AppColors.green),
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

  static const _gold = Color(0xFFE9C987);

  Widget _info(IconData ic, String t, String v) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: cardDecoration(radius: 16),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.greenLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: AkIcon(ic, size: 17, color: AppColors.green),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.muted,
                  ),
                ),
                Text(
                  v,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _badge(IconData ic, String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: _gold,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkIcon(ic, size: 14, color: AppColors.greenDark),
        const SizedBox(width: 4),
        Text(
          t,
          style: const TextStyle(
            color: AppColors.greenDark,
            fontSize: 11.5,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    ),
  );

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
    final sc = _stColor(st.$2);
    final waiting = !RegExp(r'^(done|rejected|cancel)$')
        .hasMatch('${r?['st'] ?? ''}');
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 30),
        children: [
          Stack(
            children: [
              AspectRatio(
                aspectRatio: 16 / 12,
                child: shopImg(x['img']).isNotEmpty
                    ? NetImage(shopImg(x['img']), fit: BoxFit.cover)
                    : const ColoredBox(
                        color: AppColors.greenLight,
                        child: Center(
                          child: AkIcon(
                            Icons.card_giftcard_rounded,
                            size: 72,
                            color: AppColors.green,
                          ),
                        ),
                      ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0, .3, .55, 1],
                        colors: [
                          Color(0x66000000),
                          Colors.transparent,
                          Colors.transparent,
                          Color(0xE60F3523),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Material(
                    color: Colors.black.withValues(alpha: .35),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'رجوع',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                start: 16,
                end: 16,
                bottom: 34,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _badge(Icons.card_giftcard_rounded, 'مجاني'),
                        _badge(Icons.local_shipping_outlined, 'توصيل مجاني'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${x['t']}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Transform.translate(
            offset: const Offset(0, -22),
            child: Container(
              decoration: const BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              ),
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if ('${x['place'] ?? ''}'.isNotEmpty || end > 0) ...[
                    Row(
                      children: [
                        if ('${x['place'] ?? ''}'.isNotEmpty)
                          _info(
                            Icons.place_outlined,
                            'المكان',
                            '${x['place']}',
                          ),
                        if ('${x['place'] ?? ''}'.isNotEmpty && end > 0)
                          const SizedBox(width: 8),
                        if (end > 0)
                          _info(
                            Icons.event_rounded,
                            when.isNotEmpty ? when : 'ينتهي',
                            _date(end),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  if ('${x['d'] ?? ''}'.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: cardDecoration(radius: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.notes_rounded,
                                size: 18,
                                color: AppColors.copper,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'عن المبادرة',
                                style: TextStyle(fontWeight: FontWeight.w900),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${x['d']}',
                            style: const TextStyle(height: 1.7),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (proof.isNotEmpty) ...[
                    const Row(
                      children: [
                        Icon(
                          Icons.photo_library_outlined,
                          size: 18,
                          color: AppColors.copper,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'صور من التوصيل',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 104,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final p in proof)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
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
                                          child: NetImage(
                                            p,
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    color: AppColors.card,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(13),
                                    child: SizedBox(
                                      width: 96,
                                      height: 96,
                                      child: NetImage(p, fit: BoxFit.cover),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (Auth.instance.signedIn && left != null && !mine) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: cardDecoration(radius: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.inventory_2_outlined,
                                size: 18,
                                color: AppColors.copper,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  left > 0
                                      ? '${shopFmt(left)} باقي من أصل ${shopFmt(x['goal'])}'
                                      : 'خلصت الكمية',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value:
                                  (left /
                                          (_n(x['goal']) > 0
                                              ? _n(x['goal'])
                                              : 1))
                                      .clamp(0, 1)
                                      .toDouble(),
                              minHeight: 9,
                              backgroundColor: AppColors.chip,
                              color: left <= 5
                                  ? AppColors.red
                                  : AppColors.copper,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (mine) ...[
                    Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        gradient: const LinearGradient(
                          begin: AlignmentDirectional.topStart,
                          end: AlignmentDirectional.bottomEnd,
                          colors: [Color(0xFF0F3523), AppColors.green],
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'تذكرة طلبك',
                                        style: TextStyle(
                                          color: _gold,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Container(
                                            width: 9,
                                            height: 9,
                                            decoration: BoxDecoration(
                                              color: sc == AppColors.red
                                                  ? AppColors.red
                                                  : _gold,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              st.$1,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w900,
                                                fontSize: 16,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                if (pos > 0)
                                  Container(
                                    width: 78,
                                    height: 78,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _gold,
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: .4,
                                        ),
                                        width: 4,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'دورك',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppColors.greenDark,
                                          ),
                                        ),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            shopFmt(pos),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 24,
                                              color: AppColors.greenDark,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (pos > 0)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              child: Text(
                                '${pos == 1 ? 'انت الأول بالدور! طلبك هو الجاي.' : 'قدامك ${shopFmt(pos - 1)} ${pos - 1 == 1 ? 'طلب' : 'طلبات'}.'}\n'
                                'الطلبات تطلع بالدور حسب وكت الطلب، والرقم ينزل وحده كل ما يطلع طلب.',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.5,
                                  color: Colors.white.withValues(alpha: .8),
                                ),
                              ),
                            ),
                          if (r != null || '${r?['msg'] ?? ''}'.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.all(14),
                              color: Colors.black.withValues(alpha: .18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if ('${r?['msg'] ?? ''}'.isNotEmpty) ...[
                                    Text(
                                      'ملاحظة من الإدارة: ${r!['msg']}',
                                      style: const TextStyle(
                                        color: _gold,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                  ],
                                  if (r != null) ...[
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.home_outlined,
                                          size: 15,
                                          color: Colors.white.withValues(
                                            alpha: .7,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            '${r['gov'] ?? ''} · ${r['dist'] ?? ''} · ${r['near'] ?? ''}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.phone_outlined,
                                          size: 15,
                                          color: Colors.white.withValues(
                                            alpha: .7,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          iniPhoneFmt(r['phone']),
                                          textDirection: TextDirection.ltr,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Colors.white,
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
                    if (waiting) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.copperLight,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          s.waitNote,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.copper,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                    if (r != null && r['st'] == 'new') ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          foregroundColor: AppColors.red,
                          side: const BorderSide(color: AppColors.red),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: busy ? null : () => _cancel(x),
                        icon: const Icon(Icons.undo_rounded),
                        label: const Text('الغي طلبي'),
                      ),
                    ],
                    if (link.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () =>
                            openLink(context, link, title: '${x['t']}'),
                        icon: const AkIcon(Icons.chat_bubble_outline_rounded),
                        label: const Text('رابط المبادرة'),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Text(
                      'إذا عندك استفسار تواصل ويانا:',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 6),
                    contactButtons(),
                  ] else if (over)
                    _endNote(
                      Icons.celebration_rounded,
                      'هذي المبادرة خلصت. شكراً لكل اللي شاركوا.',
                    )
                  else if (left != null && left <= 0)
                    _endNote(
                      Icons.inventory_2_outlined,
                      'خلصت الكمية. تابعنا، تنزل مبادرات ثانية قريب.',
                    )
                  else
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      onPressed: () => iniRequest(context, id),
                      icon: const AkIcon(Icons.card_giftcard_rounded),
                      label: const Text('اطلبه مجاناً'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _endNote(IconData ic, String t) => Container(
    padding: const EdgeInsets.all(16),
    decoration: cardDecoration(radius: 20),
    child: Column(
      children: [
        AkIcon(ic, color: AppColors.copper, size: 32),
        const SizedBox(height: 6),
        Text(t, textAlign: TextAlign.center),
      ],
    ),
  );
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
          prefixIcon: AkIcon(i),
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
            s.waitNote,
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
                      'مجاني ويوصلك لباب البيت',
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
            'معلوماتك تشوفها إدارة التطبيق بس، حتى نوصلك الطلب.',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: _send,
            icon: const AkIcon(Icons.send_rounded),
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
          AkIcon(i, color: c, size: 20),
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
                const AkIcon(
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
                  'هاي بس أول مرة. بعدها التحقق يصير وحده من التطبيق بدون ما تسوي شي.',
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
      'book' => 'تبرع ملازم وكتب',
      'money' => 'تبرع بمبلغ',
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
      const Icon(
        Icons.volunteer_activism_rounded,
        size: 64,
        color: Color(0xFF047857),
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
      'got': ('استلمناه، شكراً إلك', Color(0xFF047857)),
      'done': ('وصل لطالب يحتاجه', Color(0xFF047857)),
      'rejected': ('انلغى', Color(0xFFB91C1C)),
    };
    Widget opt(IconData e, Color bg, String t, String sub, String go) => Card(
      child: ListTile(
        onTap: () => setState(() => view = go),
        leading: CircleAvatar(
          backgroundColor: bg,
          child: Icon(e, color: const Color(0xFF0E3522)),
        ),
        title: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(sub),
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (k.books)
          opt(
            Icons.menu_book_rounded,
            const Color(0xFFD1FAE5),
            'تبرع ملازم وكتب',
            'ملازم أو كتب مستعملة أو جديدة. نجي ناخذها منك أو تسلّمها، وتوصل لطالب يحتاجها.',
            'book',
          ),
        if (k.money)
          opt(
            Icons.payments_rounded,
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
                leading: Icon(
                  x['k'] == 'money'
                      ? Icons.payments_rounded
                      : Icons.menu_book_rounded,
                  color: const Color(0xFF047857),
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
        child: Text(busy ? 'جاي يرسل...' : 'إرسال التبرع'),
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
        child: Text(busy ? 'جاي يرسل...' : 'حوّلت المبلغ'),
      ),
      const Text(
        'نأكد وصول المبلغ ونشكرك برسالة.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: AppColors.muted),
      ),
    ],
  );
}
