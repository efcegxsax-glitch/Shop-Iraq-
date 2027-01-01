import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/auth.dart';
import '../data/stages.dart';
import '../data/student_market.dart';
import '../widgets/ak_icon.dart';
import 'gems_page.dart' show PremiumPage;
import 'papers_page.dart' show deliverFile;

part 'student_market_art.dart';
part 'student_market_detail.dart';
part 'student_market_store.dart';
part 'student_market_submit.dart';

String _message(Object error) => error is MarketIssue
    ? error.message
    : 'تعذّر الاتصال، حدّث السوق وتأكد من الطلب';

void _tell(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _run(BuildContext context, Future<void> Function() work) async {
  try {
    await work();
  } catch (e) {
    if (context.mounted) _tell(context, _message(e));
  }
}

Future<T?> _push<T>(BuildContext context, Widget page) {
  final reduce = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push<T>(
    PageRouteBuilder(
      transitionDuration: Duration(milliseconds: reduce ? 0 : 440),
      reverseTransitionDuration: Duration(milliseconds: reduce ? 0 : 330),
      pageBuilder: (_, _, _) =>
          Directionality(textDirection: TextDirection.rtl, child: page),
      transitionsBuilder: (_, animation, _, child) {
        final eased = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: eased,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .045),
              end: Offset.zero,
            ).animate(eased),
            child: child,
          ),
        );
      },
    ),
  );
}

Future<T?> _sheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 350),
              reverseDuration: Duration(milliseconds: 240),
            ),
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              21,
              13,
              21,
              MediaQuery.viewInsetsOf(context).bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 4,
                  width: 42,
                  decoration: _dec(color: _border),
                ),
                const SizedBox(height: 17),
                child,
              ],
            ),
          ),
        ),
      ),
    );

