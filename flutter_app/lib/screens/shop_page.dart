// المتجر (website js/shop.js): three tabs, المبادرات (free giveaways,
// ini_page.dart), المتجر (products under their categories, a product with
// its clear picture, TikTok video and order link, the cart, the order paid
// in points or cash on delivery, my orders) and الجوائز (rewards_page.dart).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth.dart';
import '../data/models.dart' show iraqGovernorates, normalizeGov;
import '../data/points.dart';
import '../data/shop_store.dart';
import '../widgets/common.dart';
import 'account_pages.dart' show LoginPage;
import 'chat_pages.dart' show MyProfile;
import 'ini_page.dart';
import 'rewards_page.dart';

void shopToast(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

Future<bool> shopNeedLogin(BuildContext context, String m) async {
  if (Auth.instance.signedIn) return true;
  shopToast(context, m);
  await Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const LoginPage()));
  return Auth.instance.signedIn;
}

class ShopPage extends StatefulWidget {
  const ShopPage({super.key, @visibleForTesting this.tab});

  /// Tests only: the first tab (ini, shop, rw).
  final String? tab;
  @override
  State<ShopPage> createState() => _ShopPageState();
}

class _ShopPageState extends State<ShopPage>
    with SingleTickerProviderStateMixin {
  final s = ShopStore.instance;
  late final TabController tabs = TabController(
    length: 3,
    vsync: this,
    initialIndex: 1,
  );
  static const _keys = ['ini', 'shop', 'rw'];

  @override
  void initState() {
    super.initState();
    s.start();
    s.loadCart();
    s.addListener(_up);
    tabs.addListener(_tab);
    if (widget.tab != null) {
      tabs.index = _keys.indexOf(widget.tab!).clamp(0, 2);
    } else {
      SharedPreferences.getInstance().then((p) {
        final t = p.getString('shTab');
        if (mounted && t != null && _keys.contains(t)) {
          tabs.index = _keys.indexOf(t);
        }
      });
    }
    _tab();
  }

  void _up() {
    if (mounted) setState(() {});
  }

  void _tab() {
    if (tabs.indexIsChanging) return;
    s.watchJoins(tabs.index == 0);
    SharedPreferences.getInstance().then(
      (p) => p.setString('shTab', _keys[tabs.index]),
    );
    _up();
  }

  @override
  void dispose() {
    s.removeListener(_up);
    s.watchJoins(false);
    s.stop();
    tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final open = s.inits.where((x) {
      if (iniOver(x, now)) return false;
      final l = iniLeft(x, s.joins);
      return !Auth.instance.signedIn || l == null || l > 0;
    }).length;
    final n = s.cartCount;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Text(['المبادرات', 'المتجر', 'الجوائز'][tabs.index]),
        actions: [
          if (tabs.index == 1)
            IconButton(
              tooltip: 'السلة',
              onPressed: () => openCart(context),
              icon: Badge(
                isLabelVisible: n > 0,
                label: Text('$n'),
                child: const Icon(Icons.shopping_cart_outlined),
              ),
            ),
        ],
        bottom: TabBar(
          controller: tabs,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.w800,
            fontFamily: 'Tajawal',
          ),
          tabs: [
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('مبادرات'),
                  if (open > 0) ...[
                    const SizedBox(width: 4),
                    Badge(
                      label: Text('$open'),
                      backgroundColor: AppColors.green,
                    ),
                  ],
                ],
              ),
            ),
            const Tab(text: 'المتجر'),
            const Tab(text: 'الجوائز'),
          ],
        ),
      ),
      body: TabBarView(
        controller: tabs,
        children: const [IniTab(), _ShopTab(), RewardsPage(embedded: true)],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Products
// ---------------------------------------------------------------------------

class _ShopTab extends StatefulWidget {
  const _ShopTab();
  @override
  State<_ShopTab> createState() => _ShopTabState();
}

class _ShopTabState extends State<_ShopTab> {
  final s = ShopStore.instance;
  String cat = '', q = '';
  final _q = TextEditingController();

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
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!s.itemsLoaded) return const Center(child: CircularProgressIndicator());
    if (s.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: s.refresh,
        child: ListView(
          children: const [
            SizedBox(height: 80),
            EmptyState(
              icon: Icons.storefront_outlined,
              text: 'المتجر يتجهز\nالمنتجات راح تنزل قريباً إن شاء الله.',
            ),
          ],
        ),
      );
    }
    final byCat = <String, List<Map>>{};
    for (final x in s.items) {
      (byCat['${x['cat']}'] ??= []).add(x);
    }
    final cats = [
      for (final c in s.cats)
        if (byCat.containsKey(c['id'])) c,
    ];
    final other = s.items
        .where((x) => !s.cats.any((c) => c['id'] == x['cat']))
        .toList();
    if (other.isNotEmpty) {
      cats.add({'id': '_other', 'n': 'منتجات ثانية'});
      byCat['_other'] = other;
    }
    if (cat.isNotEmpty && !byCat.containsKey(cat)) cat = '';
    final qq = q.trim().toLowerCase();
    final children = <Widget>[];
    if (qq.isNotEmpty) {
      final found = s.items
          .where((x) => '${x['n']} ${x['d'] ?? ''}'.toLowerCase().contains(qq))
          .toList();
      children.add(
        found.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(30),
                child: Center(
                  child: Text(
                    'ماكو منتج بهذا الاسم.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
              )
            : _grid(found),
      );
    } else if (cat.isNotEmpty) {
      children.add(_grid(byCat[cat]!));
    } else {
      for (final c in cats) {
        final list = byCat[c['id']]!, more = list.length > shopPerSection;
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${c['n']}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
                if (more || cats.length > 1)
                  TextButton(
                    onPressed: () => setState(() => cat = '${c['id']}'),
                    child: Text(
                      more ? 'الكل (${list.length})' : '${list.length} منتج',
                    ),
                  ),
              ],
            ),
          ),
        );
        children.add(_grid(list.take(shopPerSection).toList()));
        children.add(const SizedBox(height: 10));
      }
    }
    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 30),
        children: [
          TextField(
            controller: _q,
            onChanged: (v) => setState(() => q = v),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: AppColors.card,
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: 'دوّر على منتج',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${s.items.length} منتج${cats.isNotEmpty ? ' · ${cats.length} أقسام' : ''}',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          if (cats.length > 1 && qq.isEmpty) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _chip('الكل', '', null),
                  for (final c in cats)
                    _chip('${c['n']}', '${c['id']}', byCat[c['id']]!.length),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _chip(String t, String id, int? n) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 6),
    child: ChoiceChip(
      label: Text(n == null ? t : '$t  $n'),
      selected: cat == id,
      onSelected: (_) => setState(() => cat = id),
    ),
  );

  Widget _grid(List<Map> l) => GridView.count(
    crossAxisCount: 2,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    childAspectRatio: .62,
    children: [for (final x in l) ShopCard(item: x)],
  );
}

