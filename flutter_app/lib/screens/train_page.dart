import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/train.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'chat_pages.dart' show MyProfile;
import '../widgets/float_clock.dart';
import '../widgets/gold_seal.dart';

// قطار الدراسة (in the المؤقتات group of المزيد): make a train, friends get
// on with its number, and it runs from city to city only while everyone
// studies. Someone who leaves the study slows it down, and all see who.
// The logic and the database layout are in data/train.dart.

const _ink = Color(0xFF1B2440);

/// The cars' colours (one per seat).
const trainCarColors = [
  Color(0xFFE5484D),
  Color(0xFF3E63DD),
  Color(0xFF30A46C),
  Color(0xFFF5A524),
  Color(0xFF8E4EC6),
  Color(0xFF12A594),
  Color(0xFFE93D82),
  Color(0xFF6E56CF),
];

String _clock(int s) =>
    '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

void _toast(BuildContext c, String s) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(s)));

Future<String> _myName() async {
  final u = await MyProfile.get();
  final n = '${u['fullName'] ?? ''}'.trim();
  return n.isEmpty ? 'طالب' : n.split(RegExp(r'\s+')).take(2).join(' ');
}

// ===================================================================== lobby

class TrainPage extends StatefulWidget {
  const TrainPage({super.key});
  @override
  State<TrainPage> createState() => _TrainPageState();
}

