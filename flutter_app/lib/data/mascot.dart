import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

// أبو الهمّة (js/mascot.js, js/mascot2.js): what he says and when, kept on
// the phone in the website's own keys: isp:mc:v1 (settings and today's
// count), isp:mcc:v1 (chat time and the lock), isp:mcs:v1 (stunts today).

final _rnd = math.Random();
T mcPick<T>(List<T> a, [math.Random? r]) => a[(r ?? _rnd).nextInt(a.length)];
String _pad(int n) => '$n'.padLeft(2, '0');
String mcToday([DateTime? d]) {
  final t = d ?? DateTime.now();
  return '${t.year}-${_pad(t.month)}-${_pad(t.day)}';
}

/// Minutes between talks and talks a day.
const mcFreq = {'rare': (90, 3), 'normal': (38, 7), 'often': (16, 14)};

const mcTexts = <String, List<String>>{
  'nag': [
    '{name}، شكد صار لك فاتح التطبيق؟ يلا ادرس شوية، 25 دقيقة بس!',
    'الملزمة تشتكي عليك، صار لها وقت ما انفتحت.',
    'ادرس ادرس ادرس! بعدين تفرح بالنتيجة.',
    'ضميرك مرتاح؟ لا؟ خلّيه يرتاح وافتح الكتاب.',
    'الوقت ما يرجع يا {name}. 25 دقيقة تركيز وبعدها ارتاح.',
    'اللي يدرس اليوم يفتخر بيه أهله باجر.',
    'أني أنتظرك، شغّل المؤقت وخلّ نبدي.',
    'كل دقيقة تدرسها هسه تخفف عليك سهر الامتحان.',
    'فتحت التطبيق وما درست؟ هذا مو عدل، يلا!',
    'لا تضيّع الوقت بالتنقل، ادرس شوية وبعدها سوي اللي تريده.',
    'تريدني أعاتبك أكثر لو تقوم تدرس؟ أنت اختار.',
    'النجاح ما ينزل من السما، يريد جلسة تركيز وحدة هسه.',
  ],
  'scold': [
    'اليوم كله وما درست ولا دقيقة! وين ضميرك يا {name}؟',
    'صفر دقيقة دراسة اليوم. أني زعلان منك مرة.',
    'ما أريد أعاتبك بس دراسة اليوم صفر... يلا بسرعة!',
    'كل يوم تأجل لباجر، وباجر يصير بعد باجر. ابدأ هسه!',
    '{name}! الكتب مشتاقتلك وانت لاهي بالموبايل؟',
    'لا تكسل. حتى 15 دقيقة تفرق، يلا المؤقت.',
    'أسكت عنك لين متى؟ ادرس ولو شوية وارتاحني.',
  ],
  'praise': [
    'ما شاء الله عليك! درست {m} دقيقة اليوم، كمّل يا بطل.',
    'هيج الشغل، {m} دقيقة تركيز اليوم. أني فخور بيك.',
    'أحسنت يا {name}! خذ راحة قصيرة وارجع كمل.',
    'اليوم يومك، دراسة {m} دقيقة. لا توقف!',
  ],
  'late': [
    'الساعة صارت {t} وما درست؟ طيب هسه شوية وبعدها نام بدري.',
    'تأخر الوقت يا {name}. ارتاح، النوم يثبّت المعلومات.',
    'موبايل بالليل ما يدرّس. ادرس 15 دقيقة وبعدها نام.',
  ],
  'exam': [
    'باقي {d} على امتحان {s}. هسه وقت المراجعة مو اللعب!',
    'امتحان {s} يقرّب ({d}). كل دقيقة تفرق يا {name}.',
    '{s} باقي له {d}، وانت وين وصلت بالمراجعة؟',
  ],
  'fun': [
    '{name}، حلو التسلية بس الدراسة أحلى! ارجع للمؤقت.',
    'خلصت لعب؟ يلا نرجع للدراسة شوية.',
    'استراحة قصيرة تمام، بس لا تطوّلها. ادرس!',
  ],
  'shake': [
    'آآآخ! لا تهزني، هز الموبايل ما يدرّس عنك!',
    'شنو هالهز؟ بدل ما تهز التلفون، هز عقلك وادرس!',
    'دوّختني! خلاص خلاص، ادرس وأني أسكت.',
    'تريد تتخلص مني بالهز؟ ما أروح لين تدرس.',
    'زلزال؟ لا لا، هذا {name} ويا هاتفه. يلا للدراسة!',
    'هيه! صحّيت ضميرك لو لا؟ يلا ادرس.',
  ],
  'chat1': [
    '{name}، صار لك 8 دقايق تدردش. المحادثة حلوة بس الدراسة أهم!',
    'الدردشة تاخذك والوقت يضيع... 8 دقايق مضت، رجّع انتباهك للكتاب.',
    'أني شايفك تراسل من شوية. جاوب الرسالة وارجع ادرس.',
  ],
  'chat2': [
    '{name}! هذي 14 دقيقة دردشة! بعد شوية أوقف المحادثة بنفسي.',
    'آخر تنبيه: الدردشة صارت أكثر من اللازم. اختصر وروح ادرس.',
    'ما أريد أوقفها عليك... بس إذا تطوّل أضطر. ادرس!',
  ],
  'lock': [
    'كافي دردشة يا {name}! وقفت المحادثة، روح ادرس وبعدها ارجع.',
    'وقت الدراسة! المحادثات مقفولة لين ترتاح عيونك من الشاشة.',
    'خلصت حصتك من الدردشة اليوم. يلا للدراسة، الأصحاب ينتظرون.',
  ],
};
const mcMoods = {
  'nag': ['stern', 'angry', 'stern'],
  'scold': ['angry'],
  'praise': ['happy'],
  'late': ['sleepy', 'stern'],
  'exam': ['stern', 'angry'],
  'fun': ['stern'],
  'shake': ['shock', 'angry'],
  'chat1': ['stern'],
  'chat2': ['angry'],
  'lock': ['angry'],
};
const mcLove = [
  'حلو حلو، بس بعدين تدرس!',
  'أحبك، يلا ادرس!',
  'مرة طيب، هسه افتح الكتاب.',
];

