import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/gather.dart';
import '../data/one_timer.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import '../widgets/embed/g3d.dart';
import 'account_pages.dart';
import 'chat_pages.dart';

// تجمع دراسي (js/gather.js): the lobby (make one, join with a number and a
// code, my gatherings) and the room. The room is the website's own 3D scene
// (js/gather3d.js through web/g3d_room.html: an iframe on the web, a WebView
// on phones); where 3D cannot run, the same room is drawn flat here.

const _roomUrl =
    'https://efcegxsax-glitch.github.io/Asiacell-Iraq-/akadmy/g3d_room.html';

/// The face of a 3D character, kept in the app (assets/g3d/).
String gtPic(String id) => 'assets/g3d/$id.jpg';

Future<String> _myChar() async {
  final p = await SharedPreferences.getInstance();
  final c = p.getString(gtCharKey);
  return gtChars.any((x) => x.$1 == c) ? c! : gtChars.first.$1;
}

Future<void> _setChar(String c) async =>
    (await SharedPreferences.getInstance()).setString(gtCharKey, c);

Future<String> _myName() async {
  try {
    final n = '${(await MyProfile.get())['fullName'] ?? ''}'.trim();
    if (n.isNotEmpty) return n.length > 60 ? n.substring(0, 60) : n;
  } catch (_) {}
  return 'طالب';
}

void _toast(String t) => appMessengerKey.currentState
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(t)));

/// The characters to pick from.
class GtCharPicker extends StatelessWidget {
  final String sel;
  final ValueChanged<String> onPick;
  const GtCharPicker({super.key, required this.sel, required this.onPick});

