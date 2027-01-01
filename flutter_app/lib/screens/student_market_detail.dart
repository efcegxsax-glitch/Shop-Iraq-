part of 'student_market_page.dart';

Future<void> _share(BuildContext context, String text) async {
  final box = context.findRenderObject() as RenderBox?;
  await SharePlus.instance.share(
    ShareParams(
      text: text,
      sharePositionOrigin: box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size,
    ),
  );
}

Future<void> _read(
  BuildContext context,
  MarketSession market,
  MarketItem item, {
  bool preview = false,
}) => _run(context, () async {
  final bytes = await market.file(item, preview: preview);
  if (!context.mounted) return;
  final type = preview ? 'preview' : 'file';
  await deliverFile(bytes, 'akadmy-${item.id}-$type.pdf', 'application/pdf');
});

class _Detail extends StatelessWidget {
  final MarketSession market;
  final MarketItem initial;
  final Object tag;
  const _Detail(this.market, this.initial, this.tag);

  Future<void> _checkout(BuildContext context, MarketItem item) async {
    final outcome = await _sheet<String>(context, _Checkout(market, item));
    if (!context.mounted) return;
    if (outcome == 'market') {
      Navigator.pop(context);
    } else if (outcome == 'read') {
      final purchased = market.data!.byId(item.id);
      if (purchased != null && purchased.owned) {
        await _read(context, market, purchased);
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: market,
    builder: (context, _) {
      final data = market.data!, item = data.byId(initial.id);
      if (item == null) {
        return Scaffold(
          appBar: AppBar(),
          body: _empty(AkArt.books, 'الملف مو متاح هسه'),
        );
      }
      final owned = item.owned || item.mine;
      final balance = data.points >= item.price;
      return Scaffold(
        backgroundColor: Colors.white,
        body: _limit(
          Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => _run(context, market.load),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color.lerp(
                                _tints[item.cover],
                                Colors.white,
                                .55,
                              )!,
                              _tints[item.cover]!,
                            ],
                          ),
                        ),
                        child: SafeArea(
                          bottom: false,
                          child: Column(
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                alignment: Alignment.topCenter,
                                children: [
                                  const Positioned.fill(
                                    child: CustomPaint(painter: _BookTrail()),
                                  ),
                                  Positioned(
                                    left: 18,
                                    top: 7,
                                    child: Row(
                                      children: [
                                        if (item.published)
                                          _bookmark(context, market, item),
                                        const SizedBox(width: 8),
                                        if (item.published)
                                          _round(
                                            Icons.share_outlined,
                                            'مشاركة',
                                            () => _run(
                                              context,
                                              () => _share(
                                                context,
                                                'شوف «${item.title}» بمتجر ${item.author} في سوق الطلاب بتطبيق أكادمي',
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Positioned(
                                    right: 18,
                                    top: 7,
                                    child: _round(
                                      Icons.chevron_left,
                                      'رجوع',
                                      () => Navigator.pop(context),
                                    ),
                                  ),
                                  const Positioned(
                                    right: 44,
                                    top: 135,
                                    child: Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 25,
                                      color: Color(0xffffb637),
                                    ),
                                  ),
                                  const Positioned(
                                    left: 53,
                                    bottom: 18,
                                    child: Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 23,
                                      color: Color(0xff409972),
                                    ),
                                  ),
                                  Align(
                                    alignment: Alignment.topCenter,
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        top: 56,
                                        bottom: 24,
                                      ),
                                      child: _Book(
                                        item,
                                        math.min(
                                          184,
                                          MediaQuery.sizeOf(context).width *
                                              .49,
                                        ),
                                        tilt: -.08,
                                        tag: tag,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (item.published)
                                _tap(
                                  market.busy
                                      ? null
                                      : () => _read(
                                          context,
                                          market,
                                          item,
                                          preview: true,
                                        ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 15,
                                      vertical: 10,
                                    ),
                                    decoration: _dec(shadow: true, r: 25),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.visibility_outlined,
                                          size: 21,
                                          color: _green,
                                        ),
                                        const SizedBox(width: 7),
                                        _text(
                                          item.pages > 2
                                              ? 'عاين صفحتين مجاناً'
                                              : 'معاينة مجانية',
                                          15,
                                          color: _green,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 20),
                              Container(
                                height: 28,
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(32),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 25),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: _dec(color: _mint, r: 12),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _art(switch (item.cover) {
                                          'biology' => AkArt.biology,
                                          'physics' => AkArt.physics,
                                          _ => AkArt.notes,
                                        }, 23),
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: _fit(
                                            item.subject,
                                            15,
                                            color: _green,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  flex: 2,
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: _fit(
                                      gradeLabel(item.grade),
                                      15,
                                      color: _dim,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                _stars(item),
                                if (item.ratingCount > 0)
                                  Flexible(
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 7),
                                      child: _fit(
                                        '(${item.ratingCount})',
                                        14,
                                        color: _dim,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _text(item.title, 27),
                            const SizedBox(height: 16),
                            Container(
                              decoration: _dec(
                                color: _bg,
                                r: 16,
                                border: _border,
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                                horizontal: 7,
                              ),
                              child: Row(
                                children: [
                                  _metric(AkArt.weekPlan, '${item.pages} صفحة'),
                                  _metric(AkArt.notes, 'PDF'),
                                  _metric(AkArt.friends, '${item.sales} مشتري'),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                _avatar(item.author, 44),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: _text(item.author, 18, lines: 2),
                                ),
                                if (item.published)
                                  _link(
                                    'زيارة المتجر',
                                    () => _push<void>(
                                      context,
                                      _Collection(market: market, seller: item),
                                    ),
                                  ),
                              ],
                            ),
                            const Divider(height: 30, color: _border),
                            _text('شنو بالملف؟', 19),
                            const SizedBox(height: 8),
                            _text(
                              item.description,
                              17,
                              color: _dim,
                              weight: FontWeight.w500,
                            ),
                            if (item.owned && item.published) ...[
                              const SizedBox(height: 15),
                              _text('قيّم الملف', 17),
                              Row(
                                children: [
                                  for (int i = 1; i <= 5; i++)
                                    Flexible(
                                      child: IconButton(
                                        tooltip: 'تقييم $i من 5',
                                        onPressed: market.busy
                                            ? null
                                            : () => _run(
                                                context,
                                                () => market.rate(item, i),
                                              ),
                                        icon: Icon(
                                          i <= item.myRating
                                              ? Icons.star_rounded
                                              : Icons.star_border_rounded,
                                          color: const Color(0xffe9a218),
                                          size: 30,
                                        ),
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
              ),
              if (market.busy) const LinearProgressIndicator(color: _green),
              _bottom(
                Row(
                  children: [
                    if (!owned) ...[
                      Flexible(
                        flex: 3,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _text('السعر', 14, color: _dim),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: _price(item.price, size: 22),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 18),
                    ],
                    Expanded(
                      flex: 6,
                      child: _button(
                        owned
                            ? 'افتح الملف'
                            : balance
                            ? 'شراء ${item.kind.label == 'ملخّص' ? 'الملخّص' : 'الملف'}'
                            : 'رصيدك ما يكفي',
                        market.busy
                            ? null
                            : owned
                            ? () => _read(context, market, item)
                            : item.canBuy && balance
                            ? () => _checkout(context, item)
                            : null,
                        icon: owned
                            ? Icons.menu_book_rounded
                            : Icons.shopping_bag_outlined,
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

Widget _metric(AkArt art, String text) => Expanded(
  child: FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [_art(art, 24), const SizedBox(width: 6), _text(text, 14)],
    ),
  ),
);

Widget _bottom(Widget child) => Container(
  decoration: const BoxDecoration(
    color: Colors.white,
    border: Border(top: BorderSide(color: _border)),
  ),
  child: SafeArea(
    top: false,
    minimum: const EdgeInsets.fromLTRB(20, 15, 20, 16),
    child: child,
  ),
);

class _Checkout extends StatefulWidget {
  final MarketSession market;
  final MarketItem item;
  const _Checkout(this.market, this.item);
  @override
  State<_Checkout> createState() => _CheckoutState();
}

class _CheckoutState extends State<_Checkout> {
  bool sending = false, done = false;
  String? issue;

  Future<void> _confirm() async {
    if (sending || done) return;
    setState(() => sending = true);
    try {
      await widget.market.buy(widget.item);
      done = true;
    } catch (e) {
      issue = _message(e);
    }
    if (mounted) setState(() => sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.item, points = widget.market.data!.points;
    return PopScope(
      canPop: !sending,
      child: AnimatedSize(
        duration: _duration(context, 280),
        curve: Curves.easeOutCubic,
        child: AnimatedSwitcher(
          duration: _duration(context, 280),
          child: done
              ? Column(
                  key: const ValueKey('done'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TweenAnimationBuilder<double>(
                      duration: _duration(context, 560),
                      curve: Curves.easeOutBack,
                      tween: Tween(begin: 0, end: 1),
                      builder: (_, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: Container(
                        width: 104,
                        height: 104,
                        decoration: _dec(color: _mint, r: 60),
                        child: Center(child: _art(AkArt.check, 54)),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _text('تمّ الشراء', 25),
                    const SizedBox(height: 8),
                    _text(
                      'انضاف ${it.title} لمكتبتك',
                      17,
                      color: _dim,
                      center: true,
                    ),
                    const SizedBox(height: 16),
                    _balance(points),
                    const SizedBox(height: 20),
                    _button('افتح الملف', () => Navigator.pop(context, 'read')),
                    TextButton(
                      onPressed: () => Navigator.pop(context, 'market'),
                      child: _text('الرجوع للسوق', 16, color: _green),
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _text('تأكيد الشراء', 23),
                    const SizedBox(height: 19),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: _dec(color: _bg),
                      child: Row(
                        children: [
                          _Book(it, 46),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _text(it.title, 17, lines: 2),
                                _text(it.author, 14, color: _dim, lines: 1),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: _price(it.price),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    _amount('رصيدك الحالي', points),
                    const Divider(height: 31, color: _border),
                    _amount('رصيدك بعد الشراء', points - it.price, net: true),
                    const SizedBox(height: 22),
                    if (issue == null)
                      _button(
                        'تأكيد الشراء بـ ${it.price} نقطة',
                        sending ? null : _confirm,
                        loading: sending,
                      )
                    else ...[
                      _text(issue!, 16, color: _brown, center: true),
                      const SizedBox(height: 15),
                      _button('تحديث السوق', () {
                        Navigator.pop(context);
                        _run(context, widget.market.load);
                      }),
                    ],
                    TextButton(
                      onPressed: sending ? null : () => Navigator.pop(context),
                      child: _text('إلغاء', 16, color: _dim),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

Widget _amount(String label, int value, {bool net = false}) => Row(
  children: [
    Expanded(child: _text(label, net ? 17 : 16, color: net ? _green : _dim)),
    const SizedBox(width: 7),
    Flexible(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: net ? _price(value) : _text('$value نقطة', 17),
      ),
    ),
  ],
);