/// 30 reactions to a tap: motion, mood, particles, what he says.
const mcReact = [
  ('laugh', 'laugh', 'tears', 'هههههه دغدغتني!'),
  ('mad', 'angry', 'anger', 'لا تلمسني وأني أدرّس!'),
  ('flip', 'happy', 'stars', 'شفت؟ أني أقلب بعد!'),
  ('spin', 'dizzy', 'stars', 'دوخة... الدنيا تلف'),
  ('dizzy', 'dizzy', 'stars', 'ويييي شكو؟ أشوف نجوم!'),
  ('sleep', 'sleepy', 'zzz', 'زززز... خمس دقايق بس...'),
  ('wink', 'wink', 'sparks', 'سرّي بيني وبينك: ادرس!'),
  ('cry', 'cry', 'tears', 'تبجّيني؟ ادرس وفرّحني!'),
  ('love', 'love', 'hearts', 'حبيبي أنت، بس لا تنسى الدراسة'),
  ('jump', 'happy', 'stars', 'هوووب! شفت شكد أطفر؟'),
  ('grow', 'angry', '', 'أني كبير وكلمتي مسموعة: ادرس!'),
  ('shrink', 'shock', '', 'ضيّقتني! ما أكدر أتنفس'),
  ('wings', 'happy', 'sparks', 'أطير أطير! تريد تطير وياي للنجاح؟'),
  ('peek', 'stern', '', 'ششش... أراقبك من الجنب'),
  ('salute', 'stern', '', 'أمرك سيدي! بس انت وين ملزمتك؟'),
  ('sneeze', 'shock', 'steam', 'أتشوووو! الغبار من الكتب اللي ما تفتحها'),
  ('yawn', 'sleepy', 'zzz', 'آآآه... مملل. هات مادة نذاكرها'),
  ('party', 'laugh', 'confetti', 'مبروك! لأنك رجعت للدراسة... رجعت؟'),
  ('facepalm', 'cry', '', 'يا ربي... ما درست ولا شي!'),
  ('think', 'stern', 'dots', 'ممم... أفكر، الجواب: ادرس'),
  ('shock', 'shock', 'sparks', 'واااااو! خوفتني!'),
  ('kiss', 'love', 'hearts', 'مواااح! هذا حتى تدرس'),
  ('super', 'cool', 'sparks', 'أني سوبر أبو الهمّة! أنقذ علاماتك'),
  ('cold', 'cry', 'drops', 'برررد! سكّر الشباك'),
  ('hot', 'angry', 'steam', 'حااار! وأنت لاهي وما تدرس'),
  ('roll', 'happy', 'stars', 'أتدحرج للمستقبل، تعال وياي'),
  ('stretch', 'sleepy', '', 'مطّ مطّ... هسه جاهز للدراسة'),
  ('dance', 'happy', 'notes', 'تعال ندبك وبعدها ندرس'),
  ('pop', 'shock', 'confetti', 'بووم! طلعتلك من الشاشة'),
  ('teach', 'stern', 'sparks', 'اسمع يا ولدي: ساعة وحدة تركيز وتفرح'),
];