  @override
  Widget build(BuildContext context) => GridView.count(
    crossAxisCount: 4,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: 8,
    crossAxisSpacing: 8,
    childAspectRatio: .78,
    children: [
      for (final (id, n) in gtChars)
        GestureDetector(
          onTap: () => onPick(id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: id == sel ? AppColors.green : AppColors.border,
                width: id == sel ? 2.5 : 1,
              ),
            ),
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: NetImage(gtPic(id), fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  n,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: id == sel ? AppColors.green : AppColors.text,
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class GatherPage extends StatefulWidget {
  /// For tests: my gatherings without reading the database.
  final List<(String, String)>? sample;
  const GatherPage({super.key, this.sample});
  @override
  State<GatherPage> createState() => _GatherPageState();
}

class _GatherPageState extends State<GatherPage> {
  List<(String, String)>? mine;
  bool failed = false;

  bool get _in => widget.sample != null || Auth.instance.signedIn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.sample != null) {
      setState(() => mine = widget.sample);
      return;
    }
    if (!Auth.instance.signedIn) return;
    try {
      final a = await GtApi.mine();
      if (mounted) setState(() => mine = a);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _enter(String id) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => GatherRoomPage(id: id)),
    );
    if (mounted) _load();
  }

  Future<void> _newSheet() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      builder: (_) => const _NewSheet(),
    );
    if (id != null && mounted) _enter(id);
  }

  Future<void> _joinSheet() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      builder: (_) => const _JoinSheet(),
    );
    if (id != null && mounted) _enter(id);
  }

  static const _gold = Color(0xFFE9C987);

  // the top: a round study table with seats around it
  Widget _top() => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF0E3522), AppColors.greenDark, AppColors.green],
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
                const Expanded(
                  child: Text(
                    'تجمع دراسي',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(
            height: 130,
            width: 240,
            child: CustomPaint(painter: _Table()),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 10, 22, 46),
            child: Column(
              children: [
                Text(
                  'ادرس ويّا أصدقائك',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  'بغرفة ثلاثية الأبعاد، كل واحد بشخصيته',
                  style: TextStyle(color: _gold, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 8),
                Text(
                  'سوّي تجمع وانطي أصدقائك الرقم والرمز، أو ادخل تجمع صديقك. تشوفون بعض، وتشتغلون على مؤقت واحد، وتحجون بالدردشة.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white70,
                    height: 1.6,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: !_in
        ? ListView(
            padding: EdgeInsets.zero,
            children: [
              _top(),
              const EmptyState(
                icon: Icons.groups_outlined,
                text: 'سجّل دخولك حتى تسوي تجمع أو تدخل تجمع أصدقائك',
              ),
              Center(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 26,
                      vertical: 14,
                    ),
                  ),
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginPage()),
                    );
                    if (mounted) setState(() {});
                    _load();
                  },
                  icon: const Icon(Icons.login),
                  label: const Text('سجّل دخول'),
                ),
              ),
            ],
          )
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 30),
              children: [
                _top(),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Transform.translate(
                      offset: const Offset(0, -30),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _Act(
                                      icon: Icons.add,
                                      color: AppColors.green,
                                      title: 'سوّي تجمع',
                                      sub: 'تاخذ رقم ورمز سري',
                                      onTap: _newSheet,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _Act(
                                      icon: Icons.key_outlined,
                                      color: AppColors.copper,
                                      title: 'ادخل برمز',
                                      sub: 'صديقك انطاك رقم ورمز؟',
                                      onTap: _joinSheet,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.fromLTRB(2, 20, 2, 10),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.table_restaurant_rounded,
                                    color: AppColors.copper,
                                    size: 20,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'تجمعاتي',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (failed)
                              const EmptyState(
                                icon: Icons.wifi_off,
                                text: 'ما انحملت القائمة، تأكد من النت',
                              )
                            else if (mine == null)
                              const Center(
                                child: CircularProgressIndicator(
                                  color: AppColors.green,
                                ),
                              )
                            else if (mine!.isEmpty)
                              const EmptyState(
                                icon: Icons.groups_outlined,
                                text: 'ما دخلت أي تجمع بعد. سوّي واحد أو ادخل تجمع صديقك.',
                              )
                            else
                              for (final (id, n) in mine!) _row(id, n),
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

  Widget _row(String id, String n) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _enter(id),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [AppColors.green, AppColors.greenDark],
                  ),
                ),
                child: const AkIcon(Icons.groups_rounded, color: _gold),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.chip,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '# ${gtSpaced(id)}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.green,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _enter(id),
                child: const Text('ادخل'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Act extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, sub;
  final VoidCallback onTap;
  const _Act({
    required this.icon,
    required this.color,
    required this.title,
    required this.sub,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.card,
    elevation: 4,
    shadowColor: const Color(0x33154A2F),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(16),
              ),
              child: AkIcon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
            Text(
              sub,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
      ),
    ),
  );
}

// a round table seen from above with six seats, two of them taken
class _Table extends CustomPainter {
  const _Table();
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final rx = size.width * .3, ry = size.height * .28;
    final seat = Paint();
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3 + math.pi / 6;
      final o = c + Offset(math.cos(a) * (rx + 30), math.sin(a) * (ry + 24));
      seat.color = i == 1 || i == 4
          ? const Color(0xFFE9C987)
          : const Color(0x33FFFFFF);
      canvas.drawCircle(o, 13, seat);
    }
    final r = Rect.fromCenter(center: c, width: rx * 2, height: ry * 2);
    canvas.drawOval(r, Paint()..color = const Color(0xFF8A5A3B));
    canvas.drawOval(r.deflate(5), Paint()..color = const Color(0xFFB4622D));
    // a book and a clock on the table
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: c + const Offset(-14, 0),
          width: 26,
          height: 18,
        ),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFF7F5F1),
    );
    canvas.drawCircle(
      c + const Offset(18, 0),
      9,
      Paint()..color = const Color(0xFFE9C987),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

Widget _sheet(BuildContext context, List<Widget> children) => Padding(
  padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
  child: SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    ),
  ),
);

Widget _title(String t, String s) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Text(
      t,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
    ),
    const SizedBox(height: 2),
    Text(
      s,
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppColors.muted),
    ),
    const SizedBox(height: 14),
  ],
);

Widget _label(String t) => Padding(
  padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
  child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
);

InputDecoration _in(String hint) => InputDecoration(
  hintText: hint,
  counterText: '',
  filled: true,
  fillColor: AppColors.card,
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
);

/// A new gathering: its name and my character, then its number and code.
class _NewSheet extends StatefulWidget {
  const _NewSheet();
  @override
  State<_NewSheet> createState() => _NewSheetState();
}

class _NewSheetState extends State<_NewSheet> {
  final nm = TextEditingController();
  String char = gtChars.first.$1;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _myChar().then((c) => mounted ? setState(() => char = c) : null);
  }

  @override
  void dispose() {
    nm.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (busy) return;
    setState(() => busy = true);
    final name = await _myName();
    var n = nm.text.trim();
    if (n.length > 40) n = n.substring(0, 40);
    if (n.isEmpty) n = 'تجمع ${name.split(' ').first}';
    final r = await GtApi.create(n, name, char);
    if (!mounted) return;
    if (r == null) {
      setState(() => busy = false);
      _toast('ما صار، تأكد من النت وحاول مرة ثانية');
      return;
    }
    final go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      builder: (_) => GtCodeSheet(id: r.$1, k: r.$2, n: n),
    );
    if (mounted) Navigator.pop(context, go == true ? r.$1 : null);
  }

  @override
  Widget build(BuildContext context) => _sheet(context, [
    _title('تجمع جديد', 'اختار اسم وشخصيتك، وتاخذ رقم ورمز تشاركهم'),
    _label('اسم التجمع'),
    TextField(
      controller: nm,
      maxLength: 40,
      decoration: _in('مثلاً: شلة الفيزياء'),
    ),
    _label('شخصيتك'),
    GtCharPicker(
      sel: char,
      onPick: (c) {
        _setChar(c);
        setState(() => char = c);
      },
    ),
    const SizedBox(height: 14),
    FilledButton.icon(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
      ),
      onPressed: busy ? null : _go,
      icon: const Icon(Icons.auto_awesome),
      label: Text(busy ? 'جاي يسوي...' : 'سوّي التجمع'),
    ),
  ]);
}