class _TrainPageState extends State<TrainPage> with KeepScreenOn<TrainPage> {
  String route = trainRoutes.first.id;
  int mins = 45;
  final code = TextEditingController();
  bool busy = false;
  String? last;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final s = p.getString('train_last') ?? '';
      final parts = s.split(':');
      if (parts.length == 2 &&
          DateTime.now().millisecondsSinceEpoch -
                  (int.tryParse(parts[1]) ?? 0) <
              86400000 &&
          mounted) {
        setState(() => last = parts[0]);
      }
    });
  }

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<bool> _signedIn() async {
    if (Auth.instance.signedIn) return true;
    _toast(context, 'سجّل دخولك حتى تركب القطار');
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const LoginPage()));
    return false;
  }

  Future<void> _ride(String tid) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      'train_last',
      '$tid:${DateTime.now().millisecondsSinceEpoch}',
    );
    if (!mounted) return;
    setState(() => last = tid);
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => TrainRidePage(tid: tid)));
  }

  Future<void> _create() async {
    if (busy || !await _signedIn()) return;
    setState(() => busy = true);
    final tid = await TrainSession.create(route, mins, await _myName());
    if (!mounted) return;
    setState(() => busy = false);
    if (tid == null) return _toast(context, 'ما انسوى القطار، تأكد من النت');
    await _ride(tid);
  }

  Future<void> _join([String? t]) async {
    final tid = (t ?? code.text).replaceAll(RegExp(r'\D'), '');
    if (busy || !await _signedIn()) return;
    setState(() => busy = true);
    final why = await TrainSession.join(tid, await _myName());
    if (!mounted) return;
    setState(() => busy = false);
    if (why != null) {
      if (t != null && why == 'ما لكيت هذا القطار') {
        final p = await SharedPreferences.getInstance();
        await p.remove('train_last');
        if (mounted) setState(() => last = null);
        if (mounted) _toast(context, 'قطارك خلص رحلته');
        return;
      }
      return _toast(context, why);
    }
    code.clear();
    await _ride(tid);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF4F1EA),
    body: ListView(
      padding: EdgeInsets.zero,
      children: [
        _hero(),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (last != null) ...[
                    _back(last!),
                    const SizedBox(height: 12),
                  ],
                  _makeCard(),
                  const SizedBox(height: 12),
                  _joinCard(),
                  const SizedBox(height: 12),
                  _how(),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _hero() => SizedBox(
    height: 250 + MediaQuery.paddingOf(context).top,
    child: Stack(
      children: [
        const Positioned.fill(
          child: TrainScene(
            cars: [
              SceneCar('أنت', 0, 's'),
              SceneCar('صديقك', 1, 's'),
              SceneCar('صديقتك', 2, 's'),
            ],
            ratio: .55,
            bottomRadius: 28,
          ),
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 4,
          right: 4,
          left: 12,
          child: Row(
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_forward_rounded),
                color: Colors.white,
                tooltip: 'رجوع',
              ),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'قطار الدراسة',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      'القطار يمشي بس لما كلكم تدرسون',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _card({required Widget child}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 14,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: child,
  );

  Widget _title(IconData i, String t, Color c) => Row(
    children: [
      Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: c.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: AkIcon(i, color: c, size: 20),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Text(
          t,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w900,
            color: _ink,
          ),
        ),
      ),
    ],
  );

  Widget _back(String tid) => Material(
    color: const Color(0xFF1F7A5A),
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: busy ? null : () => _join(tid),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const AkIcon(Icons.train_rounded, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'ارجع لقطارك رقم $tid',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const Icon(Icons.chevron_left_rounded, color: Colors.white),
          ],
        ),
      ),
    ),
  );

  Widget _makeCard() => _card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(Icons.add_road_rounded, 'سوّي قطار', const Color(0xFFE5484D)),
        const SizedBox(height: 12),
        const Text(
          'وين رايحين؟',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted),
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.6,
          children: [
            for (final r in trainRoutes)
              _RouteTile(
                r: r,
                on: r.id == route,
                onTap: () => setState(() => route = r.id),
              ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'مدة الرحلة',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in trainMins)
              ChoiceChip(
                label: Text('$m دقيقة'),
                selected: mins == m,
                onSelected: (_) => setState(() => mins = m),
              ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: busy ? null : _create,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFE5484D),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          icon: const AkIcon(Icons.train_rounded),
          label: Text(
            busy ? 'لحظة...' : 'سوّي القطار وادعي أصدقائك',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );

  Widget _joinCard() => _card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(
          Icons.confirmation_number_rounded,
          'اركب ويا صديقك',
          const Color(0xFF3E63DD),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: code,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(
                  fontSize: 20,
                  letterSpacing: 6,
                  fontWeight: FontWeight.w800,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'رقم القطار',
                  hintStyle: const TextStyle(letterSpacing: 0, fontSize: 15),
                  filled: true,
                  fillColor: const Color(0xFFF1F3F9),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (_) => _join(),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: busy ? null : () => _join(),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF3E63DD),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'اركب',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _how() => _card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(Icons.lightbulb_rounded, 'شلون يشتغل؟', const Color(0xFFF5A524)),
        const SizedBox(height: 10),
        for (final (i, t) in const [
          (Icons.groups_rounded, 'كل واحد بعربة باسمه، لحد 8 أصدقاء بالقطار'),
          (
            Icons.speed_rounded,
            'القطار يمشي بأقصى سرعة لما كلكم تدرسون. واحد يطلع من التطبيق أو ياخذ استراحة، القطار يبطّئ والكل يشوف منو',
          ),
          (
            Icons.location_city_rounded,
            'تمرون بمحطات المدن العراقية، وبكل محطة تنحسب نقاطك',
          ),
          (
            Icons.stars_rounded,
            'كل 20 دقيقة دراسة = نقطة، ووصولكم سوا لآخر محطة = نقطة زيادة',
          ),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AkIcon(i, size: 20, color: AppColors.muted),
                const SizedBox(width: 10),
                Expanded(child: Text(t, style: const TextStyle(height: 1.5))),
              ],
            ),
          ),
      ],
    ),
  );
}

