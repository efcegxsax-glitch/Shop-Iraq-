import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/study_island.dart';
import '../widgets/ak_icon.dart';
import '../widgets/island_scene.dart';
import 'timer_page.dart';

const _ink = Color(0xff153f39),
    _green = Color(0xff086548),
    _mint = Color(0xffe4f4eb),
    _sun = Color(0xffffbd42),
    _milk = Color(0xfffffcf2),
    _dim = Color(0xff517069);
const _elevation = [
  BoxShadow(color: Color(0x3006364a), offset: Offset(0, 5), blurRadius: 15),
];
TextStyle _type(double size, {Color color = _ink, bool title = false}) =>
    TextStyle(
      color: color,
      fontFamily: title ? 'Marhey' : 'Tajawal',
      height: 1.32,
      fontWeight: FontWeight.w800,
      fontSize: size,
    );
Widget _line(String s, double size, {Color color = _ink, bool title = false}) =>
    FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        s,
        style: _type(size, color: color, title: title),
        maxLines: 1,
      ),
    );
Widget _pill(
  Widget child, {
  Color color = _milk,
  double radius = 22,
  bool shade = false,
  EdgeInsetsGeometry? padding,
}) => DecoratedBox(
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    boxShadow: shade ? _elevation : null,
  ),
  child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
);
Widget _tap(
  String id,
  VoidCallback? action,
  Widget child, {
  Color color = _green,
  double radius = 19,
  bool shade = false,
}) => _pill(
  Material(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    clipBehavior: Clip.antiAlias,
    child: InkWell(key: Key(id), onTap: action, child: child),
  ),
  radius: radius,
  color: Colors.transparent,
  shade: shade,
);
Widget _button(String key, String text, IconData icon, VoidCallback? action) =>
    _tap(
      key,
      action,
      SizedBox(
        height: 49,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 21),
            const SizedBox(width: 7),
            Flexible(child: _line(text, 16, color: Colors.white)),
          ],
        ),
      ),
      color: action == null ? _dim : _green,
      radius: 16,
    );
Widget _balance(int n) => _pill(
  Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xffffdd5b), Color(0xfffb9626)],
          ),
          border: Border.all(width: 1.75, color: const Color(0xfff8bb37)),
        ),
        child: const Icon(
          Icons.star_rounded,
          color: Color(0xfffff7d3),
          size: 18,
        ),
      ),
      const SizedBox(width: 5),
      Flexible(child: _line('$n', 16)),
    ],
  ),
  padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 11, 6),
  shade: true,
);
Widget _gap(double h) => SizedBox(height: h);

class StudyIslandPage extends StatefulWidget {
  final IslandService? service;
  const StudyIslandPage({super.key, this.service});
  @override
  State<StudyIslandPage> createState() => _IslandState();
}

class _IslandState extends State<StudyIslandPage> {
  String? owner;
  late final IslandService service = widget.service ?? IslandCloud(owner ?? '');
  IslandView? mine, guest;
  String? problem;
  String guestName = '', highlight = '';
  int change = 0;
  bool busy = false;
  IslandSky? selected;
  IslandSky sky = islandTime(DateTime.now());
  Timer? clock;
  @override
  void initState() {
    super.initState();
    if (widget.service == null) {
      // Pin this page to the original account even if an auth refresh occurs.
      owner = Auth.instance.uid;
      Auth.instance.addListener(_auth);
    }
    clock = Timer.periodic(const Duration(minutes: 1), (_) {
      final now = islandTime(DateTime.now());
      if (mounted && now != sky) setState(() => sky = now);
    });
    request('load');
  }

  @override
  void dispose() {
    clock?.cancel();
    if (widget.service == null) Auth.instance.removeListener(_auth);
    super.dispose();
  }

