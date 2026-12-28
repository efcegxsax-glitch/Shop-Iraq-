import 'board_page.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/timetable.dart';
import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/mistakes.dart';
import '../data/nutrition.dart';
import '../data/money.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'voice_page.dart';

// المعلم الذكي: the same tutor server as the website (the Worker, or the
// address in siteConfig/tutorUrl). A question (text or a photo) goes with
// the last 20 messages and a short report of the student's studying; the
// answer streams back as server-sent events: data: {"t": "..."} …
// data: {"done": true, "stop": "..."}. The chat is kept on the phone under
// the same key as the website (isp_tutor_<uid>), the last 40 messages.
// The surprise quiz (mode "quiz") works the same; its points stay a website
// thing for now.

const _keep = 40, _sendLast = 20;
const _letters = ['أ', 'ب', 'ج', 'د', 'هـ'];
const tutorSubjects = [
  'الإسلامية',
  'العربي',
  'الإنكليزي',
  'الرياضيات',
  'الفيزياء',
  'الكيمياء',
  'الأحياء',
  'التاريخ',
  'الجغرافية',
  'الاقتصاد',
];

String _pad(int n) => n.toString().padLeft(2, '0');
String _day(DateTime d) => '${d.year}-${_pad(d.month)}-${_pad(d.day)}';

/// Reads the server's stream: complete "data: {...}" events, in order.
/// Returns what is left over (an event not finished yet).
String readEvents(String buf, void Function(Map ev) onEvent) {
  int cut;
  while ((cut = buf.indexOf('\n\n')) >= 0) {
    final line = buf.substring(0, cut).trim();
    buf = buf.substring(cut + 2);
    if (!line.startsWith('data:')) continue;
    try {
      final ev = jsonDecode(line.substring(5));
      if (ev is Map) onEvent(ev);
    } catch (_) {}
  }
  return buf;
}

String tutorError(int? status, String code) => status == 401
    ? 'انتهت جلستك، سجّل دخول مرة ثانية.'
    : status == 429 || code == 'slow_down'
    ? 'على كيفك، سألت هواية بدقيقة وحدة. انتظر شوية وارجع اسأل.'
    : code == 'busy'
    ? 'المعلم مشغول هسه، حاول بعد دقيقة.'
    : code == 'key'
    ? 'المعلم بعده ما مضبوط، بلّغ الإدارة.'
    : 'صار خلل، حاول مرة ثانية. (${code.isNotEmpty ? code : status ?? 'net'})';

class _TutorErr implements Exception {
  final int? status;
  final String code;
  _TutorErr(this.status, [this.code = '']);
}

class TutorPage extends StatefulWidget {
  /// A question ready to send (from the mistakes notebook), and its photo.
  final String initialText;
  final ({String type, String data, String thumb})? initialImage;
  const TutorPage({
    super.key,
    this.initialText = '',
    this.initialImage,
    @visibleForTesting this.seed,
  });

  /// Tests and screenshots: these messages, and nothing is loaded or sent.
  final List<Map<String, dynamic>>? seed;

  @override
  State<TutorPage> createState() => _TutorPageState();
}

