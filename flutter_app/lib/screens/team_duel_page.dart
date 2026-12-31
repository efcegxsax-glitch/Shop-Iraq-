import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../data/auth.dart';
import '../data/team_duel.dart';
import '../widgets/common.dart';
import '../widgets/free_turn.dart';
import '../widgets/subject_float.dart';
import '../widgets/team_duel_art.dart';
import 'account_pages.dart';
import '../widgets/vip.dart';
import 'student_profile.dart';
import 'timer_page.dart';

const _green = Color(0xff075035),
    _red = Color(0xff922322),
    _ink = Color(0xff1c1a17),
    _night = Color(0xff08130f);
TextStyle _bold(double size, [Color color = _ink]) => TextStyle(
  fontSize: size,
  fontWeight: FontWeight.w800,
  color: color,
  height: 1.24,
);
const _gap = SizedBox(height: 12);
Widget _fit(String text, double size, [Color color = _ink]) => FittedBox(
  fit: BoxFit.scaleDown,
  child: Text(text, style: _bold(size, color)),
);
Widget _panel(
  Widget child, {
  Color color = Colors.white,
  Color border = AppColors.border,
  double padding = 13,
}) => Container(
  padding: EdgeInsets.all(padding),
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(19),
    border: Border.all(color: border),
  ),
  child: child,
);

Future<void> openTeamDuel(BuildContext context) async {
  if (!Auth.instance.signedIn) {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const LoginPage()));
    if (!context.mounted || !Auth.instance.signedIn) return;
  }
  final box = context.findRenderObject() as RenderBox?;
  final from = box == null || !box.hasSize
      ? null
      : box.localToGlobal(Offset.zero) & box.size;
  final reduced = MediaQuery.of(context).disableAnimations;
  Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: Duration(milliseconds: reduced ? 0 : 420),
      reverseTransitionDuration: Duration(milliseconds: reduced ? 0 : 245),
      pageBuilder: (_, _, _) => const TeamDuelPage(),
      transitionsBuilder: (ctx, a, _, child) {
        if (from == null || a.isCompleted || reduced) return child;
        final t = Curves.easeInOutCubic.transform(a.value);
        final r = Rect.lerp(from, Offset.zero & MediaQuery.sizeOf(ctx), t)!;
        return Opacity(
          opacity: (a.value * 4).clamp(0.0, 1.0),
          child: ClipPath(clipper: _Reveal(r, 20 * (1 - t)), child: child),
        );
      },
    ),
  );
}

class _Reveal extends CustomClipper<Path> {
  final Rect rect;
  final double radius;
  const _Reveal(this.rect, this.radius);
  @override
  Path getClip(Size size) =>
      Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
  @override
  bool shouldReclip(_Reveal old) => old.rect != rect || old.radius != radius;
}

class TeamDuelPage extends StatefulWidget {
  const TeamDuelPage({super.key, this.request});
  @visibleForTesting
  final DuelRequest? request;
  @override
  State<TeamDuelPage> createState() => _TeamDuelState();
}