  void _auth() {
    if (!mounted || Auth.instance.uid == owner) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).popUntil((r) => r == route || r.isFirst);
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  void backHome() => setState(() {
    guest = null;
    guestName = '';
  });
  Future<bool> request(
    String action, {
    Map<String, Object> args = const {},
    String pop = '',
    String name = '',
  }) async {
    if (!mounted || busy) {
      return false;
    }
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      final result = await service.act(action, args);
      if (!mounted) {
        return false;
      }
      setState(() {
        if (action == 'visit') {
          guest = result;
          guestName = name;
        } else {
          mine = result;
        }
        if (pop.isNotEmpty &&
            (action != 'build' || result.level == args['level'])) {
          change++;
          highlight = pop;
        }
      });
      return true;
    } catch (e) {
      if (mounted) {
        final message = e is IslandIssue
            ? e.message
            : 'تعذّر الاتصال، جرّب مرة ثانية';
        if (mine == null) {
          setState(() => problem = message);
        } else {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(message)));
        }
      }
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> study() async {
    if (busy) {
      return;
    }
    final v = mine!;
    if (v.ready) {
      await request(
        'build',
        args: {'level': v.level + 1},
        pop: 'level${v.level + 1}',
      );
      return;
    }
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const TimerPage()));
    if (mounted) {
      await request('load');
    }
  }

  Future<T?> sheet<T>(String title, Widget body, {bool coins = false}) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: _milk,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 11, 18, 23),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: _pill(
                    const SizedBox(width: 41, height: 4),
                    color: const Color(0xffcfdcd5),
                  ),
                ),
                _gap(12),
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: _line(title, 21, title: true),
                      ),
                    ),
                    if (coins)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 100),
                        child: _balance(mine!.points),
                      ),
                    IconButton(
                      key: const Key('close-sheet'),
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded, color: _ink),
                    ),
                  ],
                ),
                _gap(11),
                body,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> store() async {
    if (busy || guest != null) {
      return;
    }
    final v = mine!;
    final item = await sheet<String>(
      'متجر الجزيرة',
      Builder(
        builder: (ctx) => LayoutBuilder(
          builder: (_, space) {
            final count = space.maxWidth >= 310 ? 3 : 2;
            final width = (space.maxWidth - 11 * (count - 1)) / count;
            return Wrap(
              spacing: 10,
              runSpacing: 12,
              children: [
                for (final e in islandGoods.entries)
                  _tap(
                    'item-${e.key}',
                    () => Navigator.of(ctx).pop(e.key),
                    SizedBox(
                      width: width,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 10,
                        ),
                        child: Column(
                          children: [
                            IslandMiniature(e.key, size: 81),
                            _gap(4),
                            _line(e.value, 14),
                            _gap(8),
                            _pill(
                              SizedBox(
                                height: 29,
                                child: Center(
                                  child: v.owned.contains(e.key)
                                      ? _line(
                                          v.placed.contains(e.key)
                                              ? 'إخفاء'
                                              : 'وضع',
                                          14,
                                          color: _green,
                                        )
                                      : Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            const Icon(
                                              Icons.stars_rounded,
                                              size: 18,
                                              color: Color(0xffe7900d),
                                            ),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: _line(
                                                '${v.prices[e.key] ?? '—'}',
                                                15,
                                                color: const Color(0xff815316),
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                              color: v.owned.contains(e.key)
                                  ? _mint
                                  : const Color(0xffffefc1),
                            ),
                          ],
                        ),
                      ),
                    ),
                    color: Colors.white,
                    radius: 21,
                  ),
              ],
            );
          },
        ),
      ),
      coins: true,
    );
    if (item == null || !mounted) {
      return;
    }
    if (v.owned.contains(item)) {
      final visible = !v.placed.contains(item);
      await request(
        'place',
        args: {'item': item, 'show': visible},
        pop: visible ? item : '',
      );
      return;
    }
    final price = v.prices[item];
    if (price == null) {
      await request('load');
      return;
    }
    final enough = v.points >= price;
    final ok = await sheet<bool>(
      'تأكيد الشراء',
      Builder(
        builder: (ctx) => Column(
          children: [
            IslandMiniature(item, size: 112),
            _gap(8),
            _line(islandGoods[item]!, 21),
            _gap(6),
            _line(
              enough
                  ? 'يبقى برصيدك ${v.points - price} نقطة'
                  : 'تحتاج ${price - v.points} نقطة إضافية',
              15,
              color: _dim,
            ),
            _gap(20),
            _button(
              'buy',
              enough ? 'اشتري بـ $price نقطة' : 'رجوع لجزيرتي',
              enough ? Icons.shopping_bag_rounded : Icons.home_rounded,
              () => Navigator.of(ctx).pop(enough),
            ),
          ],
        ),
      ),
      coins: true,
    );
    if (ok == true && mounted) {
      await request('buy', args: {'item': item, 'price': price}, pop: item);
    }
  }

  Future<void> areas() async {
    final v = mine!;
    final go = await sheet<bool>(
      'مراحل البناء',
      Builder(
        builder: (ctx) => Column(
          children: [
            for (int i = 0; i < islandLevels.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: _pill(
                  Row(
                    children: [
                      IslandMiniature('$i', size: 59),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 6,
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: _line(islandLevels[i].name, 16),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        flex: 5,
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: _line(
                            i == 0
                                ? 'البداية'
                                : islandTimeText(islandLevels[i].minutes),
                            13,
                            color: _dim,
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Icon(
                        i <= v.level
                            ? Icons.check_circle_rounded
                            : i == v.level + 1 && v.ready
                            ? Icons.auto_awesome_rounded
                            : Icons.lock_outline_rounded,
                        color: i <= v.level
                            ? _green
                            : i == v.level + 1 && v.ready
                            ? _sun
                            : _dim,
                        size: 21,
                      ),
                    ],
                  ),
                  color: i == v.level + 1 ? _mint : Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                ),
              ),
            _gap(8),
            _button(
              'go-stage',
              v.ready ? 'افتح المرحلة التالية' : 'ابدأ الدراسة',
              v.ready ? Icons.construction_rounded : Icons.play_arrow_rounded,
              () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );
    if (go == true && mounted) {
      await study();
    }
  }

  Future<void> friends() async {
    if (busy) {
      return;
    }
    final rows = Future<List<IslandFriend>>.sync(service.friends);
    final chosen = await sheet<IslandFriend>(
      'جزر الأصدقاء',
      Builder(
        builder: (ctx) => Column(
          children: [
            Material(
              color: _mint,
              borderRadius: BorderRadius.circular(21),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                key: const Key('sharing'),
                value: mine!.shared,
                activeThumbColor: _green,
                title: Text('السماح لأصدقائي بالزيارة', style: _type(15)),
                subtitle: Text(
                  'يشوفون جزيرتك فقط، رصيدك يبقى خاص',
                  style: _type(12, color: _dim),
                ),
                onChanged: (value) => Navigator.of(ctx).pop((id: '', name: '')),
              ),
            ),
            _gap(12),
            FutureBuilder<List<IslandFriend>>(
              future: rows,
              builder: (context, snap) {
                if (snap.hasError) {
                  return _line('تعذّر تحميل الأصدقاء، أعد فتح القائمة', 15);
                }
                if (!snap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(25),
                    child: CircularProgressIndicator(color: _green),
                  );
                }
                final list = snap.data!;
                if (list.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(26),
                    child: _line('أضف صديق حتى تزور جزيرته', 15),
                  );
                }
                return Column(
                  children: [
                    for (final friend in list)
                      ListTile(
                        key: Key('friend-${friend.id}'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xffd8f0ee),
                          child: Text(
                            friend.name.characters.first,
                            style: _type(19, color: _green),
                          ),
                        ),
                        title: Text(
                          friend.name,
                          style: _type(16),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: _pill(
                          _line('زيارة', 14, color: Colors.white),
                          color: _green,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 21,
                            vertical: 8,
                          ),
                        ),
                        onTap: () => Navigator.of(ctx).pop(friend),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
    if (!mounted || chosen == null) {
      return;
    }
    if (chosen.id.isEmpty) {
      await request('share', args: {'allow': !mine!.shared});
    } else {
      await request('visit', args: {'friend': chosen.id}, name: chosen.name);
    }
  }

  Widget _sky(IslandSky? mode, String label, IconData icon) {
    final on = selected == mode;
    return Semantics(
      label: label,
      selected: on,
      child: _tap(
        'sky-${mode?.name ?? 'auto'}',
        () => setState(() => selected = mode),
        SizedBox.square(
          dimension: 41,
          child: Center(
            child: Icon(
              icon,
              size: 22,
              color: on
                  ? switch (mode) {
                      IslandSky.day => const Color(0xffe89520),
                      IslandSky.night => const Color(0xff48449d),
                      IslandSky.rain => const Color(0xff1074a8),
                      _ => _green,
                    }
                  : Colors.white,
            ),
          ),
        ),
        color: on ? _milk : Colors.transparent,
        radius: 25,
      ),
    );
  }

  Widget _header(IslandView v) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            SizedBox(
              width: 78,
              child: Align(
                alignment: Alignment.centerRight,
                child: _tap(
                  'exit',
                  guest != null
                      ? backHome
                      : () => Navigator.of(context).maybePop(),
                  const SizedBox.square(
                    dimension: 42,
                    child: Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: _ink,
                      size: 20,
                    ),
                  ),
                  color: _milk,
                  shade: true,
                  radius: 21,
                ),
              ),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  guest == null ? 'جزيرتي الدراسية' : 'جزيرة $guestName',
                  maxLines: 1,
                  style: _type(21, title: true, color: Colors.white).copyWith(
                    shadows: const [
                      Shadow(
                        color: Color(0x66104360),
                        blurRadius: 7,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 78,
              child: Align(
                alignment: Alignment.centerLeft,
                child: guest == null
                    ? _balance(v.points)
                    : _pill(
                        _line('زيارة', 13, color: _ink),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 7,
                        ),
                      ),
              ),
            ),
          ],
        ),
        _gap(15),
        Align(
          alignment: Alignment.centerRight,
          child: _pill(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _sky(IslandSky.day, 'نهار', Icons.wb_sunny_rounded),
                _sky(IslandSky.night, 'ليل', Icons.nightlight_round),
                _sky(IslandSky.rain, 'مطر', Icons.thunderstorm_rounded),
                _sky(null, 'تلقائي حسب توقيت بغداد', Icons.schedule_rounded),
              ],
            ),
            color: const Color(0x6207314d),
            padding: const EdgeInsets.all(3),
            radius: 26,
          ),
        ),
      ],
    );
  }

  Widget _menu(String id, AkArt art, String text, VoidCallback action) =>
      Expanded(
        child: _tap(
          id,
          busy ? null : action,
          SizedBox(
            height: 54,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AkIcon.art(art, size: 31, color: _green),
                  const SizedBox(width: 4),
                  Flexible(child: _line(text, 15)),
                ],
              ),
            ),
          ),
          color: _milk,
          radius: 18,
          shade: true,
        ),
      );
  Widget _footer(IslandView v) {
    if (guest != null) {
      return _pill(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _line(islandLevels[v.level].name, 20, title: true),
            _gap(14),
            _button('return', 'رجوع لجزيرتي', Icons.home_rounded, backHome),
          ],
        ),
        padding: const EdgeInsets.all(15),
        shade: true,
      );
    }
    final level = v.complete ? v.level : v.level + 1;
    final ratio = (v.minutes / v.target).clamp(0.0, 1.0);
    final next = islandLevels[level].name;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _menu('shop', AkArt.store, 'المتجر', store),
            const SizedBox(width: 9),
            _menu('areas', AkArt.compass, 'المراحل', areas),
            const SizedBox(width: 9),
            _menu('friends', AkArt.twin, 'الأصدقاء', friends),
          ],
        ),
        _gap(13),
        _pill(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IslandMiniature('$level', size: 65),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(child: _line(next, 18)),
                            const SizedBox(width: 8),
                            _pill(
                              _line(
                                v.complete
                                    ? 'اكتملت'
                                    : v.ready
                                    ? 'جاهزة'
                                    : 'المرحلة $level',
                                12,
                                color: _green,
                              ),
                              color: _mint,
                              radius: 12,
                              padding: const EdgeInsets.symmetric(
                                vertical: 3,
                                horizontal: 10,
                              ),
                            ),
                          ],
                        ),
                        _gap(5),
                        _line(
                          v.complete
                              ? 'أنجزت كل المراحل في ${islandTimeText(v.minutes)}'
                              : v.ready
                              ? 'أكملت ${islandTimeText(v.target)} من الدراسة'
                              : 'باقي ${islandTimeText(v.target - v.minutes)}',
                          14,
                          color: _dim,
                        ),
                        _gap(7),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: LinearProgressIndicator(
                            value: ratio,
                            color: v.ready || v.complete
                                ? _sun
                                : const Color(0xff28b985),
                            minHeight: 7,
                            backgroundColor: const Color(0xffdfe9e1),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              _gap(12),
              _button(
                'study',
                v.ready
                    ? (level < 4 ? 'ابنِ $next' : 'افتح $next')
                    : 'ابدأ الدراسة',
                v.ready ? Icons.auto_awesome_rounded : Icons.play_arrow_rounded,
                busy ? null : study,
              ),
            ],
          ),
          radius: 26,
          shade: true,
          padding: const EdgeInsets.fromLTRB(15, 12, 15, 14),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = guest ?? mine;
    return PopScope(
      canPop: guest == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && guest != null) backHome();
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xff0d6381),
          body: v == null
              ? Center(
                  child: problem == null
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Padding(
                          padding: const EdgeInsets.all(30),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _line(problem!, 18, color: Colors.white),
                              _gap(18),
                              _button(
                                'retry',
                                'إعادة المحاولة',
                                Icons.refresh_rounded,
                                () => request('load'),
                              ),
                            ],
                          ),
                        ),
                )
              : LayoutBuilder(
                  builder: (ctx, s) {
                    final safe = MediaQuery.paddingOf(ctx);
                    final usableHeight = s.maxHeight - safe.vertical;
                    final wide = s.maxWidth > usableHeight * 1.14;
                    final maxWidth = s.maxWidth.clamp(0.0, 490.0);
                    final footerWidth = wide
                        ? (s.maxWidth * .41).clamp(260.0, 410.0)
                        : maxWidth;
                    final top = usableHeight > 780 ? 25.0 : 10.0;
                    final margin = usableHeight > 780 ? 23.0 : 11.0;
                    final bottomScale = ((usableHeight - margin) * .322 / 225)
                        .clamp(.68, 1.0);
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        IslandScene(
                          key: ValueKey(guestName),
                          island: v,
                          weather: selected ?? sky,
                          change: change,
                          highlight: highlight,
                        ),
                        const IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0x69062850), Color(0x00062850)],
                                stops: [0, .159],
                              ),
                            ),
                          ),
                        ),
                        SafeArea(
                          child: Padding(
                            padding: EdgeInsets.only(top: top, bottom: margin),
                            child: Stack(
                              children: [
                                Align(
                                  alignment: Alignment.topCenter,
                                  child: SizedBox(
                                    width: maxWidth,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                      ),
                                      child: _header(v),
                                    ),
                                  ),
                                ),
                                Align(
                                  alignment: wide
                                      ? Alignment.bottomLeft
                                      : Alignment.bottomCenter,
                                  child: SizedBox(
                                    width: footerWidth,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      child: FittedBox(
                                        alignment: Alignment.bottomCenter,
                                        fit: BoxFit.scaleDown,
                                        child: SizedBox(
                                          width:
                                              (footerWidth - 28) / bottomScale,
                                          child: _footer(v),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (busy)
                          const ColoredBox(
                            color: Color(0x20073344),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }
}
