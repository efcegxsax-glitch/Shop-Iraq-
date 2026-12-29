part of 'shop_page.dart';

const _paper = AppColors.bg;
const _ink = AppColors.greenDark;
const _goldLeaf = Color(0xffe9c987);
const _type = AppColors.text;
const _fade = AppColors.muted;
const _rule = AppColors.border;
const _ease = Curves.easeOutCubic;
const _motion = Duration(milliseconds: 250);

/// The shop uses its normal destination tiles for the library as well.
class _LibraryBanner extends StatelessWidget {
  const _LibraryBanner();
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: cardDecoration(radius: 20),
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AkadmyLibraryPage()),
          ),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Container(
                  height: 59,
                  width: 59,
                  decoration: BoxDecoration(
                    color: AppColors.greenLight,
                    borderRadius: BorderRadius.circular(17),
                  ),
                  alignment: Alignment.center,
                  child: AkIcon.art(AkArt.books, size: 44),
                ),
                const SizedBox(width: 13),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'مكتبة أكادمي',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 19,
                          color: _ink,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'ملازم، كتب وقرطاسية',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: _fade,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.green,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    size: 20,
                    color: Colors.white,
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

AkArt _categoryIcon(String label) {
  final text = libraryText(label);
  if (text.contains('ملازم') || text.contains('ملزمه')) return AkArt.notes;
  if (text.contains('قرطاس') ||
      text.contains('اقلام') ||
      text.contains('ادوات')) {
    return AkArt.edit;
  }
  if (text.contains('دفتر') || text.contains('دفاتر')) return AkArt.agenda;
  if (text.contains('اختبار') || text.contains('اسئله')) return AkArt.quiz;
  if (text.contains('جهاز') || text.contains('حاسب')) {
    return AkArt.admissionCalculator;
  }
  if (text.contains('عروض')) return AkArt.gift;
  if (text.contains('منوعات')) return AkArt.store;
  return AkArt.books;
}

enum _SortBooks {
  picked('ترتيب المكتبة'),
  recent('الأحدث'),
  low('الأقل سعراً'),
  high('الأعلى سعراً');

  const _SortBooks(this.label);
  final String label;
}

class AkadmyLibraryPage extends StatefulWidget {
  const AkadmyLibraryPage({super.key});
  @override
  State<AkadmyLibraryPage> createState() => _AkadmyLibraryPageState();
}

class _AkadmyLibraryPageState extends State<AkadmyLibraryPage> {
  final store = ShopStore.instance;
  final search = TextEditingController();
  late final admin = AdminCheck.mine();
  final saved = <String>{};
  final focus = FocusNode();
  final scroll = ScrollController();
  String category = '';
  _SortBooks sort = _SortBooks.picked;
  bool savedOnly = false, grid = false, affordableOnly = false;
  ShopWallet? balance;
  int walletRequest = 0;
  String get savedKey =>
      'akadmy_library_favourites_${Auth.instance.uid ?? "guest"}';
  static const gridKey = 'akadmy_library_grid';
  late final Future<SharedPreferences> favourites;

  @override
  void initState() {
    super.initState();
    favourites = SharedPreferences.getInstance();
    Auth.instance.addListener(_loadPersonal);
    _loadPersonal();
  }

  Future<void> _loadPersonal() async {
    final account = Auth.instance.uid, request = ++walletRequest;
    if (mounted) {
      setState(() {
        balance = null;
        affordableOnly = false;
        saved.clear();
      });
    }
    final prefs = await favourites;
    if (!mounted || walletRequest != request) return;
    setState(() {
      grid = prefs.getBool(gridKey) ?? false;
      saved.addAll(prefs.getStringList(savedKey) ?? []);
    });
    if (account == null) return;
    try {
      final wallet = await const ShopCheckout().wallet(account);
      if (mounted && walletRequest == request && Auth.instance.uid == account) {
        setState(() => balance = wallet);
      }
    } catch (_) {
      // The catalog and cash checkout remain available without a points read.
    }
  }

  Future<void> _layout(bool useGrid) async {
    if (grid == useGrid) return;
    _change(() => grid = useGrid);
    final prefs = await favourites;
    await prefs.setBool(gridKey, useGrid);
  }