/// The number and the code to give friends. Pops true for "ادخل التجمع".
class GtCodeSheet extends StatelessWidget {
  final String id, k, n;
  final bool inside;
  const GtCodeSheet({
    super.key,
    required this.id,
    required this.k,
    required this.n,
    this.inside = false,
  });

  @override
  Widget build(BuildContext context) => _sheet(context, [
    _title(n, 'انطي أصدقائك هذا الرقم والرمز حتى يدخلون'),
    Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Text('رقم التجمع', style: TextStyle(color: AppColors.muted)),
          Text(
            gtSpaced(id),
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
              color: AppColors.green,
            ),
          ),
          const SizedBox(height: 8),
          const Text('الرمز السري', style: TextStyle(color: AppColors.muted)),
          const SizedBox(height: 6),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final d in k.split(''))
                  Container(
                    width: 38,
                    height: 46,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.greenLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      d,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: gtShareText(id, k, n)),
              );
              _toast('انتسخ، الصقه لأصدقائك');
            },
            icon: const Icon(Icons.copy),
            label: const Text('نسخ'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF25D366),
            ),
            onPressed: () => openLink(
              context,
              'https://wa.me/?text=${Uri.encodeComponent(gtShareText(id, k, n))}',
            ),
            icon: const AkIcon(Icons.chat_outlined),
            label: const Text('واتساب'),
          ),
        ),
      ],
    ),
    if (!inside) ...[
      const SizedBox(height: 8),
      FilledButton.icon(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
        onPressed: () => Navigator.pop(context, true),
        icon: const Icon(Icons.login),
        label: const Text('ادخل التجمع'),
      ),
    ],
  ]);
}

/// Joining a friend's gathering with its number and code.
class _JoinSheet extends StatefulWidget {
  const _JoinSheet();
  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends State<_JoinSheet> {
  final idC = TextEditingController(), kC = TextEditingController();
  String char = gtChars.first.$1;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _myChar().then((c) => mounted ? setState(() => char = c) : null);
  }

  @override
  void dispose() {
    idC.dispose();
    kC.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (busy) return;
    final id = gtNum(idC.text), k = gtNum(kC.text);
    if (id.length != 6) return _toast('رقم التجمع 6 أرقام');
    if (k.length != 6) return _toast('الرمز السري 6 أرقام');
    setState(() => busy = true);
    final ok = await GtApi.join(id, k, await _myName(), char);
    if (!mounted) return;
    if (!ok) {
      setState(() => busy = false);
      _toast('الرقم أو الرمز غلط، تأكد منهم ويّا صديقك');
      return;
    }
    Navigator.pop(context, id);
  }

  Widget _num(TextEditingController c, String hint, int max) => TextField(
    controller: c,
    maxLength: max,
    keyboardType: TextInputType.number,
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
    style: const TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w900,
      letterSpacing: 4,
    ),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩]'))],
    decoration: _in(hint),
  );

  @override
  Widget build(BuildContext context) => _sheet(context, [
    _title('ادخل تجمع', 'اكتب الرقم والرمز اللي انطاك ياهم صديقك'),
    _label('رقم التجمع'),
    _num(idC, '000000', 6),
    _label('الرمز السري'),
    _num(kC, '••••••', 6),
    _label('شخصيتك'),
    GtCharPicker(
      sel: char,
      onPick: (c) {
        _setChar(c);
        setState(() => char = c);
      },
    ),
    const SizedBox(height: 14),
    FilledButton.icon(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
      ),
      onPressed: busy ? null : _go,
      icon: const Icon(Icons.auto_awesome),
      label: Text(busy ? 'جاي يدخل...' : 'ادخل'),
    ),
  ]);
}

// ============================== the room ==============================

/// For tests: the room's state in place of the database.
typedef GtSample = ({Map meta, Map members, Map? tm, String me});

