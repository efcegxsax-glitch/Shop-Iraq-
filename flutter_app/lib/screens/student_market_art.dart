part of 'student_market_page.dart';

const _ink = Color(0xff142f25),
    _green = Color(0xff10663f),
    _dim = Color(0xff63766c),
    _bg = Color(0xfff7f9f6),
    _border = Color(0xffe1eae3),
    _mint = Color(0xffe0f4e8),
    _honey = Color(0xfffff1cc),
    _brown = Color(0xff724513);
const _shadow = [
  BoxShadow(blurRadius: 13, offset: Offset(0, 4), color: Color(0x0e113923)),
];
const _tabs = [
  (AkArt.store, 'سوق الطلاب'),
  (AkArt.bookmark, 'المحفوظات'),
  (AkArt.books, 'مكتبتي'),
  (AkArt.wallet, 'متجري'),
];
const _tints = {
  'biology': Color(0xffd7f1e5),
  'physics': Color(0xffdaeaff),
  'chemistry': Color(0xffffe9d0),
  'planner': Color(0xfff1e4fb),
};
const _stall = 'assets/images/student_market.webp';

Duration _duration(BuildContext context, int ms) =>
    Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : ms);
TextStyle _style(
  double size, {
  Color color = _ink,
  FontWeight weight = FontWeight.w700,
}) => TextStyle(
  fontFamily: 'Tajawal',
  fontSize: size,
  color: color,
  fontWeight: weight,
  height: 1.34,
);
Widget _text(
  String value,
  double size, {
  Color color = _ink,
  bool center = false,
  int? lines,
  FontWeight? weight,
}) => Text(
  value,
  style: _style(
    size,
    color: color,
    weight: weight ?? (size >= 17 ? FontWeight.w800 : FontWeight.w700),
  ),
  textAlign: center ? TextAlign.center : null,
  maxLines: lines,
  overflow: lines != null ? TextOverflow.ellipsis : null,
);
Widget _fit(String s, double size, {Color color = _ink}) => FittedBox(
  fit: BoxFit.scaleDown,
  child: _text(s, size, color: color, lines: 1),
);
Widget _art(AkArt art, double size) => AkIcon.art(art, size: size);
BoxDecoration _dec({
  Color color = Colors.white,
  double r = 18,
  Color? border,
  bool shadow = false,
}) => BoxDecoration(
  color: color,
  borderRadius: BorderRadius.circular(r),
  border: border == null ? null : Border.all(color: border),
  boxShadow: shadow ? _shadow : null,
);
Widget _limit(Widget child) => Align(
  alignment: Alignment.topCenter,
  child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 720),
    child: child,
  ),
);
Widget _tap(
  VoidCallback? action,
  Widget child, {
  String? label,
  double radius = 15,
}) => Semantics(
  button: true,
  label: label,
  enabled: action != null,
  child: Material(
    type: MaterialType.transparency,
    child: InkWell(
      onTap: action,
      borderRadius: BorderRadius.circular(radius),
      child: child,
    ),
  ),
);
Widget _round(
  IconData icon,
  String label,
  VoidCallback? action, {
  double size = 41,
  Color color = _ink,
}) => _tap(
  action,
  Container(
    width: size,
    height: size,
    decoration: _dec(r: 32, border: _border),
    child: Icon(icon, size: size * .53, color: color),
  ),
  label: label,
  radius: 32,
);

Widget _button(
  String label,
  VoidCallback? onTap, {
  IconData? icon,
  bool gold = false,
  bool small = false,
  bool loading = false,
}) {
  final color = gold ? _brown : Colors.white;
  return _tap(
    onTap,
    AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: small ? 41 : 54,
      padding: EdgeInsets.symmetric(horizontal: small ? 13 : 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(small ? 13 : 16),
        boxShadow: _shadow,
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: onTap == null
              ? const [Color(0xff82968d), _dim]
              : gold
              ? const [Color(0xffffecb3), Color(0xffffce5f)]
              : const [Color(0xff178453), Color(0xff0b613d)],
        ),
      ),
      child: Center(
        child: loading
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: small ? 18 : 21, color: color),
                      const SizedBox(width: 7),
                    ],
                    _text(
                      label,
                      small ? 15 : 18,
                      color: color,
                      weight: FontWeight.w800,
                    ),
                    if (gold && small) ...[
                      const SizedBox(width: 9),
                      Icon(
                        Icons.arrow_back,
                        color: color,
                        textDirection: TextDirection.ltr,
                        size: 17,
                      ),
                    ],
                  ],
                ),
              ),
      ),
    ),
  );
}

