part of 'shop_page.dart';

const _pine = Color(0xff0d443a), _honey = Color(0xffffd486);
const _paper = Color(0xfff7f5f0);
const _libraryArt = 'assets/images/akadmy_library.webp';

/// The entry on the shop tab and the expanded library share the same artwork.
class _LibraryBanner extends StatelessWidget {
  const _LibraryBanner({this.inside = false});
  final bool inside;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, b) {
        final compact = b.maxWidth < 350;
        final size = (b.maxWidth * .38).clamp(97.0, inside ? 172.0 : 134.0);
        final border = BorderRadius.circular(24);
        return Material(
          color: _pine,
          borderRadius: border,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  Color(0xff0a352d),
                  Color(0xff105448),
                  Color(0xff24745b),
                ],
              ),
            ),
            child: InkWell(
              borderRadius: border,
              onTap: inside
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AkadmyLibraryPage(),
                      ),
                    ),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Positioned(
                    left: -size * .38,
                    top: -size * .38,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: RadialGradient(
                          colors: [Color(0x55ffde8a), Color(0x00ffc963)],
                        ),
                      ),
                      child: SizedBox.square(dimension: size * 1.9),
                    ),
                  ),
                  for (final ratio in [1.25, 1.55, 1.92])
                    Positioned(
                      left: size * (.55 - ratio / 2),
                      child: Container(
                        width: size * ratio,
                        height: size * ratio,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _honey.withValues(alpha: .17),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 7,
                    child: Hero(
                      tag: 'akadmy-library-art',
                      child: Image.asset(
                        _libraryArt,
                        width: size,
                        height: size,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: size + 9),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        size + 12,
                        16,
                        compact ? 14 : 22,
                        16,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (inside) ...[
                            const Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 15,
                                  color: _honey,
                                ),
                                SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'اختيارات للدراسة',
                                    style: TextStyle(
                                      color: _honey,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                          ],
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              'مكتبة أكاديمي',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: inside ? 29 : 24,
                                height: 1.4,
                              ),
                            ),
                          ),
                          if (inside)
                            const Text(
                              'اطلب هسه وادفع عند الاستلام\nأو بنقاطك إذا مشترك بـ Premium',
                              style: TextStyle(
                                color: Color(0xffe4f6ef),
                                fontSize: 12.5,
                                height: 1.55,
                                fontWeight: FontWeight.w500,
                              ),
                            )
                          else ...[
                            const Text(
                              'كتب، ملازم وقرطاسية',
                              style: TextStyle(
                                color: Color(0xffe4f6ef),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: _honey,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          'تصفّح المكتبة',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w900,
                                            color: _pine,
                                          ),
                                        ),
                                      ),
                                      SizedBox(width: 6),
                                      Icon(
                                        Icons.arrow_back_rounded,
                                        textDirection: TextDirection.ltr,
                                        color: _pine,
                                        size: 16,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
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
  String category = '';
  _SortBooks sort = _SortBooks.picked;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _history() async {
    if (await shopNeedLogin(context, 'سجّل دخولك حتى تشوف طلباتك') && mounted) {
      openCart(context, step: 'orders');
    }
  }

  Widget _filter(String id, String text) {
    final active = category == id;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: TextButton(
        onPressed: () => setState(() => category = id),
        style: TextButton.styleFrom(
          backgroundColor: active ? _pine : Colors.white,
          foregroundColor: active ? Colors.white : AppColors.text,
          minimumSize: const Size(62, 38),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          side: BorderSide(color: active ? _pine : AppColors.border),
          shape: const StadiumBorder(),
        ),
        child: Semantics(
          selected: active,
          child: Text(
            text,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  Widget _searchBox() => TextField(
    controller: search,
    onChanged: (_) => setState(() {}),
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: 'ابحث عن كتاب، ملزمة أو قرطاسية',
      hintStyle: const TextStyle(color: AppColors.muted, fontSize: 13),
      filled: true,
      fillColor: Colors.white,
      prefixIcon: const Icon(Icons.search_rounded, color: _pine),
      suffixIcon: search.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'مسح البحث',
              onPressed: () => setState(search.clear),
              icon: const Icon(Icons.close_rounded),
            ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _pine, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: 14),
    ),
  );

  Widget _heading(int count, bool filtered) => Row(
    children: [
      Flexible(
        child: Text(
          filtered ? 'نتائج البحث' : 'رفوف المكتبة',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: AppColors.text,
          ),
        ),
      ),
      const SizedBox(width: 7),
      Text(
        shopFmt(count),
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.muted,
        ),
      ),
      const Spacer(),
      PopupMenuButton<_SortBooks>(
        tooltip: 'ترتيب المنتجات',
        initialValue: sort,
        onSelected: (v) => setState(() => sort = v),
        itemBuilder: (_) => [
          for (final value in _SortBooks.values)
            CheckedPopupMenuItem(
              value: value,
              checked: value == sort,
              child: Text(value.label),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.swap_vert_rounded, color: _pine, size: 18),
              const SizedBox(width: 3),
              Text(
                sort == _SortBooks.picked ? 'ترتيب' : sort.label,
                style: const TextStyle(
                  color: _pine,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _empty(bool noProducts) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      child: Column(
        children: [
          Icon(
            noProducts ? Icons.menu_book_rounded : Icons.search_off_rounded,
            size: 50,
            color: _pine,
          ),
          const SizedBox(height: 15),
          Text(
            noProducts
                ? 'بعد ما نزلت منتجات بالمكتبة'
                : 'ما لقينا شي يطابق بحثك',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: noProducts
                ? () => Navigator.maybePop(context)
                : () => setState(() {
                    search.clear();
                    category = '';
                  }),
            child: Text(noProducts ? 'ارجع للمتجر' : 'اعرض كل المنتجات'),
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
        return Scaffold(
          backgroundColor: _paper,
          appBar: AppBar(
            backgroundColor: _paper,
            surfaceTintColor: Colors.transparent,
            foregroundColor: _pine,
            titleSpacing: 0,
            centerTitle: false,
            title: const Text(
              'المتجر',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            actions: [
              FutureBuilder<bool>(
                future: admin,
                builder: (context, v) => v.data == true
                    ? IconButton(
                        tooltip: 'إدارة المكتبة',
                        icon: const Icon(Icons.tune_rounded),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const _LibraryEditor(),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              IconButton(
                tooltip: 'طلباتي',
                onPressed: _history,
                icon: const Icon(Icons.receipt_long_outlined),
              ),
              IconButton(
                tooltip: 'السلة',
                onPressed: () => openCart(context),
                icon: Badge(
                  isLabelVisible: count > 0,
                  backgroundColor: AppColors.copper,
                  label: Text('$count'),
                  child: const Icon(Icons.shopping_bag_outlined),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
          bottomNavigationBar: AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: count == 0
                ? const SizedBox.shrink()
                : _LibraryCart(count: count),
          ),
          body: SafeArea(
            top: false,
            bottom: count == 0,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 950),
                child: LayoutBuilder(
                  builder: (context, b) {
                    final textScale =
                        MediaQuery.textScalerOf(context).scale(16) / 16;
                    final cols = (b.maxWidth < 305 || textScale > 1.4)
                        ? 1
                        : b.maxWidth >= 840
                        ? 4
                        : b.maxWidth >= 595
                        ? 3
                        : 2;
                    final width = (b.maxWidth - 32 - 12 * (cols - 1)) / cols;
                    final cover = (width * .83).clamp(118.0, 214.0);
                    final height =
                        cover + 170 + (textScale - 1).clamp(0.0, 3.0) * 108;
                    return RefreshIndicator(
                      onRefresh: store.refresh,
                      child: CustomScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const _LibraryBanner(inside: true),
                                  const SizedBox(height: 16),
                                  _searchBox(),
                                  if (cats.length > 1) ...[
                                    const SizedBox(height: 10),
                                    SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          _filter('', 'الكل'),
                                          for (final e in cats.entries)
                                            _filter(e.key, e.value),
                                        ],
                                      ),
                                    ),
                                  ],
                                  _heading(shown.length, query.isNotEmpty),
                                ],
                              ),
                            ),
                          ),
                          if (!store.itemsLoaded)
                            const SliverToBoxAdapter(
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (shown.isEmpty)
                            SliverToBoxAdapter(child: _empty(items.isEmpty))
                          else
                            SliverPadding(
                              padding: const EdgeInsets.only(
                                left: 16,
                                right: 16,
                                bottom: 22,
                              ),
                              sliver: SliverGrid(
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: cols,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 14,
                                      mainAxisExtent: height,
                                    ),
                                delegate: SliverChildBuilderDelegate((
                                  context,
                                  i,
                                ) {
                                  final x = shown[i];
                                  return _BookCard(
                                    key: ValueKey(x['id']),
                                    item: x,
                                    cover: cover,
                                    category: cats[x['cat']] ?? 'منوّعات',
                                  );
                                }, childCount: shown.length),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BookCard extends StatelessWidget {
  const _BookCard({
    super.key,
    required this.item,
    required this.cover,
    required this.category,
  });
  final Map item;
  final double cover;
  final String category;

  @override
  Widget build(BuildContext context) {
    final s = ShopStore.instance;
    final id = '${item['id']}', q = s.cart[id] ?? 0;
    final points = shopFmt(shopPts(item, s.rate));
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openProduct(context, id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: cover,
              margin: const EdgeInsets.fromLTRB(6, 6, 6, 0),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xfff5f4ef),
                borderRadius: BorderRadius.circular(15),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: NetImage(
                  '${item['img']}',
                  fit: BoxFit.contain,
                  fallbackWidget: const Icon(
                    Icons.menu_book_rounded,
                    color: _pine,
                    size: 40,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${item['n']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.28,
                        fontWeight: FontWeight.w900,
                        color: AppColors.text,
                      ),
                    ),
                    const Spacer(),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        '${shopFmt(item['pd'])} د.ع',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          height: 1.22,
                          color: _pine,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Semantics(
                      label: 'أو $points نقطة لمشتركي Premium',
                      excludeSemantics: true,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.stars_rounded,
                            color: Color(0xffb67819),
                            size: 15,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                '$points نقطة',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                  color: Color(0xff88520c),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 7),
                    SizedBox(
                      height: 39,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.center,
                          fit: StackFit.expand,
                          children: [...previous, ?current],
                        ),
                        child: q == 0
                            ? FilledButton(
                                onPressed: () => s.add(id, 1),
                                style: FilledButton.styleFrom(
                                  backgroundColor: _pine,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                ),
                                child: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.add_shopping_cart_rounded,
                                        size: 17,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'أضف للسلة',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : DecoratedBox(
                                decoration: BoxDecoration(
                                  color: AppColors.greenLight,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: IconButton(
                                        tooltip: 'زيادة الكمية',
                                        padding: EdgeInsets.zero,
                                        onPressed: q < 20
                                            ? () => s.line(id, 1)
                                            : null,
                                        icon: const Icon(
                                          Icons.add_rounded,
                                          size: 20,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 30,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '$q',
                                          style: const TextStyle(
                                            color: _pine,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: IconButton(
                                        tooltip: q > 1
                                            ? 'تقليل الكمية'
                                            : 'حذف من السلة',
                                        padding: EdgeInsets.zero,
                                        onPressed: () => s.line(id, -1),
                                        icon: Icon(
                                          q > 1
                                              ? Icons.remove_rounded
                                              : Icons.delete_outline_rounded,
                                          color: q > 1 ? _pine : AppColors.red,
                                          size: 20,
                                        ),
                                      ),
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
          ],
        ),
      ),
    );
  }
}

class _LibraryCart extends StatelessWidget {
  const _LibraryCart({required this.count});
  final int count;
  @override
  Widget build(BuildContext context) {
    final price = ShopStore.instance.lines.fold<int>(
      0,
      (t, l) => t + (l.x['pd'] as num).round() * l.q,
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Material(
        color: _pine,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openCart(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Row(
              children: [
                const Icon(
                  Icons.shopping_bag_outlined,
                  color: _honey,
                  size: 23,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: FittedBox(
                    alignment: AlignmentDirectional.centerStart,
                    fit: BoxFit.scaleDown,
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
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${shopFmt(price)} د.ع',
                      style: const TextStyle(
                        color: _honey,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                  size: 19,
                ),
              ],
            ),
          ),
        ),
      ),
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
                                      ? _pine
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