  @override
  void dispose() {
    Auth.instance.removeListener(_loadPersonal);
    search.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _bookmark(String id) async {
    final prefs = await favourites;
    if (!mounted) return;
    setState(() {
      if (!saved.add(id)) saved.remove(id);
    });
    await prefs.setStringList(savedKey, saved.toList());
  }

  Future<void> _history() async {
    if (await shopNeedLogin(context, 'سجّل دخولك حتى تشوف طلباتك') && mounted) {
      _openBag(context, orders: true);
    }
  }

  void _change(VoidCallback change) {
    setState(change);
    if (scroll.hasClients && scroll.offset > 0) {
      scroll.animateTo(0, duration: _motion, curve: _ease);
    }
  }

  Widget _glass(
    IconData icon,
    String hint,
    VoidCallback onTap, {
    int badge = 0,
  }) {
    return Material(
      color: Colors.white.withValues(alpha: .12),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Colors.white.withValues(alpha: .18)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: SizedBox.square(
        dimension: 44,
        child: IconButton(
          tooltip: hint,
          onPressed: onTap,
          color: Colors.white,
          icon: Badge(
            isLabelVisible: badge > 0,
            label: Text('$badge'),
            backgroundColor: _goldLeaf,
            textColor: _ink,
            child: Icon(icon, size: 22),
          ),
        ),
      ),
    );
  }

  Widget _header(int n) {
    final wallet = balance;
    final active = wallet?.premium == true;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xff0f3523), AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _PageLines())),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 14, 15),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _glass(
                        Icons.arrow_back_rounded,
                        'رجوع',
                        () => Navigator.maybePop(context),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                'مكتبة أكادمي',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 23,
                                  height: 1.35,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (wallet != null) ...[
                                    const Icon(
                                      Icons.stars_rounded,
                                      color: _goldLeaf,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'رصيدك ${shopFmt(wallet.balance)} نقطة',
                                      style: const TextStyle(
                                        color: _goldLeaf,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    if (active) ...[
                                      const SizedBox(width: 8),
                                      AkIcon.art(AkArt.premium, size: 18),
                                      const SizedBox(width: 4),
                                      const Text(
                                        'Premium',
                                        style: TextStyle(
                                          color: _goldLeaf,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ] else
                                    const Text(
                                      'ملازم، كتب وقرطاسية',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: _goldLeaf,
                                        fontSize: 13,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      FutureBuilder<bool>(
                        future: admin,
                        builder: (_, a) => a.data == true
                            ? Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: 5,
                                ),
                                child: _glass(
                                  Icons.tune_rounded,
                                  'إدارة المكتبة',
                                  () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const _LibraryEditor(),
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(width: 9),
                      _glass(
                        Icons.shopping_bag_outlined,
                        'السلة',
                        () => _openBag(context),
                        badge: n,
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Container(
                    height: 49,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .11),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .16),
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (context, b) {
                        final width = b.maxWidth / 3;
                        Widget item(
                          String title,
                          IconData icon,
                          bool selected,
                          VoidCallback onTap,
                        ) => Expanded(
                          child: Semantics(
                            selected: selected,
                            button: true,
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: onTap,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  child: Center(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            icon,
                                            size: 17,
                                            color: selected
                                                ? _ink
                                                : Colors.white,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            title,
                                            style: TextStyle(
                                              fontSize: 14,
                                              color: selected
                                                  ? _ink
                                                  : Colors.white,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            AnimatedPositionedDirectional(
                              duration: _motion,
                              curve: _ease,
                              start: savedOnly ? width : 0,
                              top: 0,
                              bottom: 0,
                              width: width,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: _goldLeaf,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x33000000),
                                      offset: Offset(0, 2),
                                      blurRadius: 5,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                item(
                                  'تسوّق',
                                  Icons.storefront_outlined,
                                  !savedOnly,
                                  () => _change(() {
                                    savedOnly = false;
                                    category = '';
                                    search.clear();
                                  }),
                                ),
                                item(
                                  'المحفوظات',
                                  savedOnly
                                      ? Icons.bookmark_rounded
                                      : Icons.bookmark_border_rounded,
                                  savedOnly,
                                  () => _change(() {
                                    savedOnly = true;
                                    category = '';
                                    search.clear();
                                  }),
                                ),
                                item(
                                  'طلباتي',
                                  Icons.receipt_long_outlined,
                                  false,
                                  _history,
                                ),
                              ],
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
        ],
      ),
    );
  }

  Widget _searchRow() => Padding(
    padding: const EdgeInsets.fromLTRB(15, 16, 15, 16),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: search,
            focusNode: focus,
            textInputAction: TextInputAction.search,
            onChanged: (_) => _change(() {}),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              hintText: 'ابحث عن منتج أو مادة',
              hintStyle: const TextStyle(fontSize: 14, color: _fade),
              prefixIcon: const AkIcon(Icons.search_rounded, size: 23),
              suffixIcon: search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'مسح البحث',
                      onPressed: () => _change(search.clear),
                      icon: const Icon(Icons.close_rounded),
                    ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: _rule),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(
                  color: AppColors.green,
                  width: 1.4,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        PopupMenuButton<_SortBooks>(
          tooltip: 'ترتيب المنتجات',
          color: Colors.white,
          position: PopupMenuPosition.under,
          offset: const Offset(0, 7),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          initialValue: sort,
          onSelected: (v) => _change(() => sort = v),
          itemBuilder: (_) => [
            for (final value in _SortBooks.values)
              PopupMenuItem(
                value: value,
                child: Row(
                  children: [
                    Expanded(child: Text(value.label)),
                    if (value == sort)
                      const Icon(Icons.check_rounded, color: _ink, size: 19),
                  ],
                ),
              ),
          ],
          child: Container(
            width: 50,
            height: 50,
            alignment: Alignment.center,
            decoration: cardDecoration(radius: 16),
            child: Badge(
              isLabelVisible: sort != _SortBooks.picked,
              backgroundColor: AppColors.copper,
              child: AkIcon.art(AkArt.tune, size: 25),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _categories(Map<String, String> cats) {
    return LayoutBuilder(
      builder: (context, b) {
        final all = {'': 'الكل', ...cats};
        final n = all.length.clamp(1, 6);
        final width = ((b.maxWidth - 30 - 9 * (n - 1)) / n).clamp(65.0, 95.0);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: Row(
            children: [
              for (final c in all.entries) ...[
                if (c.key != '') const SizedBox(width: 9),
                Semantics(
                  selected: c.key == category,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => _change(() => category = c.key),
                      borderRadius: BorderRadius.circular(17),
                      child: AnimatedContainer(
                        duration: _motion,
                        curve: _ease,
                        width: width,
                        height: 85,
                        padding: const EdgeInsets.fromLTRB(5, 10, 5, 7),
                        decoration: BoxDecoration(
                          color: c.key == category
                              ? AppColors.greenLight
                              : Colors.white,
                          borderRadius: BorderRadius.circular(17),
                          border: Border.all(
                            color: c.key == category ? AppColors.green : _rule,
                            width: c.key == category ? 1.55 : 1,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x062a2622),
                              offset: Offset(0, 3),
                              blurRadius: 7,
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            AkIcon.art(
                              c.key == '' ? AkArt.more : _categoryIcon(c.value),
                              size: 35,
                            ),
                            const SizedBox(height: 7),
                            Expanded(
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    c.value,
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: c.key == category ? _ink : _type,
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
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _section(String title, int count) {
    Widget icon(bool tiles) => Semantics(
      selected: grid == tiles,
      child: IconButton(
        tooltip: tiles ? 'عرض شبكي' : 'عرض القائمة',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 34),
        style: IconButton.styleFrom(
          foregroundColor: grid == tiles ? Colors.white : _fade,
          backgroundColor: grid == tiles ? AppColors.green : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        icon: Icon(
          tiles ? Icons.grid_view_rounded : Icons.view_agenda_outlined,
          size: 18,
        ),
        onPressed: () => _layout(tiles),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 19, 16, 12),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 20,
            decoration: BoxDecoration(
              color: _goldLeaf,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 7,
            child: Text(
              title,
              style: const TextStyle(
                color: _type,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.greenLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                color: _ink,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const Spacer(flex: 1),
          if (balance?.premium == true &&
              MediaQuery.sizeOf(context).width >= 365 &&
              MediaQuery.textScalerOf(context).scale(13) <= 15)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Tooltip(
                message: 'منتجات ضمن رصيدك',
                child: Material(
                  color: affordableOnly ? AppColors.green : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: _rule),
                  ),
                  child: InkWell(
                    onTap: () =>
                        _change(() => affordableOnly = !affordableOnly),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.stars_rounded,
                            color: affordableOnly
                                ? _goldLeaf
                                : const Color(0xffb17a1f),
                            size: 15,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'ضمن رصيدي',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: affordableOnly ? Colors.white : _ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              color: Colors.white,
              border: Border.all(color: _rule),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [icon(false), icon(true)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(bool noProducts) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
      child: Column(
        children: [
          Icon(
            savedOnly
                ? Icons.bookmark_border_rounded
                : noProducts
                ? Icons.menu_book_rounded
                : Icons.search_off_rounded,
            size: 47,
            color: AppColors.green,
          ),
          const SizedBox(height: 13),
          Text(
            noProducts
                ? 'بعد ما نزلت منتجات بالمكتبة'
                : savedOnly && search.text.isEmpty
                ? 'ما حفظت أي منتج بعد'
                : affordableOnly
                ? 'ماكو منتجات ضمن رصيدك حالياً'
                : 'ما لقينا شي يطابق بحثك',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _type,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: noProducts
                ? () => Navigator.maybePop(context)
                : () => _change(() {
                    search.clear();
                    category = '';
                    savedOnly = false;
                    affordableOnly = false;
                  }),
            child: Text(
              noProducts ? 'ارجع للمتجر' : 'اعرض كل المنتجات',
              style: const TextStyle(color: AppColors.green),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final items = store.libraryItems;
        final ids = {for (final item in items) item['cat']};
        final cats = {
          for (final c in store.cats)
            if (ids.contains(c['id'])) '${c['id']}': '${c['n']}',
        };
        final other = ids.any((id) => !cats.containsKey(id));
        const misc = '@other';
        if (other) cats[misc] = 'منوّعات';
        if (!cats.containsKey(category)) category = '';
        final query = libraryText(search.text);
        final shown = items.where((x) {
          final id = cats.containsKey(x['cat']) ? x['cat'] : misc;
          if (affordableOnly &&
              balance?.covers(shopPts(x, store.rate)) != true) {
            return false;
          }
          if (savedOnly && !saved.contains(x['id'])) return false;
          if (category.isNotEmpty && category != id) return false;
          if (query.isEmpty) return true;
          final text = libraryText(
            '${x['n']} ${x['d'] ?? ''} ${cats[id] ?? ''}',
          );
          return query.split(' ').every(text.contains);
        }).toList();
        if (sort != _SortBooks.picked) {
          num by(Map x) => sort == _SortBooks.recent
              ? ((x['at'] as num?) ?? 0)
              : shopPts(x, store.rate);
          shown.sort(
            (a, b) => sort == _SortBooks.low
                ? by(a).compareTo(by(b))
                : by(b).compareTo(by(a)),
          );
        }
        final count = store.cartCount;

        final sizing = MediaQuery.textScalerOf(context).scale(16) / 16;
        final pad = MediaQuery.paddingOf(context);
        final title = query.isNotEmpty
            ? 'نتائج البحث'
            : savedOnly
            ? 'محفوظاتي'
            : category.isNotEmpty
            ? cats[category] ?? 'المنتجات'
            : 'كل المنتجات';
        final displayFilter =
            balance?.premium == true &&
            (MediaQuery.sizeOf(context).width < 365 || sizing > 1.15);
        return Scaffold(
          backgroundColor: _paper,
          body: SafeArea(
            top: false,
            bottom: false,
            child: Column(
              children: [
                _header(count),
                Expanded(
                  child: Stack(
                    children: [
                      RefreshIndicator(
                        onRefresh: () async {
                          await Future.wait([store.refresh(), _loadPersonal()]);
                        },
                        child: CustomScrollView(
                          controller: scroll,
                          physics: const AlwaysScrollableScrollPhysics(),
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          slivers: [
                            SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _searchRow(),
                                  if (cats.isNotEmpty) _categories(cats),
                                  if (displayFilter)
                                    Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Padding(
                                        padding:
                                            const EdgeInsetsDirectional.only(
                                              start: 16,
                                              top: 10,
                                            ),
                                        child: FilterChip(
                                          label: const Text('ضمن رصيدي'),
                                          selected: affordableOnly,
                                          onSelected: (v) =>
                                              _change(() => affordableOnly = v),
                                        ),
                                      ),
                                    ),
                                  _section(title, shown.length),
                                ],
                              ),
                            ),
                            if (!store.itemsLoaded)
                              const SliverToBoxAdapter(
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            else if (shown.isEmpty)
                              SliverToBoxAdapter(child: _empty(items.isEmpty))
                            else
                              SliverPadding(
                                padding: EdgeInsets.fromLTRB(
                                  15,
                                  0,
                                  15,
                                  pad.bottom + (count > 0 ? 104 : 24),
                                ),
                                sliver: SliverLayoutBuilder(
                                  builder: (context, limits) {
                                    final width = limits.crossAxisExtent;
                                    final useGrid =
                                        grid && width >= 280 && sizing <= 1.42;
                                    Widget buildCard(
                                      BuildContext context,
                                      int i,
                                    ) {
                                      final item = shown[i],
                                          id = '${item['id']}';
                                      return _LibraryProduct(
                                        key: ValueKey((id, useGrid)),
                                        item: item,
                                        index: i,
                                        category:
                                            cats[item['cat']] ?? 'منوّعات',
                                        grid: useGrid,
                                        saved: saved.contains(id),
                                        onSave: () => _bookmark(id),
                                        quantity: store.cart[id] ?? 0,
                                      );
                                    }

                                    final cards = SliverChildBuilderDelegate(
                                      buildCard,
                                      childCount: shown.length,
                                    );
                                    if (!useGrid) {
                                      return SliverList(delegate: cards);
                                    }
                                    final columns = width >= 820
                                        ? 4
                                        : width >= 560
                                        ? 3
                                        : 2;
                                    return SliverGrid(
                                      gridDelegate:
                                          SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: columns,
                                            crossAxisSpacing: 12,
                                            mainAxisSpacing: 13,
                                            mainAxisExtent:
                                                298 +
                                                (sizing - 1).clamp(0.0, 1.0) *
                                                    90,
                                          ),
                                      delegate: cards,
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: AnimatedSwitcher(
                          duration: _motion,
                          switchInCurve: _ease,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, a) => SlideTransition(
                            position: Tween(
                              begin: const Offset(0, 1),
                              end: Offset.zero,
                            ).animate(a),
                            child: FadeTransition(opacity: a, child: child),
                          ),
                          child:
                              count > 0 &&
                                  MediaQuery.viewInsetsOf(context).bottom == 0
                              ? _BagBar(count: count)
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A small fan of pages tucked into the green shop header.
class _PageLines extends CustomPainter {
  const _PageLines();
  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height, w = size.width;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9;
    for (int i = 0; i < 15; i++) {
      final t = i / 14;
      line.color = _goldLeaf.withValues(alpha: .08 + .085 * t);
      canvas.drawPath(
        Path()
          ..moveTo(-20, h * (.12 + .9 * t))
          ..cubicTo(
            w * .22,
            h * (.75 - .82 * t),
            w * .24,
            h * (.1 + .84 * t),
            w * .61,
            -8,
          ),
        line,
      );
    }
    canvas.drawCircle(
      Offset(w * .90, h * 1.35),
      h * .98,
      Paint()..color = Colors.white.withValues(alpha: .037),
    );
    canvas.drawCircle(
      Offset(w * .89, h * 1.35),
      h * 1.13,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: .035),
    );
  }

  @override
  bool shouldRepaint(_PageLines old) => false;
}

class _LibraryProduct extends StatelessWidget {
  const _LibraryProduct({
    super.key,
    required this.item,
    required this.index,
    required this.category,
    required this.grid,
    required this.saved,
    required this.onSave,
    required this.quantity,
  });
  final Map item;
  final int index, quantity;
  final String category;
  final bool grid, saved;
  final VoidCallback onSave;

  Widget _image() {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        color: _paper,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: NetImage(
            shopImg(item['img']),
            fit: BoxFit.contain,
            fallbackWidget: Center(
              child: AkIcon.art(_categoryIcon(category), size: 45),
            ),
          ),
        ),
      ),
    );
  }

  Widget _save() => IconButton(
    tooltip: saved ? 'إزالة من المحفوظات' : 'حفظ',
    onPressed: onSave,
    constraints: const BoxConstraints.tightFor(width: 38, height: 38),
    style: IconButton.styleFrom(
      backgroundColor: saved ? AppColors.greenLight : Colors.white,
    ),
    padding: EdgeInsets.zero,
    icon: AnimatedSwitcher(
      duration: const Duration(milliseconds: 210),
      transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
      child: Icon(
        saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
        key: ValueKey(saved),
        color: saved ? AppColors.green : _fade,
        size: 22,
      ),
    ),
  );

  Widget _button(String id, bool small) {
    final store = ShopStore.instance;
    return SizedBox(
      height: 40,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 210),
        child: quantity > 0
            ? SizedBox(
                key: const ValueKey('counter'),
                height: 40,
                child: _ShelfCounter(
                  q: quantity,
                  compact: !grid,
                  change: (d) => store.line(id, d),
                ),
              )
            : SizedBox(
                key: const ValueKey('add'),
                width: double.infinity,
                height: 40,
                child: Tooltip(
                  message: 'أضف للسلة',
                  child: FilledButton(
                    onPressed: () => store.add(id, 1),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.add_shopping_cart_rounded, size: 18),
                          if (!small) ...[
                            const SizedBox(width: 5),
                            Text(
                              grid ? 'أضف للسلة' : 'أضف',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = '${item['id']}';
    final art = _categoryIcon(category);
    final amounts = _Amounts(
      dinar: shopFmt(item['pd']),
      points: shopFmt(shopPts(item, ShopStore.instance.rate)),
    );
    final title = Text(
      '${item['n']}',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: _type,
        fontWeight: FontWeight.w900,
        fontSize: 16.5,
        height: 1.32,
      ),
    );
    void open() => _bookDetails(context, item, AppColors.bg, category);
    final child = grid
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 125,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _image(),
                    Positioned(top: 1, left: 1, child: _save()),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              title,
              const Spacer(),
              amounts,
              const SizedBox(height: 8),
              _button(id, false),
            ],
          )
        : LayoutBuilder(
            builder: (context, b) {
              final narrow = b.maxWidth < 304;
              final picture = (b.maxWidth * .29).clamp(76.0, 124.0);
              final stacked =
                  b.maxWidth < 251 ||
                  MediaQuery.textScalerOf(context).scale(16) > 21;
              Widget addButton() => SizedBox(
                width: quantity > 0
                    ? 83
                    : narrow
                    ? 42
                    : 75,
                child: _button(id, narrow),
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    height: picture * 1.18,
                    width: picture,
                    child: _image(),
                  ),
                  SizedBox(width: narrow ? 10 : 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      art == AkArt.edit || art == AkArt.agenda
                                      ? AppColors.copperLight
                                      : AppColors.greenLight,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  category,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                    height: 1.25,
                                    color:
                                        art == AkArt.edit || art == AkArt.agenda
                                        ? const Color(0xff8c491b)
                                        : _ink,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const Spacer(),
                            _save(),
                          ],
                        ),
                        title,
                        const SizedBox(height: 11),
                        if (stacked) ...[
                          amounts,
                          const SizedBox(height: 7),
                          _button(id, false),
                        ] else
                          Row(
                            children: [
                              Expanded(child: amounts),
                              const SizedBox(width: 5),
                              addButton(),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          );
    return Padding(
      padding: EdgeInsets.only(bottom: grid ? 0 : 12),
      child: TweenAnimationBuilder<double>(
        duration: Duration(milliseconds: 270 + index % 4 * 40),
        curve: _ease,
        tween: Tween(begin: 0, end: 1),
        builder: (context, t, child) => Transform.translate(
          offset: Offset(0, 10 * (1 - t)),
          child: Opacity(opacity: t, child: child),
        ),
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: cardDecoration(radius: 21),
            child: InkWell(
              onTap: open,
              borderRadius: BorderRadius.circular(21),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  grid ? 10 : 13,
                  grid ? 10 : 11,
                  grid ? 10 : 13,
                  grid ? 11 : 14,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Amounts extends StatelessWidget {
  const _Amounts({required this.dinar, required this.points});
  final String dinar, points;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            '$dinar د.ع',
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 17,
              height: 1.36,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.stars_rounded,
                color: Color(0xffbf872b),
                size: 15,
              ),
              const SizedBox(width: 4),
              Text(
                '$points نقطة',
                style: const TextStyle(
                  color: Color(0xff8c6224),
                  fontSize: 12.5,
                  height: 1.42,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ShelfCounter extends StatelessWidget {
  const _ShelfCounter({
    required this.q,
    required this.change,
    this.compact = false,
    this.canDelete = true,
  });
  final int q;
  final ValueChanged<int> change;
  final bool compact, canDelete;
  @override
  Widget build(BuildContext context) {
    Widget control(int d) {
      final del = d < 0 && q == 1 && canDelete;
      return Expanded(
        child: IconButton(
          tooltip: d > 0
              ? 'زيادة الكمية'
              : del
              ? 'حذف من السلة'
              : 'تقليل الكمية',
          padding: EdgeInsets.zero,
          onPressed: (d > 0 && q >= 20) || (d < 0 && !canDelete && q == 1)
              ? null
              : () => change(d),
          icon: Icon(
            d > 0
                ? Icons.add_rounded
                : del
                ? Icons.delete_outline_rounded
                : Icons.remove_rounded,
            size: compact ? 17 : 21,
          ),
          color: AppColors.green,
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.greenLight,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          control(1),
          SizedBox(
            width: compact ? 17 : 28,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$q',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          control(-1),
        ],
      ),
    );
  }
}

Future<void> _openBag(BuildContext context, {bool orders = false}) async {
  final library = context.findAncestorStateOfType<_AkadmyLibraryPageState>();
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => CartPage(step: orders ? 'orders' : 'cart', library: true),
    ),
  );
  if (library != null && library.mounted) await library._loadPersonal();
}

class _BagBar extends StatelessWidget {
  const _BagBar({required this.count});
  final int count;
  @override
  Widget build(BuildContext context) {
    final price = ShopStore.instance.lines.fold<int>(
      0,
      (t, l) => t + (l.x['pd'] as num).round() * l.q,
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(15, 6, 15, 14),
      child: Material(
        color: _ink,
        elevation: 8,
        shadowColor: _ink.withValues(alpha: .34),
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          onTap: () => _openBag(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
            child: Row(
              children: [
                const Icon(
                  Icons.shopping_bag_outlined,
                  color: _goldLeaf,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'عرض السلة ($count)',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${shopFmt(price)} د.ع',
                      style: const TextStyle(
                        color: _goldLeaf,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void _bookDetails(BuildContext context, Map item, Color tone, String category) {
  final store = ShopStore.instance, id = '${item['id']}';
  // The existing sheet handles products with a video or external order link.
  if (shopHttps(item['tt']).isNotEmpty || shopHttps(item['buy']).isNotEmpty) {
    openProduct(context, id);
    return;
  }
  final full = store.fullImg(id);
  var qty = 1;
  final remaining = 20 - (store.cart[id] ?? 0);
  final inBag = remaining <= 0;
  showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: false,
    isScrollControlled: true,
    backgroundColor: _paper,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheet) => StatefulBuilder(
      builder: (_, update) {
        void add({bool go = false}) {
          if (!inBag) store.add(id, qty);
          Navigator.pop(sheet);
          if (go && context.mounted) _openBag(context);
        }

        final desc = '${item['d'] ?? ''}'.trim();
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: (MediaQuery.sizeOf(sheet).height * .35).clamp(
                    196.0,
                    334.0,
                  ),
                  color: tone,
                  child: Stack(
                    children: [
                      Align(
                        alignment: Alignment.topCenter,
                        child: Container(
                          margin: const EdgeInsets.only(top: 12),
                          height: 4,
                          width: 42,
                          decoration: BoxDecoration(
                            color: const Color(0x40674743),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(28, 34, 28, 24),
                          child: FutureBuilder<String>(
                            future: full,
                            builder: (_, v) {
                              final source = (v.data ?? '').isNotEmpty
                                  ? v.data!
                                  : shopImg(item['img']);
                              return Center(
                                child: GestureDetector(
                                  onTap: () => showDialog<void>(
                                    context: sheet,
                                    builder: (context) => Dialog.fullscreen(
                                      backgroundColor: _paper,
                                      child: SafeArea(
                                        child: Stack(
                                          children: [
                                            Positioned.fill(
                                              child: InteractiveViewer(
                                                maxScale: 5,
                                                child: NetImage(
                                                  source,
                                                  fit: BoxFit.contain,
                                                ),
                                              ),
                                            ),
                                            const Align(
                                              alignment:
                                                  AlignmentDirectional.topStart,
                                              child: CloseButton(),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  child: NetImage(
                                    source,
                                    fit: BoxFit.contain,
                                    fallbackWidget: AkIcon.art(
                                      _categoryIcon(category),
                                      size: 68,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      Positioned(
                        top: 12,
                        right: 12,
                        child: IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: _ink,
                          ),
                          tooltip: 'إغلاق',
                          onPressed: () => Navigator.pop(sheet),
                          icon: const Icon(Icons.close_rounded, size: 21),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 21),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        category,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.green,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item['n']}',
                        style: const TextStyle(
                          color: _type,
                          fontSize: 23,
                          fontWeight: FontWeight.w900,
                          height: 1.45,
                        ),
                      ),
                      if (desc.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          desc,
                          style: const TextStyle(
                            color: _fade,
                            fontSize: 15,
                            height: 1.6,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: _Amounts(
                              dinar: shopFmt((item['pd'] as num) * qty),
                              points: shopFmt(shopPts(item, store.rate) * qty),
                            ),
                          ),
                          if (!inBag)
                            SizedBox(
                              width: 132,
                              height: 45,
                              child: _ShelfCounter(
                                q: qty,
                                canDelete: false,
                                change: (d) => update(
                                  () => qty = (qty + d).clamp(1, remaining),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 13),
                      const Row(
                        children: [
                          Icon(
                            Icons.workspace_premium_outlined,
                            color: Color(0xff9e6a21),
                            size: 18,
                          ),
                          SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'الدفع بالنقاط لمشتركي Premium',
                              style: TextStyle(
                                fontSize: 13,
                                color: _fade,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: _actionStyle(),
                              onPressed: () => add(go: inBag),
                              icon: const Icon(
                                Icons.shopping_bag_outlined,
                                size: 20,
                              ),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(inBag ? 'عرض السلة' : 'أضف للسلة'),
                              ),
                            ),
                          ),
                          if (!inBag) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => add(go: true),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 54),
                                  foregroundColor: AppColors.green,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  side: const BorderSide(
                                    color: AppColors.green,
                                  ),
                                  textStyle: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'Tajawal',
                                  ),
                                ),
                                child: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text('اطلب هسه'),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

ButtonStyle _actionStyle() => FilledButton.styleFrom(
  minimumSize: const Size(0, 54),
  padding: const EdgeInsets.symmetric(horizontal: 12),
  backgroundColor: AppColors.green,
  foregroundColor: Colors.white,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  textStyle: const TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w800,
    fontFamily: 'Tajawal',
  ),
);

Widget _sheetGroup(List<Widget> children) => Container(
  margin: const EdgeInsets.only(bottom: 14),
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: _rule),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  ),
);

Widget _subtitle(String text) => Text(
  text,
  style: const TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w900,
    color: _type,
  ),
);

/// Use the same shared cart and checkout state, including all validation and the
/// account-bound Premium recheck on submission. Only the presentation differs.
extension _LibraryCartView on _CartPageState {
  Widget _libraryFrame() {
    final title = switch (step) {
      'form' => 'الدفع والتوصيل',
      'orders' => 'طلباتي',
      'done' => 'تم الطلب',
      _ => 'سلة التسوّق',
    };
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.green,
      primary: AppColors.green,
      surface: _paper,
    );
    return Theme(
      data: Theme.of(context).copyWith(colorScheme: scheme),
      child: Scaffold(
        backgroundColor: _paper,
        appBar: AppBar(
          centerTitle: true,
          backgroundColor: _paper,
          surfaceTintColor: Colors.transparent,
          foregroundColor: _ink,
          title: Text(
            title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
          ),
          actions: [
            if (step == 'cart')
              IconButton(
                onPressed: _orders,
                tooltip: 'طلباتي',
                icon: const Icon(Icons.receipt_long_outlined),
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: AnimatedSwitcher(
            duration: _motion,
            switchInCurve: _ease,
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, ?current]),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(-.06, 0),
                  end: Offset.zero,
                ).animate(a),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey(step),
              child: switch (step) {
                'done' => _done(),
                'orders' => _ordersList(),
                'form' => AbsorbPointer(absorbing: busy, child: _form()),
                _ => _libraryBag(),
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _libraryBag() {
    if (s.lines.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.shopping_bag_outlined,
              color: AppColors.green,
              size: 62,
            ),
            const SizedBox(height: 15),
            _subtitle('سلتك فارغة'),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () => Navigator.maybePop(context),
              style: _actionStyle(),
              child: const Text('تصفّح المكتبة'),
            ),
          ],
        ),
      );
    }
    final lines = s.lines;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(17, 12, 17, 10),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: _subtitle('المنتجات (${s.cartCount})'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: TextButton(
                        onPressed: () => Navigator.maybePop(context),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('متابعة التسوّق'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              for (final line in lines)
                _sheetGroup([
                  Row(
                    children: [
                      Container(
                        width: 76,
                        height: 108,
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: _paper,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Center(
                          child: NetImage(
                            shopImg(line.x['img']),
                            fit: BoxFit.contain,
                            fallbackWidget: const Icon(
                              Icons.auto_stories_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${line.x['n']}',
                              style: const TextStyle(
                                fontSize: 16,
                                color: _type,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${shopFmt((line.x['pd'] as num) * line.q)} د.ع',
                              style: const TextStyle(
                                color: AppColors.green,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 9),
                            SizedBox(
                              height: 39,
                              width: 112,
                              child: _ShelfCounter(
                                q: line.q,
                                change: (d) => s.line(line.id, d),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ]),
              _sheetGroup([
                _subtitle('ملخّص الطلب'),
                const SizedBox(height: 16),
                _sumRow('عدد القطع', '${s.cartCount}'),
                const Divider(color: _rule, height: 29),
                _sumRow('المجموع', '${shopFmt(totalD)} د.ع', strong: true),
                const SizedBox(height: 8),
                _sumRow(
                  'أو بنقاط Premium',
                  '${shopFmt(totalP)} نقطة',
                  gold: true,
                ),
              ]),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(17, 10, 17, 14),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: _actionStyle(),
              onPressed: _checkout,
              icon: const Icon(Icons.arrow_forward_rounded, size: 20),
              iconAlignment: IconAlignment.end,
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('إكمال الطلب'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _sumRow(
    String name,
    String value, {
    bool strong = false,
    bool gold = false,
  }) => Row(
    children: [
      Expanded(
        child: Text(
          name,
          style: TextStyle(
            fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
            color: strong ? _type : _fade,
          ),
        ),
      ),
      if (gold)
        const Icon(Icons.stars_rounded, color: Color(0xffbc8424), size: 17),
      const SizedBox(width: 5),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: gold ? const Color(0xff91601c) : AppColors.green,
              fontSize: strong ? 19 : 15,
            ),
          ),
        ),
      ),
    ],
  );

  Widget _libraryCheckout(
    List<Widget> address,
    bool can,
    bool member,
    String details,
    ValueChanged<String> select,
  ) {
    Widget choice(
      String method,
      String label,
      String price,
      String hint,
      IconData icon,
    ) {
      final enabled = method == 'cash' || can;
      final selected = pay == method;
      return Semantics(
        button: true,
        selected: selected,
        enabled: enabled,
        child: InkWell(
          onTap: enabled ? () => select(method) : null,
          borderRadius: BorderRadius.circular(15),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 225),
            curve: _ease,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            decoration: BoxDecoration(
              color: selected ? const Color(0xfff0f8f1) : _paper,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: selected ? AppColors.green : _rule,
                width: 1.35,
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: enabled ? AppColors.green : _fade, size: 23),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: enabled ? _type : _fade,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hint,
                        style: const TextStyle(fontSize: 12, color: _fade),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      price,
                      style: TextStyle(
                        fontSize: 15,
                        color: enabled ? AppColors.green : _fade,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Icon(
                  !enabled
                      ? Icons.lock_outline_rounded
                      : selected
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  size: 19,
                  color: selected ? AppColors.green : AppColors.muted,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      key: const PageStorageKey('library-checkout'),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        _sheetGroup([
          _subtitle('طريقة الدفع'),
          const SizedBox(height: 13),
          choice(
            'cash',
            'نقداً',
            '${shopFmt(totalD)} د.ع',
            'عند الاستلام',
            Icons.payments_outlined,
          ),
          const SizedBox(height: 10),
          choice(
            'points',
            'نقاط Premium',
            '${shopFmt(totalP)} نقطة',
            details,
            Icons.stars_rounded,
          ),
          if (checking)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: LinearProgressIndicator(),
            )
          else if (wallet == null || member && !can)
            TextButton(
              onPressed: _refreshWallet,
              child: const Text('تحديث الاشتراك والرصيد'),
            )
          else if (!member)
            TextButton.icon(
              onPressed: _premium,
              icon: const Icon(Icons.workspace_premium_outlined),
              label: const Text('اشترك بـ Premium للدفع بالنقاط'),
            )
          else if (pay == 'points')
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _sumRow(
                'رصيدك بعد الطلب',
                '${shopFmt(wallet!.balance - totalP)} نقطة',
                gold: true,
              ),
            ),
          if (pay == 'points' && !checking && !can)
            const Text(
              'ما تم إرسال الطلب. اختار طريقة دفع متاحة.',
              style: TextStyle(color: AppColors.red),
            ),
        ]),
        _sheetGroup([
          _subtitle('معلومات التوصيل'),
          for (final field in address)
            if (field is! SizedBox)
              Padding(padding: const EdgeInsets.only(top: 14), child: field),
        ]),
        FilledButton.icon(
          style: _actionStyle(),
          onPressed: busy || s.lines.isEmpty || pay == 'points' && !can
              ? null
              : _send,
          icon: busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.send_rounded, size: 19),
          label: const Text('أرسل الطلب'),
        ),
      ],
    );
  }
}

/// Admin-only shelf curation. Price, pictures and fulfillment still belong to the shop.
class _LibraryEditor extends StatefulWidget {
  const _LibraryEditor();
  @override
  State<_LibraryEditor> createState() => _LibraryEditorState();
}

class _LibraryEditorState extends State<_LibraryEditor> {
  final s = ShopStore.instance;
  final saving = <String>{};
  String query = '';
  Future<void> _place(String id, String value) async {
    if (saving.contains(id)) return;
    setState(() => saving.add(id));
    var ok = false;
    try {
      ok = await s.setPlacement(id, value == 'auto' ? null : value == 'show');
    } catch (_) {}
    if (!mounted) return;
    setState(() => saving.remove(id));
    if (!ok) shopToast(context, 'ما انحفظ التغيير، تأكد من الاتصال والصلاحية');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        title: const Text('إدارة المكتبة'),
        backgroundColor: _paper,
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: s,
          builder: (context, _) {
            final items = s.items
                .where(
                  (x) =>
                      shopPts(x, s.rate) > 0 &&
                      libraryText(x['n']).contains(query),
                )
                .toList();
            final shelf = {for (final x in s.libraryItems) x['id']};
            return ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: items.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'العرض التلقائي يعتمد على قسم المنتج. إخفاؤه من المكتبة يبقيه بالمتجر.',
                        style: TextStyle(height: 1.6),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        decoration: const InputDecoration(
                          hintText: 'ابحث بمنتجات المتجر',
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                        onChanged: (v) =>
                            setState(() => query = libraryText(v)),
                      ),
                      const SizedBox(height: 12),
                      if (items.isEmpty)
                        const Center(child: Text('ماكو منتجات متاحة')),
                    ],
                  );
                }
                final x = items[i - 1], id = '${x['id']}';
                return Card(
                  color: Colors.white,
                  elevation: 0,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${x['n']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                shelf.contains(id)
                                    ? 'ظاهر بالمكتبة'
                                    : 'بالمتجر فقط',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: shelf.contains(id)
                                      ? AppColors.green
                                      : AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (saving.contains(id))
                          const SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          DropdownButton<String>(
                            value: switch (s.placement[id]) {
                              true => 'show',
                              false => 'hide',
                              null => 'auto',
                            },
                            items: const [
                              DropdownMenuItem(
                                value: 'auto',
                                child: Text('تلقائي'),
                              ),
                              DropdownMenuItem(
                                value: 'show',
                                child: Text('عرض'),
                              ),
                              DropdownMenuItem(
                                value: 'hide',
                                child: Text('إخفاء'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) _place(id, v);
                            },
                          ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