class ShopCard extends StatelessWidget {
  const ShopCard({super.key, required this.item});
  final Map item;
  @override
  Widget build(BuildContext context) {
    final s = ShopStore.instance, x = item, pts = shopPts(x, s.rate);
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openProduct(context, '${x['id']}'),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NetImage(shopImg(x['img']), fit: BoxFit.cover),
                    if (shopHttps(x['tt']).isNotEmpty)
                      PositionedDirectional(
                        top: 6,
                        start: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 14,
                              ),
                              Text(
                                'فيديو',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (pts > 0)
                      PositionedDirectional(
                        bottom: 6,
                        end: 6,
                        child: Material(
                          color: AppColors.green,
                          shape: const CircleBorder(),
                          child: IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'أضف للسلة',
                            onPressed: () {
                              s.add('${x['id']}', 1);
                              shopToast(context, 'انضاف للسلة');
                            },
                            icon: const Icon(
                              Icons.add_rounded,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${x['n']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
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
                      const Spacer(),
                      if (pts > 0) ...[
                        Text(
                          '${shopFmt(x['pd'])} د.ع',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.green,
                          ),
                        ),
                        Text(
                          '${shopFmt(pts)} نقطة',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.copper,
                          ),
                        ),
                      ] else if ('${x['price'] ?? ''}'.isNotEmpty)
                        Text(
                          '${x['price']}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.green,
                          ),
                        ),
                    ],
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

/// One product, in a sheet.
void openProduct(BuildContext context, String id) {
  final s = ShopStore.instance;
  final x = s.items.where((y) => y['id'] == id).firstOrNull;
  if (x == null) return;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _Product(item: x),
  );
}

class _Product extends StatefulWidget {
  const _Product({required this.item});
  final Map item;
  @override
  State<_Product> createState() => _ProductState();
}

class _ProductState extends State<_Product> {
  final s = ShopStore.instance;
  late String img = shopImg(widget.item['img']);
  int qty = 1;

  @override
  void initState() {
    super.initState();
    s.fullImg('${widget.item['id']}').then((v) {
      if (mounted && v.isNotEmpty) setState(() => img = v);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.item, id = '${x['id']}', pts = shopPts(x, s.rate);
    final cat = s.cats.where((c) => c['id'] == x['cat']).firstOrNull;
    final tt = shopHttps(x['tt']),
        buy = shopHttps(x['buy']),
        vid = shopTtId(tt);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .9,
      maxChildSize: .95,
      builder: (c, sc) => ListView(
        controller: sc,
        padding: EdgeInsets.zero,
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  backgroundColor: Colors.black,
                  appBar: AppBar(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                  ),
                  body: InteractiveViewer(
                    maxScale: 5,
                    child: Center(child: NetImage(img, fit: BoxFit.contain)),
                  ),
                ),
              ),
            ),
            child: AspectRatio(
              aspectRatio: 1,
              child: NetImage(img, fit: BoxFit.cover),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (cat != null)
                  Text(
                    '${cat['n']}',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                Text(
                  '${x['n']}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
                const SizedBox(height: 6),
                if (pts > 0)
                  Wrap(
                    spacing: 8,
                    children: [
                      _price('${shopFmt(x['pd'])} د.ع', AppColors.green),
                      _price('${shopFmt(pts)} نقطة', AppColors.copper),
                    ],
                  )
                else if ('${x['price'] ?? ''}'.isNotEmpty)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _price('${x['price']}', AppColors.green),
                  ),
                if ('${x['d'] ?? ''}'.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('${x['d']}', style: const TextStyle(height: 1.6)),
                ],
                if (tt.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => openLink(
                      context,
                      vid.isNotEmpty
                          ? 'https://www.tiktok.com/embed/v2/$vid?lang=ar'
                          : tt,
                      title: 'فيديو المنتج',
                    ),
                    icon: const Icon(Icons.play_circle_outline_rounded),
                    label: const Text('شوف فيديو المنتج (تيك توك)'),
                  ),
                ],
                if (pts > 0) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      IconButton.outlined(
                        tooltip: 'زيد',
                        onPressed: () =>
                            setState(() => qty = (qty + 1).clamp(1, 20)),
                        icon: const Icon(Icons.add_rounded),
                      ),
                      SizedBox(
                        width: 36,
                        child: Text(
                          '$qty',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                      ),
                      IconButton.outlined(
                        tooltip: 'نقّص',
                        onPressed: () =>
                            setState(() => qty = (qty - 1).clamp(1, 20)),
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: () {
                            s.add(id, qty);
                            shopToast(context, 'انضاف للسلة');
                          },
                          icon: const Icon(Icons.add_shopping_cart_rounded),
                          label: const Text('أضف للسلة'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                    ),
                    onPressed: () async {
                      await s.add(id, qty);
                      if (!context.mounted) return;
                      Navigator.pop(context);
                      openCart(context);
                    },
                    child: const Text('اطلب هسه'),
                  ),
                ],
                if (buy.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  (pts > 0 ? OutlinedButton.icon : FilledButton.icon)(
                    style: ButtonStyle(
                      minimumSize: WidgetStateProperty.all(
                        const Size.fromHeight(46),
                      ),
                    ),
                    onPressed: () => openLink(context, buy, title: '${x['n']}'),
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: Text(pts > 0 ? 'اسألنا عن المنتج' : 'اطلب المنتج'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _price(String t, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: c.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      t,
      style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 15),
    ),
  );
}

// ---------------------------------------------------------------------------
// The cart, the order, my orders
// ---------------------------------------------------------------------------

void openCart(BuildContext context, {String step = 'cart'}) =>
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => CartPage(step: step)));

class CartPage extends StatefulWidget {
  const CartPage({super.key, this.step = 'cart'});
  final String step;
  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final s = ShopStore.instance;
  late String step = widget.step;
  final name = TextEditingController(), phone = TextEditingController();
  final addr = TextEditingController(), note = TextEditingController();
  String gov = '', pay = '', lastOrder = '';
  int points = 0;
  bool busy = false, gotPts = false;
  List<Map>? orders;

  @override
  void initState() {
    super.initState();
    s.addListener(_up);
    if (step == 'orders') _orders();
  }

  void _up() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    s.removeListener(_up);
    for (final c in [name, phone, addr, note]) {
      c.dispose();
    }
    super.dispose();
  }

  int get totalD =>
      s.lines.fold(0, (a, l) => a + (l.x['pd'] as num? ?? 0).round() * l.q);
  int get totalP => s.lines.fold(0, (a, l) => a + shopPts(l.x, s.rate) * l.q);

  Future<void> _checkout() async {
    if (!await shopNeedLogin(context, 'سجّل دخولك حتى تطلب')) return;
    setState(() => step = 'form');
    if (gotPts) return;
    try {
      final u = await MyProfile.get();
      final p = await Auth.instance.getAs('users/${Auth.instance.uid}/points');
      if (!mounted) return;
      setState(() {
        gotPts = true;
        points = p is num ? p.toInt() : 0;
        if (name.text.isEmpty) name.text = '${u['fullName'] ?? ''}';
        if (phone.text.isEmpty) phone.text = '${u['phone'] ?? ''}';
        if (gov.isEmpty) {
          final g = normalizeGov('${u['governorate'] ?? ''}');
          if (iraqGovernorates.contains(g)) gov = g;
        }
      });
    } catch (_) {
      if (mounted) setState(() => gotPts = true);
    }
  }

  Future<void> _send() async {
    final lines = s.lines, ph = phone.text.replaceAll(RegExp(r'[\s-]'), '');
    if (lines.isEmpty) return setState(() => step = 'cart');
    final n = name.text.trim(), ad = addr.text.trim();
    if (n.isEmpty) return shopToast(context, 'اكتب اسمك');
    if (!shopPhone.hasMatch(ph)) {
      return shopToast(context, 'رقم الهاتف مو صحيح، اكتبه مثل 07701234567');
    }
    if (gov.isEmpty) return shopToast(context, 'اختار محافظتك');
    if (ad.length < 5) return shopToast(context, 'اكتب عنوانك بالتفصيل');
    final tp = totalP,
        td = totalD,
        p = pay.isNotEmpty ? pay : (points >= tp ? 'points' : 'cash');
    setState(() => busy = true);
    final uid = Auth.instance.uid!;
    final id =
        'o${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${shopNewId().substring(8, 11)}';
    final order = <String, dynamic>{
      'u': uid,
      'name': n.length > 60 ? n.substring(0, 60) : n,
      'phone': ph,
      'gov': gov,
      'addr': ad.length > 300 ? ad.substring(0, 300) : ad,
      'items': {
        for (final l in lines)
          l.id: {
            'n': '${l.x['n']}'.length > 80
                ? '${l.x['n']}'.substring(0, 80)
                : '${l.x['n']}',
            'q': l.q,
            'pd': l.x['pd'],
            'pp': shopPts(l.x, s.rate),
          },
      },
      'totalD': td,
      'totalP': tp,
      'rate': s.rate,
      'pay': p,
      'st': 'new',
      'at': {'.sv': 'timestamp'},
      if (note.text.trim().isNotEmpty)
        'note': note.text.trim().length > 300
            ? note.text.trim().substring(0, 300)
            : note.text.trim(),
    };
    final extra = {'shopOrders/$id': order, 'shopMine/$uid/$id': true};
    var ok = false;
    String err = 'ما وصل الطلب، تأكد من النت وحاول مرة ثانية';
    if (p == 'points') {
      final np = await Points.instance.add(
        -tp,
        reject: true,
        spend: 's:$id',
        extra: extra,
      );
      ok = np != null;
      if (ok) points = np;
      if (!ok) err = 'نقاطك ما تكفي، اختار الدفع عند الاستلام';
    } else {
      ok = await Auth.instance.patchAs('', extra);
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) return shopToast(context, err);
    await s.saveCart({});
    note.clear();
    setState(() {
      lastOrder = id.substring(id.length - 6).toUpperCase();
      step = 'done';
    });
  }

  Future<void> _orders() async {
    if (!await shopNeedLogin(context, 'سجّل دخولك حتى تشوف طلباتك')) return;
    setState(() {
      step = 'orders';
      orders = null;
    });
    final a = Auth.instance, out = <Map>[];
    try {
      final m = await a.getAs('shopMine/${a.uid}');
      final ids = (m is Map ? m.keys.map((k) => '$k').toList() : <String>[])
        ..sort();
      final last = ids.reversed.take(30).toList();
      final got = await Future.wait([
        for (final id in last)
          a
              .getAs('shopOrders/$id')
              .then(
                (v) => v is Map ? {...v, 'id': id} : null,
                onError: (_) => null,
              ),
      ]);
      out.addAll(got.whereType<Map>());
      out.sort(
        (x, y) => ((y['at'] as num?) ?? 0).compareTo((x['at'] as num?) ?? 0),
      );
    } catch (_) {}
    if (mounted && step == 'orders') setState(() => orders = out);
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (step) {
      'done' => 'تم الطلب',
      'form' => 'معلومات التوصيل',
      'orders' => 'طلباتي',
      _ => 'السلة',
    };
    return PopScope(
      canPop: step == 'cart' || step == 'done' || widget.step == 'orders',
      onPopInvokedWithResult: (did, _) {
        if (!did) setState(() => step = 'cart');
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: Text(title)),
        body: switch (step) {
          'done' => _done(),
          'form' => _form(),
          'orders' => _ordersList(),
          _ => _cart(),
        },
      ),
    );
  }

  Widget _done() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 72),
      const SizedBox(height: 10),
      const Text(
        'وصل طلبك',
        textAlign: TextAlign.center,
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
      ),
      Text(
        'رقم الطلب $lastOrder. راح نتواصل وياك على رقمك حتى نأكد التوصيل.',
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.muted, height: 1.6),
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _orders, child: const Text('شوف طلباتي')),
    ],
  );

  Widget _cart() {
    final lines = s.lines;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (lines.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 40),
            child: EmptyState(
              icon: Icons.shopping_cart_outlined,
              text: 'السلة فارغة\nضيف منتجات من المتجر وارجع هنا.',
            ),
          )
        else ...[
          for (final l in lines)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: cardDecoration(radius: 14),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 60,
                      height: 60,
                      child: NetImage(shopImg(l.x['img']), fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${l.x['n']}',
                          maxLines: 2,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${shopFmt(l.x['pd'])} د.ع · ${shopFmt(shopPts(l.x, s.rate))} نقطة',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'زيد',
                    onPressed: () => s.line(l.id, 1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                  Text(
                    '${l.q}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  IconButton(
                    tooltip: l.q > 1 ? 'نقّص' : 'شيل',
                    onPressed: () => s.line(l.id, -1),
                    icon: Icon(
                      l.q > 1
                          ? Icons.remove_circle_outline
                          : Icons.delete_outline,
                    ),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: cardDecoration(radius: 14),
            child: Row(
              children: [
                const Text(
                  'المجموع',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${shopFmt(totalD)} د.ع',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                        color: AppColors.green,
                      ),
                    ),
                    Text(
                      'أو ${shopFmt(totalP)} نقطة',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.copper,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: _checkout,
            icon: const Icon(Icons.check_rounded),
            label: const Text('إكمال الطلب'),
          ),
        ],
        TextButton(onPressed: _orders, child: const Text('طلباتي السابقة')),
      ],
    );
  }

  Widget _form() {
    final tp = totalP, can = points >= tp;
    final p = pay.isNotEmpty ? pay : (can ? 'points' : 'cash');
    InputDecoration dec(String l, [String h = '']) => InputDecoration(
      labelText: l,
      hintText: h,
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
    Widget payBtn(
      String id,
      IconData ic,
      String t,
      String sub,
      bool on,
    ) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: on ? () => setState(() => pay = id) : null,
        child: Opacity(
          opacity: on ? 1 : .5,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: p == id
                  ? AppColors.green.withValues(alpha: .08)
                  : AppColors.card,
              border: Border.all(
                color: p == id ? AppColors.green : AppColors.border,
                width: p == id ? 2 : 1,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Icon(ic, color: AppColors.green),
                Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  sub,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        TextField(
          controller: name,
          maxLength: 60,
          decoration: dec('الاسم', 'اسمك الكامل'),
        ),
        TextField(
          controller: phone,
          maxLength: 16,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          decoration: dec('رقم الهاتف', '07XXXXXXXXX'),
        ),
        DropdownButtonFormField<String>(
          initialValue: gov.isEmpty ? null : gov,
          decoration: dec('المحافظة'),
          hint: const Text('اختار محافظتك'),
          items: [
            for (final g in iraqGovernorates)
              DropdownMenuItem(value: g, child: Text(g)),
          ],
          onChanged: (v) => setState(() => gov = v ?? ''),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: addr,
          maxLength: 300,
          maxLines: 2,
          decoration: dec('العنوان', 'المنطقة، أقرب نقطة دالة'),
        ),
        TextField(
          controller: note,
          maxLength: 300,
          decoration: dec('ملاحظة (اختياري)', 'مثلاً: اتصل قبل ما توصل'),
        ),
        const Text(
          'طريقة الدفع',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            payBtn(
              'points',
              Icons.star_rounded,
              '${shopFmt(tp)} نقطة',
              can
                  ? 'رصيدك ${shopFmt(points)}'
                  : 'نقاطك ${shopFmt(points)} ما تكفي',
              can,
            ),
            const SizedBox(width: 8),
            payBtn(
              'cash',
              Icons.payments_outlined,
              '${shopFmt(totalD)} د.ع',
              'نقداً عند الاستلام',
              true,
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: busy ? null : _send,
          icon: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.send_rounded),
          label: const Text('أرسل الطلب'),
        ),
      ],
    );
  }

  Widget _ordersList() {
    final l = orders;
    if (l == null) return const Center(child: CircularProgressIndicator());
    if (l.isEmpty) {
      return const EmptyState(
        icon: Icons.inventory_2_outlined,
        text: 'ماكو طلبات بعد',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        for (final o in l)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: cardDecoration(radius: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '#${'${o['id']}'.substring(max(0, '${o['id']}'.length - 6)).toUpperCase()}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(shopOrderSt[o['st']] ?? 'جديد'),
                    ),
                  ],
                ),
                Text(
                  [
                    for (final i
                        in (o['items'] is Map
                            ? (o['items'] as Map).values
                            : const []))
                      if (i is Map) '${i['n']} ×${i['q'] ?? 1}',
                  ].join('، '),
                ),
                const SizedBox(height: 4),
                Text(
                  '${o['pay'] == 'points' ? '${shopFmt(o['totalP'])} نقطة' : '${shopFmt(o['totalD'])} د.ع عند الاستلام'}'
                  ' · ${_date(o['at'])}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static int max(int a, int b) => a > b ? a : b;
  static String _date(Object? at) {
    final d = DateTime.fromMillisecondsSinceEpoch(at is num ? at.toInt() : 0);
    return '${d.year}/${d.month}/${d.day}';
  }
}