class _TutorPageState extends State<TutorPage> {
  List<Map<String, dynamic>> msgs = [];
  bool busy = false, ready = false, off = false, picking = false;
  String url = '';
  ({String type, String data, String thumb})? img;
  http.Client? _live;
  bool _stop = false;
  final input = TextEditingController();
  final topic = TextEditingController();
  final scroll = ScrollController();
  String get _key => 'isp_tutor_${Auth.instance.uid ?? 'guest'}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _live?.close();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.seed != null) {
      msgs = [for (final m in widget.seed!) Map<String, dynamic>.from(m)];
      url = 'seed';
      setState(() => ready = true);
      _toEnd();
      return;
    }
    final p = await SharedPreferences.getInstance();
    try {
      final l = jsonDecode(p.getString(_key) ?? '[]');
      if (l is List) {
        msgs = [
          for (final m in l)
            if (m is Map) Map<String, dynamic>.from(m),
        ];
        if (msgs.length > _keep) msgs = msgs.sublist(msgs.length - _keep);
      }
    } catch (_) {}
    url = await Auth.instance.tutorUrl();
    off = url.isEmpty;
    if (widget.initialText.isNotEmpty) input.text = widget.initialText;
    img ??= widget.initialImage;
    if (mounted) setState(() => ready = true);
    _toEnd();
  }

  Future<void> _save() async {
    if (widget.seed != null) return;
    final list = msgs.where((m) => m['pending'] != true).toList();
    final keep = list.length > _keep ? list.sublist(list.length - _keep) : list;
    final p = await SharedPreferences.getInstance();
    try {
      await p.setString(_key, jsonEncode(keep));
    } catch (_) {
      // too big: drop the thumbnails
      await p.setString(
        _key,
        jsonEncode([
          for (final m in keep) {...m}..remove('thumb'),
        ]),
      );
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (msgs.isEmpty && !picking) return;
    if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
  });

  // ------------------------------------------------ asking
  bool _needLogin() {
    if (Auth.instance.signedIn) return false;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('سجّل دخولك حتى تسأل المعلم')));
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const LoginPage()));
    return true;
  }

  Future<void> _send([String? preset]) async {
    if (busy) {
      _stop = true;
      _live?.close();
      return;
    }
    final text = (preset ?? input.text).trim();
    if (text.isEmpty && img == null) return;
    if (_needLogin()) return;
    final photo = img;
    msgs.add({
      'role': 'user',
      'content': text.isEmpty
          ? 'حل هذا السؤال'
          : (text.length > 4000 ? text.substring(0, 4000) : text),
      if (photo != null && photo.thumb.isNotEmpty) 'thumb': photo.thumb,
    });
    final ans = <String, dynamic>{
      'role': 'assistant',
      'content': '',
      'pending': true,
    };
    msgs.add(ans);
    final history = [
      for (final m in msgs.sublist(0, msgs.length - 1))
        if (m['error'] == null &&
            '${m['content'] ?? ''}'.isNotEmpty &&
            m['pending'] != true)
          {'role': m['role'], 'content': m['content']},
    ];
    final last = history.length > _sendLast
        ? history.sublist(history.length - _sendLast)
        : history;
    setState(() {
      img = null;
      busy = true;
      picking = false;
      input.clear();
    });
    _toEnd();
    var stop = '';
    _stop = false;
    final client = _live = http.Client();
    try {
      final ctx = await tutorContext();
      final token = await Auth.instance.token();
      if (token == null) throw _TutorErr(401);
      final req = http.Request('POST', Uri.parse(url))
        ..headers.addAll({
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        })
        ..body = jsonEncode({
          'messages': last,
          if (photo != null) 'image': {'type': photo.type, 'data': photo.data},
          'context': ctx,
        });
      final res = await client.send(req);
      if (res.statusCode != 200) throw _TutorErr(res.statusCode);
      var buf = '';
      var shown = DateTime.now();
      await for (final chunk in res.stream.transform(utf8.decoder)) {
        buf = readEvents(buf + chunk, (ev) {
          if (ev['t'] is String) ans['content'] = '${ans['content']}${ev['t']}';
          if (ev['error'] != null) throw _TutorErr(null, '${ev['error']}');
          if (ev['done'] == true) stop = '${ev['stop'] ?? ''}';
        });
        // redraw at most ~12 times a second
        if (DateTime.now().difference(shown).inMilliseconds > 80 && mounted) {
          shown = DateTime.now();
          setState(() {});
          _toEnd();
        }
      }
      if (stop == 'refusal') {
        ans['error'] = 'ما أكدر أجاوب على هذا السؤال. جرّب تسأله بطريقة ثانية.';
      } else if ('${ans['content']}'.isEmpty) {
        ans['error'] = 'ما وصل جواب، حاول مرة ثانية.';
      } else if (stop == 'max_tokens') {
        ans['content'] =
            '${ans['content']}\n\n(الجواب طويل وانقطع، اكتب "كمّل" حتى أكمله)';
      }
    } on _TutorErr catch (e) {
      ans['error'] = tutorError(e.status, e.code);
    } catch (_) {
      // closed by the stop button, or no internet
      if ('${ans['content']}'.isEmpty) {
        ans['error'] = _stop ? 'وكفت الجواب.' : 'ماكو نت، تأكد من الاتصال.';
      }
    }
    client.close();
    _live = null;
    ans.remove('pending');
    if (!mounted) return;
    setState(() => busy = false);
    await _save();
    _toEnd();
  }

  Future<void> _pickImage(ImageSource src) async {
    try {
      final f = await ImagePicker().pickImage(
        source: src,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 82,
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      final type = (f.mimeType ?? 'image/jpeg').startsWith('image/')
          ? (f.mimeType ?? 'image/jpeg')
          : 'image/jpeg';
      // a small copy (220 px) for the chat history, as on the website
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 220);
      final frame = await codec.getNextFrame();
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      final thumb = png == null
          ? ''
          : 'data:image/png;base64,${base64Encode(png.buffer.asUint8List())}';
      setState(
        () => img = (type: type, data: base64Encode(bytes), thumb: thumb),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('ما كدرت أقرا الصورة')));
      }
    }
  }

  Future<void> _photoMenu() async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const AkIcon(Icons.photo_camera_outlined),
              title: const Text('صوّر السؤال'),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('اختار صورة'),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (src != null) await _pickImage(src);
  }

  // ------------------------------------------------ quiz
  Future<void> _quiz(String subject) async {
    if (busy || _needLogin()) return;
    final t = topic.text.trim();
    msgs.add({
      'role': 'user',
      'content': 'اختبرني بـ$subject${t.isNotEmpty ? ' عن $t' : ''}',
    });
    final m = <String, dynamic>{
      'role': 'assistant',
      'content': '',
      'pending': true,
    };
    msgs.add(m);
    setState(() {
      busy = true;
      picking = false;
    });
    _toEnd();
    try {
      final token = await Auth.instance.token();
      if (token == null) throw _TutorErr(401);
      final r = await http.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'mode': 'quiz',
          'subject': subject,
          'topic': t,
          'context': await tutorContext(),
        }),
      );
      Map? data;
      try {
        data = jsonDecode(utf8.decode(r.bodyBytes)) as Map?;
      } catch (_) {}
      if (r.statusCode != 200 || data == null) {
        throw _TutorErr(r.statusCode, '${data?['error'] ?? ''}');
      }
      final qs = data['questions'];
      if (qs is! List || qs.isEmpty) throw Exception('quiz');
      m['quiz'] = {
        's': subject,
        'title': '${data['title'] ?? 'اختبار مفاجئ'}',
        'qs': qs,
        'picks': List<int?>.filled(qs.length, null),
      };
      m['content'] =
          'اختبار مفاجئ بـ$subject (${qs.length} أسئلة)، بعده ما مخلص.';
    } on _TutorErr catch (e) {
      m['error'] = tutorError(e.status, e.code);
    } catch (_) {
      m['error'] = 'ما كدرت أسوي الاختبار، حاول مرة ثانية.';
    }
    m.remove('pending');
    topic.clear();
    if (!mounted) return;
    setState(() => busy = false);
    await _save();
    _toEnd();
  }

  void _answer(Map m, int k, int j) {
    final q = m['quiz'] as Map;
    final picks = q['picks'] as List;
    if (picks[k] != null) return;
    picks[k] = j;
    // a wrong answer goes to the mistakes notebook, as on the website
    final x = (q['qs'] as List)[k] as Map;
    if (x['answer'] is num && j != (x['answer'] as num).toInt()) {
      Mistakes.instance.add({
        'src': 'quiz',
        's': q['s'],
        'q': x['q'],
        'ch': x['choices'],
        'a': (x['answer'] as num).toInt(),
        'why': x['why'],
        'pick': j,
      });
    }
    if (!picks.contains(null)) {
      final qs = q['qs'] as List;
      final n = qs.length;
      var right = 0;
      final wrong = <String>[];
      for (var i = 0; i < n; i++) {
        final x = qs[i] as Map,
            p = picks[i] as int,
            a = (x['answer'] as num).toInt();
        if (p == a) {
          right++;
        } else {
          final ch = (x['choices'] as List).map((e) => '$e').toList();
          String cut(String s, int l) => s.length > l ? s.substring(0, l) : s;
          wrong.add(
            '- ${cut('${x['q']}', 160)} (جاوب ${_letters[p]}) ${cut(ch[p], 60)}، والصح ${_letters[a]}) ${cut(ch[a], 60)}',
          );
        }
      }
      // the result as text, so the tutor knows it in the rest of the chat
      m['content'] =
          'نتيجة الاختبار المفاجئ بـ${q['s']}: $right من $n.${wrong.isEmpty ? '' : '\nالأسئلة اللي غلط بيها:\n${wrong.join('\n')}'}';
      _logQuiz(q['s'], right, n);
    }
    setState(() {});
    _save();
  }

  Future<void> _logQuiz(Object? s, int r, int n) async {
    final p = await SharedPreferences.getInstance();
    final k = 'isp_tutor_quiz_${Auth.instance.uid}';
    List log = [];
    try {
      log = jsonDecode(p.getString(k) ?? '[]') as List;
    } catch (_) {}
    log.add({
      's': s,
      'r': r,
      'n': n,
      't': DateTime.now().millisecondsSinceEpoch,
    });
    await p.setString(
      k,
      jsonEncode(log.length > 30 ? log.sublist(log.length - 30) : log),
    );
  }

  // ------------------------------------------------ UI
  static const _gold = Color(0xFFE9C987);

  void _newChat() {
    setState(() => msgs = []);
    _save();
  }

  void _openQuiz() {
    if (!_needLogin()) setState(() => picking = !picking);
    _toEnd();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: Column(
      children: [
        _top(),
        Expanded(
          child: !ready
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.green),
                )
              : off
              ? const EmptyState(
                  icon: Icons.auto_awesome,
                  text: 'المعلم الذكي بعده ما مفعّل. راح يشتغل قريباً إن شاء الله.',
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: ListView(
                      controller: scroll,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                      children: [
                        if (msgs.isEmpty) _hello(),
                        for (final m in msgs) _bubble(m),
                        if (picking) _picker(),
                      ],
                    ),
                  ),
                ),
        ),
        if (ready && !off) _composer(),
      ],
    ),
  );

  // Dark top: the tutor's glowing orb, its name and what it is doing.
  Widget _top() {
    final canPop = Navigator.of(context).canPop();
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF0F3523), AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
        boxShadow: [
          BoxShadow(
            color: Color(0x261C5B3A),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
          child: Row(
            children: [
              if (canPop) ...[
                _glass(
                  Icons.arrow_back_rounded,
                  'رجوع',
                  () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: 10),
              ],
              _Orb(size: 46, live: busy),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FullText(
                      'المعلم الذكي',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: busy ? _gold : const Color(0xFF5BD68A),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            busy
                                ? 'يكتب جوابك…'
                                : off
                                ? 'بعده ما مفعّل'
                                : 'جاهز يساعدك بأي مادة',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .75),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!off && ready)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: msgs.isNotEmpty ? 8 : 0,
                  ),
                  child: _glass(
                    Icons.call_rounded,
                    'مكالمة صوتية ويا $voiceTeacher',
                    () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const VoicePage()),
                    ),
                  ),
                ),
              if (msgs.isNotEmpty)
                _glass(
                  Icons.add_comment_outlined,
                  'محادثة جديدة',
                  busy ? null : _newChat,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _glass(IconData ic, String tip, VoidCallback? onTap) => Material(
    color: Colors.white.withValues(alpha: .12),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    child: IconButton(
      tooltip: tip,
      onPressed: onTap,
      icon: AkIcon(ic, color: onTap == null ? Colors.white38 : Colors.white),
    ),
  );

  Widget _hello() => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: _Orb(size: 92, live: true)),
        const SizedBox(height: 14),
        const Text(
          'هلا بيك، شنو نذاكر اليوم؟',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 6),
        const Text(
          'اسألني بأي مادة، أو صوّر السؤال وأحله وياك خطوة بخطوة.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, height: 1.6),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (c, box) {
            final w = (box.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final s in [
                  (
                    Icons.menu_book_rounded,
                    'اشرحلي درس',
                    'أي درس، بطريقة سهلة',
                    AppColors.green,
                    () {
                      input.text = 'اشرحلي ';
                      input.selection = TextSelection.collapsed(
                        offset: input.text.length,
                      );
                      setState(() {});
                    },
                  ),
                  (
                    Icons.photo_camera_rounded,
                    'حل سؤال بالصورة',
                    'صوّره وأحله وياك',
                    AppColors.copper,
                    _photoMenu,
                  ),
                  (
                    Icons.quiz_rounded,
                    'اختبار مفاجئ',
                    '5 أسئلة تختبرك',
                    const Color(0xFF1C8FC7),
                    _openQuiz,
                  ),
                  (
                    Icons.insights_rounded,
                    'شلون دراستي؟',
                    'أحاسبك بصراحة',
                    const Color(0xFFB8913F),
                    () => _send(
                      'شلون دراستي هالفترة؟ حاسبني بصراحة وگلي شنو لازم أسوي.',
                    ),
                  ),
                ])
                  SizedBox(
                    width: w,
                    child: _starter(s.$1, s.$2, s.$3, s.$4, s.$5),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        const VoiceCallCard(),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.greenLight.withValues(alpha: .6),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                color: AppColors.green,
                size: 18,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'المعلم يعرف دراستك وامتحاناتك القريبة حتى يساعدك صح، ومحادثتك تبقى على موبايلك.',
                  style: TextStyle(
                    color: AppColors.green,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _starter(
    IconData i,
    String l,
    String sub,
    Color c,
    VoidCallback onTap,
  ) => Material(
    color: AppColors.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: c.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: AkIcon(i, color: c, size: 22),
            ),
            const SizedBox(height: 10),
            FullText(
              l,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 14,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 2),
            FullText(
              sub,
              style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
            ),
          ],
        ),
      ),
    ),
  );

  /// The student's turn that [m] answers (text, and a photo when it was one).
  ({String q, ({String type, String data})? image})? _askedBefore(Map m) {
    final i = msgs.indexOf(m as Map<String, dynamic>);
    for (var k = i - 1; k >= 0; k--) {
      final u = msgs[k];
      if (u['role'] != 'user') continue;
      final q = '${u['content'] ?? ''}'.trim();
      final th = '${u['thumb'] ?? ''}';
      final mt = RegExp(r'^data:(image/(?:jpeg|png|webp));base64,(.+)$')
          .firstMatch(th);
      final img = mt == null ? null : (type: mt.group(1)!, data: mt.group(2)!);
      if (q.isEmpty && img == null) return null;
      return (q: q, image: img);
    }
    return null;
  }

  void _board(Map m) {
    final a = _askedBefore(m);
    if (a == null || _needLogin()) return;
    BoardPage.open(context, q: a.q, image: a.image);
  }

  Widget _bubble(Map m) {
    final me = m['role'] == 'user';
    final err = m['error'] as String?;
    final content = '${m['content'] ?? ''}';
    final thumb = m['thumb'] as String?;
    final last = identical(m, msgs.last);
    if (me) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: min(MediaQuery.of(context).size.width * .8, 520),
          ),
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [AppColors.green, AppColors.greenDark],
            ),
            borderRadius: BorderRadiusDirectional.only(
              topStart: Radius.circular(6),
              topEnd: Radius.circular(20),
              bottomStart: Radius.circular(20),
              bottomEnd: Radius.circular(20),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (thumb != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: NetImage(thumb, fit: BoxFit.contain),
                    ),
                  ),
                ),
              SelectableText(
                content,
                style: const TextStyle(color: Colors.white, height: 1.6),
              ),
            ],
          ),
        ),
      );
    }
    final quiz = m['quiz'] is Map;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const _Orb(size: 24, live: false),
              const SizedBox(width: 6),
              const Text(
                'المعلم',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 12.5,
                  color: AppColors.green,
                ),
              ),
              if (quiz) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.copperLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'اختبار مفاجئ',
                    style: TextStyle(
                      color: AppColors.copper,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: const BorderRadiusDirectional.only(
                topStart: Radius.circular(6),
                topEnd: Radius.circular(22),
                bottomStart: Radius.circular(22),
                bottomEnd: Radius.circular(22),
              ),
              border: Border.all(
                color: err != null
                    ? AppColors.red.withValues(alpha: .3)
                    : AppColors.border,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A2A2622),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Container(
              decoration: const BoxDecoration(
                border: BorderDirectional(
                  start: BorderSide(color: _gold, width: 3),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (quiz)
                    _quizView(m)
                  else if (content.isNotEmpty)
                    MarkdownText(content)
                  else if (err == null)
                    const _Typing(),
                  if (err != null)
                    Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: AppColors.red,
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            err,
                            style: const TextStyle(
                              color: AppColors.red,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (last &&
                      !busy &&
                      err == null &&
                      m['quiz'] == null &&
                      content.contains('اختبار'))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: FilledButton.tonalIcon(
                        onPressed: () => setState(() => picking = true),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.greenLight,
                          foregroundColor: AppColors.green,
                        ),
                        icon: const AkIcon(Icons.quiz_rounded),
                        label: const Text('ابدأ اختبار مفاجئ'),
                      ),
                    ),
                  if (last &&
                      !busy &&
                      err == null &&
                      m['quiz'] == null &&
                      m['pending'] == null &&
                      content.isNotEmpty &&
                      _askedBefore(m) != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: OutlinedButton.icon(
                        key: const Key('tutor-board'),
                        onPressed: () => _board(m),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.green,
                          side: const BorderSide(color: AppColors.green),
                        ),
                        icon: const Icon(Icons.draw_outlined, size: 19),
                        label: const Text('اشرحلي على السبورة'),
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

  Widget _quizView(Map m) {
    final q = m['quiz'] as Map;
    final qs = q['qs'] as List, picks = q['picks'] as List;
    final next = picks.indexOf(null);
    final show = next < 0 ? qs.length : next + 1;
    final answered = picks.where((p) => p != null).length;
    final right = [
      for (var k = 0; k < qs.length; k++)
        if (picks[k] != null && picks[k] == (qs[k] as Map)['answer']) k,
    ].length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${q['title']}',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
            ),
            Text(
              '${q['s']} · $answered/${qs.length}',
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var k = 0; k < qs.length; k++)
              Expanded(
                child: Container(
                  height: 5,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: picks[k] == null
                        ? (k == next ? _gold : AppColors.chip)
                        : picks[k] == (qs[k] as Map)['answer']
                        ? const Color(0xFF22A35A)
                        : AppColors.red,
                  ),
                ),
              ),
          ],
        ),
        for (var k = 0; k < show; k++)
          Builder(
            builder: (_) {
              final x = qs[k] as Map;
              final pick = picks[k] as int?;
              final ans = (x['answer'] as num).toInt();
              final ch = (x['choices'] as List).map((e) => '$e').toList();
              return Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${k + 1}. ${x['q']}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var j = 0; j < ch.length; j++)
                      _choice(
                        j < _letters.length ? _letters[j] : '${j + 1}',
                        ch[j],
                        pick == null
                            ? 0
                            : j == ans
                            ? 1
                            : j == pick
                            ? 2
                            : 3,
                        pick == null ? () => _answer(m, k, j) : null,
                      ),
                    if (pick != null)
                      Container(
                        margin: const EdgeInsets.only(top: 2),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: pick == ans
                              ? const Color(0xFFE6F6EC)
                              : AppColors.alertBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${pick == ans ? 'صح.' : 'غلط.'} ${x['why'] ?? ''}',
                          style: TextStyle(
                            color: pick == ans
                                ? const Color(0xFF15803D)
                                : AppColors.red,
                            height: 1.5,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        if (next < 0) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [Color(0xFF0F3523), AppColors.green],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  width: 62,
                  height: 62,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _gold, width: 3),
                  ),
                  child: Text(
                    '$right/${qs.length}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: _gold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    right == qs.length
                        ? 'ممتاز، كلها صح. استمر هيج.'
                        : right / qs.length >= .6
                        ? 'زين، بس راجع اللي غلطت بيهن.'
                        : 'تحتاج مراجعة لهذا الموضوع، لا تأجلها.',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (right < qs.length)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => _send('اشرحلي الأسئلة اللي غلطت بيها بالاختبار'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.copper,
                  side: const BorderSide(color: AppColors.copper),
                ),
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('اشرحلي غلطاتي'),
              ),
            ),
        ],
      ],
    );
  }

  // One answer: 0 = open, 1 = the right one, 2 = my wrong pick, 3 = other.
  Widget _choice(String letter, String text, int st, VoidCallback? onTap) {
    final bg = switch (st) {
      1 => const Color(0xFFE6F6EC),
      2 => const Color(0xFFFDE8E3),
      _ => AppColors.card,
    };
    final edge = switch (st) {
      1 => const Color(0xFF22A35A),
      2 => AppColors.red,
      _ => AppColors.border,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: edge, width: st == 1 || st == 2 ? 1.5 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: st == 1
                        ? const Color(0xFF22A35A)
                        : st == 2
                        ? AppColors.red
                        : AppColors.chip,
                  ),
                  child: st == 1 || st == 2
                      ? AkIcon(
                          st == 1 ? Icons.check_rounded : Icons.close_rounded,
                          color: Colors.white,
                          size: 16,
                        )
                      : Text(
                          letter,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: AppColors.green,
                            fontSize: 13,
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      height: 1.4,
                      color: st == 3 ? AppColors.muted : AppColors.text,
                      fontWeight: st == 1 ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _picker() => Container(
    padding: const EdgeInsets.all(14),
    margin: const EdgeInsets.only(top: 6, bottom: 6),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: _gold.withValues(alpha: .8), width: 1.3),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14B4622D),
          blurRadius: 16,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF1C8FC7).withValues(alpha: .12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const AkIcon(Icons.quiz_rounded, color: Color(0xFF1C8FC7)),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'اختبار مفاجئ',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                  Text(
                    'اختار المادة، وإذا تريد اكتب الموضوع. 5 أسئلة.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'إلغاء',
              onPressed: () => setState(() => picking = false),
              icon: const AkIcon(Icons.close_rounded, color: AppColors.muted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: topic,
          maxLength: 120,
          decoration: InputDecoration(
            hintText: 'الموضوع (اختياري)، مثلاً: الفصل الثالث',
            counterText: '',
            isDense: true,
            filled: true,
            fillColor: AppColors.chip,
            prefixIcon: const Icon(Icons.topic_outlined),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (c, box) {
            final w = (box.maxWidth - 16) / 3;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in tutorSubjects)
                  SizedBox(
                    width: w,
                    child: Material(
                      color: AppColors.greenLight.withValues(alpha: .55),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _quiz(s),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 4,
                          ),
                          child: FullText(
                            s,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.green,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );

  // A floating pill: photo, quiz, the question, and send/stop.
  Widget _composer() => SafeArea(
    top: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: AppColors.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x142A2622),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (img != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: SizedBox(
                              width: 70,
                              height: 70,
                              child: NetImage(img!.thumb),
                            ),
                          ),
                          PositionedDirectional(
                            top: 2,
                            end: 2,
                            child: InkWell(
                              onTap: () => setState(() => img = null),
                              child: const CircleAvatar(
                                radius: 11,
                                backgroundColor: Colors.black54,
                                child: AkIcon(
                                  Icons.close,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const SizedBox(width: 2),
                    _tool(
                      Icons.photo_camera_rounded,
                      'صورة السؤال',
                      AppColors.copper,
                      busy ? null : _photoMenu,
                    ),
                    const SizedBox(width: 6),
                    _tool(
                      Icons.bolt_rounded,
                      'اختبار مفاجئ',
                      const Color(0xFF1C8FC7),
                      busy ? null : _openQuiz,
                      on: picking,
                    ),
                    Expanded(
                      child: TextField(
                        controller: input,
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.newline,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: 'اكتب سؤالك…',
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    _sendButton(),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  // A small round tool: a soft tint of its colour, solid when it is on.
  Widget _tool(
    IconData ic,
    String tip,
    Color c,
    VoidCallback? onTap, {
    bool on = false,
  }) => Tooltip(
    message: tip,
    child: Material(
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      color: on ? c : c.withValues(alpha: onTap == null ? .05 : .12),
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: AkIcon(
            ic,
            size: 21,
            color: on
                ? Colors.white
                : c.withValues(alpha: onTap == null ? .4 : 1),
          ),
        ),
      ),
    ),
  );

  Widget _sendButton() {
    final can = busy || input.text.trim().isNotEmpty || img != null;
    return Tooltip(
      message: busy ? 'وكّف' : 'إرسال',
      child: Material(
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        color: Colors.transparent,
        child: InkWell(
          onTap: can ? () => _send() : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: can
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: busy
                          ? [const Color(0xFFE46A4F), AppColors.red]
                          : [AppColors.green, AppColors.greenDark],
                    )
                  : null,
              color: can ? null : AppColors.chip,
            ),
            child: AkIcon(
              busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
              color: can ? (busy ? Colors.white : _gold) : AppColors.muted,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}

/// The tutor's face: a green orb with a gold rim and a spark. When [live]
/// it breathes (a soft gold glow that comes and goes).
class _Orb extends StatefulWidget {
  const _Orb({required this.size, required this.live});
  final double size;
  final bool live;

  @override
  State<_Orb> createState() => _OrbState();
}

class _OrbState extends State<_Orb> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.live) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_Orb old) {
    super.didUpdateWidget(old);
    if (widget.live && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.live && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final v = Curves.easeInOut.transform(_c.value);
          return Container(
            width: s,
            height: s,
            padding: EdgeInsets.all(s * .06),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFE9C987), AppColors.copper],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFE9C987)
                      .withValues(alpha: .15 + .35 * v),
                  blurRadius: s * (.2 + .3 * v),
                  spreadRadius: s * .02 * v,
                ),
              ],
            ),
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: Alignment(-.3, -.4),
                  colors: [
                    Color(0xFF2E8A5A),
                    AppColors.green,
                    Color(0xFF0F3523),
                  ],
                  stops: [0, .55, 1],
                ),
              ),
              child: Icon(
                Icons.auto_awesome,
                color: const Color(0xFFE9C987),
                size: s * .48,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Three dots that rise in turn while the answer is on its way.
class _Typing extends StatefulWidget {
  const _Typing();

  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Transform.translate(
                offset: Offset(
                  0,
                  -4 * max(0, sin((_c.value - i * .18) * 2 * pi)),
                ),
                child: Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i == 1 ? AppColors.copper : AppColors.green,
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      const Text(
        'المعلم يفكر…',
        style: TextStyle(color: AppColors.muted, fontSize: 12.5),
      ),
    ],
  );
}

/// Light markdown, like the website: headings, bold, lists, inline code.
class MarkdownText extends StatelessWidget {
  final String text;
  const MarkdownText(this.text, {super.key});

  static List<InlineSpan> inline(String s) {
    final out = <InlineSpan>[];
    final re = RegExp(r'\*\*([^*]+)\*\*|`([^`]+)`');
    var i = 0;
    for (final m in re.allMatches(s)) {
      if (m.start > i) out.add(TextSpan(text: s.substring(i, m.start)));
      if (m[1] != null) {
        out.add(
          TextSpan(
            text: m[1],
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        );
      } else {
        out.add(
          TextSpan(
            text: m[2],
            style: const TextStyle(
              fontFamily: 'monospace',
              backgroundColor: AppColors.chip,
            ),
          ),
        );
      }
      i = m.end;
    }
    if (i < s.length) out.add(TextSpan(text: s.substring(i)));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];
    for (final raw in text.split('\n')) {
      final t = raw.trim();
      if (t.isEmpty) {
        blocks.add(const SizedBox(height: 6));
        continue;
      }
      RegExpMatch? m;
      if ((m = RegExp(r'^#{1,3}\s+(.*)$').firstMatch(t)) != null) {
        blocks.add(
          Text.rich(
            TextSpan(children: inline(m![1]!)),
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              height: 1.7,
            ),
          ),
        );
      } else if ((m = RegExp(r'^[-•*]\s+(.*)$').firstMatch(t)) != null) {
        blocks.add(_item('•', m![1]!));
      } else if ((m = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(t)) != null) {
        blocks.add(_item('${m![1]}.', m[2]!));
      } else {
        blocks.add(
          Text.rich(
            TextSpan(children: inline(t)),
            style: const TextStyle(height: 1.7),
          ),
        );
      }
    }
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: blocks,
      ),
    );
  }

  Widget _item(String mark, String s) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4, bottom: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 22,
          child: Text(
            mark,
            style: const TextStyle(fontWeight: FontWeight.w800, height: 1.7),
          ),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(children: inline(s)),
            style: const TextStyle(height: 1.7),
          ),
        ),
      ],
    ),
  );
}

