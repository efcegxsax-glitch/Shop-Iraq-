import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/cards_store.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'premai_page.dart';

/// بطاقات المراجعة (js/cards.js): decks per subject, cards with a question
/// on the front and the answer on the back, and spaced repetition: a card
/// you know comes back later and later, one you miss comes back soon. The
/// card flips with a tap and is thrown right (knew it) or left (didn't).
/// A photographed page can be turned into cards by the AI tutor.

num _n(Object? v) => v is num ? v : 0;

class CardsPage extends StatefulWidget {
  const CardsPage({super.key});
  @override
  State<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends State<CardsPage> {
  KdData? d;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    d = await KdStore.instance.load();
    if (mounted) setState(() {});
    if (await KdStore.instance.sync()) {
      d = await KdStore.instance.load();
      if (mounted) setState(() {});
    }
  }

  Future<void> _openDeck(String id) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _DeckPage(id: id)),
    );
    setState(() {});
  }

  Future<void> _start(String? deck, {bool all = false}) async {
    final x = d!;
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = all ? x.cardsOf(deck) : x.due(deck, now);
    if (list.isEmpty) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KdReviewPage(ids: kdOrder(list), cram: all),
      ),
    );
    setState(() {});
  }

  static const _gold = Color(0xFFE9C987);
  static const _ink = Color(0xFF0E3522);

  @override
  Widget build(BuildContext context) {
    final x = d;
    final now = DateTime.now().millisecondsSinceEpoch;
    final total = x?.cardsOf(null).length ?? 0;
    return Scaffold(
      backgroundColor: AppColors.bg,
      floatingActionButton: x == null
          ? null
          : FloatingActionButton(
              tooltip: 'بطاقة جديدة',
              backgroundColor: AppColors.green,
              foregroundColor: _gold,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              onPressed: () =>
                  kdEditCard(context, null, null).then((_) => setState(() {})),
              child: const Icon(Icons.add_card_rounded),
            ),
      body: x == null
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.green),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 90),
              children: [
                _hero(x, now, total),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 700),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          KdSnapButton(
                            deck: null,
                            onDone: () => setState(() {}),
                          ),
                          const SizedBox(height: 8),
                          _aiRow(
                            icon: Icons.edit_note_rounded,
                            color: AppColors.green,
                            title: 'حوّل ملاحظاتك لبطاقات',
                            sub: 'من دفتر الملاحظات مباشرة',
                            onTap: () async {
                              await pmOpen(context, 'cards');
                              if (mounted) setState(() {});
                            },
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(2, 18, 0, 8),
                            child: Row(
                              children: [
                                const AkIcon(
                                  Icons.style_rounded,
                                  color: AppColors.copper,
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'المواد',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppColors.green,
                                  ),
                                  onPressed: () async {
                                    final id = await kdNewDeck(context);
                                    if (id != null) _openDeck(id);
                                  },
                                  icon: const Icon(
                                    Icons.create_new_folder_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('مجموعة جديدة'),
                                ),
                              ],
                            ),
                          ),
                          GridView.count(
                            crossAxisCount:
                                MediaQuery.of(context).size.width > 700 ? 4 : 2,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 12,
                            childAspectRatio: 1.05,
                            children: [
                              for (final k in x.deckList) _deckTile(x, k, now),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _aiRow({
    required IconData icon,
    required Color color,
    required String title,
    required String sub,
    required VoidCallback onTap,
  }) => Material(
    color: AppColors.card,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(13),
              ),
              child: AkIcon(icon, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  Text(
                    sub,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.auto_awesome, color: color, size: 20),
          ],
        ),
      ),
    ),
  );

  // a dark top with a fan of three cards; the front one holds today's count
  Widget _hero(KdData x, int now, int total) {
    final due = x.due(null, now).length;
    final today = _n(x.days[dayKey(DateTime.now())]).toInt();
    final streak = x.streak(DateTime.now());
    final pct = today + due > 0
        ? today / (today + due)
        : (total > 0 ? 1.0 : 0.0);
    Widget back(double angle, Color c, Offset o) => Transform.translate(
      offset: o,
      child: Transform.rotate(
        angle: angle,
        child: Container(
          width: 108,
          height: 140,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white24),
          ),
        ),
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_ink, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'رجوع',
                    color: Colors.white,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'بطاقات المراجعة',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          total > 0
                              ? '$total بطاقة بكل موادك'
                              : 'سوّي بطاقاتك وراجعها بذكاء',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white60,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Row(
                children: [
                  SizedBox(
                    width: 132,
                    height: 160,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        back(
                          -.2,
                          const Color(0xFF2E6B4B),
                          const Offset(-12, 4),
                        ),
                        back(.14, AppColors.copper, const Offset(12, 2)),
                        Container(
                          width: 108,
                          height: 140,
                          decoration: BoxDecoration(
                            color: AppColors.bg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _gold, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x55000000),
                                blurRadius: 14,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 70,
                                height: 70,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    SizedBox.expand(
                                      child: TweenAnimationBuilder<double>(
                                        tween: Tween(begin: 0, end: pct),
                                        duration: const Duration(
                                          milliseconds: 800,
                                        ),
                                        builder: (_, v, _) =>
                                            CircularProgressIndicator(
                                              value: v,
                                              strokeWidth: 6,
                                              strokeCap: StrokeCap.round,
                                              backgroundColor:
                                                  AppColors.greenLight,
                                              color: AppColors.green,
                                            ),
                                      ),
                                    ),
                                    Text(
                                      '$due',
                                      style: const TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.green,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                due == 1 ? 'بطاقة' : 'بطاقات',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          due > 0
                              ? 'تنتظرك اليوم'
                              : total > 0
                              ? 'خلصت مراجعة اليوم'
                              : 'ابدي أول مجموعة',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          due > 0
                              ? 'كل بطاقة تعرفها ترجعلك بعد مدة أطول، واللي تغلط بيها ترجع قريب'
                              : total > 0
                              ? 'رجع باچر، البطاقات تنتظرك بوقتها'
                              : 'اكتب السؤال بوجه والجواب بالوجه الثاني',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _pill(Icons.done_all_rounded, '$today اليوم'),
                            _pill(
                              Icons.local_fire_department_rounded,
                              '$streak ${streak == 1 ? 'يوم' : 'أيام'}',
                              hot: streak > 0,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _gold,
                    foregroundColor: _ink,
                    disabledBackgroundColor: Colors.white12,
                    disabledForegroundColor: Colors.white54,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: due == 0 ? null : () => _start(null),
                  icon: const AkIcon(Icons.play_arrow_rounded),
                  label: Text(
                    due > 0
                        ? 'راجع كل البطاقات المستحقة'
                        : 'ماكو بطاقات مستحقة هسه',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(IconData icon, String t, {bool hot = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white24),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkIcon(icon, size: 15, color: hot ? _gold : Colors.white70),
        const SizedBox(width: 4),
        Text(
          t,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );

  // a deck as a small pile: two paper edges peek out behind the front card
  Widget _deckTile(KdData x, KdDeck k, int now) {
    final cs = x.cardsOf(k.id);
    final dd = cs.where((c) => _n(c['due']) <= now).length;
    final m = cs.isEmpty
        ? 0.0
        : cs.fold<num>(0, (s, c) => s + _n(c['box'])) / (cs.length * kdMax);
    final dark = Color.lerp(k.color, Colors.black, .3)!;
    return GestureDetector(
      onTap: () => _openDeck(k.id),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (cs.length > 1)
            Positioned.fill(
              top: 10,
              left: 8,
              right: 8,
              bottom: -8,
              child: Container(
                decoration: BoxDecoration(
                  color: k.color.withValues(alpha: .25),
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          if (cs.isNotEmpty)
            Positioned.fill(
              top: 6,
              left: 4,
              right: 4,
              bottom: -4,
              child: Container(
                decoration: BoxDecoration(
                  color: k.color.withValues(alpha: .5),
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _openDeck(k.id),
                child: Ink(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [k.color, dark],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .18),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: AkIcon(
                              k.icon,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const Spacer(),
                          if (dd > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.schedule_rounded,
                                    size: 12,
                                    color: dark,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    '$dd',
                                    style: TextStyle(
                                      color: dark,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const Spacer(),
                      FullText(
                        k.name,
                        maxLines: 1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        cs.isNotEmpty ? '${cs.length} بطاقة' : 'فارغة',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (var i = 0; i < 5; i++)
                            Expanded(
                              child: Container(
                                height: 5,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: m * 5 > i + .01
                                      ? Colors.white
                                      : Colors.white24,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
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
    );
  }
}

// ---------- one deck ----------

class _DeckPage extends StatefulWidget {
  final String id;
  const _DeckPage({required this.id});
  @override
  State<_DeckPage> createState() => _DeckPageState();
}

class _DeckPageState extends State<_DeckPage> {
  KdData? d;
  String q = '';

  @override
  void initState() {
    super.initState();
    KdStore.instance.load().then((v) => setState(() => d = v));
  }

  Future<void> _delete(KdDeck k) async {
    final x = d!;
    final cs = x.cardsOf(k.id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تحذف المجموعة؟'),
        content: Text(
          cs.isNotEmpty
              ? 'تنحذف ويا ${cs.length} بطاقة بيها.'
              : 'المجموعة فارغة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('احذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final up = <String, Object>{};
    x.decks[k.id] = {'x': 1, 'u': now};
    up['decks/${k.id}'] = x.decks[k.id]!;
    for (final c in cs) {
      x.cards['${c['id']}'] = {'id': c['id'], 'x': 1, 'u': now};
      up['cards/${c['id']}'] = x.cards['${c['id']}']!;
    }
    await KdStore.instance.save(up);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _start({bool all = false}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = all ? d!.cardsOf(widget.id) : d!.due(widget.id, now);
    if (list.isEmpty) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KdReviewPage(ids: kdOrder(list), cram: all),
      ),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final x = d;
    final k = x?.deck(widget.id);
    if (x == null || k == null) {
      return Scaffold(appBar: AppBar(), body: const SizedBox());
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final all = x.cardsOf(k.id);
    final due = all.where((c) => _n(c['due']) <= now).length;
    final qq = q.trim();
    final list = qq.isEmpty
        ? all
        : [
            for (final c in all)
              if ('${c['f']} ${c['b']}'.contains(qq)) c,
          ];
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: k.color,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(k.name),
            Text(
              all.isNotEmpty
                  ? '${all.length} بطاقة · $due مستحقة'
                  : 'مجموعة فارغة',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (!k.fixed)
            IconButton(
              tooltip: 'حذف المجموعة',
              onPressed: () => _delete(k),
              icon: const AkIcon(Icons.delete_outline),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'بطاقة جديدة',
        backgroundColor: k.color,
        foregroundColor: Colors.white,
        onPressed: () =>
            kdEditCard(context, null, k.id).then((_) => setState(() {})),
        child: const AkIcon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 90),
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: k.color),
                  onPressed: due > 0 ? _start : null,
                  icon: const AkIcon(Icons.play_arrow),
                  label: Text('راجع المستحقة ($due)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  onPressed: all.isNotEmpty ? () => _start(all: true) : null,
                  icon: const Icon(Icons.shuffle),
                  label: const Text('كلها'),
                ),
              ),
            ],
          ),
          if (all.length > 5)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextField(
                onChanged: (v) => setState(() => q = v),
                decoration: const InputDecoration(
                  prefixIcon: AkIcon(Icons.search),
                  hintText: 'دوّر بالبطاقات',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          const SizedBox(height: 10),
          KdSnapButton(deck: k.id, onDone: () => setState(() {})),
          const SizedBox(height: 8),
          if (all.isEmpty)
            const EmptyState(
              icon: Icons.style_outlined,
              text: 'ماكو بطاقات بعد\nاضغط + واكتب سؤال بوجه وجوابه بالوجه الثاني',
            )
          else if (list.isEmpty)
            const EmptyState(
              icon: Icons.search_off,
              text: 'ماكو بطاقة بهالكلمة',
            )
          else
            for (final c in list) _row(c, now, k.color),
        ],
      ),
    );
  }

  Widget _row(Map c, int now, Color col) {
    final b = _n(c['box']).toInt(), dd = _n(c['due']) <= now;
    final left = ((kdDayStart(_n(c['due']).toInt()) - kdDayStart(now)) / kdDay)
        .ceil();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () => kdEditCard(
          context,
          '${c['id']}',
          null,
        ).then((_) => setState(() {})),
        title: Text('${c['f']}'),
        subtitle: Text('${c['b']}'),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var j = 0; j < kdMax; j++)
                  Container(
                    width: 5,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      color: j < b ? col : Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              dd
                  ? 'مستحقة'
                  : left == 1
                  ? 'باچر'
                  : 'بعد $left يوم',
              style: TextStyle(
                fontSize: 11,
                color: dd ? const Color(0xFFDC2626) : AppColors.muted,
                fontWeight: dd ? FontWeight.w800 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- sheets ----------

String? _lastDeck;

String _clean(String s, int max) {
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length > max ? t.substring(0, max) : t;
}

/// A new card or a change to one (website: kdEdit).
Future<void> kdEditCard(
  BuildContext context,
  String? cardId,
  String? deckId,
) async {
  final d = await KdStore.instance.load();
  if (!context.mounted) return;
  final c = cardId == null ? null : d.cards[cardId];
  final decks = d.deckList;
  var sel =
      (c?['d'] as String?) ??
      deckId ??
      (_lastDeck != null && d.deck(_lastDeck) != null
          ? _lastDeck!
          : decks.first.id);
  final f = TextEditingController(text: '${c?['f'] ?? ''}');
  final b = TextEditingController(text: '${c?['b'] ?? ''}');
  final ff = FocusNode();
  var added = 0;
  void toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (s) => StatefulBuilder(
      builder: (s, set) {
        Future<void> save(bool again) async {
          final fv = _clean(f.text, 300), bv = _clean(b.text, 300);
          if (fv.isEmpty) return toast('اكتب السؤال');
          if (bv.isEmpty) return toast('اكتب الجواب');
          final now = DateTime.now().millisecondsSinceEpoch;
          final deck = d.deck(sel) != null ? sel : decks.first.id;
          var card = cardId == null ? null : d.cards[cardId];
          if (card != null) {
            card
              ..['f'] = fv
              ..['b'] = bv
              ..['d'] = deck
              ..['u'] = now;
          } else {
            card = {
              'id': kdNewId('c'),
              'd': deck,
              'f': fv,
              'b': bv,
              'box': 0,
              'due': now,
              'n': 0,
              'ok': 0,
              'bad': 0,
              'at': now,
              'u': now,
            };
            d.cards['${card['id']}'] = card;
          }
          _lastDeck = deck;
          await KdStore.instance.save({'cards/${card['id']}': card});
          HapticFeedback.selectionClick();
          if (again) {
            f.clear();
            b.clear();
            ff.requestFocus();
            set(() => added++);
          } else {
            if (s.mounted) Navigator.pop(s);
            toast(cardId != null ? 'انحفظ التعديل' : 'انضافت البطاقة');
          }
        }

        Future<void> del() async {
          final ok = await showDialog<bool>(
            context: s,
            builder: (x) => AlertDialog(
              title: const Text('تحذف البطاقة؟'),
              content: const Text('تنحذف من كل أجهزتك.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(x, false),
                  child: const Text('لا'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(x, true),
                  child: const Text('احذف'),
                ),
              ],
            ),
          );
          if (ok != true) return;
          final x = {
            'id': cardId,
            'x': 1,
            'u': DateTime.now().millisecondsSinceEpoch,
          };
          d.cards[cardId!] = x;
          await KdStore.instance.save({'cards/$cardId': x});
          if (s.mounted) Navigator.pop(s);
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            16 + MediaQuery.of(s).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  c != null ? 'تعديل البطاقة' : 'بطاقة جديدة',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (added > 0)
                  Text(
                    'انحفظت $added ${added == 1 ? 'بطاقة' : 'بطاقات'}، اكتب اللي بعدها',
                    style: const TextStyle(
                      color: AppColors.green,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: f,
                  focusNode: ff,
                  autofocus: c == null,
                  maxLength: 300,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'الوجه: السؤال',
                    hintText: 'مثلاً: ما وحدة قياس القوة؟',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: b,
                  maxLength: 300,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'الظهر: الجواب',
                    hintText: 'مثلاً: نيوتن',
                    border: OutlineInputBorder(),
                  ),
                ),
                const Text(
                  'المادة',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final k in decks)
                      ChoiceChip(
                        label: Text(k.name),
                        selected: sel == k.id,
                        selectedColor: k.color.withValues(alpha: .25),
                        onSelected: (_) => set(() => sel = k.id),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => save(false),
                        icon: const AkIcon(Icons.check),
                        label: const Text('حفظ'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: c != null
                          ? FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFDC2626),
                              ),
                              onPressed: del,
                              icon: const AkIcon(Icons.delete_outline),
                              label: const Text('حذف'),
                            )
                          : OutlinedButton.icon(
                              onPressed: () => save(true),
                              icon: const AkIcon(Icons.add),
                              label: const Text('حفظ وبطاقة ثانية'),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// A new deck of the student's own. Returns its id.
Future<String?> kdNewDeck(BuildContext context) async {
  final d = await KdStore.instance.load();
  if (!context.mounted) return null;
  final used = d.decks.keys.where((k) => k.startsWith('d')).length;
  var col = kdColors[used % kdColors.length];
  final n = TextEditingController();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (s) => StatefulBuilder(
      builder: (s, set) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.of(s).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'مجموعة جديدة',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: n,
              autofocus: true,
              maxLength: 30,
              decoration: const InputDecoration(
                labelText: 'الاسم',
                hintText: 'مثلاً: قواعد الإنكليزي، قوانين الفيزياء',
                border: OutlineInputBorder(),
              ),
            ),
            const Text('اللون', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final c in kdColors)
                  GestureDetector(
                    onTap: () => set(() => col = c),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: kdHex(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: col == c ? Colors.black87 : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () async {
                final name = _clean(n.text, 30);
                if (name.isEmpty) {
                  ScaffoldMessenger.of(s).showSnackBar(
                    const SnackBar(content: Text('اكتب اسم المجموعة')),
                  );
                  return;
                }
                final now = DateTime.now().millisecondsSinceEpoch,
                    id = kdNewId('d');
                d.decks[id] = {'n': name, 'c': col, 'at': now, 'u': now};
                await KdStore.instance.save({'decks/$id': d.decks[id]!});
                if (s.mounted) Navigator.pop(s, id);
              },
              icon: const AkIcon(Icons.check),
              label: const Text('إنشاء'),
            ),
          ],
        ),
      ),
    ),
  );
}

// ---------- a page photographed into cards ----------

class KdSnapButton extends StatelessWidget {
  final String? deck;
  final VoidCallback onDone;
  const KdSnapButton({super.key, required this.deck, required this.onDone});

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.copperLight,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () async {
        if (!Auth.instance.signedIn) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('سجّل دخولك أول')));
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LoginPage()),
          );
          return;
        }
        final src = await showModalBottomSheet<ImageSource>(
          context: context,
          builder: (c) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const AkIcon(Icons.photo_camera_outlined),
                  title: const Text('صوّر الصفحة'),
                  onTap: () => Navigator.pop(c, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('اختار من الصور'),
                  onTap: () => Navigator.pop(c, ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
        if (src == null || !context.mounted) return;
        XFile? f;
        try {
          f = await ImagePicker().pickImage(
            source: src,
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 85,
          );
        } catch (_) {}
        if (f == null || !context.mounted) return;
        final bytes = await f.readAsBytes();
        if (!context.mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => KdPickPage(bytes: bytes, deck: deck),
          ),
        );
        onDone();
      },
      child: const Padding(
        padding: EdgeInsets.all(12),
        child: Row(
          children: [
            SizedBox(
              width: 42,
              height: 42,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.copper,
                  borderRadius: BorderRadius.all(Radius.circular(13)),
                ),
                child: AkIcon(
                  Icons.photo_camera_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'صوّر صفحة وحوّلها بطاقات',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  Text(
                    'المعلم الذكي يقرا الملزمة ويكتب البطاقات',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            Icon(Icons.auto_awesome, color: AppColors.copper, size: 20),
          ],
        ),
      ),
    ),
  );
}

/// Picks which review cards to keep and into which deck (website _kdScr
/// 'snap'): from a photo the tutor reads ([bytes]), or from cards already
/// made ([cards]: a summary, a notebook).
class KdPickPage extends StatefulWidget {
  final Uint8List? bytes;
  final List<Map>? cards;
  final String title;
  final String? deck;
  const KdPickPage({
    super.key,
    this.bytes,
    this.cards,
    this.title = '',
    this.deck,
  });
  @override
  State<KdPickPage> createState() => _KdPickPageState();
}

class _KdPickPageState extends State<KdPickPage> {
  bool busy = true;
  String err = '', title = '';
  List<Map> cards = [];
  List<bool> pick = [];
  String deck = '';
  KdData? d;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    d = await KdStore.instance.load();
    deck = widget.deck ?? d!.deckList.first.id;
    if (d!.deck(deck) == null) deck = d!.deckList.first.id;
    if (widget.bytes == null) {
      cards = [
        for (final c in widget.cards ?? const <Map>[])
          if ('${c['q'] ?? ''}'.isNotEmpty && '${c['a'] ?? ''}'.isNotEmpty) c,
      ];
      title = widget.title;
      pick = [for (final _ in cards) true];
      if (cards.isEmpty) err = 'ما كو شي أسويه بطاقات';
      if (mounted) setState(() => busy = false);
      return;
    }
    try {
      final r = await Auth.instance.workerCall({
        'mode': 'cards',
        'image': {'type': 'image/jpeg', 'data': base64Encode(widget.bytes!)},
        'subject': d!.deck(deck)?.name ?? '',
      });
      cards = [
        for (final c in (r['cards'] as List? ?? const []))
          if (c is Map &&
              '${c['q'] ?? ''}'.isNotEmpty &&
              '${c['a'] ?? ''}'.isNotEmpty)
            c,
      ];
      title = '${r['title'] ?? ''}';
      pick = [for (final _ in cards) true];
      if (cards.isEmpty) {
        err = 'ما لكيت بالصورة شي أسويه بطاقات. صوّر الصفحة من قريب وبإضاءة زينة.';
      }
    } catch (e) {
      final s = '$e';
      err = s.contains('429')
          ? 'على كيفك، انتظر دقيقة وجرب مرة ثانية.'
          : s.contains('503')
          ? 'المعلم مشغول هسه، جرب بعد دقيقة.'
          : 'ما كدرت أسوي البطاقات، جرب مرة ثانية.';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _save() async {
    final x = d!, now = DateTime.now().millisecondsSinceEpoch;
    final up = <String, Object>{};
    var n = 0;
    for (var i = 0; i < cards.length; i++) {
      if (!pick[i]) continue;
      final q = '${cards[i]['q']}', a = '${cards[i]['a']}';
      final card = {
        'id': kdNewId('c'),
        'd': deck,
        'f': q.length > 300 ? q.substring(0, 300) : q,
        'b': a.length > 600 ? a.substring(0, 600) : a,
        'box': 0,
        'due': now,
        'n': 0,
        'ok': 0,
        'bad': 0,
        'at': now + n,
        'u': now,
      };
      x.cards['${card['id']}'] = card;
      up['cards/${card['id']}'] = card;
      n++;
    }
    await KdStore.instance.save(up);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('انضافت $n ${n == 1 ? 'بطاقة' : 'بطاقات'}')),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final n = pick.where((x) => x).length;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.bytes == null ? 'اختار البطاقات' : 'صوّر وحوّلها بطاقات',
            ),
            Text(
              busy
                  ? 'المعلم دا يقرا الصفحة...'
                  : cards.isNotEmpty
                  ? '${cards.length} بطاقة'
                  : '',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (widget.bytes != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: Image.memory(
                  widget.bytes!,
                  fit: BoxFit.cover,
                  width: double.infinity,
                ),
              ),
            ),
          const SizedBox(height: 14),
          if (busy)
            const Column(
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 10),
                Text(
                  'المعلم دا يقرا الصفحة ويكتب البطاقات...',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                Text('تاخذ ثواني', style: TextStyle(color: AppColors.muted)),
              ],
            )
          else if (err.isNotEmpty)
            Text(
              err,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800),
            )
          else ...[
            if (title.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
            for (var i = 0; i < cards.length; i++)
              CheckboxListTile(
                value: pick[i],
                onChanged: (_) => setState(() => pick[i] = !pick[i]),
                title: Text(
                  '${cards[i]['q']}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text('${cards[i]['a']}'),
              ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: deck,
              decoration: const InputDecoration(
                labelText: 'تنضاف لمجموعة',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final k in d!.deckList)
                  DropdownMenuItem(value: k.id, child: Text(k.name)),
              ],
              onChanged: (v) => setState(() => deck = v ?? deck),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: n > 0 ? _save : null,
              icon: const AkIcon(Icons.check),
              label: Text('أضف $n ${n == 1 ? 'بطاقة' : 'بطاقات'}'),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------- review ----------

class KdReviewPage extends StatefulWidget {
  final List<String> ids;
  final bool cram;
  const KdReviewPage({super.key, required this.ids, this.cram = false});
  @override
  State<KdReviewPage> createState() => _KdReviewPageState();
}

class _KdReviewPageState extends State<KdReviewPage>
    with SingleTickerProviderStateMixin {
  KdData? d;
  late List<String> q = List.of(widget.ids);
  late bool cram = widget.cram;
  int i = 0, ok = 0, hard = 0, bad = 0;
  bool flipped = false, busy = false, done = false;
  final seen = <String, String>{}, again = <String, int>{};
  double dx = 0, dy = 0;
  late final flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  ({String r, double tx, double ty})? fly;
  int pts = 0;

  @override
  void initState() {
    super.initState();
    KdStore.instance.load().then((v) => setState(() => d = v));
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar(),
    );
  }

  @override
  void dispose() {
    flip.dispose();
    super.dispose();
  }

  void _flip() {
    if (busy || done) return;
    flipped = !flipped;
    flipped ? flip.forward() : flip.reverse();
    HapticFeedback.selectionClick();
    setState(() {});
  }

  Future<void> _rate(String r) async {
    if (busy || done) return;
    if (!flipped) return _flip();
    busy = true;
    final x = d!,
        id = q[i],
        c = x.cards[id],
        now = DateTime.now().millisecondsSinceEpoch;
    if (c != null && c['x'] == null) {
      kdRate(c, r, now, cram: cram);
      final today = dayKey(DateTime.now());
      x.days[today] = _n(x.days[today]) + 1;
      KdStore.instance.save({'cards/$id': c, 'days/$today': x.days[today]!});
    }
    if (r == 'ok') ok++;
    if (r == 'hard') hard++;
    if (r == 'bad') bad++;
    seen[id] = r;
    // a missed card comes back a few cards later in this same round (at most twice)
    if (r == 'bad' && (again[id] ?? 0) < 2) {
      again[id] = (again[id] ?? 0) + 1;
      q.insert(math.min(q.length, i + 4), id);
    }
    r == 'ok' ? HapticFeedback.lightImpact() : HapticFeedback.mediumImpact();
    final w = MediaQuery.of(context).size.width,
        h = MediaQuery.of(context).size.height;
    setState(
      () => fly = (
        r: r,
        tx: r == 'ok'
            ? w * 1.2
            : r == 'bad'
            ? -w * 1.2
            : dx,
        ty: r == 'hard' ? -h * .9 : 60,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    i++;
    flipped = false;
    flip.value = 0;
    dx = dy = 0;
    fly = null;
    busy = false;
    if (i >= q.length) return _finish();
    setState(() {});
  }

  Future<void> _finish() async {
    final uniq = seen.length;
    // 10 points once a day for a round of at least 10 cards
    final today = dayKey(DateTime.now());
    final pk = 'isp_kd_pts_${Auth.instance.uid ?? 'guest'}';
    final p = await SharedPreferences.getInstance();
    if (Auth.instance.signedIn && uniq >= 10 && p.getString(pk) != today) {
      await p.setString(pk, today);
      pts = 10;
      Points.instance.add(10).then((v) {
        if (v != null) Points.instance.logActivity(points: 10);
      });
    }
    if (mounted) setState(() => done = true);
  }

  void _retryMissed() {
    final ids = [
      for (final e in seen.entries)
        if (e.value == 'bad' && d!.cards[e.key]?['x'] == null) e.key,
    ];
    if (ids.isEmpty) return;
    setState(() {
      q = ids;
      i = ok = hard = bad = 0;
      seen.clear();
      again.clear();
      cram = true;
      done = false;
      pts = 0;
      flipped = false;
      flip.value = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final x = d;
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(done ? 'خلصت المراجعة' : 'مراجعة'),
            Text(
              done
                  ? '${seen.length} بطاقة'
                  : cram
                  ? 'مراجعة حرة، ما تغير مواعيد البطاقات'
                  : 'اقلب البطاقة وقيّم نفسك بصدق',
              style: const TextStyle(fontSize: 12, color: Colors.white60),
            ),
          ],
        ),
      ),
      body: x == null
          ? const SizedBox()
          : done
          ? _done()
          : Focus(
              autofocus: true,
              onKeyEvent: (_, e) {
                if (e is! KeyDownEvent) return KeyEventResult.ignored;
                final k = e.logicalKey;
                if (k == LogicalKeyboardKey.space ||
                    k == LogicalKeyboardKey.enter) {
                  _flip();
                } else if (flipped &&
                    (k == LogicalKeyboardKey.arrowRight ||
                        k == LogicalKeyboardKey.digit3)) {
                  _rate('ok');
                } else if (flipped &&
                    (k == LogicalKeyboardKey.arrowLeft ||
                        k == LogicalKeyboardKey.digit1)) {
                  _rate('bad');
                } else if (flipped &&
                    (k == LogicalKeyboardKey.arrowUp ||
                        k == LogicalKeyboardKey.digit2)) {
                  _rate('hard');
                } else {
                  return KeyEventResult.ignored;
                }
                return KeyEventResult.handled;
              },
              child: _review(x),
            ),
    );
  }

  Widget _review(KdData x) {
    final total = q.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: i / total,
                    minHeight: 6,
                    color: const Color(0xFF22C55E),
                    backgroundColor: Colors.white12,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${math.min(i + 1, total)} / $total',
                style: const TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (c, box) => Stack(
              alignment: Alignment.center,
              children: [
                for (var j = math.min(2, total - i - 1); j >= 0; j--)
                  if (i + j < total) _cardAt(x, q[i + j], j, box),
              ],
            ),
          ),
        ),
        Text(
          flipped
              ? 'اسحب يمين إذا عرفتها، ويسار إذا ما عرفتها'
              : 'اضغط على البطاقة حتى تنقلب',
          style: const TextStyle(color: Colors.white60),
        ),
        AnimatedOpacity(
          opacity: flipped ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
            child: Row(
              children: [
                _rateBtn(
                  'bad',
                  'ما عرفتها',
                  Icons.close,
                  const Color(0xFFEF4444),
                ),
                _rateBtn('hard', 'صعبة', Icons.remove, const Color(0xFFF59E0B)),
                _rateBtn('ok', 'عرفتها', Icons.check, const Color(0xFF22C55E)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _rateBtn(String r, String t, IconData ic, Color c) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: c,
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
        onPressed: flipped ? () => _rate(r) : null,
        child: Column(children: [AkIcon(ic), Text(t)]),
      ),
    ),
  );

  Widget _cardAt(KdData x, String id, int j, BoxConstraints box) {
    final c = x.cards[id] ?? const {};
    final k = x.deck('${c['d']}');
    final col = k?.color ?? const Color(0xFF64748B);
    final w = math.min(box.maxWidth - 40, 420.0),
        h = math.min(box.maxHeight - 30, 300.0);
    final top = j == 0;
    var tx = 0.0, ty = j * 14.0, rot = 0.0, sc = 1 - j * .05;
    if (top) {
      if (fly != null) {
        tx = fly!.tx;
        ty = fly!.ty;
        rot = fly!.r == 'hard' ? 0 : (tx > 0 ? .42 : -.42);
      } else {
        tx = dx;
        ty = dy * .35;
        rot = dx / 18 * math.pi / 180;
      }
    }
    final okP = top
        ? (fly?.r == 'ok'
              ? 1.0
              : dx > 0
              ? math.min(1.0, dx / 110)
              : 0.0)
        : 0.0;
    final badP = top
        ? (fly?.r == 'bad'
              ? 1.0
              : dx < 0
              ? math.min(1.0, -dx / 110)
              : 0.0)
        : 0.0;
    Widget face(bool back) => Container(
      width: w,
      height: h,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: back ? const Color(0xFFFFFBEB) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border(top: BorderSide(color: col, width: 6)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black38,
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                back
                    ? Icons.lightbulb_outline
                    : (k?.icon ?? Icons.layers_outlined),
                size: 16,
                color: col,
              ),
              const SizedBox(width: 4),
              Text(
                back ? 'الجواب' : (k?.name ?? ''),
                style: TextStyle(
                  color: col,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Text(
                  back ? '${c['b'] ?? ''}' : '${c['f'] ?? ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF111827),
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ),
          if (back)
            FullText(
              '${c['f'] ?? ''}',
              maxLines: 2,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            )
          else
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.touch_app_outlined,
                  size: 16,
                  color: AppColors.muted,
                ),
                SizedBox(width: 4),
                Text(
                  'اضغط للجواب',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
        ],
      ),
    );
    Widget stamp(String t, Color cl, double o, Alignment a) => Positioned.fill(
      child: IgnorePointer(
        child: Align(
          alignment: a,
          child: Opacity(
            opacity: o,
            child: Container(
              margin: const EdgeInsets.all(20),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(color: cl, width: 3),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                t,
                style: TextStyle(
                  color: cl,
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final card = top
        ? AnimatedBuilder(
            animation: flip,
            builder: (_, _) {
              final a = flip.value * math.pi;
              final back = a > math.pi / 2;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, .0012)
                  ..rotateY(a),
                child: back
                    ? Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.rotationY(math.pi),
                        child: face(true),
                      )
                    : face(false),
              );
            },
          )
        : face(false);
    return AnimatedContainer(
      key: ValueKey('$id-$i-$j'),
      duration: Duration(
        milliseconds: top && fly == null && dx == 0
            ? 220
            : (fly != null ? 300 : 0),
      ),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(tx, ty, 0)
        ..rotateZ(rot)
        ..scaleByDouble(sc, sc, 1, 1),
      transformAlignment: Alignment.center,
      child: GestureDetector(
        onTap: top ? _flip : null,
        onHorizontalDragUpdate: top && flipped && !busy
            ? (e) => setState(() {
                dx += e.delta.dx;
                dy += e.delta.dy;
              })
            : null,
        onHorizontalDragEnd: top && flipped && !busy
            ? (_) {
                if (dx.abs() > 100) {
                  _rate(dx > 0 ? 'ok' : 'bad');
                } else {
                  setState(() => dx = dy = 0);
                }
              }
            : null,
        child: Stack(
          children: [
            card,
            if (top) ...[
              stamp('عرفتها', const Color(0xFF16A34A), okP, Alignment.topLeft),
              stamp(
                'ما عرفتها',
                const Color(0xFFDC2626),
                badP,
                Alignment.topRight,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _done() {
    final uniq = seen.length;
    final okN = seen.values.where((v) => v == 'ok').length;
    final missed = seen.values.where((v) => v == 'bad').length;
    final pct = uniq > 0 ? okN / uniq : 0.0;
    final msg = pct >= .9
        ? 'أسطورة! تقريباً كلشي تعرفه'
        : pct >= .6
        ? 'شغل حلو، كمّل هيج'
        : pct >= .3
        ? 'بدينا نثبّتها، البطاقات الصعبة ترجعلك قريب'
        : 'عادي، التكرار هو السر. راح ترجعلك قريب';
    Widget st(String n, String t, Color c) => Expanded(
      child: Column(
        children: [
          Text(
            n,
            style: TextStyle(
              color: c,
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(t, style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
    final list = ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: SizedBox(
            width: 160,
            height: 160,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: pct),
                    duration: const Duration(milliseconds: 900),
                    builder: (_, v, _) => CircularProgressIndicator(
                      value: v,
                      strokeWidth: 13,
                      color: const Color(0xFF22C55E),
                      backgroundColor: Colors.white12,
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${(pct * 100).round()}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 40,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Text(
                      '% عرفتها',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          msg,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            st('$ok', 'عرفتها', const Color(0xFF4ADE80)),
            st('$hard', 'صعبة', const Color(0xFFFBBF24)),
            st('$bad', 'ما عرفتها', const Color(0xFFF87171)),
          ],
        ),
        if (pts > 0)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              '+$pts نقطة لمراجعة اليوم',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFFBBF24),
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        const SizedBox(height: 20),
        if (missed > 0)
          FilledButton.icon(
            onPressed: _retryMissed,
            icon: const AkIcon(Icons.replay),
            label: Text('راجع اللي ما عرفتها ($missed)'),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.layers_outlined),
          label: const Text('رجوع للبطاقات'),
        ),
      ],
    );
    if (pct < .5 || MediaQuery.of(context).disableAnimations) return list;
    return Stack(
      children: [
        list,
        Positioned.fill(
          child: IgnorePointer(child: _Confetti(n: (60 + pct * 60).round())),
        ),
      ],
    );
  }
}

class _Confetti extends StatefulWidget {
  final int n;
  const _Confetti({required this.n});
  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti>
    with SingleTickerProviderStateMixin {
  late final a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..forward();
  final r = math.Random();
  late final ps = [
    for (var i = 0; i < widget.n; i++)
      (
        x: r.nextDouble(),
        vx: (r.nextDouble() - .5) * .5,
        vy: .25 + r.nextDouble() * .6,
        rot: r.nextDouble() * 6,
        c: kdHex(kdColors[r.nextInt(kdColors.length)]),
      ),
  ];

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: a,
    builder: (_, _) => CustomPaint(painter: _ConfettiPaint(ps, a.value)),
  );
}

class _ConfettiPaint extends CustomPainter {
  final List<({double x, double vx, double vy, double rot, Color c})> ps;
  final double t;
  _ConfettiPaint(this.ps, this.t);
  @override
  void paint(Canvas cv, Size s) {
    final o = (1 - t).clamp(0.0, 1.0);
    for (final p in ps) {
      final x = (p.x + p.vx * t) * s.width;
      final y = -20 + (p.vy * t + .9 * t * t) * s.height;
      cv
        ..save()
        ..translate(x, y)
        ..rotate(p.rot + t * 8);
      cv.drawRect(
        const Rect.fromLTWH(-4, -2.5, 8, 5),
        Paint()..color = p.c.withValues(alpha: o),
      );
      cv.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPaint o) => o.t != t;
}
