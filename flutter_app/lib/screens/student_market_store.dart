part of 'student_market_page.dart';

String _points(int n) =>
    '$n'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

Widget _shareStore(BuildContext context, String name) => _round(
  Icons.share_outlined,
  'مشاركة المتجر',
  () => _run(
    context,
    () => _share(
      context,
      'تلكون ملفاتي باسم «$name» في سوق الطلاب بتطبيق أكادمي',
    ),
  ),
);

Future<void> _premium(BuildContext context, MarketSession market) async {
  final quote = 50 - market.data!.feeFor(50);
  final choice = await _sheet<String>(
    context,
    Builder(
      builder: (ctx) => Column(
        children: [
          Image.asset(_stall, width: 250, height: 160),
          Container(
            decoration: _dec(color: _honey),
            padding: const EdgeInsets.fromLTRB(13, 4, 13, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _art(AkArt.premium, 24),
                const SizedBox(width: 6),
                _text('برميوم', 15, color: _brown),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _text('افتح متجرك الخاص', 24, center: true),
          const SizedBox(height: 8),
          _text(
            'بيع ملخّصاتك وملاحظاتك وتصاميمك الأصلية بعد المراجعة، واكسب نقاط من كل بيعة.',
            16,
            center: true,
            color: _dim,
          ),
          const SizedBox(height: 17),
          Container(
            decoration: _dec(color: _mint, r: 15),
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                _coin(24),
                const SizedBox(width: 7),
                Expanded(
                  child: _text(
                    'إذا تبيع بـ 50 نقطة، يوصلك $quote نقطة',
                    16,
                    color: _green,
                    center: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 19),
          _button('شوف خطط البرميوم', () => Navigator.pop(ctx, 'plans')),
          TextButton.icon(
            onPressed: () => Navigator.pop(ctx, 'example'),
            icon: const Icon(Icons.visibility_outlined, color: _green),
            label: _text('شوف مثال على متجرك', 16, color: _green),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (choice == 'plans') {
    await _push<void>(context, const PremiumPage());
    if (context.mounted) await _run(context, market.load);
  } else if (choice == 'example') {
    await _push<void>(context, _StoreExample(market.data!.feeFor(50)));
  }
}

/// The explicitly labelled, read-only preview never enters a live session.
class _StoreExample extends StatelessWidget {
  final int fee;
  const _StoreExample(this.fee);
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _bg,
    body: SafeArea(
      child: _limit(
        ListView(
          padding: const EdgeInsets.symmetric(vertical: 5),
          children: [
            _header(context, 'معاينة المتجر'),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  _text(
                    'مثال توضيحي لبيع 100 نسخة بسعر 50 نقطة',
                    16,
                    center: true,
                  ),
                  const SizedBox(height: 21),
                  _Earnings(gross: 5000, fees: fee * 100, sales: 100),
                  const SizedBox(height: 20),
                  const _Listing(
                    item: MarketItem(
                      id: 'example',
                      sellerId: 'sample',
                      author: 'زينب علي',
                      title: 'ملخّص الوراثة',
                      description: '',
                      subject: 'أحياء',
                      grade: 'scientific',
                      cover: 'biology',
                      kind: MarketKind.summary,
                      price: 50,
                      pages: 24,
                      sales: 100,
                      mine: true,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _text(
                    'بعد ما تختار ملفّك، نراجعه قبل ما ينعرض بالسوق.',
                    16,
                    color: _dim,
                    center: true,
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

class _Store extends StatelessWidget {
  final MarketSession market;
  const _Store({required this.market});
  @override
  Widget build(BuildContext context) {
    final data = market.data!, name = data.name.isEmpty ? 'الطالب' : data.name;
    final files = data.mine.toList();
    final public = files.where((i) => i.published).firstOrNull;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
      children: [
        Row(
          children: [
            _avatar(name, 57),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _text('متجر $name', 19, lines: 2),
                  if (data.premium)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 2,
                      ),
                      decoration: _dec(color: _honey, r: 17),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _art(AkArt.premium, 19),
                          const SizedBox(width: 6),
                          Flexible(child: _fit('برميوم', 13.5, color: _brown)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (public != null)
              SizedBox(
                width: 92,
                child: TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: _mint,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => _push<void>(
                    context,
                    _Collection(market: market, seller: public),
                  ),
                  child: _fit('عرض المتجر', 14, color: _green),
                ),
              ),
          ],
        ),
        const SizedBox(height: 19),
        _Earnings(gross: data.gross, fees: data.fees, sales: data.sales),
        const SizedBox(height: 21),
        Row(
          children: [
            Expanded(child: _text('ملفاتي', 20)),
            Flexible(
              child: _button(
                data.premium ? 'إضافة ملف' : 'جدّد البرميوم',
                market.busy
                    ? null
                    : () async {
                        if (!data.premium) {
                          await _premium(context, market);
                          return;
                        }
                        final added = await _push<bool>(
                          context,
                          _Submit(market),
                        );
                        if (context.mounted && added == true) {
                          await _sheet<void>(
                            context,
                            Builder(
                              builder: (ctx) => Column(
                                children: [
                                  _art(AkArt.tasks, 75),
                                  const SizedBox(height: 18),
                                  _text('ملفّك قيد المراجعة', 23, center: true),
                                  const SizedBox(height: 11),
                                  _text(
                                    'استلمنا الملف، وينعرض بالسوق بعد الموافقة عليه.',
                                    17,
                                    color: _dim,
                                    center: true,
                                  ),
                                  const SizedBox(height: 22),
                                  _button(
                                    'الرجوع لمتجري',
                                    () => Navigator.pop(ctx),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                      },
                small: true,
                icon: Icons.add,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (files.isEmpty) _empty(AkArt.notes, 'أضف أول ملف لمتجرك'),
        for (final item in files)
          Padding(
            padding: const EdgeInsets.only(bottom: 13),
            child: _Listing(item: item, market: market),
          ),
        Row(
          children: [
            const Icon(Icons.verified_user_outlined, size: 19, color: _dim),
            const SizedBox(width: 7),
            Expanded(
              child: _text('نراجع كل ملف قبل ما ينعرض بالسوق', 14, color: _dim),
            ),
          ],
        ),
      ],
    );
  }
}

class _Earnings extends StatelessWidget {
  final int gross, fees, sales;
  const _Earnings({
    required this.gross,
    required this.fees,
    required this.sales,
  });
  @override
  Widget build(BuildContext context) => _Forest(
    Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(11, 16, 20, 16),
          child: Row(
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fit('صافي أرباحي', 17, color: Colors.white),
                    const SizedBox(height: 7),
                    TweenAnimationBuilder<int>(
                      tween: IntTween(begin: 0, end: gross - fees),
                      duration: _duration(context, 880),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _text(_points(v), 39, color: Colors.white),
                            const SizedBox(width: 7),
                            _text('نقطة', 19, color: Colors.white),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 4,
                        horizontal: 11,
                      ),
                      decoration: _dec(color: Colors.white12),
                      child: _fit('$sales عملية بيع', 14, color: Colors.white),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 5,
                child: Image.asset(
                  'assets/images/market_earnings.webp',
                  height: 123,
                ),
              ),
            ],
          ),
        ),
        ColoredBox(
          color: const Color(0x38033123),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 19),
            child: Row(
              children: [
                for (final (s, v) in [
                  ('إجمالي المبيعات', gross),
                  ('عمولة أكادمي', fees),
                ])
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fit(s, 14, color: const Color(0xffc4ebd6)),
                        const SizedBox(height: 4),
                        _fit('${_points(v)} نقطة', 18, color: Colors.white),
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

class _Listing extends StatelessWidget {
  final MarketItem item;
  final MarketSession? market;
  const _Listing({required this.item, this.market});

  @override
  Widget build(BuildContext context) {
    final it = item;
    final (label, paper, color) = switch (it.status) {
      MarketStatus.approved => ('منشور', _mint, _green),
      MarketStatus.pending => ('قيد المراجعة', _honey, _brown),
      MarketStatus.rejected => (
        'مرفوض',
        const Color(0xffffe1da),
        const Color(0xff943420),
      ),
      MarketStatus.withdrawn => ('متوقف', _border, _dim),
    };
    final session = market;
    return Container(
      decoration: _dec(shadow: true),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 71,
            height: 90,
            alignment: Alignment.center,
            decoration: _dec(color: _tints[it.cover]!, r: 13),
            child: _Book(it, 54),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: _text(it.title, 17, lines: 2)),
                    if (session != null)
                      _tap(
                        session.busy
                            ? null
                            : () => _sheet<void>(
                                context,
                                Builder(
                                  builder: (ctx) => Column(
                                    children: [
                                      _text(it.title, 20, center: true),
                                      const SizedBox(height: 10),
                                      _text(
                                        it.description,
                                        16,
                                        color: _dim,
                                        center: true,
                                      ),
                                      const SizedBox(height: 16),
                                      _button('افتح الملف', () {
                                        Navigator.pop(ctx);
                                        _read(context, session, it);
                                      }),
                                      if (it.published)
                                        TextButton(
                                          onPressed: () {
                                            Navigator.pop(ctx);
                                            _run(
                                              context,
                                              () => _share(
                                                context,
                                                'شوف «${it.title}» بمتجر ${it.author} في سوق الطلاب بتطبيق أكادمي',
                                              ),
                                            );
                                          },
                                          child: _text(
                                            'مشاركة الإعلان',
                                            16,
                                            color: _green,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                        const SizedBox(
                          width: 35,
                          height: 30,
                          child: Icon(Icons.more_horiz, color: _dim),
                        ),
                        label: 'خيارات الملف',
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: _dec(r: 10, color: paper),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        it.status == MarketStatus.pending
                            ? Icons.schedule
                            : Icons.circle,
                        size: it.status == MarketStatus.pending ? 14 : 7,
                        color: color,
                      ),
                      const SizedBox(width: 5),
                      Flexible(child: _fit(label, 13, color: color)),
                    ],
                  ),
                ),
                if (it.reason.isNotEmpty) _text(it.reason, 14, color: _dim),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _price(it.price, size: 16),
                      const SizedBox(width: 12),
                      if (it.published)
                        _text('${it.sales} عملية بيع', 14, color: _dim)
                      else if (it.pages > 0)
                        _text('${it.pages} صفحة', 14, color: _dim),
                    ],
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
