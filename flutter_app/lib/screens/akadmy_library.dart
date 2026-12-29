part of 'shop_page.dart';

const _wine = Color(0xff79283b),
    _ink = Color(0xff400e1d),
    _goldLeaf = Color(0xfff7d398);
const _type = Color(0xff2e2021),
    _fade = Color(0xff786568),
    _paper = Color(0xfffcfaf7);
const _rule = Color(0xffeee6e2), _rose = Color(0xfff5e6e5);
const _mural = 'assets/images/akadmy_mural.webp';
const _ease = Curves.easeOutCubic;
const _motion = Duration(milliseconds: 290);
const _artShadow = [
  BoxShadow(color: Color(0x1c482025), offset: Offset(0, 5), blurRadius: 16),
];

/// One wide illustration for the shop entrance and the library masthead.
class _LibraryBanner extends StatelessWidget {
  const _LibraryBanner();
  @override
  Widget build(BuildContext context) {
    return Material(
      color: _ink,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(21),
      child: Stack(
        children: [
          const Positioned.fill(child: _ReadingRoom()),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AkadmyLibraryPage()),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 17,
                  vertical: 17,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: .52,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'مكتبة أكاديمي',
                            style: TextStyle(
                              fontFamily: 'Marhey',
                              color: Colors.white,
                              fontSize: 23,
                              fontWeight: FontWeight.bold,
                              height: 1.75,
                            ),
                          ),
                        ),
                        const Text(
                          'كتب وملازم وقرطاسية',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: Color(0xfff7ded3),
                          ),
                        ),
                        const SizedBox(height: 13),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: _goldLeaf,
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: 7,
                              horizontal: 13,
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'تصفّح المكتبة',
                                    style: TextStyle(
                                      color: _ink,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    color: _ink,
                                    size: 17,
                                  ),
                                ],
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
          ),
        ],
      ),
    );
  }
}