/// What he says during a stunt (js/mascot2.js).
const mcLines = <String, List<String>>{
  'peek': [
    'شششش... ما شفتني؟',
    'أني هنا من ساعة أراقبك!',
    'لا تلتفت... أني مو موجود.',
    'شفتك شفتك! تتصفح بدل ما تدرس؟',
    'أني أبو الهمّة المخابراتي، مهمتي: أنت.',
    'وصلني خبر انك ما درست... صحيح؟',
    'أراقب أراقب أراقب!',
  ],
  'hide': [
    'لبدت... محد يشوفني.',
    'ششش اسكت، هسه راح يروح.',
    'أني صخرة، ما أتحرك.',
    'هذا مو أني، هذا أثاث.',
  ],
  'back': ['بوووو!', 'رجعت! اشتقتلي؟', 'ها؟ شفتني؟', 'ما كدرت أبتعد عنك!'],
  'caught': [
    'انمسكت! طيب طيب، أدرس وياك!',
    'آآخ كشفتني! أني بريء!',
    'ليش مسكتني؟ كنت أمزح!',
    'خلاص استسلمت، لا تضربني!',
    'مسكتني! هسه تعال ادرس مثل ما وعدتني.',
  ],
  'joke': [
    'واحد كال لصاحبه: دراستك شلونها؟ كاله: مثل الإنترنت، كلما أحتاجها تنقطع!',
    'المعلم: ليش متأخر؟ الطالب: شفت لافتة "المدرسة قدّام، سوق على مهلك" فمشيت على مهلي.',
    'ليش البومة ما تنام بالليل؟ لأنها تدرس! وانت ليش تنام؟',
    'طالب نام بالامتحان وحلم إنه يحل، يوم صحي ورقته فاضية بس بكامل الأحلام.',
    'الطالب الذكي يدرس قبل الامتحان بشهر، والطالب المؤمن بالمعجزات يدرس قبله بليلة.',
    'قال الأستاذ: اللي يعرف الجواب يرفع إيده. محد رفع... حتى أني خفت أنطي الجواب!',
    'الكتاب مثل الصديق، تحجي وياه شوية وتكتشف إنه أصدق من البقية.',
    'سألوا الطالب: شنو هوايتك؟ كال: النوم بالمحاضرة. كالوا: هذا مو هواية، هذا موهبة!',
    'أني بومة، وما أسهر بالغلط، أني أسهر بقصد... وانت؟',
    'ليش الطالب يحب الجمعة؟ لأنها الوحيدة اللي ما فيها امتحان مفاجئ.',
    'سالفة الدفتر الفاضي: ينطيك أمل بس ما ينطيك علامة.',
    'قال لي واحد: الدراسة صعبة. كلتله: صعبة لو ما بدأت؟ سكت.',
    'شلون تعرف إن الطالب يدرس؟ يكول "هسه هسه" من ثلاث ساعات.',
    'اللي يكول باجر أدرس، باجر يكول باجر. هذي السلسلة ما تنتهي!',
    'المنبّه مثل المعلم: كل يوم يصيح وأنت ما تسمع.',
  ],
  'chat': [
    'شلونك اليوم؟',
    'الجو حلو للدراسة اليوم، تدري؟',
    'أني أحب أسولف وياك، بس بعد الدراسة.',
    'شكد صار لك تتصفح؟ أني عديت!',
    'أحب الشاي مع الدراسة، أنت؟',
    'اليوم شنو أكلت؟ الدماغ يريد غدا حلو.',
    'أسمع صوت معدتك... روح كل شي ورجّع ادرس.',
  ],
  'silly': [
    'أكلت ملزمة اليوم... طعمها مو حلو.',
    'سمعت شخير؟ لا لا أني ما أنام!',
    'عندي مشكلة: كل ما أقرا أنعس. شنو أسوي؟',
    'شفت شكد أنا أنيق بالقبعة؟',
    'أحاول أحفظ جدول الضرب من يومين... بعدني على الاثنين.',
  ],
};

