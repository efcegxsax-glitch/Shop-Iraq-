import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/timetable.dart';
import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/mistakes.dart';
import '../data/nutrition.dart';
import '../data/money.dart';
import '../widgets/common.dart';
import 'account_pages.dart';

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
  const TutorPage({super.key, this.initialText = '', this.initialImage});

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
              leading: const Icon(Icons.photo_camera_outlined),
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
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    appBar: AppBar(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.green,
      title: const Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.green,
            child: Icon(Icons.auto_awesome, color: Colors.white, size: 18),
          ),
          SizedBox(width: 8),
          Text('المعلم الذكي', style: TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
      actions: [
        if (msgs.isNotEmpty)
          IconButton(
            tooltip: 'محادثة جديدة',
            onPressed: busy
                ? null
                : () {
                    setState(() => msgs = []);
                    _save();
                  },
            icon: const Icon(Icons.add_comment_outlined),
          ),
      ],
    ),
    body: !ready
        ? const Center(child: CircularProgressIndicator(color: AppColors.green))
        : off
        ? const EmptyState(
            icon: Icons.auto_awesome,
            text: 'المعلم الذكي بعده ما مفعّل. راح يشتغل قريباً إن شاء الله.',
          )
        : Column(
            children: [
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  children: [
                    if (msgs.isEmpty) _hello(),
                    for (final m in msgs) _bubble(m),
                    if (picking) _picker(),
                  ],
                ),
              ),
              _composer(),
            ],
          ),
  );

  Widget _hello() => Padding(
    padding: const EdgeInsets.only(top: 30),
    child: Column(
      children: [
        const CircleAvatar(
          radius: 34,
          backgroundColor: AppColors.green,
          child: Icon(Icons.auto_awesome, color: Colors.white, size: 34),
        ),
        const SizedBox(height: 12),
        const Text(
          'هلا بيك، شنو نذاكر اليوم؟',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'اسألني بأي مادة، أو صوّر السؤال وأحله وياك خطوة بخطوة.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _starter(Icons.menu_book_outlined, 'اشرحلي درس', () {
              input.text = 'اشرحلي ';
              input.selection = TextSelection.collapsed(
                offset: input.text.length,
              );
            }),
            _starter(
              Icons.photo_camera_outlined,
              'حل سؤال بالصورة',
              _photoMenu,
            ),
            _starter(Icons.checklist, 'اختبار مفاجئ', () {
              if (!_needLogin()) setState(() => picking = !picking);
            }),
            _starter(
              Icons.insights,
              'شلون دراستي؟',
              () => _send(
                'شلون دراستي هالفترة؟ حاسبني بصراحة وگلي شنو لازم أسوي.',
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _starter(IconData i, String l, VoidCallback onTap) => ActionChip(
    avatar: Icon(i, size: 18, color: AppColors.green),
    label: Text(l),
    onPressed: onTap,
    backgroundColor: AppColors.card,
    side: const BorderSide(color: AppColors.border),
  );

  Widget _bubble(Map m) {
    final me = m['role'] == 'user';
    final err = m['error'] as String?;
    final content = '${m['content'] ?? ''}';
    final thumb = m['thumb'] as String?;
    final last = identical(m, msgs.last);
    return Align(
      alignment: me
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: min(MediaQuery.of(context).size.width * .86, 560),
        ),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: me ? AppColors.green : AppColors.card,
          borderRadius: BorderRadius.circular(18),
          border: me ? null : Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (thumb != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: NetImage(thumb, fit: BoxFit.contain),
                ),
              ),
            if (m['quiz'] is Map)
              _quizView(m)
            else if (me)
              SelectableText(
                content,
                style: const TextStyle(color: Colors.white, height: 1.6),
              )
            else if (content.isNotEmpty)
              MarkdownText(content)
            else if (err == null)
              const SizedBox(
                width: 40,
                child: LinearProgressIndicator(color: AppColors.green),
              ),
            if (err != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(err, style: const TextStyle(color: AppColors.red)),
              ),
            if (!me &&
                last &&
                !busy &&
                err == null &&
                m['quiz'] == null &&
                content.contains('اختبار'))
              TextButton.icon(
                onPressed: () => setState(() => picking = true),
                icon: const Icon(Icons.checklist),
                label: const Text('ابدأ اختبار مفاجئ'),
              ),
          ],
        ),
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
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              '${q['s']} · $answered/${qs.length}',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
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
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${k + 1}. ${x['q']}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (var j = 0; j < ch.length; j++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: OutlinedButton(
                          onPressed: pick == null
                              ? () => _answer(m, k, j)
                              : null,
                          style: OutlinedButton.styleFrom(
                            alignment: AlignmentDirectional.centerStart,
                            backgroundColor: pick == null
                                ? null
                                : j == ans
                                ? const Color(0xFFDCFCE7)
                                : j == pick
                                ? const Color(0xFFFEE2E2)
                                : null,
                            disabledForegroundColor: AppColors.text,
                            foregroundColor: AppColors.text,
                            side: const BorderSide(color: AppColors.border),
                          ),
                          child: Text(
                            '${j < _letters.length ? _letters[j] : j + 1}) ${ch[j]}',
                          ),
                        ),
                      ),
                    if (pick != null)
                      Text(
                        '${pick == ans ? 'صح.' : 'غلط.'} ${x['why'] ?? ''}',
                        style: TextStyle(
                          color: pick == ans
                              ? const Color(0xFF15803D)
                              : AppColors.red,
                          height: 1.5,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        if (next < 0) ...[
          const Divider(height: 24),
          Text(
            '$right/${qs.length}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.green,
            ),
          ),
          Text(
            right == qs.length
                ? 'ممتاز، كلها صح. استمر هيج.'
                : right / qs.length >= .6
                ? 'زين، بس راجع اللي غلطت بيهن.'
                : 'تحتاج مراجعة لهذا الموضوع، لا تأجلها.',
            textAlign: TextAlign.center,
          ),
          if (right < qs.length)
            TextButton.icon(
              onPressed: busy
                  ? null
                  : () => _send('اشرحلي الأسئلة اللي غلطت بيها بالاختبار'),
              icon: const Icon(Icons.lightbulb_outline),
              label: const Text('اشرحلي غلطاتي'),
            ),
        ],
      ],
    );
  }

  Widget _picker() => Container(
    padding: const EdgeInsets.all(14),
    margin: const EdgeInsets.only(top: 6),
    decoration: cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'اختبار مفاجئ',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const Text(
          'اختار المادة، وإذا تريد اكتب الموضوع. 5 أسئلة.',
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: topic,
          maxLength: 120,
          decoration: const InputDecoration(
            hintText: 'الموضوع (اختياري)، مثلاً: الفصل الثالث',
            counterText: '',
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in tutorSubjects)
              ActionChip(label: Text(s), onPressed: () => _quiz(s)),
          ],
        ),
        TextButton(
          onPressed: () => setState(() => picking = false),
          child: const Text('إلغاء'),
        ),
      ],
    ),
  );

  Widget _composer() => SafeArea(
    top: false,
    child: Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (img != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 70,
                      height: 70,
                      child: NetImage(img!.thumb),
                    ),
                  ),
                  PositionedDirectional(
                    top: 0,
                    end: 0,
                    child: InkWell(
                      onTap: () => setState(() => img = null),
                      child: const CircleAvatar(
                        radius: 11,
                        backgroundColor: Colors.black54,
                        child: Icon(Icons.close, size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'صورة السؤال',
                onPressed: busy ? null : _photoMenu,
                icon: const Icon(
                  Icons.add_photo_alternate_outlined,
                  color: AppColors.green,
                ),
              ),
              IconButton(
                tooltip: 'اختبار مفاجئ',
                onPressed: busy
                    ? null
                    : () {
                        if (!_needLogin()) setState(() => picking = !picking);
                        _toEnd();
                      },
                icon: const Icon(Icons.checklist, color: AppColors.green),
              ),
              Expanded(
                child: TextField(
                  controller: input,
                  minLines: 1,
                  maxLines: 5,
                  textInputAction: TextInputAction.newline,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'اكتب سؤالك…',
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                tooltip: busy ? 'وكّف' : 'إرسال',
                onPressed: busy || input.text.trim().isNotEmpty || img != null
                    ? () => _send()
                    : null,
                style: IconButton.styleFrom(backgroundColor: AppColors.green),
                icon: Icon(busy ? Icons.stop : Icons.send),
              ),
            ],
          ),
        ],
      ),
    ),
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