class GatherRoomPage extends StatefulWidget {
  final String id;
  final GtSample? sample;

  /// Try the website's 3D room (off in tests).
  final bool use3d;
  const GatherRoomPage({
    super.key,
    required this.id,
    this.sample,
    this.use3d = true,
  });
  @override
  State<GatherRoomPage> createState() => _GatherRoomPageState();
}

enum _View { wait, three, flat }

class _GatherRoomPageState extends State<GatherRoomPage>
    with KeepScreenOn<GatherRoomPage>, WidgetsBindingObserver {
  Map meta = {}, members = {};
  Map? tm;
  String me = '', name = 'طالب', char = gtChars.first.$1, myKey = '';
  final seen = <String>{};
  final bubbles = <String, (String, int)>{};
  final rx = <(String, String, int, double)>[];
  final msg = TextEditingController();
  final link = G3dLink();
  Timer? _poll, _beat, _tick, _g3dWait;
  _View view = _View.wait;
  bool loading = true, ready3d = false, gone = false, visible = true;
  int study = 0, lastRx = 0;

  /// My minutes count now; [_halted]: the shared timer the panel ended for me.
  bool _counting = false;
  String? _halted;
  String _lastSeats = '';
  Widget? _g3d;
  final _rnd = math.Random();

  int get now => Points.instance.now();
  List<GtSeat> get seats => gtSeats(members, me, char, now);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.sample == null) {
      OneTimer.watch(this, 'gather', () => _counting, () {
        _halted = '$tm';
        _counting = false;
      });
    }
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) =>
      visible = appOnScreen(s);

  Future<void> _start() async {
    char = await _myChar();
    final s = widget.sample;
    if (s != null) {
      me = s.me;
      meta = s.meta;
      members = s.members;
      tm = s.tm;
      myKey = '${(members[me] as Map?)?['k'] ?? ''}';
      _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
      return _room();
    }
    me = Auth.instance.uid ?? '';
    name = await _myName();
    try {
      final r = await GtApi.poll(widget.id);
      if (r.meta is! Map || r.m is! Map || (r.m as Map)[me] == null) {
        return _out('التجمع انمسح أو انشالت عضويتك', forget: true);
      }
      _apply(r, first: true);
    } catch (_) {
      return _out(
        'ما عندك دخول لهذا التجمع. اطلب الرقم والرمز من صاحبه',
        forget: true,
      );
    }
    myKey = '${(members[me] as Map?)?['k'] ?? ''}';
    final n = '${meta['n'] ?? 'تجمع'}';
    Auth.instance.putAs('gatherMine/$me/${widget.id}', {
      'n': n.length > 40 ? n.substring(0, 40) : n,
      'at': DateTime.now().millisecondsSinceEpoch,
    });
    _beatNow();
    _beat = Timer.periodic(
      const Duration(milliseconds: gtHeart),
      (_) => _beatNow(),
    );
    _poll = Timer.periodic(
      const Duration(milliseconds: 2500),
      (_) => _pollNow(),
    );
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _room();
  }

  /// The website's 3D room when it can run here, else the flat one.
  void _room() {
    if (widget.use3d) {
      _g3d = g3dView(
        src: kIsWeb ? 'g3d_room.html' : _roomUrl,
        link: link,
        onMsg: _on3d,
      );
    }
    if (_g3d != null) {
      _g3dWait = Timer(const Duration(seconds: 25), () {
        if (view == _View.wait && mounted) setState(() => view = _View.flat);
      });
    } else {
      view = _View.flat;
    }
    if (mounted) setState(() => loading = false);
  }

  void _on3d(Map m) {
    if (!mounted || gone) return;
    switch (m['t']) {
      case 'ok':
        _g3dWait?.cancel();
        _lastSeats = '';
        setState(() => view = _View.three);
        _push3d();
      case 'ready':
        setState(() => ready3d = true);
      case 'fail':
        _g3dWait?.cancel();
        setState(() => view = _View.flat);
    }
  }

  void _push3d() {
    if (view != _View.three) return;
    final list = [
      for (final s in seats)
        {
          'uid': s.uid,
          'name': s.name,
          'char': s.char,
          'seat': s.seat,
          'me': s.me,
          'mins': s.mins,
        },
    ];
    final j = jsonEncode(list);
    if (j != _lastSeats) {
      _lastSeats = j;
      link.send({'t': 'members', 'list': list});
    }
    final (a, b) = gtClockText(tm, now);
    link.send({'t': 'clock', 'a': a, 'b': b});
  }

  void _apply(
    ({Object? meta, Object? m, Object? tm, Object? ch, Object? rx}) r, {
    bool first = false,
  }) {
    meta = r.meta is Map ? r.meta as Map : meta;
    members = r.m is Map ? r.m as Map : {};
    tm = r.tm is Map ? r.tm as Map : null;
    final t = DateTime.now().millisecondsSinceEpoch;
    if (r.ch is Map) {
      final ch = r.ch as Map;
      for (final k in ch.keys.map((k) => '$k').toList()..sort()) {
        final v = ch[k];
        if (!seen.add(k) || v is! Map) continue;
        final at = v['at'] is num ? (v['at'] as num).toInt() : 0;
        if (t - at < 60000 && v['u'] != me) _bubble('${v['u']}', '${v['t']}');
      }
    }
    if (r.rx is Map) {
      final x = r.rx as Map;
      for (final k in x.keys.map((k) => '$k')) {
        final v = x[k];
        if (!seen.add('rx$k') || v is! Map) continue;
        final at = v['at'] is num ? (v['at'] as num).toInt() : 0;
        if (t - at <= 15000 && v['u'] != me) _float('${v['u']}', '${v['e']}');
      }
    }
  }

  Future<void> _pollNow() async {
    if (gone) return;
    try {
      final r = await GtApi.poll(widget.id);
      if (gone || !mounted) return;
      if (r.meta is! Map) return _out('صاحب التجمع مسحه');
      if (r.m is! Map || (r.m as Map)[me] == null) {
        return _out('انشالت عضويتك من التجمع');
      }
      setState(() => _apply(r));
      _push3d();
    } catch (_) {}
  }

  void _beatNow() {
    if (gone) return;
    GtApi.beat(widget.id, name, char, gtMySeat(members, me, now));
  }

  void _bubble(String u, String t) {
    bubbles[u] = (
      t.length > 80 ? t.substring(0, 80) : t,
      DateTime.now().millisecondsSinceEpoch,
    );
    link.send({'t': 'bubble', 'u': u, 'text': t});
  }

  void _float(String u, String e) {
    if (!gtRx.containsKey(e)) return;
    rx.add((
      u,
      e,
      DateTime.now().millisecondsSinceEpoch,
      (_rnd.nextDouble() - .5) * 30,
    ));
    link.send({'t': 'rx', 'u': u, 'e': e});
  }

  void _onTick() {
    if (gone || !mounted) return;
    final on = gtTimerOn(tm, now);
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    // not beside another timer, nor after the panel ended this one
    _counting = OneTimer.counts(
      'gather',
      on && visible && current && _halted != '$tm',
      _counting,
    );
    if (_counting) {
      study++;
    } else {
      _pay();
    }
    _push3d();
    setState(() {});
  }

  Future<void> _pay() async {
    if (study < 60 || widget.sample != null) return;
    final min = study ~/ 60;
    study -= min * 60;
    final m = members[me] is Map ? members[me] as Map : const {};
    final cm = await GtApi.pay(
      widget.id,
      min,
      m['mins'] is num ? (m['mins'] as num).toInt() : 0,
    );
    if (cm > 0) _toast('+$cm نقطة على $cm دقيقة دراسة بالتجمع');
  }

  void _out(String t, {bool forget = false}) {
    if (gone) return;
    _toast(t);
    if (forget) GtApi.forget(widget.id);
    _leave();
    if (mounted) Navigator.maybePop(context);
  }

  void _leave() {
    if (gone) return;
    _pay();
    gone = true;
    _poll?.cancel();
    _beat?.cancel();
    _tick?.cancel();
    _g3dWait?.cancel();
    if (widget.sample == null && me.isNotEmpty && !loading) {
      GtApi.beat(widget.id, name, char, gtMySeat(members, me, now), gone: true);
    }
  }

  @override
  void dispose() {
    OneTimer.forget(this);
    _leave();
    WidgetsBinding.instance.removeObserver(this);
    msg.dispose();
    super.dispose();
  }

  void _send() {
    var t = msg.text.trim();
    if (t.isEmpty) return;
    if (t.length > 300) t = t.substring(0, 300);
    t = filterBadWords(t).clean;
    msg.clear();
    _bubble(me, t);
    setState(() {});
    if (widget.sample != null) return;
    GtApi.send(widget.id, name, t).then((ok) {
      if (!ok) _toast('ما انرسلت');
    });
  }

  void _react(String e) {
    final t = DateTime.now().millisecondsSinceEpoch;
    if (t - lastRx < 700) return;
    lastRx = t;
    _float(me, e);
    setState(() {});
    if (widget.sample == null) GtApi.react(widget.id, e);
  }

  Future<void> _timerSheet() async {
    final on = gtTimerOn(tm, now);
    final min = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.bg,
      builder: (c) => _sheet(c, [
        _title(
          'المؤقت المشترك',
          'يشتغل للكل بنفس الوكت، ويطلع على ساعة الغرفة',
        ),
        if (on) ...[
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(c, 0),
            icon: const AkIcon(Icons.stop),
            label: const Text('وقّف المؤقت'),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            for (final m in [25, 45, 60, 90])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Material(
                    color: AppColors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.border),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.pop(c, m),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Column(
                          children: [
                            Text(
                              '$m',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: AppColors.green,
                              ),
                            ),
                            const Text(
                              'دقيقة',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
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
      ]),
    );
    if (min == null || !mounted) return;
    if (widget.sample != null) {
      final t = DateTime.now().millisecondsSinceEpoch;
      setState(
        () => tm = min > 0
            ? {
                'end': t + min * 60000,
                'dur': min * 60000,
                'by': me,
                'run': true,
              }
            : {'end': t, 'dur': 1500000, 'by': me, 'run': false},
      );
      return;
    }
    final ok = await GtApi.timer(widget.id, name, min, tm);
    if (!ok) return _toast('ما صار، حاول مرة ثانية');
    _bubble(
      me,
      min > 0 ? '⏱ شغّلت المؤقت $min دقيقة، يلا نركز' : '⏹ وقّفت المؤقت',
    );
    _pollNow();
  }

  void _share() {
    final n = '${meta['n'] ?? 'تجمع'}';
    if (myKey.isEmpty) return _toast('رقم التجمع ${widget.id}');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      builder: (_) => GtCodeSheet(id: widget.id, k: myKey, n: n, inside: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = seats;
    final (clockA, clockB) = gtClockText(tm, now);
    return Scaffold(
      backgroundColor: const Color(0xFF1A1430),
      resizeToAvoidBottomInset: true,
      body: loading
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : Stack(
              children: [
                Positioned.fill(
                  child: view == _View.flat
                      ? GtFlatRoom(
                          seats: list,
                          bubbles: bubbles,
                          rx: rx,
                          clock: (clockA, clockB),
                        )
                      : (_g3d ?? const SizedBox()),
                ),
                if (view == _View.wait || (view == _View.three && !ready3d))
                  const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Colors.white),
                        SizedBox(height: 10),
                        Text(
                          'جاي يجهز الغرفة...',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                SafeArea(
                  child: Column(
                    children: [_top(list.length), const Spacer(), _bottom()],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _glass({required Widget child, EdgeInsets? padding}) => Container(
    padding: padding ?? const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xB3140E28),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Colors.white24),
    ),
    child: child,
  );

  Widget _top(int n) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
    child: _glass(
      child: Row(
        children: [
          IconButton(
            tooltip: 'اطلع',
            color: Colors.white,
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.logout),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${meta['n'] ?? 'تجمع'}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  '# ${gtSpaced(widget.id)} · $n ${n == 1 ? 'داخل' : 'داخلين'}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: _share,
            icon: const AkIcon(Icons.share_outlined, size: 18),
            label: const Text('شارك'),
          ),
        ],
      ),
    ),
  );

  Widget _bottom() => Padding(
    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _glass(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final e in gtRx.entries)
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _react(e.key),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(e.value, style: const TextStyle(fontSize: 22)),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _glass(
          child: Row(
            children: [
              IconButton(
                tooltip: 'المؤقت',
                color: Colors.white,
                onPressed: _timerSheet,
                icon: const AkIcon(Icons.timer_outlined),
              ),
              Expanded(
                child: TextField(
                  controller: msg,
                  maxLength: 300,
                  style: const TextStyle(color: Colors.white),
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(
                    hintText: 'اكتب لأصدقائك...',
                    hintStyle: TextStyle(color: Colors.white54),
                    counterText: '',
                    border: InputBorder.none,
                    isDense: true,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'إرسال',
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.green,
                  foregroundColor: Colors.white,
                ),
                onPressed: _send,
                icon: const AkIcon(Icons.send),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The room drawn flat: a cosy corner with a window, the wall clock, a low
/// table and six seats; each student is their character's picture with
/// the name, chat bubbles and reactions over the head.
class GtFlatRoom extends StatefulWidget {
  final List<GtSeat> seats;
  final Map<String, (String, int)> bubbles;
  final List<(String, String, int, double)> rx;
  final (String, String) clock;
  const GtFlatRoom({
    super.key,
    required this.seats,
    required this.bubbles,
    required this.rx,
    required this.clock,
  });
  @override
  State<GtFlatRoom> createState() => _GtFlatRoomState();
}

class _GtFlatRoomState extends State<GtFlatRoom>
    with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  )..repeat();

  /// Where each seat is (fractions of the room): two on the sofa, two
  /// armchairs, two chairs in front of the table.
  static const _pos = [
    Offset(.38, .42),
    Offset(.62, .42),
    Offset(.16, .58),
    Offset(.84, .58),
    Offset(.36, .76),
    Offset(.64, .76),
  ];

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  bool get _night {
    final h = DateTime.now().hour + DateTime.now().minute / 60;
    return h < 5.5 || h > 18.5;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight, night = _night;
      final r = math.min(34.0, w / 11);
      return AnimatedBuilder(
        animation: a,
        builder: (context, _) {
          final t = DateTime.now().millisecondsSinceEpoch;
          widget.rx.removeWhere((x) => t - x.$3 > 2200);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _RoomPainter(night, a.value)),
              ),
              Positioned(
                top: h * .13,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2B2140),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFB98B5E),
                        width: 3,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          widget.clock.$1,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            color: Color(0xFFFFE1A8),
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          widget.clock.$2,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              for (final s in widget.seats)
                ..._person(s, _pos[s.seat % 6], w, h, r, t),
            ],
          );
        },
      );
    },
  );

  List<Widget> _person(
    GtSeat s,
    Offset p,
    double w,
    double h,
    double r,
    int t,
  ) {
    final x = p.dx * w,
        y = p.dy * h + math.sin((a.value + s.seat * .17) * math.pi * 2) * 1.5;
    final b = widget.bubbles[s.uid];
    return [
      Positioned(
        left: x - r,
        top: y - r,
        width: r * 2,
        height: r * 2,
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: s.me ? AppColors.green : Colors.white,
              width: 3,
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: ClipOval(child: NetImage(gtPic(s.char), fit: BoxFit.cover)),
        ),
      ),
      Positioned(
        left: x - 60,
        width: 120,
        top: y + r + 2,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(
              color: s.me ? AppColors.green : const Color(0x9E140E28),
              borderRadius: BorderRadius.circular(99),
            ),
            child: FullText(
              s.name.split(' ').first,
              maxLines: 1,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
      if (b != null && t - b.$2 < 6500)
        Positioned(
          left: x - 105,
          width: 210,
          bottom: (MediaQuery.sizeOf(context).height - y) + r + 4,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(14),
                  topRight: Radius.circular(14),
                  bottomRight: Radius.circular(14),
                  bottomLeft: Radius.circular(4),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Text(
                b.$1,
                style: const TextStyle(
                  color: Color(0xFF2A2040),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      for (final f in widget.rx.where((f) => f.$1 == s.uid))
        () {
          final k = ((t - f.$3) / 2200).clamp(0.0, 1.0);
          return Positioned(
            left: x + f.$4 - 20,
            top: y - r - 34 - k * 90,
            child: Opacity(
              opacity: 1 - k,
              child: Transform.scale(
                scale: .7 + k * .5,
                child: Text(gtRx[f.$2]!, style: const TextStyle(fontSize: 26)),
              ),
            ),
          );
        }(),
    ];
  }
}

class _RoomPainter extends CustomPainter {
  final bool night;
  final double t;
  _RoomPainter(this.night, this.t);

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    // the wall
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: night
              ? const [Color(0xFF2A2046), Color(0xFF0F0B1C)]
              : const [Color(0xFFFFD9C2), Color(0xFFF3B9A8)],
        ).createShader(Offset.zero & s),
    );
    // the window with the city outside
    final win = Rect.fromLTWH(w * .04, h * .09, w * .3, h * .16);
    c.drawRRect(
      RRect.fromRectAndRadius(win, const Radius.circular(8)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: night
              ? const [Color(0xFF151033), Color(0xFF3A2C63)]
              : const [Color(0xFFFFB98A), Color(0xFFFFE3B3)],
        ).createShader(win),
    );
    final city = Paint()
      ..color = night ? const Color(0xFF0C0920) : const Color(0xFFB9776A);
    final rnd = math.Random(7);
    for (var x = win.left; x < win.right - 4; x += win.width / 7) {
      final bh = win.height * (.25 + rnd.nextDouble() * .4);
      c.drawRect(Rect.fromLTWH(x, win.bottom - bh, win.width / 8, bh), city);
    }
    if (night) {
      final star = Paint()..color = Colors.white;
      for (var i = 0; i < 10; i++) {
        final tw = .5 + .5 * math.sin((t + i * .13) * math.pi * 2);
        c.drawCircle(
          Offset(
            win.left + rnd.nextDouble() * win.width,
            win.top + rnd.nextDouble() * win.height * .4,
          ),
          .6 + tw,
          star..color = Colors.white.withValues(alpha: .4 + tw * .6),
        );
      }
    }
    c.drawRRect(
      RRect.fromRectAndRadius(win, const Radius.circular(8)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = const Color(0xFF8A5A3B),
    );
    // string lights along the top
    for (var i = 0; i < 14; i++) {
      final x = w * (i + .5) / 14,
          y = h * .045 + math.sin(i / 13 * math.pi) * 10;
      final on = .55 + .45 * math.sin((t * 2 + i * .21) * math.pi * 2);
      c.drawCircle(
        Offset(x, y),
        4,
        Paint()
          ..color = const Color(0xFFFFD27A).withValues(alpha: night ? on : .7)
          ..maskFilter = night
              ? const MaskFilter.blur(BlurStyle.normal, 3)
              : null,
      );
    }
    // the shelf with books on the other side
    final shelf = Rect.fromLTWH(w * .66, h * .12, w * .26, h * .02);
    c.drawRect(shelf, Paint()..color = const Color(0xFF8A5A3B));
    const books = [
      Color(0xFFF27A9E),
      Color(0xFF7BC96F),
      Color(0xFFF6D55C),
      Color(0xFFB58BE0),
      Color(0xFF6CB4EE),
      Color(0xFFF29B6C),
    ];
    for (var i = 0; i < 6; i++) {
      c.drawRect(
        Rect.fromLTWH(
          shelf.left + 6 + i * shelf.width / 7,
          shelf.top - h * .05,
          shelf.width / 9,
          h * .05,
        ),
        Paint()..color = books[i],
      );
    }
    // the floor and the rug
    final floor = Rect.fromLTWH(0, h * .5, w, h * .5);
    c.drawRect(
      floor,
      Paint()
        ..color = night ? const Color(0xFF3A2A35) : const Color(0xFFC98E6B),
    );
    c.drawOval(
      Rect.fromCenter(
        center: Offset(w * .5, h * .62),
        width: w * .9,
        height: h * .32,
      ),
      Paint()
        ..color = night ? const Color(0xFF5A3E66) : const Color(0xFFE7B7A0),
    );
    // the sofa behind, the armchairs at the sides
    final sofa = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * .22, h * .38, w * .56, h * .1),
      const Radius.circular(18),
    );
    c.drawRRect(
      sofa,
      Paint()
        ..color = night ? const Color(0xFF6B4C8A) : const Color(0xFF8FB8A8),
    );
    for (final cx in [w * .16, w * .84]) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, h * .6),
            width: w * .2,
            height: h * .1,
          ),
          const Radius.circular(16),
        ),
        Paint()
          ..color = night ? const Color(0xFF7A4E5E) : const Color(0xFFE59A7A),
      );
    }
    // the low table with a lamp and books
    final table = Rect.fromCenter(
      center: Offset(w * .5, h * .6),
      width: w * .42,
      height: h * .09,
    );
    c.drawOval(
      table.shift(const Offset(0, 8)),
      Paint()..color = Colors.black26,
    );
    c.drawOval(table, Paint()..color = const Color(0xFF9C6B47));
    c.drawCircle(
      Offset(w * .5, h * .58),
      night ? 26 : 14,
      Paint()
        ..color = const Color(0xFFFFD27A).withValues(alpha: night ? .35 : .5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    c.drawCircle(
      Offset(w * .5, h * .58),
      6,
      Paint()..color = const Color(0xFFFFE6A8),
    );
    // two wooden chairs in front of the table
    for (final cx in [w * .36, w * .64]) {
      final seat = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, h * .8),
          width: w * .16,
          height: h * .05,
        ),
        const Radius.circular(8),
      );
      c.drawRRect(
        seat.shift(const Offset(0, 6)),
        Paint()..color = Colors.black26,
      );
      c.drawRRect(seat, Paint()..color = const Color(0xFF7A4A30));
    }
    // a plant in the corner
    final pot = Rect.fromLTWH(w * .04, h * .86, w * .08, h * .06);
    c.drawRect(pot, Paint()..color = const Color(0xFFB7643F));
    final leaf = Paint()..color = const Color(0xFF4E9A5B);
    for (var i = -2; i <= 2; i++) {
      c.drawOval(
        Rect.fromCenter(
          center: Offset(
            pot.center.dx + i * 7,
            pot.top - 14 - (2 - i.abs()) * 6,
          ),
          width: 12,
          height: 30,
        ),
        leaf,
      );
    }
  }

  @override
  bool shouldRepaint(_RoomPainter o) => o.night != night || o.t != t;
}