Widget _link(String s, VoidCallback? action) => _tap(
  action,
  Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _text(s, 14.5, color: _green),
        const SizedBox(width: 4),
        const Icon(
          Icons.chevron_left,
          textDirection: TextDirection.ltr,
          size: 18,
          color: _green,
        ),
      ],
    ),
  ),
);
Widget _empty(AkArt art, String text, {String? label, VoidCallback? action}) =>
    Center(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _art(art, 76),
            const SizedBox(height: 15),
            _text(text, 17, center: true),
            if (label != null) _link(label, action),
          ],
        ),
      ),
    );

InputDecoration _field(String hint) => InputDecoration(
  hintText: hint,
  hintStyle: _style(15, color: _dim, weight: FontWeight.w500),
  filled: true,
  fillColor: Colors.white,
  isDense: true,
  contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(15),
    borderSide: const BorderSide(color: _border),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(15),
    borderSide: const BorderSide(color: _green),
  ),
);

Widget _choices(
  List<String> names,
  int active,
  ValueChanged<int> change, {
  bool solid = false,
}) => Row(
  children: [
    for (final (i, s) in names.indexed) ...[
      if (i > 0) const SizedBox(width: 7),
      Expanded(
        flex: solid && i == 0 ? 7 : 10,
        child: _tap(
          () => change(i),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.center,
            height: solid ? 40 : 45,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: _dec(
              r: solid ? 21 : 14,
              color: i != active
                  ? Colors.white
                  : solid
                  ? _green
                  : _mint,
              border: i == active ? _green : _border,
            ),
            child: _fit(
              s,
              15.5,
              color: i == active ? (solid ? Colors.white : _green) : _dim,
            ),
          ),
        ),
      ),
    ],
  ],
);

Widget _gradeSelect(
  String? stage,
  ValueChanged<String?> onChange, {
  bool all = false,
}) => DropdownButtonFormField<String>(
  initialValue: stage ?? '',
  style: _style(16),
  decoration: _field('المرحلة'),
  items: [
    if (all) DropdownMenuItem(value: '', child: _text('كل المراحل', 16)),
    for (final g in stages)
      DropdownMenuItem(value: g.id, child: _text(g.label, 16)),
  ],
  onChanged: (v) => onChange(v == '' ? null : v),
);

Widget _coin(double size) => Image.asset(
  'assets/images/market_coin.webp',
  width: size,
  height: size,
  excludeFromSemantics: true,
);
Widget _price(int n, {double size = 18, Color color = _green}) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    _coin(size * 1.2),
    const SizedBox(width: 5),
    _text('$n', size, color: color),
    const SizedBox(width: 4),
    _text('نقطة', size * .78, color: color),
  ],
);
Widget _balance(int n) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
  decoration: _dec(color: _honey, r: 22),
  child: FittedBox(
    fit: BoxFit.scaleDown,
    child: _price(n, size: 17, color: _brown),
  ),
);
Widget _avatar(String name, [double size = 23]) => Container(
  height: size,
  width: size,
  alignment: Alignment.center,
  decoration: _dec(color: const Color(0xffc7efdf), r: size),
  child: _text(
    name.isEmpty ? 'ط' : name.characters.first,
    size * .55,
    color: _green,
  ),
);
Widget _stars(MarketItem item) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    const Icon(Icons.star_rounded, color: Color(0xffffb51b), size: 19),
    _text(item.ratingCount == 0 ? 'جديد' : item.rating.toStringAsFixed(1), 14),
  ],
);

Widget _header(BuildContext context, String title, {Widget? leading}) =>
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 17),
      child: SizedBox(
        height: 53,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: _round(
                Icons.chevron_left,
                'رجوع',
                () => Navigator.maybePop(context),
              ),
            ),
            FractionallySizedBox(widthFactor: .43, child: _fit(title, 24)),
            if (leading != null)
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: .28,
                  child: Align(alignment: Alignment.centerLeft, child: leading),
                ),
              ),
          ],
        ),
      ),
    );