class _TeamDuelState extends State<TeamDuelPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  final _api = DuelApi();
  final _elapsed = Stopwatch();
  Timer? _timer;
  DuelSnapshot? _data;
  DuelRoom? get room => _data?.room;
  int _chosen = 0, _tab = 0;
  bool _started = false, _waiting = false, _sending = false, _resumed = true;
  String? _problem;
  int get now => (_data?.now ?? 0) + _elapsed.elapsedMilliseconds;
  bool get preview => room != null && !room!.joined;
  List<String> get names => room?.names ?? duelDefaults;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _call('state');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _intro.value = 1;
      _started = true;
    }
    if (!_started) {
      _started = true;
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _api.close();
    _intro.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (_resumed && !preview && room?.done != true) _call('state', quiet: true);
  }

  void _schedule() {
    _timer?.cancel();
    if (preview || room?.done == true || _data == null) return;
    final r = room;
    final seconds = r == null
        ? 35
        : r.waiting
        ? 12
        : r.phase == 'settling' || r.end <= now
        ? 8
        : 30;
    _timer = Timer(Duration(seconds: seconds), () {
      if (!mounted) return;
      if (_resumed && ModalRoute.of(context)?.isCurrent == true) {
        _call('state', quiet: true);
      } else {
        _schedule();
      }
    });
  }

  void _say(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _call(
    String act, {
    Map<String, dynamic> fields = const {},
    bool quiet = false,
  }) async {
    if (_waiting || !mounted) return;
    _timer?.cancel();
    _waiting = true;
    if (!quiet) {
      setState(() {
        _sending = true;
        _problem = null;
      });
    }
    try {
      final result = await (widget.request ?? _api.send)({
        'act': act,
        if (room != null) 'id': room!.id,
        ...fields,
      });
      if (!mounted) return;
      final old = room, next = result.room;
      _data = result;
      _elapsed
        ..reset()
        ..start();
      _problem = null;
      if (old?.id != next?.id || old?.side != next?.side) {
        _chosen = next?.joined == true
            ? next!.side
            : next?.counts[0] == duelLimit
            ? 1
            : 0;
        _tab = 0;
      }
      if (act == 'invite') _say('وصلت الدعوة لقسم تحدّي الأصدقاء.');
      if (old?.waiting == true && next == null && act == 'state') {
        _say('انتهت الدعوة أو ألغى صاحبها التحدّي.');
      }
    } catch (e) {
      if (!mounted) return;
      final error = e is DuelError ? e : const DuelError('db');
      if (_data == null || quiet) {
        _problem = error.message;
      } else {
        _say(error.message);
      }
      if (error.code == 'closed' && preview) {
        _data = DuelSnapshot({'now': now});
      }
    } finally {
      _waiting = false;
      if (mounted) {
        setState(() => _sending = false);
        _schedule();
      }
    }
  }

  Future<void> _joinCode() async {
    var value = '';
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('رمز التحدّي'),
        content: TextField(
          autofocus: true,
          textDirection: TextDirection.ltr,
          textCapitalization: TextCapitalization.characters,
          maxLength: 9,
          onChanged: (s) => value = s,
          decoration: const InputDecoration(hintText: 'D1234ABCD'),
          onSubmitted: (s) => Navigator.pop(c, s),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, value),
            child: const Text('عرض الفريقين'),
          ),
        ],
      ),
    );
    if (code != null && mounted) {
      await _call('preview', fields: {'id': code.trim().toUpperCase()});
    }
  }

  Future<void> _create() async {
    final labels = duelDefaults.toList();
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('سمّوا الفريقين'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < 2; i++)
                TextFormField(
                  initialValue: labels[i],
                  maxLength: 18,
                  decoration: InputDecoration(
                    labelText: i == 0 ? 'الفريق الأخضر' : 'الفريق الأحمر',
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(7),
                      child: SizedBox(
                        width: 30,
                        height: 34,
                        child: duelImage(i == 0 ? 'falcon' : 'lion'),
                      ),
                    ),
                  ),
                  onChanged: (s) => labels[i] = s,
                ),
              const Text(
                'تبدأ مدة الشهر من تضغط «ابدأ التحدّي» بعد انضمام أصدقائك.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('أنشئ الدعوة'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await _call(
        'create',
        fields: {'green': labels[0], 'red': labels[1], 'side': _chosen},
      );
    }
  }

  Future<void> _confirm(bool start) async {
    final r = room!;
    final action = start
        ? 'ابدأ التحدّي'
        : r.host
        ? 'إلغاء التحدّي'
        : 'مغادرة التحدّي';
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(action),
        content: Text(
          start
              ? 'راح تنقفل قوائم الفريقين ويبدأ شهر المنافسة. تأكد الكل انضم.'
              : r.host
              ? 'راح تنلغي الدعوة لكل الأعضاء.'
              : 'تريد تطلع من الفريق؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (yes == true && mounted && room?.id == r.id) {
      await _call(start ? 'start' : 'leave');
    }
  }

  Future<void> _share(String text) async {
    try {
      final box = context.findRenderObject() as RenderBox;
      final res = await SharePlus.instance.share(
        ShareParams(
          text: text,
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
      if (res.status != ShareResultStatus.unavailable) return;
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: text));
    _say('تم نسخ النص.');
  }

  Future<void> _invite() async {
    final r = room!;
    final list = Auth.instance.getAs('friends/${Auth.instance.uid}');
    final to = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text('دعوة الأصدقاء', style: _bold(20)),
                subtitle: Text('رمز التحدّي  ${r.id}'),
                trailing: IconButton(
                  tooltip: 'نسخ الرمز',
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () => Navigator.pop(ctx, '#copy'),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.share_rounded),
                title: const Text('مشاركة رمز الدعوة'),
                onTap: () => Navigator.pop(ctx, '#share'),
              ),
              const Divider(),
              Flexible(
                child: FutureBuilder<dynamic>(
                  future: list,
                  builder: (_, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final raw = snap.data;
                    final friends = raw is Map
                        ? raw.entries.where((e) => e.value is Map).toList()
                        : [];
                    if (friends.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(22),
                        child: Text(
                          snap.hasError
                              ? 'تعذّر تحميل الأصدقاء. تقدر تشارك الرمز.'
                              : 'شارك الرمز ويا أصدقائك حتى ينضمون.',
                        ),
                      );
                    }
                    return ListView.builder(
                      shrinkWrap: true,
                      itemCount: friends.length,
                      itemBuilder: (_, i) {
                        final k = friends[i],
                            m = k.value as Map,
                            name = '${m['name'] ?? 'طالب'}';
                        return ListTile(
                          leading: StudentAvatar(
                            uid: '${k.key}',
                            avatar: '${m['avatar'] ?? ''}',
                            name: name,
                            size: 44,
                          ),
                          title: ModName(uid: '${k.key}', name: name),
                          trailing: const Text('دعوة'),
                          onTap: () => Navigator.pop(ctx, '${k.key}'),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (to == null || !mounted || room?.id != r.id) return;
    if (to == '#copy') {
      await Clipboard.setData(ClipboardData(text: r.id));
      _say('تم نسخ رمز الدعوة.');
      return;
    }
    if (to == '#share') {
      await _share(
        '${r.names[0]} ضد ${r.names[1]}\nافتح أكادمي ← المزيد ← تحدّي الأصدقاء ← عندي رمز دعوة\n${r.id}',
      );
      return;
    }
    await _call('invite', fields: {'to': to});
  }

  Future<void> _study() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SubjectFloat(child: FreeTurn(child: TimerPage())),
      ),
    );
    if (mounted) await _call('state', quiet: true);
  }

  void _info() => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('شلون نفوز؟'),
      content: const SingleChildScrollView(
        child: Text(
          'اختار فريقك وادعُ أصدقاءك. الدعوة تبقى أسبوع بانتظار البداية، وكل فريق يسع 20 شخص. تقدر تشارك بتحدّي واحد بنفس الوقت.\n\n'
          'من يبدأ صاحب الدعوة، تثبت الفرق لمدة شهر. نحسب دقائق جلسات الدراسة المكتملة والمحفوظة بحسابك خلال التحدّي، والوقت المتداخل ينحسب مرة وحدة.\n\n'
          'نقسم مجموع الدقائق على عدد أعضاء كل فريق. الأعلى بالمتوسط يفوز، وكل عضو بيه يحصل على 2,000 نقطة. التعادل بدون جائزة.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('تمام'),
        ),
      ],
    ),
  );

  Widget _button(
    String title,
    VoidCallback? fn, {
    IconData? icon,
    bool light = false,
  }) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: _sending ? null : fn,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 51),
        backgroundColor: light ? Colors.white : _green,
        foregroundColor: light ? _green : Colors.white,
        side: light ? const BorderSide(color: AppColors.border) : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[Icon(icon, size: 23), const SizedBox(width: 9)],
          Flexible(
            child: _fit(
              title,
              18,
              light
                  ? _green
                  : fn == null
                  ? AppColors.muted
                  : Colors.white,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _appear(Widget child, double delay) => AnimatedBuilder(
    animation: _intro,
    child: child,
    builder: (_, child) {
      final f = Curves.easeOutCubic.transform(
        ((_intro.value - delay) / .38).clamp(0.0, 1.0),
      );
      return Opacity(
        opacity: f,
        child: Transform.translate(
          offset: Offset(0, (1 - f) * 35),
          child: child,
        ),
      );
    },
  );

  Widget _card(int i) {
    final selected = i == _chosen, count = room?.counts[i] ?? 0;
    final full = count >= duelLimit && room?.side != i;
    final color = i == 0 ? _green : _red;
    final list = room?.team(i) ?? <DuelPlayer>[];
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected
              ? (i == 0 ? const Color(0xffe4f9ec) : const Color(0xffffeeec))
              : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: selected ? color : AppColors.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: full || _sending ? null : () => setState(() => _chosen = i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
              child: Column(
                children: [
                  Icon(
                    selected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: selected ? color : AppColors.muted,
                    size: 22,
                  ),
                  const SizedBox(height: 5),
                  SizedBox(height: 29, child: _fit(names[i], 22)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    textDirection: TextDirection.ltr,
                    children: [
                      Icon(
                        Icons.people_outline_rounded,
                        size: 19,
                        color: color,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '$count / $duelLimit',
                        textDirection: TextDirection.ltr,
                        style: _bold(15),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 30,
                    child: Center(
                      child: list.isEmpty
                          ? _fit(
                              selected ? 'فريقك' : 'اختر الفريق',
                              13,
                              selected ? color : AppColors.muted,
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                children: [
                                  for (final p in list.take(4))
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 1,
                                      ),
                                      child: Tooltip(
                                        message: p.name,
                                        child: CircleAvatar(
                                          radius: 14,
                                          backgroundColor: color,
                                          child: Text(
                                            p.name.characters.first,
                                            style: _bold(14, Colors.white),
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (list.length > 4)
                                    _fit('+${list.length - 4}', 12, color),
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
    );
  }

  Widget _prize({bool won = false}) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xffdba345), width: 1.4),
      gradient: const LinearGradient(
        colors: [Color(0xfffff1ce), Color(0xfffff9ed)],
      ),
    ),
    child: Row(
      children: [
        SizedBox(width: 103, height: 72, child: duelImage('prize')),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Column(
              children: [
                _fit(
                  won ? 'ربحت 2,000 نقطة' : '2,000 نقطة',
                  23,
                  const Color(0xff4c3006),
                ),
                _fit(
                  won ? 'لك ولكل عضو بفريقك' : 'لكل عضو بالفريق الفائز',
                  14,
                  const Color(0xff4c3006),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
  Widget _rule(IconData icon, String label, String value) => Row(
    children: [
      Icon(icon, color: _green, size: 22),
      const SizedBox(width: 8),
      Expanded(child: Text(label, style: _bold(14))),
      const SizedBox(width: 6),
      Text(value, style: _bold(16, _green)),
    ],
  );

  List<Widget> _lobby() {
    final r = room;
    final seated = r?.joined == true;
    return [
      if (r == null)
        for (final invite in _data!.invitations) ...[
          _panel(
            Row(
              children: [
                Expanded(
                  child: Text(
                    "${invite['from']} دعاك لتحدّي ${(invite['names'] as List).join(' ضد ')}",
                    style: _bold(14),
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      _call('preview', fields: {'id': invite['id']}),
                  child: const Text('عرض'),
                ),
                IconButton(
                  tooltip: 'حذف الدعوة',
                  onPressed: () =>
                      _call('dismiss', fields: {'id': invite['id']}),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            padding: 6,
          ),
          _gap,
        ],
      _appear(
        Row(children: [_card(0), const SizedBox(width: 10), _card(1)]),
        .16,
      ),
      _gap,
      _appear(
        seated
            ? _button(
                'دعوة الأصدقاء',
                _invite,
                icon: Icons.person_add_alt_1_rounded,
                light: true,
              )
            : r == null
            ? _button(
                'عندي رمز دعوة',
                _joinCode,
                icon: Icons.key_rounded,
                light: true,
              )
            : _button('رجوع لدعواتي', () => _call('state'), light: true),
        .21,
      ),
      if (seated) ...[
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: r.id));
            _say('تم نسخ رمز التحدّي.');
          },
          icon: const Icon(Icons.copy_rounded, size: 17),
          label: Text('رمز الدعوة  ${r!.id}', style: _bold(16, _green)),
        ),
      ],
      _gap,
      _appear(
        _panel(
          Column(
            children: [
              _rule(Icons.calendar_month_rounded, 'مدة التحدّي', 'شهر واحد'),
              const Divider(height: 19),
              _rule(Icons.groups_rounded, 'الحد الأقصى لكل فريق', '20 شخص'),
            ],
          ),
        ),
        .25,
      ),
      _gap,
      _appear(_prize(), .29),
      _gap,
      _appear(
        r == null
            ? _button('أنشئ تحدّي', _create)
            : !seated || r.side != _chosen
            ? _button(
                'انضم لـ${names[_chosen]}',
                r.counts[_chosen] >= duelLimit
                    ? null
                    : () => _call('join', fields: {'side': _chosen}),
              )
            : r.host
            ? _button(
                'ابدأ التحدّي',
                r.canStart ? () => _confirm(true) : null,
                icon: Icons.play_arrow,
              )
            : _panel(
                Text(
                  'ننتظر صاحب الدعوة يبدأ التحدّي',
                  textAlign: TextAlign.center,
                  style: _bold(15, _green),
                ),
              ),
        .33,
      ),
      if (seated) ...[
        if (r!.host && !r.canStart)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text(
              'لازم ينضم شخص واحد على الأقل بكل فريق.',
              textAlign: TextAlign.center,
            ),
          ),
        _gap,
        _roster(r),
        TextButton(
          onPressed: () => _confirm(false),
          child: Text(
            r.host ? 'إلغاء التحدّي' : 'مغادرة التحدّي',
            style: _bold(14, _red),
          ),
        ),
      ],
    ];
  }

  Widget _roster(DuelRoom r) {
    final side = _tab == 0 ? r.side : 1 - r.side;
    final list = r.team(side);
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(21),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              for (int i = 0; i < 2; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _tab = i),
                    borderRadius: BorderRadius.circular(17),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 210),
                      height: 42,
                      decoration: BoxDecoration(
                        color: _tab == i ? _green : Colors.transparent,
                        borderRadius: BorderRadius.circular(17),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 25,
                            height: 30,
                            child: duelImage(
                              (i == 0 ? r.side : 1 - r.side) == 0
                                  ? 'falcon'
                                  : 'lion',
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: _fit(
                              i == 0 ? 'فريقي' : 'الفريق المنافس',
                              15,
                              _tab == i ? Colors.white : _ink,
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
        _gap,
        _panel(
          Column(
            children: [
              if (list.isEmpty) const Text('بعد ما انضم أحد'),
              for (int i = 0; i < list.length; i++) ...[
                if (i > 0) const Divider(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 25,
                        height: 25,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: r.waiting || i > 2
                              ? AppColors.bg
                              : const [
                                  Color(0xffffd675),
                                  Color(0xffd2d7df),
                                  Color(0xffe4ad84),
                                ][i],
                        ),
                        child: Text('${i + 1}', style: _bold(14)),
                      ),
                      const SizedBox(width: 8),
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: side == 0 ? _green : _red,
                        child: Text(
                          list[i].name.characters.first,
                          style: _bold(16, Colors.white),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          list[i].me ? '${list[i].name} (أنت)' : list[i].name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: _bold(16),
                        ),
                      ),
                      const SizedBox(width: 4),
                      if (!r.waiting)
                        Flexible(
                          child: _fit(duelTime(list[i].minutes), 15, _green),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _score(DuelRoom r) {
    final green = r.greenShare, pc = (green * 100).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 5, 15, 14),
      child: Column(
        children: [
          Row(
            children: [
              for (int i = 0; i < 2; i++) ...[
                if (i == 1)
                  Expanded(
                    child: Text(
                      'متوسط وقت\nالدراسة',
                      textAlign: TextAlign.center,
                      style: _bold(13, Colors.white),
                    ),
                  ),
                Expanded(
                  child: Column(
                    children: [
                      _fit(r.names[i], 18, Colors.white),
                      Text(
                        '${r.counts[i]} / 20',
                        textDirection: TextDirection.ltr,
                        style: _bold(12, Colors.white70),
                      ),
                      const SizedBox(height: 5),
                      _fit(
                        duelTime(r.mean(i).round()),
                        17,
                        i == 0
                            ? const Color(0xff91ffc0)
                            : const Color(0xffff9791),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          _gap,
          ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: SizedBox(
              height: 22,
              child: Stack(
                children: [
                  const Positioned.fill(
                    child: ColoredBox(color: Color(0xffba3231)),
                  ),
                  Positioned.fill(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: .5, end: green),
                      duration: const Duration(milliseconds: 720),
                      curve: Curves.easeOutCubic,
                      builder: (_, f, _) => Align(
                        alignment: Alignment.centerRight,
                        child: FractionallySizedBox(
                          widthFactor: f,
                          child: Container(
                            decoration: const BoxDecoration(
                              color: Color(0xff0b9352),
                              border: Border(
                                left: BorderSide(color: Colors.white, width: 2),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Text(
                          '$pc%',
                          textDirection: TextDirection.ltr,
                          style: _bold(13, Colors.white),
                        ),
                        Text(
                          '${100 - pc}%',
                          textDirection: TextDirection.ltr,
                          style: _bold(13, Colors.white),
                        ),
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

  List<Widget> _match(DuelRoom r) {
    final won = r.reward == 2000;
    final settling = !r.done && (r.phase == 'settling' || r.end <= now);
    return [
      if (won || !r.done) ...[_prize(won: won), _gap],
      if (r.done) ...[
        _button('تحدّي جديد', () => _call('leave'), icon: Icons.replay_rounded),
        if (won)
          TextButton.icon(
            onPressed: () => _share(
              'فزنا بتحدّي الأصدقاء في أكادمي! فريق ${names[r.side]} حقق متوسط ${duelTime(r.mean(r.side).round())} لكل عضو وربحنا 2,000 نقطة لكل واحد',
            ),
            icon: const Icon(Icons.share),
            label: const Text('شارك الفوز'),
          ),
        _gap,
      ] else if (settling) ...[
        const Text(
          'انتهى الشهر. جاري تثبيت النتيجة وتوزيع الجوائز…',
          textAlign: TextAlign.center,
        ),
        _gap,
      ] else ...[
        _button('ابدأ الدراسة', _study, icon: Icons.timer_outlined),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 9),
          child: Text(
            'تُحتسب الجلسات المكتملة من كل المؤقتات. تتحدّث النتائج كل دقيقة تقريباً.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ),
      ],
      _roster(r),
    ];
  }

  Widget _hero(DuelRoom? r) {
    final live = r != null && !r.waiting;
    final done = r?.done == true;
    final won = r?.reward == 2000;
    final left = Duration(milliseconds: (r?.end ?? 0) - now);
    final remaining = left.inMinutes <= 0
        ? 'بانتظار النتيجة'
        : left.inHours < 1
        ? 'باقي ${left.inMinutes} د'
        : left.inDays < 1
        ? 'باقي ${left.inHours} ساعة'
        : 'باقي ${(left.inHours / 24).ceil()} يوم';
    final status = done
        ? (r!.winner < 0
              ? 'تعادل الفريقين'
              : won
              ? 'مبروك الفوز!'
              : 'فاز فريق ${names[r.winner]}')
        : remaining;
    final header = Row(
      children: [
        IconButton(
          tooltip: 'رجوع',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
        ),
        Expanded(
          child: Center(
            child: _fit(
              done
                  ? 'نتيجة التحدّي'
                  : live
                  ? 'تحدّي الأصدقاء'
                  : 'اختار فريقك',
              23,
              Colors.white,
            ),
          ),
        ),
        IconButton(
          tooltip: 'طريقة التحدّي',
          onPressed: _info,
          icon: const Icon(Icons.info_outline_rounded, color: Colors.white),
        ),
      ],
    );
    return Column(
      children: [
        if (live) ...[
          header,
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white24),
                borderRadius: BorderRadius.circular(22),
                color: Colors.white10,
              ),
              child: _fit(status, done ? 21 : 14, const Color(0xffffda85)),
            ),
          ),
          if (won)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: _fit(names[r.side], 20, Colors.white),
            ),
          const SizedBox(height: 6),
        ],
        if (won)
          AspectRatio(
            aspectRatio: 916 / 549,
            child: Stack(
              fit: StackFit.expand,
              children: [
                duelImage('cup'),
                if (r?.winner == 1)
                  Align(
                    alignment: const Alignment(0, -.775),
                    child: FractionallySizedBox(
                      widthFactor: .207,
                      heightFactor: .363,
                      child: duelImage('lion'),
                    ),
                  ),
              ],
            ),
          )
        else
          Stack(
            children: [
              DuelArt(progress: _intro),
              if (!live) header,
            ],
          ),
        if (live) _score(r),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = room;
    final parts = _data == null
        ? <Widget>[
            if (_problem == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
          ]
        : r == null || r.waiting
        ? _lobby()
        : _match(r);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _night,
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 530),
              child: Stack(
                children: [
                  RefreshIndicator(
                    onRefresh: () =>
                        preview ? _call('preview') : _call('state'),
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverToBoxAdapter(
                          child: AnimatedSize(
                            duration: const Duration(milliseconds: 370),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: _hero(r),
                          ),
                        ),
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Container(
                            decoration: const BoxDecoration(
                              color: AppColors.bg,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(26),
                              ),
                            ),
                            child: SafeArea(
                              top: false,
                              minimum: const EdgeInsets.fromLTRB(
                                14,
                                15,
                                14,
                                18,
                              ),
                              child: AnimatedSize(
                                duration: const Duration(milliseconds: 310),
                                alignment: Alignment.topCenter,
                                curve: Curves.easeOutCubic,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (_problem != null) ...[
                                      Text(
                                        _problem!,
                                        textAlign: TextAlign.center,
                                        style: _bold(14, _red),
                                      ),
                                      TextButton(
                                        onPressed: () => _call('state'),
                                        child: const Text('إعادة المحاولة'),
                                      ),
                                    ],
                                    ...parts,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_sending && _data != null)
                    const Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