// A search for ملخص must also find ملخّص on a student's cover.
String _searchTerm(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[ـ\u064B-\u065F\u0670]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا');

class StudentMarketPage extends StatefulWidget {
  final MarketRequest? request;
  const StudentMarketPage({super.key, this.request});
  @override
  State<StudentMarketPage> createState() => _StudentMarketPageState();
}

class _StudentMarketPageState extends State<StudentMarketPage> {
  late final MarketSession market;
  Object? error;
  int tab = 0;
  final search = TextEditingController();
  MarketKind? kind;
  String? stage;
  bool cheapest = false;

  @override
  void initState() {
    super.initState();
    market = MarketSession(
      widget.request ?? MarketCloud(Auth.instance.uid ?? '').call,
    );
    _load();
  }

  @override
  void dispose() {
    search.dispose();
    market.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (market.busy) return;
    if (error != null) setState(() => error = null);
    try {
      await market.load();
    } catch (e) {
      if (!mounted) return;
      if (market.data == null) {
        setState(() => error = e);
      } else {
        _tell(context, _message(e));
      }
    }
  }

  void _reset() {
    search.clear();
    kind = null;
    cheapest = false;
    stage = null;
  }

  Future<void> _select(int index) async {
    final data = market.data!;
    if (index == 3 && !data.premium && data.mine.isEmpty && data.sales == 0) {
      await _premium(context, market);
      return;
    }
    setState(() {
      tab = index;
      _reset();
    });
  }

  Future<void> _filter() async {
    var grade = stage, low = cheapest;
    final apply = await _sheet<bool>(
      context,
      StatefulBuilder(
        builder: (ctx, update) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _text('تصفية الملفات', 21, center: true),
            const SizedBox(height: 14),
            _gradeSelect(grade, (v) => update(() => grade = v), all: true),
            const SizedBox(height: 12),
            _choices(
              ['الأكثر مبيعاً', 'الأقل سعراً'],
              low ? 1 : 0,
              (i) => update(() => low = i == 1),
            ),
            const SizedBox(height: 20),
            _button('تطبيق', () => Navigator.pop(ctx, true)),
            TextButton(
              onPressed: () {
                grade = null;
                low = false;
                Navigator.pop(ctx, true);
              },
              child: _text('إلغاء التصفية', 15, color: _green),
            ),
          ],
        ),
      ),
    );
    if (apply == true && mounted) {
      setState(() {
        stage = grade;
        cheapest = low;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: ListenableBuilder(
      listenable: market,
      builder: (context, _) {
        final data = market.data;
        return Scaffold(
          backgroundColor: _bg,
          bottomNavigationBar: data == null ? null : _nav(tab, _select),
          body: SafeArea(
            bottom: data == null,
            child: _limit(
              Column(
                children: [
                  _header(
                    context,
                    _tabs[tab].$2,
                    leading: data == null
                        ? null
                        : tab != 3
                        ? _balance(data.points)
                        : data.mine.any((item) => item.published)
                        ? _shareStore(context, data.name)
                        : null,
                  ),
                  SizedBox(
                    height: 3,
                    child: market.busy && data != null
                        ? const LinearProgressIndicator(
                            color: _green,
                            backgroundColor: _mint,
                          )
                        : null,
                  ),
                  Expanded(
                    child: data == null
                        ? error == null
                              ? const Center(
                                  child: CircularProgressIndicator(
                                    color: _green,
                                  ),
                                )
                              : _empty(
                                  AkArt.studentMarket,
                                  _message(error!),
                                  action: _load,
                                  label: 'جرّب من جديد',
                                )
                        : RefreshIndicator(
                            onRefresh: _load,
                            color: _green,
                            child: AnimatedSwitcher(
                              duration: _duration(context, 220),
                              child: KeyedSubtree(
                                key: ValueKey(tab),
                                child: tab == 3
                                    ? _Store(market: market)
                                    : _browse(data),
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _browse(MarketSnapshot data) {
    final query = _searchTerm(search.text);
    final list =
        data.items.where((it) {
          if (tab == 2 ? !it.owned : !it.published) return false;
          if (tab == 1 && !data.saved.contains(it.id)) return false;
          if (kind != null && kind != it.kind ||
              stage != null && stage != it.grade) {
            return false;
          }
          return query.isEmpty ||
              _searchTerm('${it.title} ${it.author} ${it.subject}')
                  .contains(query);
        }).toList()..sort(
          (a, b) => cheapest
              ? a.price.compareTo(b.price)
              : b.sales.compareTo(a.sales),
        );
    final searching =
        query.isNotEmpty || kind != null || stage != null || cheapest;
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                const SizedBox(height: 9),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: search,
                        style: _style(16),
                        onChanged: (_) => setState(() {}),
                        textInputAction: TextInputAction.search,
                        decoration: _field('ابحث عن ملخّص أو اسم طالب')
                            .copyWith(
                              prefixIcon: Center(
                                widthFactor: 1,
                                child: _art(AkArt.search, 23),
                              ),
                              suffixIcon: query.isEmpty
                                  ? null
                                  : IconButton(
                                      onPressed: () => setState(search.clear),
                                      icon: const Icon(Icons.close),
                                    ),
                            ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _tap(
                      () => _filter(),
                      Container(
                        height: 48,
                        width: 48,
                        decoration: _dec(
                          color: _mint,
                          r: 15,
                          border: stage != null || cheapest ? _green : null,
                        ),
                        child: Center(child: _art(AkArt.tune, 27)),
                      ),
                      label: 'تصفية',
                    ),
                  ],
                ),
                if (tab == 0) ...[
                  const SizedBox(height: 19),
                  _banner(data.premium, () => _select(3)),
                ],
                const SizedBox(height: 19),
                _choices(
                  ['الكل', for (final k in MarketKind.values) k.plural],
                  kind == null ? 0 : kind!.index + 1,
                  (i) => setState(() {
                    kind = i == 0 ? null : MarketKind.values[i - 1];
                  }),
                  solid: true,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _text(
                        searching
                            ? 'نتائج البحث'
                            : tab == 0
                            ? 'الأكثر مبيعاً'
                            : tab == 1
                            ? 'ملفات حفظتها'
                            : 'مشترياتي',
                        20,
                      ),
                    ),
                    if (searching)
                      _link('مسح الفلاتر', () => setState(_reset))
                    else if (tab == 0)
                      _link(
                        'عرض الكل',
                        () => _push<void>(context, _Collection(market: market)),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
        if (list.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _empty(
              _tabs[tab].$1,
              searching
                  ? 'ما لقينا ملف بهالمواصفات'
                  : [
                      'بعد ماكو ملفات منشورة',
                      'ما حفظت ملفات بعد',
                      'ملفاتك تظهر هنا بعد الشراء',
                    ][tab],
              label: searching ? 'عرض الكل' : 'تحديث',
              action: searching ? () => setState(_reset) : _load,
            ),
          )
        else
          _grid(context, market, list, tab: tab),
      ],
    );
  }
}