class _RouteTile extends StatelessWidget {
  final TrainRoute r;
  final bool on;
  final VoidCallback onTap;
  const _RouteTile({required this.r, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
    color: on ? const Color(0xFF1B2440) : const Color(0xFFF1F3F9),
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                r.name,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: on ? Colors.white : _ink,
                ),
              ),
            ),
            Text(
              '${r.stops.length} محطات',
              style: TextStyle(
                fontSize: 11.5,
                color: on ? Colors.white70 : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ====================================================================== ride

class TrainRidePage extends StatefulWidget {
  final String tid;

  /// A train to show without the network (tests).
  final TrainSession? session;
  const TrainRidePage({super.key, required this.tid, this.session});
  @override
  State<TrainRidePage> createState() => _TrainRidePageState();
}

class _TrainRidePageState extends State<TrainRidePage>
    with WidgetsBindingObserver {
  late final TrainSession s = widget.session ?? TrainSession(widget.tid);
  String? _shownStop;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.addListener(_changed);
    s.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    s.removeListener(_changed);
    if (widget.session == null) s.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    s.setAway(
      st != AppLifecycleState.resumed && st != AppLifecycleState.inactive,
    );
  }

  void _changed() {
    if (!mounted) return;
    if (s.closed && !s.onBoard && s.loaded && widget.session == null) {
      _toast(context, 'صاحب القطار نهى الرحلة');
      Navigator.of(context).maybePop();
      return;
    }
    if (s.reached != null && s.reached != _shownStop) {
      _shownStop = s.reached;
      HapticFeedback.mediumImpact();
    }
    setState(() {});
  }

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(
        text:
            'اركب قطاري بأكاديمي: ${s.route.name}\nرقم القطار: ${widget.tid}\nافتح قطار الدراسة واكتب الرقم.',
      ),
    );
  }

  Future<void> _leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تنزل من القطار؟'),
        content: Text(
          s.points > 0 || s.studySecs >= 60
              ? 'درست ${s.studySecs ~/ 60} دقيقة وتبقى نقاطك إلك.'
              : 'القطار يكمّل ويا أصدقائك.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('أكمل'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('أنزل'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await s.leave();
    final p = await SharedPreferences.getInstance();
    await p.remove('train_last');
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) => FloatShell(
    armed: s.loaded && s.started && !s.arrived && s.onBoard,
    face: () => FloatFace(
      icon: AkArt.train,
      title: 'قطار الدراسة',
      clock: _clock(s.studySecs),
      running: s.myState == 's',
      color: const Color(0xFFE5484D),
      sub: s.myState == 's' ? 'القطار ماشي' : 'القطار واكف',
    ),
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    if (!s.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final riders = s.riders;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F1EA),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _scene(riders),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _status(riders),
                    const SizedBox(height: 12),
                    _map(),
                    const SizedBox(height: 12),
                    _me(),
                    const SizedBox(height: 12),
                    _riders(riders),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scene(List<Rider> riders) {
    final top = MediaQuery.paddingOf(context).top;
    final fresh = s.reached != null && s.now - s.reachedAt < 6000;
    return SizedBox(
      height: 270 + top,
      child: Stack(
        children: [
          Positioned.fill(
            child: TrainScene(
              cars: [
                for (final r in riders)
                  SceneCar(
                    r.uid == s.me ? 'أنت' : r.name.split(' ').first,
                    r.car,
                    r.st,
                  ),
              ],
              ratio: s.ratio,
              bottomRadius: 28,
            ),
          ),
          Positioned(
            top: top + 4,
            right: 4,
            left: 8,
            child: Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  color: Colors.white,
                  tooltip: 'رجوع',
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.route.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        'قطار رقم ${widget.tid}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  onPressed: _share,
                  tooltip: 'ادعي أصدقائك',
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                ),
              ],
            ),
          ),
          if (fresh)
            Positioned(
              left: 0,
              right: 0,
              top: top + 64,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: const [
                      BoxShadow(color: Color(0x33000000), blurRadius: 12),
                    ],
                  ),
                  child: Text(
                    s.arrived ? 'وصلتوا ${s.reached}!' : 'وصلتوا ${s.reached}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: _ink,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _status(List<Rider> riders) {
    final out = [
      for (final r in riders)
        if (r.st == 'p') r.uid == s.me ? 'أنت' : r.name.split(' ').first,
    ];
    final (Color c, IconData i, String t) = s.arrived
        ? (
            const Color(0xFF1F7A5A),
            Icons.flag_rounded,
            'وصلتوا ${s.route.to}! رحلة موفقة',
          )
        : !s.started
        ? (
            const Color(0xFF3E63DD),
            Icons.hourglass_top_rounded,
            s.isHost
                ? 'ادعي أصدقائك، ومن تكونون جاهزين اضغط انطلق'
                : 'ننتظر صاحب القطار ينطلق...',
          )
        : out.isEmpty
        ? (
            const Color(0xFF1F7A5A),
            Icons.bolt_rounded,
            riders.length > 1
                ? 'كلكم تدرسون، القطار بأقصى سرعة'
                : 'تدرس، القطار بأقصى سرعة',
          )
        : (
            const Color(0xFFD97706),
            Icons.warning_amber_rounded,
            '${out.join('، ')} برّه الدراسة، القطار يمشي ${(s.ratio * 100).round()}% من سرعته',
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.withValues(alpha: .1),
            border: Border.all(color: c.withValues(alpha: .35)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              AkIcon(i, color: c),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t,
                  style: TextStyle(color: c, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        if (!s.started && s.isHost) ...[
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () async {
              if (!await s.go() && mounted) {
                _toast(context, 'ما انطلق، تأكد من النت');
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE5484D),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const AkIcon(Icons.play_arrow_rounded),
            label: const Text(
              'انطلق',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ],
    );
  }

  Widget _map() {
    final r = s.route, km = s.km;
    final i = trainStopIndex(r, km);
    final next = i + 1 < r.stops.length ? r.stops[i + 1] : null;
    final v = s.speed * s.ratio;
    final eta = next == null || v <= 0
        ? null
        : ((next.$2 - km) / v / 60).ceil();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.route_rounded, size: 20, color: _ink),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  next == null
                      ? 'وصلتوا آخر محطة'
                      : eta == null
                      ? 'المحطة الجاية: ${next.$1}'
                      : 'المحطة الجاية: ${next.$1} بعد $eta د',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${km.round()} / ${r.km.round()} كم',
                style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 54,
            child: CustomPaint(
              painter: _MapPainter(r, km),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _me() {
    final st = s.myState;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1B2440), Color(0xFF2E3A66)],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'دراستك بهالرحلة',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    Text(
                      _clock(s.studySecs),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        fontWeight: FontWeight.w900,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                children: [
                  const Icon(Icons.stars_rounded, color: Color(0xFFF5C451)),
                  GoldPoints(
                    child: Text(
                      s.points > 0 ? '+${s.points}' : '0',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  const Text(
                    'نقطة',
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            s.arrived
                ? 'الرحلة خلصت، كفو عليكم'
                : !s.started
                ? 'العداد يبدي من ينطلق القطار'
                : st == 's'
                ? 'باقي ${_clock((trainBlock * 60 - s.studySecs % (trainBlock * 60)))} على النقطة الجاية'
                : 'انت باستراحة، القطار يبطّئ بسببك',
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (s.started && !s.arrived)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => s.setPaused(!s.paused),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white38),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: Icon(
                      s.paused
                          ? Icons.menu_book_rounded
                          : Icons.free_breakfast_rounded,
                    ),
                    label: Text(s.paused ? 'رجعت أدرس' : 'استراحة'),
                  ),
                ),
              if (s.started && !s.arrived) const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _leave,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFF8A8A),
                    side: const BorderSide(color: Color(0x66FF8A8A)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.logout_rounded),
                  label: Text(s.arrived ? 'انزل' : 'انزل من القطار'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _riders(List<Rider> riders) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'الركاب (${riders.length}/$trainMaxRiders)',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            if (riders.length < trainMaxRiders && !s.arrived)
              TextButton.icon(
                onPressed: _share,
                icon: const AkIcon(Icons.share_rounded, size: 18),
                label: const Text('ادعي'),
              ),
          ],
        ),
        for (final r in riders)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: trainCarColors[r.car],
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    '${r.car + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${r.name}${r.uid == s.me ? ' (أنت)' : ''}${r.uid == s.meta['host'] ? ' · السائق' : ''}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '${r.uid == s.me ? s.studySecs ~/ 60 : r.mins} د',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(width: 8),
                _chip(r.uid == s.me ? s.myState : r.st),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _chip(String st) {
    final (Color c, String t) = switch (st) {
      's' => (const Color(0xFF1F7A5A), 'دراسة'),
      'p' => (const Color(0xFFD97706), 'برّه'),
      _ => (const Color(0xFF3E63DD), 'انتظار'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        t,
        style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// The line from the first city to the last (right to left), the stations
/// passed filled in and a small train where the train is.
class _MapPainter extends CustomPainter {
  final TrainRoute r;
  final double km;
  _MapPainter(this.r, this.km);

  @override
  void paint(Canvas c, Size z) {
    const pad = 22.0, y = 14.0;
    final w = z.width - pad * 2;
    double x(double k) => z.width - pad - w * (k / r.km);
    final base = Paint()
      ..color = const Color(0xFFE3E6EF)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    final done = Paint()
      ..color = const Color(0xFFE5484D)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    c.drawLine(Offset(x(0), y), Offset(x(r.km), y), base);
    c.drawLine(Offset(x(0), y), Offset(x(km), y), done);
    for (final (name, k) in r.stops) {
      final passed = km + 1e-6 >= k;
      c.drawCircle(
        Offset(x(k), y),
        7,
        Paint()..color = passed ? const Color(0xFFE5484D) : Colors.white,
      );
      c.drawCircle(
        Offset(x(k), y),
        7,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = passed ? const Color(0xFFE5484D) : const Color(0xFFC4C9D6),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: name,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: passed ? FontWeight.w800 : FontWeight.w500,
            color: passed ? _ink : AppColors.muted,
            fontFamily: 'Tajawal',
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: 70);
      final lx = (x(k) - tp.width / 2).clamp(0.0, z.width - tp.width);
      tp.paint(c, Offset(lx, y + 12));
    }
    // the little train
    final tx = x(km);
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(tx, y), width: 22, height: 14),
      const Radius.circular(4),
    );
    c.drawRRect(body, Paint()..color = _ink);
    c.drawRect(
      Rect.fromCenter(center: Offset(tx - 3, y - 1), width: 6, height: 5),
      Paint()..color = const Color(0xFFFFD66B),
    );
  }

  @override
  bool shouldRepaint(_MapPainter o) => o.km != km || o.r != r;
}

// ===================================================================== scene

/// One car of the drawing: the rider's short name, seat and state.
class SceneCar {
  final String name;
  final int car;
  final String st;
  const SceneCar(this.name, this.car, this.st);
}

/// The train going through the Iraqi countryside: the sky follows the real
/// hour, hills and palms slide by as fast as the train goes, a car per
/// rider (its window lit while they study, dark with "z" while they're out)
/// and smoke from the engine.
class TrainScene extends StatefulWidget {
  final List<SceneCar> cars;

  /// 0 standing still … 1 full speed.
  final double ratio;
  final double bottomRadius;

  /// The hour for the sky (tests); the clock's by default.
  final double? hour;

  /// The same for every scene at once (previews).
  static double? debugHour;
  const TrainScene({
    super.key,
    required this.cars,
    required this.ratio,
    this.bottomRadius = 0,
    this.hour,
  });
  @override
  State<TrainScene> createState() => _TrainSceneState();
}

class _TrainSceneState extends State<TrainScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();
  double _scroll = 0, _t = 0, _v = 0;
  Duration? _last;

  @override
  void initState() {
    super.initState();
    _a.addListener(_frame);
  }

  void _frame() {
    final now = _a.lastElapsedDuration ?? Duration.zero;
    final dt = _last == null
        ? 0.0
        : ((now - _last!).inMicroseconds / 1e6).clamp(0.0, .1);
    _last = now;
    // ease the speed so slowing down and speeding up look smooth
    _v += (widget.ratio - _v) * math.min(1, dt * 1.5);
    _scroll += dt * 140 * _v;
    _t += dt;
    setState(() {});
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.vertical(
      bottom: Radius.circular(widget.bottomRadius),
    ),
    child: CustomPaint(
      painter: _ScenePainter(
        cars: widget.cars,
        scroll: _scroll,
        t: _t,
        v: _v,
        hour:
            widget.hour ??
            TrainScene.debugHour ??
            DateTime.now().hour + DateTime.now().minute / 60.0,
      ),
      child: const SizedBox.expand(),
    ),
  );
}

class _ScenePainter extends CustomPainter {
  final List<SceneCar> cars;
  final double scroll, t, v, hour;
  _ScenePainter({
    required this.cars,
    required this.scroll,
    required this.t,
    required this.v,
    required this.hour,
  });

  /// 0 day … 1 night, with a warm dusk in between.
  double get night {
    if (hour >= 7 && hour <= 17) return 0;
    if (hour >= 19.5 || hour <= 5) return 1;
    return hour > 12 ? (hour - 17) / 2.5 : 1 - (hour - 5) / 2;
  }

  double get dusk {
    final d = math.min((hour - 18).abs(), (hour - 6).abs());
    return (1 - d / 1.6).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas c, Size z) {
    final n = night, k = dusk;
    final w = z.width, h = z.height;
    final ground = h * .78;
    // sky
    final top = Color.lerp(
      Color.lerp(const Color(0xFF4FA3E0), const Color(0xFF0B1230), n)!,
      const Color(0xFF6A4C93),
      k * .6,
    )!;
    final low = Color.lerp(
      Color.lerp(const Color(0xFFBFE3F5), const Color(0xFF26305A), n)!,
      const Color(0xFFF7A072),
      k * .8,
    )!;
    c.drawRect(
      Offset.zero & z,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, low],
        ).createShader(Offset.zero & z),
    );
    // stars and the moon, or the sun
    if (n > .3) {
      final p = Paint()..color = Colors.white.withValues(alpha: (n - .3) * .9);
      final r = math.Random(7);
      for (var i = 0; i < 40; i++) {
        final sx = r.nextDouble() * w, sy = r.nextDouble() * ground * .6;
        final tw = .6 + .4 * math.sin(t * 2 + i);
        c.drawCircle(Offset(sx, sy), r.nextDouble() * 1.3 * tw + .3, p);
      }
      c.drawCircle(
        Offset(w * .2, h * .22),
        16,
        Paint()..color = const Color(0xFFFFF4D6).withValues(alpha: n),
      );
      c.drawCircle(
        Offset(w * .2 + 7, h * .22 - 4),
        14,
        Paint()..color = top.withValues(alpha: n),
      );
    } else {
      c.drawCircle(
        Offset(w * .22, h * .25 + k * 30),
        22,
        Paint()
          ..color = Color.lerp(
            const Color(0xFFFFE27A),
            const Color(0xFFFF8C42),
            k,
          )!,
      );
    }
    // far hills
    _hills(
      c,
      z,
      ground - 8,
      34,
      scroll * .12,
      Color.lerp(const Color(0xFFB7C9A8), const Color(0xFF1E2747), n)!,
      240,
    );
    _hills(
      c,
      z,
      ground,
      22,
      scroll * .25,
      Color.lerp(const Color(0xFF8FB07A), const Color(0xFF18203B), n)!,
      170,
    );
    // palms
    final palm = Color.lerp(
      const Color(0xFF2F6B3A),
      const Color(0xFF0D1428),
      n,
    )!;
    const gap = 120.0;
    final off = (scroll * .55) % gap;
    for (var x = -gap + off; x < w + gap; x += gap) {
      final i = ((x - off) / gap).round();
      _palm(c, Offset(x + (i % 3) * 14, ground + 2), 46 + (i % 2) * 14, palm);
    }
    // ground and rails
    c.drawRect(
      Rect.fromLTWH(0, ground, w, h - ground),
      Paint()
        ..color = Color.lerp(
          const Color(0xFFD9C38F),
          const Color(0xFF2A2A3A),
          n,
        )!,
    );
    final railY = ground + 26;
    final sleeper = Paint()
      ..color = Color.lerp(
        const Color(0xFF8A6A45),
        const Color(0xFF3B3346),
        n,
      )!;
    final so = scroll % 22;
    for (var x = -22 + so; x < w + 22; x += 22) {
      c.drawRect(Rect.fromLTWH(x, railY - 2, 10, 7), sleeper);
    }
    c.drawRect(
      Rect.fromLTWH(0, railY - 3, w, 3),
      Paint()..color = const Color(0xFF6B7280),
    );
    // the train, facing left (the way an Arabic line reads ahead)
    _train(c, z, railY - 4, n);
  }

  void _hills(
    Canvas c,
    Size z,
    double base,
    double amp,
    double off,
    Color col,
    double len,
  ) {
    final p = Path()..moveTo(0, z.height);
    for (var x = 0.0; x <= z.width + 10; x += 8) {
      final y =
          base -
          amp * (.55 + .45 * math.sin((x - off) / len * math.pi * 2)) -
          amp * .3 * math.sin((x - off) / (len * .43));
      p.lineTo(x, y);
    }
    p
      ..lineTo(z.width, z.height)
      ..close();
    c.drawPath(p, Paint()..color = col);
  }

  void _palm(Canvas c, Offset at, double hgt, Color col) {
    final trunk = Paint()
      ..color = col
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final topP = Offset(at.dx + 6, at.dy - hgt);
    c.drawPath(
      Path()
        ..moveTo(at.dx, at.dy)
        ..quadraticBezierTo(at.dx + 8, at.dy - hgt * .5, topP.dx, topP.dy),
      trunk,
    );
    final leaf = Paint()..color = col;
    for (var i = 0; i < 6; i++) {
      final a = -math.pi / 2 + (i - 2.5) * .55 + math.sin(t * 1.3 + i) * .04;
      final end = topP + Offset(math.cos(a) * 24, math.sin(a) * 14 + 9);
      final mid = topP + Offset(math.cos(a) * 12, math.sin(a) * 12 - 3);
      c.drawPath(
        Path()
          ..moveTo(topP.dx, topP.dy)
          ..quadraticBezierTo(mid.dx, mid.dy - 3, end.dx, end.dy)
          ..quadraticBezierTo(mid.dx, mid.dy + 4, topP.dx, topP.dy),
        leaf,
      );
    }
  }

  void _train(Canvas c, Size z, double y, double n) {
    const locoW = 96.0, carW = 74.0, gapW = 6.0, carH = 44.0;
    final count = cars.length;
    final total = locoW + count * (carW + gapW);
    final s = math.min(1.0, (z.width - 20) / total);
    c.save();
    final startX = (z.width - total * s) / 2;
    c.translate(startX, y);
    c.scale(s);
    final bob = v > .02 ? math.sin(t * 18) * .8 * v : 0.0;
    final wheel = scroll / 9;

    // the engine
    final lb = Paint()..color = const Color(0xFF1B2440);
    c.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(0, -carH - 6 + bob, locoW, carH + 2),
        topLeft: const Radius.circular(22),
        topRight: const Radius.circular(8),
        bottomLeft: const Radius.circular(6),
        bottomRight: const Radius.circular(6),
      ),
      lb,
    );
    c.drawRect(
      Rect.fromLTWH(10, -14 + bob, locoW - 18, 5),
      Paint()..color = const Color(0xFFE5484D),
    );
    // cab window and lamp
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(locoW - 36, -carH + 2 + bob, 24, 16),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFFBFE3F5).withValues(alpha: 1 - n * .5),
    );
    c.drawCircle(
      Offset(6, -22 + bob),
      5,
      Paint()..color = const Color(0xFFFFE27A),
    );
    if (n > .3) {
      c.drawPath(
        Path()
          ..moveTo(4, -22 + bob)
          ..lineTo(-80, -40)
          ..lineTo(-80, -2)
          ..close(),
        Paint()
          ..shader = LinearGradient(
            colors: [
              const Color(0xFFFFE27A).withValues(alpha: .35 * n),
              const Color(0x00FFE27A),
            ],
            begin: Alignment.centerRight,
            end: Alignment.centerLeft,
          ).createShader(const Rect.fromLTWH(-80, -40, 84, 40)),
      );
    }
    // chimney and smoke
    c.drawRect(
      Rect.fromLTWH(26, -carH - 18 + bob, 12, 14),
      Paint()..color = const Color(0xFF2E3A66),
    );
    for (var i = 0; i < 5; i++) {
      final life = (t * (.6 + v) + i / 5) % 1;
      final alpha = (1 - life) * (.25 + .5 * v);
      if (alpha <= .02) continue;
      c.drawCircle(
        Offset(32 + life * 60 * (.4 + v), -carH - 22 - life * 34 + bob),
        5 + life * 12,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
    }
    _wheels(c, [16, 46, 76], wheel);

    // the cars
    for (var i = 0; i < count; i++) {
      final car = cars[i];
      final x = locoW + gapW + i * (carW + gapW);
      final cb = bob * (i.isEven ? -1 : 1);
      c.drawRect(
        Rect.fromLTWH(x - gapW, -12, gapW, 3),
        Paint()..color = const Color(0xFF4B5563),
      );
      final col = trainCarColors[car.car % trainCarColors.length];
      final out = car.st == 'p';
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, -carH + cb, carW, carH - 6),
          const Radius.circular(8),
        ),
        Paint()
          ..color = out ? Color.lerp(col, const Color(0xFF6B7280), .55)! : col,
      );
      c.drawRect(
        Rect.fromLTWH(x, -carH + cb, carW, 5),
        Paint()..color = Colors.white.withValues(alpha: .25),
      );
      // the window: lit while studying
      final win = RRect.fromRectAndRadius(
        Rect.fromLTWH(x + 10, -carH + 9 + cb, carW - 20, 18),
        const Radius.circular(5),
      );
      c.drawRRect(
        win,
        Paint()
          ..color = car.st == 's'
              ? const Color(0xFFFFE9A8)
              : out
              ? const Color(0xFF374151)
              : const Color(0xFFDDE7F3),
      );
      if (car.st == 's') {
        // a reader at the window, bent over a book
        final hx = x + carW / 2, hy = -carH + 18 + cb;
        final dark = Paint()..color = col.withValues(alpha: .85);
        c.drawCircle(Offset(hx - 4, hy - 2), 4.2, dark);
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(hx - 9, hy + 2, 10, 7),
            const Radius.circular(3),
          ),
          dark,
        );
        c.drawRect(
          Rect.fromLTWH(hx + 2, hy + 3, 8, 5),
          Paint()..color = Colors.white,
        );
      } else if (out) {
        final zp = TextPainter(
          text: const TextSpan(
            text: 'z z',
            style: TextStyle(
              fontFamily: 'Tajawal',
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w900,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        zp.paint(c, Offset(x + carW / 2 - zp.width / 2, -carH + 11 + cb));
      }
      _wheels(c, [x + 16, x + carW - 16], wheel);
      // the name tag over the car
      final tp = TextPainter(
        text: TextSpan(
          text: car.name,
          style: TextStyle(
            fontFamily: 'Tajawal',
            color: out ? const Color(0xFFB45309) : _ink,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.rtl,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: carW - 4);
      final tag = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x + carW / 2 - tp.width / 2 - 6,
          -carH - 20 + cb,
          tp.width + 12,
          17,
        ),
        const Radius.circular(9),
      );
      c.drawRRect(
        tag,
        Paint()..color = out ? const Color(0xFFFEF3C7) : Colors.white,
      );
      tp.paint(c, Offset(x + carW / 2 - tp.width / 2, -carH - 18.5 + cb));
    }
    c.restore();
  }

  void _wheels(Canvas c, List<double> xs, double turn) {
    final rim = Paint()..color = const Color(0xFF111827);
    final hub = Paint()
      ..color = const Color(0xFF9CA3AF)
      ..strokeWidth = 1.6;
    for (final x in xs) {
      c.drawCircle(Offset(x, -4), 7.5, rim);
      for (var k = 0; k < 2; k++) {
        final a = -turn + k * math.pi / 2;
        c.drawLine(
          Offset(x - math.cos(a) * 6, -4 - math.sin(a) * 6),
          Offset(x + math.cos(a) * 6, -4 + math.sin(a) * 6),
          hub,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ScenePainter o) => true;
}