class _ReadingRoom extends StatelessWidget {
  const _ReadingRoom();
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: _ink),
      Image.asset(
        _mural,
        fit: BoxFit.cover,
        alignment: const Alignment(-.61, 0),
        excludeFromSemantics: true,
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0x00000000),
              Color(0x00431214),
              Color(0xcc31040d),
              Color(0x8b350712),
            ],
            stops: [0, .34, .62, 1],
          ),
        ),
      ),
    ],
  );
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
  bool savedOnly = false;
  late final savedKey =
      'akadmy_library_favourites_${Auth.instance.uid ?? "guest"}';
  late final Future<SharedPreferences> favourites;
  @override
  void initState() {
    super.initState();
    favourites = SharedPreferences.getInstance();
    favourites.then((prefs) {
      if (mounted) {
        setState(() => saved.addAll(prefs.getStringList(savedKey) ?? []));
      }
    });
  }

  @override
  void dispose() {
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
    if (scroll.hasClients && scroll.offset > 150) {
      scroll.animateTo(140, duration: _motion, curve: _ease);
    }
  }

  Widget _top(
    String hint,
    IconData icon,
    VoidCallback onTap, {
    int count = 0,
  }) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Material(
        color: const Color(0x85300712),
        shape: const CircleBorder(side: BorderSide(color: Color(0x47ffeedb))),
        child: IconButton(
          tooltip: hint,
          onPressed: onTap,
          iconSize: 21,
          color: Colors.white,
          constraints: const BoxConstraints.tightFor(width: 42, height: 42),
          icon: Badge(
            isLabelVisible: count > 0,
            label: Text('$count'),
            textColor: _ink,
            backgroundColor: _goldLeaf,
            child: Icon(icon),
          ),
        ),
      ),
    ),
  );

  Widget _masthead(int count) => SliverAppBar(
    toolbarHeight: 58,
    expandedHeight: 202,
    pinned: true,
    backgroundColor: _ink,
    surfaceTintColor: Colors.transparent,
    automaticallyImplyLeading: false,
    leadingWidth: 68,
    leading: _top(
      'رجوع',
      Icons.arrow_back_rounded,
      () => Navigator.maybePop(context),
    ),
    actions: [
      FutureBuilder<bool>(
        future: admin,
        builder: (context, v) => v.data == true
            ? _top(
                'إدارة المكتبة',
                Icons.tune_rounded,
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const _LibraryEditor()),
                ),
              )
            : const SizedBox.shrink(),
      ),
      _top('طلباتي', Icons.receipt_long_outlined, _history),
      _top(
        'السلة',
        Icons.shopping_bag_outlined,
        () => _openBag(context),
        count: count,
      ),
      const SizedBox(width: 10),
    ],
    flexibleSpace: FlexibleSpaceBar(
      collapseMode: CollapseMode.parallax,
      background: Stack(
        fit: StackFit.expand,
        children: [
          const _ReadingRoom(),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x941b060c),
                  Color(0x001b060c),
                  Color(0x001b060c),
                  Color(0x64270712),
                ],
                stops: [0, .33, .78, 1],
              ),
            ),
          ),
          Positioned(
            right: 24,
            bottom: 45,
            left: 16,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: .44,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            color: _goldLeaf,
                            size: 15,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'مكتبة',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 23,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const Text(
                        'أكاديمي',
                        style: TextStyle(
                          fontFamily: 'Marhey',
                          fontSize: 37,
                          height: 1.6,
                          fontWeight: FontWeight.bold,
                          color: _goldLeaf,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(height: 1, width: 34, color: _goldLeaf),
                          const SizedBox(width: 7),
                          const Icon(
                            Icons.menu_book_rounded,
                            color: _goldLeaf,
                            size: 17,
                          ),
                          const SizedBox(width: 7),
                          Container(height: 1, width: 62, color: _goldLeaf),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _controls() => SizedBox(
    height: 63,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 26,
          child: ColoredBox(color: _ink),
        ),
        Positioned(
          top: 0,
          left: 17,
          right: 17,
          height: 53,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(17),
              boxShadow: _artShadow,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    focusNode: focus,
                    onChanged: (_) => _change(() {}),
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(color: _type, fontSize: 15),
                    decoration: InputDecoration(
                      hintText: 'ابحث عن كتاب أو ملزمة',
                      hintStyle: const TextStyle(fontSize: 14, color: _fade),
                      border: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      filled: false,
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 24,
                        color: _wine,
                      ),
                      suffixIcon: search.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () => _change(search.clear),
                              tooltip: 'مسح البحث',
                              icon: const Icon(Icons.close_rounded, size: 20),
                            ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                Container(width: 1, height: 23, color: _rule),
                PopupMenuButton<_SortBooks>(
                  tooltip: 'ترتيب المنتجات',
                  initialValue: sort,
                  position: PopupMenuPosition.under,
                  offset: const Offset(0, 6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  color: Colors.white,
                  onSelected: (v) => _change(() => sort = v),
                  itemBuilder: (_) => [
                    for (final value in _SortBooks.values)
                      PopupMenuItem(
                        value: value,
                        child: Row(
                          children: [
                            Expanded(child: Text(value.label)),
                            if (sort == value)
                              const Icon(
                                Icons.check_rounded,
                                color: _wine,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    child: Badge(
                      isLabelVisible: sort != _SortBooks.picked,
                      backgroundColor: _wine,
                      child: const Icon(
                        Icons.tune_rounded,
                        color: _wine,
                        size: 24,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _tabs(Map<String, String> cats) {
    Widget tab(String id, String label, {bool favourites = false}) {
      final active = favourites ? savedOnly : category == id && !savedOnly;
      return Semantics(
        selected: active,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _change(() {
            category = id;
            savedOnly = favourites;
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (favourites) ...[
                      Icon(
                        active
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_outline_rounded,
                        size: 18,
                        color: active ? _wine : _fade,
                      ),
                      const SizedBox(width: 4),
                    ],
                    AnimatedDefaultTextStyle(
                      duration: _motion,
                      curve: _ease,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 15.5,
                        height: 1.55,
                        color: active ? _wine : _fade,
                        fontWeight: active ? FontWeight.w900 : FontWeight.w600,
                      ),
                      child: Text(label),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                AnimatedContainer(
                  duration: _motion,
                  curve: _ease,
                  width: active ? 28 : 0,
                  height: 3,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: _wine,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      alignment: AlignmentDirectional.centerStart,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _rule)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        child: Row(
          children: [
            tab('', 'الكل'),
            for (final entry in cats.entries) tab(entry.key, entry.value),
            tab('', 'المحفوظات', favourites: true),
          ],
        ),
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
            color: _wine,
          ),
          const SizedBox(height: 13),
          Text(
            noProducts
                ? 'بعد ما نزلت منتجات بالمكتبة'
                : savedOnly && search.text.isEmpty
                ? 'ما حفظت أي منتج بعد'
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
                  }),
            child: Text(
              noProducts ? 'ارجع للمتجر' : 'اعرض كل المنتجات',
              style: const TextStyle(color: _wine),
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

        final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
        return Scaffold(
          backgroundColor: _paper,
          body: SafeArea(
            top: false,
            bottom: false,
            child: Stack(
              children: [
                RefreshIndicator(
                  onRefresh: store.refresh,
                  color: _wine,
                  child: CustomScrollView(
                    controller: scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      _masthead(count),
                      SliverToBoxAdapter(child: _controls()),
                      SliverToBoxAdapter(
                        child: Material(
                          color: _paper,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 7),
                            child: _tabs(cats),
                          ),
                        ),
                      ),
                      if (!store.itemsLoaded)
                        const SliverToBoxAdapter(
                          child: Center(
                            child: CircularProgressIndicator(color: _wine),
                          ),
                        )
                      else if (shown.isEmpty)
                        SliverToBoxAdapter(child: _empty(items.isEmpty))
                      else
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            18,
                            16,
                            MediaQuery.paddingOf(context).bottom +
                                (count > 0 ? 105 : 32),
                          ),
                          sliver: SliverLayoutBuilder(
                            builder: (context, limits) {
                              final available = limits.crossAxisExtent;
                              final cols = textScale > 1.36 || available < 275
                                  ? 1
                                  : available >= 818
                                  ? 4
                                  : available >= 552
                                  ? 3
                                  : 2;
                              final width =
                                  (available - (cols - 1) * 14) / cols;
                              final height = (width * 1.06).clamp(148.0, 262.0);
                              return SliverGrid(
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: cols,
                                      crossAxisSpacing: 14,
                                      mainAxisSpacing: 20,
                                      mainAxisExtent:
                                          height +
                                          111 +
                                          (textScale - 1).clamp(0.0, 4.0) * 75,
                                    ),
                                delegate: SliverChildBuilderDelegate((
                                  context,
                                  i,
                                ) {
                                  final item = shown[i], id = '${item['id']}';
                                  return _ShelfCard(
                                    key: ValueKey(id),
                                    item: item,
                                    index: i,
                                    tone: _tints[i % _tints.length],
                                    cover: height,
                                    favourite: saved.contains(id),
                                    onSave: () => _bookmark(id),
                                    category: cats[item['cat']] ?? 'منوّعات',
                                    quantity: store.cart[id] ?? 0,
                                  );
                                }, childCount: shown.length),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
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
        );
      },
    );
  }
}

const _tints = [
  Color(0xffe1ede6),
  Color(0xffe5e9f3),
  Color(0xffeee4f1),
  Color(0xfff5e7da),
  Color(0xfff2dfe0),
  Color(0xffe0eaef),
];

/// Give portrait covers a paper edge. Keep other product photos uncropped.
class _ShelfCover extends StatelessWidget {
  const _ShelfCover({required this.source, this.book = true});
  final String source;
  final bool book;
  @override
  Widget build(BuildContext context) {
    final picture = NetImage(
      source,
      fit: BoxFit.contain,
      fallbackWidget: const Icon(
        Icons.auto_stories_outlined,
        color: _wine,
        size: 50,
      ),
    );
    if (!book) return picture;
    return AspectRatio(
      aspectRatio: .675,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          boxShadow: const [
            BoxShadow(
              color: Color(0x6256493e),
              blurRadius: 13,
              offset: Offset(4, 7),
            ),
            BoxShadow(
              color: Color(0x3a4e372f),
              blurRadius: 4,
              offset: Offset(1, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Color(0xfffcfaf7)),
              picture,
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                width: 9,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.black.withValues(alpha: .0),
                        Colors.black26,
                        Colors.white24,
                        Colors.black38,
                        Colors.transparent,
                      ],
                      stops: const [0, .37, .58, .73, 1],
                    ),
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

bool _paperItem(String cat) => !RegExp(
  'قرطاس|أقلام|اقلام|أدوات|منوّعات|stationery',
  caseSensitive: false,
).hasMatch(cat);

class _ShelfCard extends StatelessWidget {
  const _ShelfCard({
    super.key,
    required this.item,
    required this.cover,
    required this.index,
    required this.tone,
    required this.favourite,
    required this.onSave,
    required this.quantity,
    required this.category,
  });
  final Map item;
  final int index, quantity;
  final double cover;
  final Color tone;
  final bool favourite;
  final VoidCallback onSave;
  final String category;

  @override
  Widget build(BuildContext context) {
    final store = ShopStore.instance;
    final id = '${item['id']}';
    void more() => _bookDetails(context, item, tone, category);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 340 + (index % 4) * 56),
      curve: _ease,
      builder: (_, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 15),
          child: child,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: more,
          borderRadius: BorderRadius.circular(19),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: cover,
                decoration: BoxDecoration(
                  color: tone,
                  borderRadius: BorderRadius.circular(19),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(19, 16, 19, 19),
                        child: Center(
                          child: _ShelfCover(
                            source: '${item['img']}',
                            book: _paperItem(category),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 3,
                      left: 1,
                      child: IconButton(
                        onPressed: onSave,
                        tooltip: favourite ? 'إزالة من المحفوظات' : 'حفظ',
                        icon: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 210),
                          transitionBuilder: (child, animation) =>
                              ScaleTransition(
                                scale: CurvedAnimation(
                                  parent: animation,
                                  curve: Curves.easeOutBack,
                                ),
                                child: child,
                              ),
                          child: Container(
                            key: ValueKey(favourite),
                            width: 29,
                            height: 29,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: favourite
                                  ? _wine
                                  : Colors.white.withValues(alpha: .95),
                            ),
                            child: Icon(
                              favourite
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              color: favourite ? Colors.white : _type,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(3, 10, 3, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${item['n']}',
                      style: const TextStyle(
                        color: _type,
                        fontSize: 16,
                        height: 1.35,
                        fontWeight: FontWeight.w900,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _Amounts(
                            dinar: shopFmt(item['pd']),
                            points: shopFmt(shopPts(item, store.rate)),
                          ),
                        ),
                        const SizedBox(width: 3),
                        AnimatedSwitcher(
                          duration: _motion,
                          switchInCurve: _ease,
                          child: quantity == 0
                              ? IconButton(
                                  key: const ValueKey('add'),
                                  tooltip: 'أضف للسلة',
                                  onPressed: () => store.add(id, 1),
                                  style: IconButton.styleFrom(
                                    backgroundColor: _wine,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size.square(43),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.add_shopping_cart_rounded,
                                    size: 21,
                                  ),
                                )
                              : SizedBox(
                                  key: const ValueKey('quantity'),
                                  width: 76,
                                  height: 44,
                                  child: _ShelfCounter(
                                    q: quantity,
                                    compact: true,
                                    change: (d) => store.line(id, d),
                                  ),
                                ),
                        ),
                      ],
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
              color: _wine,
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
          color: _wine,
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: _rose,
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

void _openBag(BuildContext context, {bool orders = false}) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            CartPage(step: orders ? 'orders' : 'cart', library: true),
      ),
    );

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
                                  : '${item['img']}';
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
                                  child: _ShelfCover(
                                    source: source,
                                    book: _paperItem(category),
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
                          color: _wine,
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
                                  foregroundColor: _wine,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  side: const BorderSide(color: _wine),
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
  backgroundColor: _wine,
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
      seedColor: _wine,
      primary: _wine,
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
            const Icon(Icons.shopping_bag_outlined, color: _wine, size: 62),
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
                            '${line.x['img']}',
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
                                color: _wine,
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
              color: gold ? const Color(0xff91601c) : _wine,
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
              color: selected ? const Color(0xfffff5f4) : _paper,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: selected ? _wine : _rule, width: 1.35),
            ),
            child: Row(
              children: [
                Icon(icon, color: enabled ? _wine : _fade, size: 23),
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
                        color: enabled ? _wine : _fade,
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
                  color: selected ? _wine : const Color(0xffae9f9e),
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
                                      ? _wine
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