Widget _nav(int index, ValueChanged<int> change) => Container(
  decoration: const BoxDecoration(
    color: Colors.white,
    boxShadow: _shadow,
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  child: SafeArea(
    top: false,
    minimum: const EdgeInsets.fromLTRB(10, 7, 10, 9),
    child: Row(
      children: [
        for (final (i, tab) in _tabs.indexed)
          Expanded(
            child: Semantics(
              selected: index == i,
              child: _tap(
                () => change(i),
                AnimatedContainer(
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  height: 61,
                  duration: const Duration(milliseconds: 200),
                  decoration: _dec(
                    color: index == i ? _mint : Colors.white,
                    r: 16,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _art(tab.$1, 30),
                      const SizedBox(height: 3),
                      Flexible(
                        child: _fit(
                          i == 0 ? 'السوق' : tab.$2,
                          13.5,
                          color: i == index ? _green : _dim,
                        ),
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

class _Forest extends StatelessWidget {
  final Widget child;
  const _Forest(this.child);
  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(
        colors: [Color(0xff188858), Color(0xff0d6945), Color(0xff0a5137)],
      ),
      boxShadow: _shadow,
    ),
    child: Stack(
      children: [
        for (double r = 60; r <= 174; r += 19)
          Positioned(
            left: 76 - r,
            top: 104 - r,
            child: Container(
              width: r * 2,
              height: r * 2,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0x22b1ffdd)),
              ),
            ),
          ),
        child,
      ],
    ),
  );
}

Widget _banner(bool premium, VoidCallback open) => _tap(
  open,
  Stack(
    clipBehavior: Clip.none,
    children: [
      _Forest(
        SizedBox(
          height: 131,
          width: double.infinity,
          child: Align(
            alignment: Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: .5,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 2, 11),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _art(AkArt.premium, 22),
                        const SizedBox(width: 5),
                        Flexible(
                          child: _fit(
                            'حصري للبرميوم',
                            13.5,
                            color: const Color(0xffffdf92),
                          ),
                        ),
                      ],
                    ),
                    _fit('حوّل تعبك لنقاط', 21.5, color: Colors.white),
                    SizedBox(
                      height: 35,
                      width: 131,
                      child: _button(
                        premium ? 'متجري' : 'افتح متجرك',
                        open,
                        small: true,
                        gold: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned.fill(
        left: -12,
        bottom: -12,
        top: -14,
        child: IgnorePointer(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: .58,
              child: Image.asset(_stall, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    ],
  ),
);

class _Book extends StatelessWidget {
  final MarketItem item;
  final double width, tilt;
  final Object? tag;
  const _Book(this.item, this.width, {this.tilt = .1, this.tag});
  @override
  Widget build(BuildContext context) {
    final color = switch (item.cover) {
      'biology' => _green,
      'physics' => const Color(0xff264985),
      'chemistry' => const Color(0xff8f420f),
      _ => const Color(0xff663694),
    };
    final title = item.title.replaceFirst(
      RegExp(r'^(ملخّ?ص|قوانين|ملاحظات)\s+'),
      '',
    );
    final book = Transform.rotate(
      angle: tilt,
      child: Container(
        width: width,
        height: width * 1.25,
        decoration: BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/market_${item.cover}.webp'),
            fit: BoxFit.cover,
          ),
          borderRadius: BorderRadius.circular(width * .04),
          boxShadow: [
            BoxShadow(color: Colors.white, offset: Offset(0, width * .018)),
            BoxShadow(color: color, offset: Offset(0, width * .026)),
            BoxShadow(
              blurRadius: width * .09,
              offset: Offset(0, width * .08),
              color: const Color(0x430e2a20),
            ),
          ],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * .04),
          gradient: const LinearGradient(
            stops: [.89, .92, .94, .96, 1],
            colors: [
              Colors.transparent,
              Colors.white24,
              Colors.black12,
              Colors.white24,
              Colors.transparent,
            ],
          ),
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              width * .035,
              width * .035,
              width * .09,
              0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: width * .103,
                  child: _fit(item.subject, 16, color: color),
                ),
                SizedBox(
                  height: width * .245,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      title.isEmpty ? item.title : title,
                      style: TextStyle(
                        fontFamily: 'Marhey',
                        color: color,
                        fontWeight: FontWeight.w700,
                        fontSize: width * .174,
                        height: 1.32,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (tag == null || MediaQuery.disableAnimationsOf(context)) return book;
    return Hero(
      tag: tag!,
      flightShuttleBuilder: (_, _, _, from, to) {
        final a = from.findAncestorWidgetOfExactType<_Book>()!;
        final b = to.findAncestorWidgetOfExactType<_Book>()!;
        return LayoutBuilder(
          builder: (_, box) {
            final t = a.width == b.width
                ? 1.0
                : ((box.maxWidth - a.width) / (b.width - a.width)).clamp(
                    0.0,
                    1.0,
                  );
            return Material(
              type: MaterialType.transparency,
              child: _Book(
                item,
                box.maxWidth,
                tilt: a.tilt + (b.tilt - a.tilt) * t,
              ),
            );
          },
        );
      },
      child: Material(type: MaterialType.transparency, child: book),
    );
  }
}

Widget _bookmark(BuildContext context, MarketSession market, MarketItem it) {
  final saved = market.data!.saved.contains(it.id);
  return _round(
    saved ? Icons.bookmark : Icons.bookmark_border,
    saved ? 'إزالة من المحفوظات' : 'حفظ الملف',
    market.busy ? null : () => _run(context, () => market.bookmark(it)),
    size: 35,
    color: saved ? _green : _ink,
  );
}

Widget _grid(
  BuildContext context,
  MarketSession market,
  List<MarketItem> items, {
  int tab = 0,
}) {
  final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
  return SliverPadding(
    padding: const EdgeInsets.fromLTRB(18, 0, 18, 26),
    sliver: SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: MediaQuery.sizeOf(context).width >= 610 ? 3 : 2,
        mainAxisExtent: 268 + math.max(0.0, (scale - 1) * 78),
        crossAxisSpacing: 12,
        mainAxisSpacing: 14,
      ),
      itemCount: items.length,
      itemBuilder: (ctx, index) {
        final it = items[index], tag = (ModalRoute.of(context), tab, it.id);
        return _tap(
          () => _push<void>(ctx, _Detail(market, it, tag)),
          Container(
            decoration: _dec(shadow: true, r: 20),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Container(
                  height: 154,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(_tints[it.cover], Colors.white, .27)!,
                        _tints[it.cover]!,
                      ],
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Center(
                        child: _Book(
                          it,
                          99,
                          tilt: index.isEven ? .105 : -.105,
                          tag: tag,
                        ),
                      ),
                      Positioned(
                        left: 8,
                        top: 8,
                        child: _bookmark(ctx, market, it),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _text(it.title, 17, lines: 1),
                        Row(
                          children: [
                            _avatar(it.author, 21),
                            const SizedBox(width: 5),
                            Expanded(
                              child: _text(
                                it.author,
                                13.5,
                                color: _dim,
                                lines: 1,
                              ),
                            ),
                            const SizedBox(width: 2),
                            FittedBox(child: _stars(it)),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: it.owned
                                      ? Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _art(AkArt.books, 21),
                                            const SizedBox(width: 5),
                                            _text('بمكتبتي', 14, color: _green),
                                          ],
                                        )
                                      : _price(it.price),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              flex: 2,
                              child: _fit('${it.pages} صفحة', 13, color: _dim),
                            ),
                          ],
                        ),
                      ],
                    ),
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

class _Collection extends StatelessWidget {
  final MarketSession market;
  final MarketItem? seller;
  const _Collection({required this.market, this.seller});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _bg,
    body: SafeArea(
      child: _limit(
        ListenableBuilder(
          listenable: market,
          builder: (context, _) {
            final items =
                market.data!.items
                    .where(
                      (i) =>
                          i.published &&
                          (seller == null
                              ? true
                              : seller!.mine
                              ? i.mine
                              : i.sellerId == seller!.sellerId),
                    )
                    .toList()
                  ..sort((a, b) => b.sales.compareTo(a.sales));
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      _header(
                        context,
                        seller == null ? 'كل الملفات' : 'متجر الطالب',
                      ),
                      if (seller != null) ...[
                        const SizedBox(height: 14),
                        _avatar(seller!.author, 58),
                        const SizedBox(height: 8),
                        _text(seller!.author, 20),
                      ],
                      const SizedBox(height: 14),
                    ],
                  ),
                ),
                _grid(context, market, items),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _BookTrail extends CustomPainter {
  const _BookTrail();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final line = Path()
      ..moveTo(-4, h * .49)
      ..cubicTo(w * .22, h * .26, w * .28, h * .63, w * .17, h * .54)
      ..cubicTo(w * .05, h * .40, w * .21, h * .33, w * .35, h * .59)
      ..cubicTo(w * .65, h * .87, w * .9, h * .86, w + 4, h * .59);
    final pen = Paint()
      ..color = const Color(0x7280b8a0)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final segment = line.computeMetrics().first;
    for (double d = 0; d < segment.length; d += 10) {
      canvas.drawPath(segment.extractPath(d, d + 4), pen);
    }
    pen.style = PaintingStyle.fill;
    for (final start in [Offset(30, h * .68), Offset(w - 66, h * .25)]) {
      for (int i = 0; i < 12; i++) {
        canvas.drawCircle(
          start + Offset((i % 4) * 10.0, (i ~/ 4) * 10.0),
          1.4,
          pen,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BookTrail oldDelegate) => false;
}