/// His settings and today's count (isp:mc:v1, the website's shape).
class McSettings {
  bool on = true, shake = true, chat = true, voice = false, stunts = true;
  String freq = 'normal', mute = '';
  String dayD = mcToday();
  int dayM = 0, dayN = 0;
  List<String> used = [];

  static const key = 'isp:mc:v1';

  static McSettings parse(Object? o) {
    final s = McSettings();
    if (o is Map && o['v'] == 1) {
      s.on = o['on'] != false;
      s.shake = o['shake'] != false;
      s.chat = o['chat'] is bool ? o['chat'] as bool : true;
      s.voice = o['voice'] == true;
      s.stunts = o['stunts'] is bool ? o['stunts'] as bool : true;
      s.freq = mcFreq.containsKey(o['freq']) ? o['freq'] as String : 'normal';
      s.mute = '${o['mute'] ?? ''}';
      if (o['day'] is Map) {
        final d = o['day'] as Map;
        s.dayD = '${d['d'] ?? ''}';
        s.dayM = d['m'] is num ? (d['m'] as num).toInt() : 0;
        s.dayN = d['n'] is num ? (d['n'] as num).toInt() : 0;
      }
      if (o['used'] is List) s.used = [for (final x in o['used']) '$x'];
    }
    s.newDay();
    return s;
  }

  /// A new day starts from zero.
  bool newDay([DateTime? now]) {
    final t = mcToday(now);
    if (dayD == t) return false;
    dayD = t;
    dayM = 0;
    dayN = 0;
    return true;
  }

  Map toJson() => {
    'v': 1,
    'on': on,
    'shake': shake,
    'chat': chat,
    'voice': voice,
    'stunts': stunts,
    'freq': freq,
    'day': {'d': dayD, 'm': dayM, 'n': dayN},
    'mute': mute,
    'used': used,
  };

  static Future<McSettings> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      return parse(jsonDecode(p.getString(key) ?? 'null'));
    } catch (_) {
      return parse(null);
    }
  }

  Future<void> save() async => (await SharedPreferences.getInstance())
      .setString(key, jsonEncode(toJson()));
}

/// "يوم واحد", "يومين", "5 أيام", "12 يوم".
String mcDaysText(int ms) {
  final d = (ms / 864e5).ceil();
  return d <= 1
      ? 'يوم واحد'
      : d == 2
      ? 'يومين'
      : d <= 10
      ? '$d أيام'
      : '$d يوم';
}

/// One thing to say: its kind, the words and the mood.
typedef McMsg = ({String cat, String t, String mood});

/// Picks what to say (website compose): the next exam when it is close,
/// late at night, after games, praise after 45 minutes, scolding at zero.
/// Lines said lately (in [s].used) are avoided.
McMsg mcCompose(
  McSettings s,
  String? kind, {
  required int minutes,
  required DateTime now,
  required String name,
  ({String s, int t})? exam,
  bool fun = false,
  math.Random? r,
}) {
  final g = r ?? _rnd, h = now.hour, ms = now.millisecondsSinceEpoch;
  var cat = kind;
  if (cat == null) {
    final x = g.nextDouble();
    if (exam != null && exam.t - ms < 10 * 864e5 && x < .4) {
      cat = 'exam';
    } else if ((h >= 22 || h < 5) && minutes < 30) {
      cat = 'late';
    } else if (fun && minutes < 30 && x < .55) {
      cat = 'fun';
    } else if (minutes >= 45 && x < .7) {
      cat = 'praise';
    } else if (minutes == 0 && x < .6) {
      cat = 'scold';
    } else {
      cat = 'nag';
    }
  }
  final list = mcTexts[cat]!;
  var i = 0, tries = 0;
  do {
    i = g.nextInt(list.length);
    tries++;
  } while (s.used.contains('$cat$i') && tries < 12);
  s.used.add('$cat$i');
  if (s.used.length > 12) s.used.removeAt(0);
  var t = list[i]
      .replaceAll('{name}', name)
      .replaceFirst('{m}', '$minutes')
      .replaceFirst(
        '{t}',
        '${h % 12 == 0 ? 12 : h % 12}${h >= 12 ? ' بالليل' : ' الصبح'}',
      );
  if (cat == 'exam' && exam != null) {
    t = t
        .replaceFirst('{d}', mcDaysText(exam.t - ms))
        .replaceAll('{s}', exam.s);
  } else if (cat == 'exam') {
    t = mcPick(mcTexts['nag']!, g).replaceAll('{name}', name);
    cat = 'nag';
  }
  return (cat: cat, t: t, mood: mcPick(mcMoods[cat]!, g));
}