/// The student's own report for the tutor (website: _ttContext): name,
/// study sessions, streak, exams in the next 3 weeks and money.
Future<String> tutorContext() async {
  final a = Auth.instance, l = <String>[];
  try {
    final u = await a.getAs('users/${a.uid}');
    final act = await a.getAs('userActivity/${a.uid}') ?? {};
    final name = '${u is Map ? u['fullName'] ?? '' : ''}'.split(' ').first;
    if (name.isNotEmpty) l.add('الاسم: $name');
    bool studied(String k) {
      final x = act is Map ? act[k] : null;
      return x is Map &&
          ((x['studySessions'] ?? 0) as num > 0 ||
              (x['tasksDone'] ?? 0) as num > 0);
    }

    num sessions(String k) {
      final x = act is Map ? act[k] : null;
      return x is Map ? (x['studySessions'] ?? 0) as num : 0;
    }

    int? since;
    num week = 0, lastWeek = 0;
    var days14 = 0;
    final now = DateTime.now();
    for (var i = 0; i < 60; i++) {
      final k = _day(now.subtract(Duration(days: i)));
      if (since == null && studied(k)) since = i;
      if (i < 7) {
        week += sessions(k);
      } else if (i < 14) {
        lastWeek += sessions(k);
      }
      if (i < 14 && studied(k)) days14++;
    }
    l.add(
      'آخر جلسة دراسة مسجلة بالتطبيق: ${since == null
          ? 'ماكو بآخر شهرين'
          : since == 0
          ? 'اليوم'
          : 'قبل $since يوم'}',
    );
    l.add(
      'جلسات الدراسة: هالأسبوع $week، الأسبوع اللي قبله $lastWeek. درس $days14 يوم من آخر 14 يوم.',
    );
    final streak = u is Map ? u['loginStreak'] : null;
    if (streak is num && streak > 0) l.add('أيام الدخول المتتالية: $streak');
  } catch (_) {}
  final exams = [
    for (final e in AppData.instance.upcomingExams)
      if (e.date.difference(DateTime.now()).inDays <= 21) e,
  ];
  if (exams.isNotEmpty) {
    l.add(
      'امتحانات قريبة: ${exams.take(4).map((e) {
        final d = e.date.difference(DateTime.now()).inHours / 24;
        final n = d.ceil();
        return '${e.subject}${n <= 0 ? ' اليوم' : ' بعد $n يوم'}';
      }).join('، ')}',
    );
  }
  final tb = tbSummary(await TimetableStore.instance.load(), DateTime.now());
  if (tb.isNotEmpty) l.add(tb);
  final nut = nutSummary(await NutStore.instance.load(), DateTime.now());
  if (nut.isNotEmpty) l.add(nut);
  final money = await MoneyStore.instance.load();
  if (money != null && (money.tx.isNotEmpty || money.totalBal != 0)) {
    final s = money.monthStats(ymOf(DateTime.now()));
    l.add(
      'مصاريفه (بالدينار العراقي): رصيده الكلي ${fmtMoney(money.totalBal)}، هالشهر دخل ${fmtMoney(s.inc)} وصرف ${fmtMoney(s.exp)}.',
    );
  }
  final txt = l.join('\n');
  return txt.length > 3300 ? txt.substring(0, 3300) : txt;
}
