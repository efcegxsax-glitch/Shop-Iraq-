// المتجر (website js/shop.js): three tabs, المبادرات (free giveaways,
// ini_page.dart), المتجر (products under their categories, a product with
// its clear picture, TikTok video and order link, the cart, the order paid
// in points or cash on delivery, my orders) and الجوائز (rewards_page.dart).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/models.dart' show iraqGovernorates, normalizeGov;
import '../data/admin_check.dart';
import '../data/shop_checkout.dart';
import '../data/shop_store.dart';
import '../widgets/common.dart';
import 'account_pages.dart' show LoginPage;
import 'chat_pages.dart' show MyProfile;
import 'gems_page.dart' show PremiumPage;
import 'ini_page.dart';
import 'rewards_page.dart';

part 'akadmy_library.dart';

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

  static const _gold = Color(0xFFE9C987);
  static const _subs = [
    'هدايا وملازم مجانية توصلك للبيت',
    'كل اللي يحتاجه الطالب، بمكان واحد',
    'بدّل نقاطك بجوائز حقيقية',
  ];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final open = s.inits.where((x) {
      if (iniOver(x, now)) return false;
      final l = iniLeft(x, s.joins);
      return !Auth.instance.signedIn || l == null || l > 0;
    }).length;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          _top(context, tabs.index, open, s.cartCount),
          Expanded(
            child: TabBarView(
              controller: tabs,
              children: const [
                IniTab(),
                _ShopTab(),
                RewardsPage(embedded: true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _top(BuildContext context, int i, int open, int n) {
    final canPop = Navigator.of(context).canPop();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF0F3523), AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            top: -50,
            end: -40,
            child: _orb(170, Colors.white.withValues(alpha: .06)),
          ),
          PositionedDirectional(
            bottom: -70,
            start: 30,
            child: _orb(140, _gold.withValues(alpha: .08)),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (canPop) ...[
                        _glassBtn(
                          Icons.arrow_back_rounded,
                          'رجوع',
                          () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  color: _gold,
                                  size: 13,
                                ),
                                SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'أكاديمي ستور',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: _gold,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 250),
                              child: Text(
                                ['المبادرات', 'المتجر', 'الجوائز'][i],
                                key: ValueKey(i),
                                maxLines: 1,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            Text(
                              _subs[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .72),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (i == 1) ...[
                        const SizedBox(width: 8),
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _glassBtn(
                              Icons.shopping_bag_outlined,
                              'السلة',
                              () => openCart(context),
                            ),
                            if (n > 0)
                              PositionedDirectional(
                                top: -4,
                                end: -4,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 20,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _gold,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: AppColors.greenDark,
                                      width: 2,
                                    ),
                                  ),
                                  child: Text(
                                    '$n',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.greenDark,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    height: 48,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .14),
                      ),
                    ),
                    child: TabBar(
                      controller: tabs,
                      indicator: BoxDecoration(
                        color: _gold,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 8,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: Colors.transparent,
                      labelColor: AppColors.greenDark,
                      unselectedLabelColor: Colors.white.withValues(alpha: .82),
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                      overlayColor: WidgetStateProperty.all(Colors.transparent),
                      splashFactory: NoSplash.splashFactory,
                      labelStyle: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                      ),
                      tabs: [
                        _tabItem(
                          Icons.volunteer_activism_rounded,
                          'مبادرات',
                          open,
                        ),
                        _tabItem(Icons.storefront_rounded, 'المتجر', 0),
                        _tabItem(Icons.emoji_events_rounded, 'الجوائز', 0),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _orb(double d, Color c) => Container(
    width: d,
    height: d,
    decoration: BoxDecoration(shape: BoxShape.circle, color: c),
  );

  Widget _glassBtn(IconData ic, String tip, VoidCallback on) => Material(
    color: Colors.white.withValues(alpha: .12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: Colors.white.withValues(alpha: .18)),
    ),
    child: IconButton(
      tooltip: tip,
      onPressed: on,
      icon: AkIcon(ic, color: Colors.white, size: 21),
    ),
  );

  Widget _tabItem(IconData ic, String t, int badge) => Tab(
    height: 40,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkIcon(ic, size: 16),
        const SizedBox(width: 4),
        Flexible(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis)),
        if (badge > 0) ...[
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: AppColors.copper,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$badge',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ],
    ),
  );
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
  final _pc = PageController(viewportFraction: .94);
  int _page = 0;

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
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!s.itemsLoaded) {
      return ListView(
        padding: const EdgeInsets.all(14),
        children: const [
          _LibraryBanner(),
          SizedBox(height: 56),
          Center(child: CircularProgressIndicator()),
        ],
      );
    }
    if (s.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: s.refresh,
        child: ListView(
          children: const [
            Padding(padding: EdgeInsets.all(14), child: _LibraryBanner()),
            SizedBox(height: 48),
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
      children.add(_secHead('نتائج البحث', found.length));
      children.add(
        found.isEmpty
            ? Container(
                padding: const EdgeInsets.all(26),
                decoration: cardDecoration(radius: 22),
                child: const Column(
                  children: [
                    Icon(
                      Icons.search_off_rounded,
                      size: 40,
                      color: AppColors.muted,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'ماكو منتج بهذا الاسم.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              )
            : _grid(found),
      );
    } else if (cat.isNotEmpty) {
      final c = cats.where((c) => c['id'] == cat).firstOrNull;
      children.add(
        _secHead(
          '${c?['n'] ?? ''}',
          byCat[cat]!.length,
          more: 'كل الأقسام',
          onMore: () => setState(() => cat = ''),
        ),
      );
      children.add(_grid(byCat[cat]!));
    } else {
      for (final c in cats) {
        final list = byCat[c['id']]!, more = list.length > shopPerSection;
        children.add(
          _secHead(
            '${c['n']}',
            list.length,
            more: more || cats.length > 1 ? 'شوف الكل' : null,
            onMore: () => setState(() => cat = '${c['id']}'),
          ),
        );
        children.add(_grid(list.take(shopPerSection).toList()));
        children.add(const SizedBox(height: 18));
      }
    }
    final feat = qq.isEmpty && cat.isEmpty && s.items.length >= 4
        ? [
            for (final x in s.items)
              if (shopPts(x, s.rate) > 0) x,
          ].take(5).toList()
        : const <Map>[];
    if (_page >= feat.length) _page = 0;
    final n = s.cartCount;
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: s.refresh,
          child: ListView(
            padding: EdgeInsets.fromLTRB(14, 14, 14, n > 0 ? 100 : 30),
            children: [
              if (qq.isEmpty) ...[
                const _LibraryBanner(),
                const SizedBox(height: 14),
              ],
              _search(),
              if (feat.isNotEmpty) ...[const SizedBox(height: 16), _spot(feat)],
              if (cats.length > 1 && qq.isEmpty) ...[
                const SizedBox(height: 18),
                _cats(cats, byCat),
              ],
              const SizedBox(height: 14),
              ...children,
            ],
          ),
        ),
        if (n > 0)
          PositionedDirectional(
            start: 12,
            end: 12,
            bottom: 12,
            child: _cartBar(n),
          ),
      ],
    );
  }

  Widget _search() => Container(
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [
        BoxShadow(
          color: Color(0x12000000),
          blurRadius: 18,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: TextField(
      controller: _q,
      onChanged: (v) => setState(() => q = v),
      decoration: InputDecoration(
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        filled: false,
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
        prefixIcon: const AkIcon(Icons.search_rounded, color: AppColors.green),
        suffixIcon: q.isEmpty
            ? null
            : IconButton(
                tooltip: 'امسح',
                onPressed: () => setState(() {
                  _q.clear();
                  q = '';
                }),
                icon: const AkIcon(Icons.close_rounded),
              ),
        hintText: 'دوّر على منتج',
      ),
    ),
  );

  Widget _spot(List<Map> feat) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 190,
        child: PageView.builder(
          controller: _pc,
          itemCount: feat.length,
          onPageChanged: (p) => setState(() => _page = p),
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: _spotCard(feat[i]),
          ),
        ),
      ),
      if (feat.length > 1) ...[
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < feat.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: i == _page ? AppColors.copper : AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ],
    ],
  );

  Widget _spotCard(Map x) {
    const gold = Color(0xFFE9C987);
    return Material(
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openProduct(context, '${x['id']}'),
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topEnd,
              end: AlignmentDirectional.bottomStart,
              colors: [Color(0xFF0F3523), AppColors.green],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              PositionedDirectional(
                end: -40,
                bottom: -60,
                child: Container(
                  width: 190,
                  height: 190,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: gold.withValues(alpha: .18),
                      width: 18,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: LayoutBuilder(
                  builder: (_, c) {
                    final w = (c.maxWidth * .4).clamp(84.0, 132.0);
                    return Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: gold.withValues(alpha: .18),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Text(
                                  '✦ مختار إلك',
                                  style: TextStyle(
                                    color: gold,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Flexible(
                                child: Text(
                                  '${x['n']}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  '${shopFmt(x['pd'])} د.ع',
                                  style: const TextStyle(
                                    color: gold,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      'شوف المنتج',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: .85,
                                        ),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 15,
                                    color: Colors.white.withValues(alpha: .85),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Transform.rotate(
                          angle: -.06,
                          child: Container(
                            width: w,
                            height: w,
                            decoration: BoxDecoration(
                              color: AppColors.chip,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x55000000),
                                  blurRadius: 18,
                                  offset: Offset(0, 8),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(17),
                              child: NetImage(
                                shopImg(x['img']),
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cats(List<Map> cats, Map<String, List<Map>> byCat) => SizedBox(
    height: 104,
    child: ListView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      children: [
        _catTile('الكل', '', s.items.length, Icons.grid_view_rounded),
        for (final c in cats)
          _catTile('${c['n']}', '${c['id']}', byCat[c['id']]!.length, null),
      ],
    ),
  );

  Widget _catTile(String t, String id, int n, IconData? ic) {
    final sel = cat == id;
    final fg = sel ? Colors.white : AppColors.green;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => cat = id),
        child: SizedBox(
          width: 76,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 58,
                height: 58,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: sel
                      ? const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [AppColors.green, AppColors.greenDark],
                        )
                      : null,
                  color: sel ? null : AppColors.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: sel ? const Color(0xFFE9C987) : AppColors.border,
                    width: sel ? 2 : 1,
                  ),
                  boxShadow: [
                    if (sel)
                      BoxShadow(
                        color: AppColors.green.withValues(alpha: .3),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                  ],
                ),
                child: ic != null
                    ? AkIcon(ic, color: fg, size: 24)
                    : Text(
                        t.isEmpty ? '?' : t.substring(0, 1),
                        style: TextStyle(
                          color: fg,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
              ),
              const SizedBox(height: 6),
              Text(
                t,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: sel ? FontWeight.w900 : FontWeight.w700,
                  color: sel ? AppColors.green : AppColors.text,
                ),
              ),
              Text(
                '$n',
                style: const TextStyle(fontSize: 10, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _secHead(
    String t,
    int n, {
    String? more,
    VoidCallback? onMore,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Container(
          width: 5,
          height: 22,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFE9C987), AppColors.copper],
            ),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.greenLight,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '$n',
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const Spacer(),
        if (more != null)
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onMore,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
                color: AppColors.card,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    more,
                    style: const TextStyle(
                      color: AppColors.green,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    size: 14,
                    color: AppColors.green,
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Widget _cartBar(int n) {
    final total = s.lines.fold<int>(
      0,
      (a, l) => a + (l.x['pd'] as num? ?? 0).round() * l.q,
    );
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => openCart(context),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F3523), AppColors.green],
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: AppColors.greenDark.withValues(alpha: .4),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFE9C987),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '$n',
                  style: const TextStyle(
                    color: AppColors.greenDark,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'سلتك',
                      maxLines: 1,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      '${shopFmt(total)} د.ع · $n قطعة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .75),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'كمّل الطلب',
                      style: TextStyle(
                        color: AppColors.green,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: AppColors.green,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _grid(List<Map> l) => GridView.count(
    crossAxisCount: 2,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: 12,
    crossAxisSpacing: 12,
    childAspectRatio: .58,
    children: [for (final x in l) ShopCard(item: x)],
  );
}

class ShopCard extends StatelessWidget {
  const ShopCard({super.key, required this.item});
  final Map item;
  @override
  Widget build(BuildContext context) {
    final s = ShopStore.instance, x = item, pts = shopPts(x, s.rate);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => openProduct(context, '${x['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(17),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const ColoredBox(color: AppColors.chip),
                        NetImage(shopImg(x['img']), fit: BoxFit.cover),
                        if (shopHttps(x['tt']).isNotEmpty)
                          PositionedDirectional(
                            top: 6,
                            start: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: .55),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AkIcon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                                  Text(
                                    'فيديو',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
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
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 8, 6, 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FullText(
                          '${x['n']}',
                          maxLines: 2,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        if ('${x['d'] ?? ''}'.isNotEmpty)
                          FullText(
                            '${x['d']}',
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        const Spacer(),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (pts > 0) ...[
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Text(
                                        '${shopFmt(x['pd'])} د.ع',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 15,
                                          color: AppColors.green,
                                        ),
                                      ),
                                    ),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.stars_rounded,
                                            size: 13,
                                            color: AppColors.copper,
                                          ),
                                          const SizedBox(width: 2),
                                          Text(
                                            '${shopFmt(pts)} نقطة',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.copper,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ] else if ('${x['price'] ?? ''}'.isNotEmpty)
                                    Text(
                                      '${x['price']}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.green,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (pts > 0) ...[
                              const SizedBox(width: 4),
                              Tooltip(
                                message: 'أضف للسلة',
                                child: Material(
                                  color: AppColors.green,
                                  borderRadius: BorderRadius.circular(13),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(13),
                                    onTap: () {
                                      s.add('${x['id']}', 1);
                                      shopToast(context, 'انضاف للسلة');
                                    },
                                    child: const SizedBox(
                                      width: 38,
                                      height: 38,
                                      child: AkIcon(
                                        Icons.add_rounded,
                                        color: Colors.white,
                                      ),
                                    ),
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
              ],
            ),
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
    showDragHandle: false,
    backgroundColor: AppColors.bg,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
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

  void _zoom() => Navigator.of(context).push(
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
  );

  @override
  Widget build(BuildContext context) {
    final x = widget.item, id = '${x['id']}', pts = shopPts(x, s.rate);
    final cat = s.cats.where((c) => c['id'] == x['cat']).firstOrNull;
    final tt = shopHttps(x['tt']),
        buy = shopHttps(x['buy']),
        vid = shopTtId(tt);
    final pd = (x['pd'] as num? ?? 0).round();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .9,
      maxChildSize: .95,
      builder: (c, sc) => ListView(
        controller: sc,
        padding: EdgeInsets.zero,
        children: [
          Stack(
            children: [
              GestureDetector(
                onTap: _zoom,
                child: AspectRatio(
                  aspectRatio: 1.05,
                  child: ColoredBox(
                    color: AppColors.chip,
                    child: NetImage(img, fit: BoxFit.cover),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 100,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: .35),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 10,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .8),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                top: 24,
                start: 14,
                child: _glass(
                  Icons.close_rounded,
                  'سد',
                  () => Navigator.pop(context),
                ),
              ),
              PositionedDirectional(
                top: 24,
                end: 14,
                child: _glass(Icons.zoom_out_map_rounded, 'كبّر الصورة', _zoom),
              ),
              if (cat != null)
                PositionedDirectional(
                  bottom: 40,
                  start: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .45),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${cat['n']}',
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
          Transform.translate(
            offset: const Offset(0, -26),
            child: Container(
              decoration: const BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${x['n']}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 21,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (pts > 0)
                    Row(
                      children: [
                        Expanded(
                          child: _ticket(
                            Icons.payments_rounded,
                            'نقداً عند الاستلام',
                            '${shopFmt(x['pd'])} د.ع',
                            AppColors.green,
                            AppColors.greenLight,
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            'أو',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Expanded(
                          child: _ticket(
                            Icons.stars_rounded,
                            'نقاط Premium',
                            '${shopFmt(pts)} نقطة',
                            AppColors.copper,
                            AppColors.copperLight,
                          ),
                        ),
                      ],
                    )
                  else if ('${x['price'] ?? ''}'.isNotEmpty)
                    _ticket(
                      Icons.sell_rounded,
                      'السعر',
                      '${x['price']}',
                      AppColors.green,
                      AppColors.greenLight,
                    ),
                  if ('${x['d'] ?? ''}'.isNotEmpty) ...[
                    const SizedBox(height: 14),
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
                                'عن المنتج',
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
                  ],
                  if (tt.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Material(
                      color: AppColors.greenDark,
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => openLink(
                          context,
                          vid.isNotEmpty
                              ? 'https://www.tiktok.com/embed/v2/$vid?lang=ar'
                              : tt,
                          title: 'فيديو المنتج',
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFE9C987),
                                  shape: BoxShape.circle,
                                ),
                                child: const AkIcon(
                                  Icons.play_arrow_rounded,
                                  color: AppColors.greenDark,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'شوف فيديو المنتج (تيك توك)',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      'شوفه على الحقيقة قبل ما تطلب',
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: .7,
                                        ),
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_rounded,
                                color: Colors.white.withValues(alpha: .7),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (pts > 0) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x12000000),
                            blurRadius: 18,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'الكمية',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: AppColors.chip,
                                  borderRadius: BorderRadius.circular(30),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _step(
                                      Icons.add_rounded,
                                      'زيد',
                                      () => setState(
                                        () => qty = (qty + 1).clamp(1, 20),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 38,
                                      child: Text(
                                        '$qty',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 18,
                                        ),
                                      ),
                                    ),
                                    _step(
                                      Icons.remove_rounded,
                                      'نقّص',
                                      () => setState(
                                        () => qty = (qty - 1).clamp(1, 20),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Text(
                                'الكلفة',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 12.5,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${shopFmt(pd * qty)} د.ع · ${shopFmt(pts * qty)} نقطة',
                                  textAlign: TextAlign.end,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: () {
                              s.add(id, qty);
                              shopToast(context, 'انضاف للسلة');
                            },
                            icon: const Icon(Icons.add_shopping_cart_rounded),
                            label: const Text('أضف للسلة'),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              foregroundColor: AppColors.copper,
                              side: const BorderSide(color: AppColors.copper),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: () async {
                              await s.add(id, qty);
                              if (!context.mounted) return;
                              Navigator.pop(context);
                              openCart(context);
                            },
                            icon: const AkIcon(Icons.bolt_rounded),
                            label: const Text('اطلب هسه'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (buy.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    (pts > 0 ? OutlinedButton.icon : FilledButton.icon)(
                      style: ButtonStyle(
                        minimumSize: WidgetStateProperty.all(
                          const Size.fromHeight(48),
                        ),
                        shape: WidgetStateProperty.all(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                      onPressed: () =>
                          openLink(context, buy, title: '${x['n']}'),
                      icon: const AkIcon(Icons.chat_bubble_outline_rounded),
                      label: Text(pts > 0 ? 'اسألنا عن المنتج' : 'اطلب المنتج'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _glass(IconData ic, String tip, VoidCallback on) => Material(
    color: Colors.black.withValues(alpha: .35),
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: tip,
      onPressed: on,
      icon: AkIcon(ic, color: Colors.white, size: 20),
    ),
  );

  Widget _step(IconData ic, String tip, VoidCallback on) => IconButton(
    tooltip: tip,
    onPressed: on,
    visualDensity: VisualDensity.compact,
    style: IconButton.styleFrom(
      backgroundColor: AppColors.card,
      foregroundColor: AppColors.green,
    ),
    icon: AkIcon(ic, size: 20),
  );

  Widget _ticket(IconData ic, String label, String v, Color c, Color bg) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.withValues(alpha: .2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                AkIcon(ic, size: 16, color: c),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: c,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                v,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: c,
                ),
              ),
            ),
          ],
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
  const CartPage({
    super.key,
    this.step = 'cart',
    this.library = false,
    this.checkout = const ShopCheckout(),
    @visibleForTesting this.sampleProfile,
  });
  final bool library;
  final ShopCheckout checkout;
  final Map? sampleProfile;
  final String step;
  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final s = ShopStore.instance;
  late String step = widget.step;
  final name = TextEditingController(), phone = TextEditingController();
  final addr = TextEditingController(), note = TextEditingController();
  String gov = '', pay = 'cash', lastOrder = '';
  bool busy = false, checking = false;
  String? owner;
  ShopWallet? wallet;
  int request = 0;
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

  Future<void> _refreshWallet() async {
    final account = owner, ticket = ++request;
    if (account == null || !mounted) return;
    setState(() {
      checking = true;
      wallet = null;
    });
    ShopWallet? loaded;
    try {
      loaded = await widget.checkout.wallet(account);
    } catch (_) {
      // Keep cash available even when membership cannot be verified.
    }
    if (!mounted || request != ticket) return;
    setState(() {
      checking = false;
      wallet = account == widget.checkout.uid ? loaded : null;
    });
  }

  Future<void> _premium() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PremiumPage()),
    );
    if (mounted) await _refreshWallet();
  }

  Future<void> _checkout() async {
    if (!await shopNeedLogin(context, 'سجّل دخولك حتى تطلب') || !mounted) {
      return;
    }
    final account = widget.checkout.uid;
    if (account == null) return;
    if (owner != account) {
      for (final c in [name, phone, addr, note]) {
        c.clear();
      }
      gov = '';
    }
    setState(() {
      owner = account;
      pay = 'cash';
      step = 'form';
    });
    unawaited(_refreshWallet());
    try {
      final u = widget.sampleProfile ?? await MyProfile.get();
      if (!mounted ||
          account != widget.checkout.uid ||
          owner != account ||
          step != 'form') {
        return;
      }
      setState(() {
        if (name.text.isEmpty) name.text = '${u['fullName'] ?? ''}';
        if (phone.text.isEmpty) phone.text = '${u['phone'] ?? ''}';
        if (gov.isEmpty) {
          final g = normalizeGov('${u['governorate'] ?? ''}');
          if (iraqGovernorates.contains(g)) gov = g;
        }
      });
    } catch (_) {}
  }

  Future<void> _send() async {
    if (busy) return;
    final uid = owner;
    if (uid == null || widget.checkout.uid != uid) {
      setState(() => step = 'cart');
      return shopToast(context, 'تغيّر الحساب، راجع السلة وسجّل دخولك');
    }
    final lines = s.lines;
    final rawPhone = phone.text.replaceAll(RegExp(r'[\s-]'), '');
    final ph = rawPhone.replaceAllMapped(
      RegExp('[٠-٩۰-۹]'),
      (m) => iniDigits(m[0]),
    );
    if (lines.isEmpty) return setState(() => step = 'cart');
    final n = name.text.trim(), ad = addr.text.trim();
    if (n.isEmpty) return shopToast(context, 'اكتب اسمك');
    if (!shopPhone.hasMatch(ph)) {
      return shopToast(context, 'رقم الهاتف مو صحيح، اكتبه مثل 07701234567');
    }
    if (gov.isEmpty) return shopToast(context, 'اختار محافظتك');
    if (ad.length < 5) return shopToast(context, 'اكتب عنوانك بالتفصيل');
    final tp = totalP, td = totalD, p = pay;
    if (p == 'points' && wallet?.covers(tp) != true) return;
    setState(() => busy = true);
    final id = 'o${shopNewId()}';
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
    final issue = await widget.checkout.submit(id, order);
    if (!mounted) return;
    if (issue != null) {
      setState(() {
        busy = false;
        if (issue == ShopIssue.account) step = 'cart';
      });
      if (p == 'points' && issue != ShopIssue.account) {
        unawaited(_refreshWallet());
      }
      return shopToast(context, switch (issue) {
        ShopIssue.premium => 'الدفع بالنقاط يحتاج اشتراك Premium فعّال',
        ShopIssue.balance =>
          'رصيدك ما يكفي، راجع السلة أو اختار الدفع عند الاستلام',
        ShopIssue.account => 'تغيّر الحساب، راجع السلة وسجّل دخولك',
        ShopIssue.failed => 'ما تأكّد الطلب، راجع طلباتك وتأكد من الاتصال',
      });
    }
    if (uid == widget.checkout.uid) unawaited(s.saveCart({}));
    note.clear();
    setState(() {
      busy = false;
      lastOrder = id.substring(id.length - 6).toUpperCase();
      step = 'done';
    });
  }

  Future<void> _orders() async {
    if (!await shopNeedLogin(context, 'سجّل دخولك حتى تشوف طلباتك') ||
        !mounted) {
      return;
    }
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

  static const _gold = Color(0xFFE9C987);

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
        if (!did && !busy) setState(() => step = 'cart');
      },
      child: widget.library
          ? _libraryFrame()
          : Scaffold(
              backgroundColor: AppColors.bg,
              appBar: AppBar(
                title: Text(title),
                backgroundColor: AppColors.bg,
                surfaceTintColor: Colors.transparent,
              ),
              body: Column(
                children: [
                  if (step != 'orders') _steps(),
                  Expanded(
                    child: switch (step) {
                      'done' => _done(),
                      'form' => AbsorbPointer(absorbing: busy, child: _form()),
                      'orders' => _ordersList(),
                      _ => _cart(),
                    },
                  ),
                ],
              ),
            ),
    );
  }

  Widget _steps() {
    final idx = switch (step) {
      'form' => 1,
      'done' => 2,
      _ => 0,
    };
    Widget node(int i, String t) {
      final on = i <= idx;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? AppColors.green : AppColors.card,
              border: Border.all(
                color: i == idx ? _gold : AppColors.border,
                width: i == idx ? 2.5 : 1,
              ),
            ),
            child: i < idx || idx == 2
                ? const AkIcon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 16,
                  )
                : Text(
                    '${i + 1}',
                    style: TextStyle(
                      color: on ? Colors.white : AppColors.muted,
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
          ),
          const SizedBox(height: 4),
          Text(
            t,
            style: TextStyle(
              fontSize: 11,
              fontWeight: i == idx ? FontWeight.w900 : FontWeight.w600,
              color: on ? AppColors.green : AppColors.muted,
            ),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 2, 24, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < 3; i++) ...[
            node(i, const ['السلة', 'التوصيل', 'تم'][i]),
            if (i < 2)
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  height: 3,
                  margin: const EdgeInsets.fromLTRB(6, 14, 6, 0),
                  decoration: BoxDecoration(
                    color: i < idx ? AppColors.green : AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _done() => ListView(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
    children: [
      Center(
        child: Container(
          width: 150,
          height: 150,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.greenLight.withValues(alpha: .7),
          ),
          child: Container(
            width: 108,
            height: 108,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.green, AppColors.greenDark],
              ),
              border: Border.all(color: _gold, width: 3),
              boxShadow: [
                BoxShadow(
                  color: AppColors.green.withValues(alpha: .35),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: const AkIcon(
              Icons.check_rounded,
              color: Colors.white,
              size: 60,
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      const Text(
        'وصل طلبك',
        textAlign: TextAlign.center,
        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 23),
      ),
      const SizedBox(height: 6),
      Text(
        'رقم الطلب $lastOrder. راح نتواصل وياك على رقمك حتى نأكد التوصيل.',
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.muted, height: 1.6),
      ),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.copperLight,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.copper.withValues(alpha: .3)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.confirmation_number_outlined,
              color: AppColors.copper,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'رقم طلبك',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              '#$lastOrder',
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                color: AppColors.copper,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: _orders,
        icon: const Icon(Icons.local_shipping_outlined),
        label: const Text('شوف طلباتي'),
      ),
      TextButton(
        onPressed: () => Navigator.of(context).maybePop(),
        child: const Text('رجوع للمتجر'),
      ),
    ],
  );

  Widget _cart() {
    final lines = s.lines;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      children: [
        if (lines.isEmpty) ...[
          const SizedBox(height: 30),
          Center(
            child: Container(
              width: 140,
              height: 140,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.greenLight.withValues(alpha: .7),
                border: Border.all(color: AppColors.card, width: 10),
              ),
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 56,
                color: AppColors.green,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'السلة فارغة',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19),
          ),
          const SizedBox(height: 4),
          const Text(
            'ضيف منتجات من المتجر وارجع هنا.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          Center(
            child: FilledButton.tonalIcon(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const AkIcon(Icons.storefront_rounded),
              label: const Text('ارجع للمتجر'),
            ),
          ),
        ] else ...[
          for (final l in lines)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: cardDecoration(radius: 20).copyWith(
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0F000000),
                    blurRadius: 14,
                    offset: Offset(0, 5),
                  ),
                ],
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      width: 76,
                      height: 76,
                      child: ColoredBox(
                        color: AppColors.chip,
                        child: NetImage(shopImg(l.x['img']), fit: BoxFit.cover),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${l.x['n']}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${shopFmt(l.x['pd'])} د.ع · ${shopFmt(shopPts(l.x, s.rate))} نقطة',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: AppColors.chip,
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _qBtn(
                                Icons.add_rounded,
                                'زيد',
                                () => s.line(l.id, 1),
                              ),
                              SizedBox(
                                width: 30,
                                child: Text(
                                  '${l.q}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              _qBtn(
                                l.q > 1
                                    ? Icons.remove_rounded
                                    : Icons.delete_outline_rounded,
                                l.q > 1 ? 'نقّص' : 'شيل',
                                () => s.line(l.id, -1),
                                red: l.q <= 1,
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
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [Color(0xFF0F3523), AppColors.green],
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: AppColors.greenDark.withValues(alpha: .3),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.receipt_long_rounded, color: _gold, size: 19),
                    SizedBox(width: 6),
                    Text(
                      'ملخص الطلب',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _rc('عدد القطع', '${s.cartCount}'),
                _rc('الأصناف', '${lines.length}'),
                SizedBox(
                  height: 26,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(child: CustomPaint(painter: _Dash())),
                      for (final side in [true, false])
                        PositionedDirectional(
                          top: 3,
                          start: side ? -28 : null,
                          end: side ? null : -28,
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'المجموع',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .8),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${shopFmt(totalD)} د.ع',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 24,
                                color: _gold,
                              ),
                            ),
                          ),
                          Text(
                            'أو ${shopFmt(totalP)} نقطة',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: .75),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              backgroundColor: AppColors.copper,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: _checkout,
            icon: const AkIcon(Icons.check_rounded),
            label: const Text('إكمال الطلب'),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text(
              'الدفع عند الاستلام للجميع، وبالنقاط لمشتركي Premium',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ),
        ],
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: _orders,
          icon: const Icon(Icons.history_rounded, size: 18),
          label: const Text('طلباتي السابقة'),
        ),
      ],
    );
  }

  Widget _qBtn(IconData ic, String tip, VoidCallback on, {bool red = false}) =>
      IconButton(
        tooltip: tip,
        onPressed: on,
        visualDensity: VisualDensity.compact,
        style: IconButton.styleFrom(
          backgroundColor: AppColors.card,
          foregroundColor: red ? AppColors.red : AppColors.green,
        ),
        icon: AkIcon(ic, size: 18),
      );

  Widget _rc(String a, String b) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            a,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .7),
              fontSize: 12.5,
            ),
          ),
        ),
        Text(
          b,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );

  Widget _box(IconData ic, String t, List<Widget> kids) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
    decoration: cardDecoration(radius: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.greenLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: AkIcon(ic, color: AppColors.green, size: 18),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...kids,
      ],
    ),
  );

  Widget _form() {
    final tp = totalP, can = wallet?.covers(totalP) == true;
    final p = pay;
    final member = wallet?.premium == true;
    final details = checking
        ? 'نتحقق من اشتراكك…'
        : wallet == null
        ? 'تعذّر التحقق'
        : !member
        ? 'للمشتركين فقط'
        : can
        ? 'رصيدك ${shopFmt(wallet!.balance)}'
        : 'ينقصك ${shopFmt(tp - wallet!.balance)} نقطة';
    InputDecoration dec(String l, IconData ic, [String h = '']) =>
        InputDecoration(
          labelText: l,
          hintText: h,
          isDense: true,
          filled: true,
          fillColor: AppColors.bg,
          counterText: widget.library ? '' : null,
          prefixIcon: widget.library
              ? Icon(ic, size: 20, color: AppColors.green)
              : AkIcon(ic, size: 20, color: AppColors.green),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.border),
          ),
        );
    Widget payBtn(String id, IconData ic, String t, String sub, bool on) {
      final sel = p == id;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: on ? () => setState(() => pay = id) : null,
          child: Opacity(
            opacity: on ? 1 : .8,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: sel
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [AppColors.green, AppColors.greenDark],
                      )
                    : null,
                color: sel ? null : AppColors.bg,
                border: Border.all(
                  color: sel ? _gold : AppColors.border,
                  width: sel ? 2 : 1,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AkIcon(ic, color: sel ? _gold : AppColors.green),
                      const Spacer(),
                      Icon(
                        sel
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 18,
                        color: sel ? _gold : AppColors.border,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      t,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: sel ? Colors.white : AppColors.text,
                      ),
                    ),
                  ),
                  Text(
                    sub,
                    style: TextStyle(
                      fontSize: 11,
                      color: sel
                          ? Colors.white.withValues(alpha: .75)
                          : AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final address = <Widget>[
      TextField(
        controller: name,
        maxLength: 60,
        decoration: dec('الاسم', Icons.person_outline_rounded, 'اسمك الكامل'),
      ),
      TextField(
        controller: phone,
        maxLength: 16,
        keyboardType: TextInputType.phone,
        textDirection: TextDirection.ltr,
        decoration: dec('رقم الهاتف', Icons.phone_outlined, '07XXXXXXXXX'),
      ),
      DropdownButtonFormField<String>(
        key: ValueKey(gov),
        initialValue: gov.isEmpty ? null : gov,
        isExpanded: true,
        decoration: dec('المحافظة', Icons.location_city_outlined),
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
        decoration: dec(
          'العنوان',
          Icons.home_outlined,
          'المنطقة، أقرب نقطة دالة',
        ),
      ),
      TextField(
        controller: note,
        maxLength: 300,
        decoration: dec(
          'ملاحظة (اختياري)',
          Icons.edit_note_rounded,
          'مثلاً: اتصل قبل ما توصل',
        ),
      ),
    ];
    if (widget.library) {
      return _libraryCheckout(
        address,
        can,
        member,
        details,
        (value) => setState(() => pay = value),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      children: [
        _box(Icons.local_shipping_outlined, 'وين نوصلك الطلب؟', address),
        _box(Icons.account_balance_wallet_outlined, 'طريقة الدفع', [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                payBtn(
                  'points',
                  member ? Icons.stars_rounded : Icons.lock_outline_rounded,
                  '${shopFmt(tp)} نقطة',
                  details,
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
          ),
          if (checking)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: LinearProgressIndicator(),
            )
          else if (wallet == null || (member && !can))
            TextButton.icon(
              onPressed: _refreshWallet,
              icon: const Icon(Icons.refresh),
              label: const Text('تحديث الاشتراك والرصيد'),
            )
          else if (!member)
            TextButton.icon(
              onPressed: _premium,
              icon: const Icon(Icons.workspace_premium_outlined),
              label: const Text('اشترك بـ Premium للدفع بالنقاط'),
            )
          else if (p == 'points')
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'رصيدك بعد الطلب ${shopFmt(wallet!.balance - tp)} نقطة',
                style: const TextStyle(
                  color: AppColors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          if (p == 'points' && !checking && !can)
            const Text(
              'ما تم إرسال الطلب. اختار طريقة دفع متاحة.',
              style: TextStyle(color: AppColors.red),
            ),
        ]),
        const SizedBox(height: 4),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          onPressed: busy || s.lines.isEmpty || (p == 'points' && !can)
              ? null
              : _send,
          icon: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const AkIcon(Icons.send_rounded),
          label: const Text('أرسل الطلب'),
        ),
      ],
    );
  }

  static Color _stColor(Object? st) => switch (st) {
    'cancel' => AppColors.red,
    'sent' || 'done' => AppColors.green,
    _ => AppColors.copper,
  };

  Widget _ordersList() {
    final l = orders;
    if (l == null) return const Center(child: CircularProgressIndicator());
    if (l.isEmpty) {
      return const EmptyState(
        icon: Icons.inventory_2_outlined,
        text: 'ماكو طلبات بعد',
      );
    }
    const stages = ['new', 'prep', 'sent', 'done'];
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        for (final o in l)
          Builder(
            builder: (_) {
              final c = _stColor(o['st']);
              final si = stages.indexOf('${o['st'] ?? 'new'}');
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: cardDecoration(radius: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: c.withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.inventory_2_outlined,
                            color: c,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '#${'${o['id']}'.substring(max(0, '${o['id']}'.length - 6)).toUpperCase()}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                _date(o['at']),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: c.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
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
                              Text(
                                shopOrderSt[o['st']] ?? 'جديد',
                                style: TextStyle(
                                  color: c,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (o['st'] != 'cancel') ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          for (var i = 0; i < 4; i++)
                            Expanded(
                              child: Container(
                                height: 4,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: i <= (si < 0 ? 0 : si)
                                      ? c
                                      : AppColors.border,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      [
                        for (final i
                            in (o['items'] is Map
                                ? (o['items'] as Map).values
                                : const []))
                          if (i is Map) '${i['n']} ×${i['q'] ?? 1}',
                      ].join('، '),
                      style: const TextStyle(height: 1.5),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          o['pay'] == 'points'
                              ? Icons.stars_rounded
                              : Icons.payments_outlined,
                          size: 15,
                          color: AppColors.copper,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            o['pay'] == 'points'
                                ? '${shopFmt(o['totalP'])} نقطة'
                                : '${shopFmt(o['totalD'])} د.ع عند الاستلام',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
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

class _Dash extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: .3)
      ..strokeWidth = 1.4;
    final y = s.height / 2;
    for (var x = 0.0; x < s.width; x += 9) {
      c.drawLine(Offset(x, y), Offset(x + 5, y), p);
    }
  }

  @override
  bool shouldRepaint(_Dash old) => false;
}