/// No talking late at night.
bool mcQuiet(DateTime now) => now.hour >= 23 || now.hour < 6;

/// When he talks next: 4-8 minutes after the start, then by the chosen
/// frequency, later when he is ignored.
int mcNextAt(String freq, int ignored, bool first, int now, [math.Random? r]) {
  final g = r ?? _rnd;
  final f = mcFreq[freq] ?? mcFreq['normal']!;
  final back = 1 + math.min(ignored, 3) * .6;
  final mins = first
      ? 4 + g.nextDouble() * 4
      : f.$1 * back * (.75 + g.nextDouble() * .5);
  return now + (mins * 60000).round();
}

/// Chat time across closings and reopenings (isp:mcc:v1). After 8 and 14
/// minutes he scolds; at 20 the chats are paused for 10, 20 and then 30
/// minutes (45 once the day's chatting passed an hour).
class McChat {
  String d = mcToday();
  double sec = 0, tot = 0;
  int locks = 0, until = 0, last = 0, w = 0;
  int _lastAt = 0;

  static const key = 'isp:mcc:v1', warn1 = 480, warn2 = 840, lock = 1200;

  static McChat parse(Object? o) {
    final c = McChat();
    if (o is Map) {
      num n(Object? v) => v is num ? v : 0;
      c.d = '${o['d'] ?? c.d}';
      c.sec = n(o['sec']).toDouble();
      c.tot = n(o['tot']).toDouble();
      c.locks = n(o['locks']).toInt();
      c.until = n(o['until']).toInt();
      c.last = n(o['last']).toInt();
      c.w = n(o['w']).toInt();
    }
    if (c.d != mcToday()) {
      c.d = mcToday();
      c.tot = 0;
      c.locks = 0;
    }
    return c;
  }

  Map toJson() => {
    'd': d,
    'sec': sec,
    'tot': tot,
    'locks': locks,
    'until': until,
    'last': last,
    'w': w,
  };

  static Future<McChat> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      return parse(jsonDecode(p.getString(key) ?? 'null'));
    } catch (_) {
      return parse(null);
    }
  }

  Future<void> save() async => (await SharedPreferences.getInstance())
      .setString(key, jsonEncode(toJson()));

  bool locked(int now) => until > now;

  /// One step (every 5 s). Returns what happened: '' nothing, 'free' the
  /// lock ended, 'warn1', 'warn2', 'lock'. [save] is set when it should be
  /// kept.
  ({String ev, bool save}) tick(
    int now, {
    required bool on,
    required bool inChat,
  }) {
    if (!on) {
      _lastAt = 0;
      return (ev: '', save: false);
    }
    if (until > now) {
      _lastAt = 0;
      return (ev: '', save: false);
    }
    var ev = '';
    var keep = false;
    if (until != 0) {
      until = 0;
      sec = 0;
      w = 0;
      keep = true;
      if (inChat) ev = 'free';
    }
    final today = mcToday(DateTime.fromMillisecondsSinceEpoch(now));
    if (d != today) {
      d = today;
      tot = 0;
      locks = 0;
    }
    if (!inChat) {
      _lastAt = 0;
      if (last != 0 && now - last > 20 * 60000 && sec > 0) {
        sec = 0;
        w = 0;
        keep = true;
      }
      return (ev: ev, save: keep);
    }
    final dt = _lastAt != 0 ? math.min(15, (now - _lastAt) / 1000) : 0;
    _lastAt = now;
    sec += dt;
    tot += dt;
    last = now;
    if (sec >= lock) {
      final mins = tot >= 3600 ? 45 : [10, 20, 30][math.min(locks, 2)];
      locks++;
      until = now + mins * 60000;
      return (ev: 'lock', save: true);
    }
    if (sec >= warn2 && w < 2) {
      w = 2;
      return (ev: 'warn2', save: true);
    }
    if (sec >= warn1 && w < 1) {
      w = 1;
      return (ev: 'warn1', save: true);
    }
    return (ev: ev, save: keep || sec.round() % 30 < 6);
  }
}
