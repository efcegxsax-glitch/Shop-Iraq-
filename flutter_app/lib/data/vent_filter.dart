// The website's word filter (js/ventfilter.js), line for line: insults,
// swearing, sexual and explicit words in standard Arabic, Iraqi dialect,
// English and Arabizi, written straight or hidden (dots or spaces between
// letters, repeated letters, diacritics, look-alike letters). It also notices
// when a text sounds like the student might hurt themselves.

String normAr(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[ً-ٰٟۖ-ۭـ]'), '')
    .replaceAll(RegExp('[إأآٱا]'), 'ا')
    .replaceAll(RegExp('[ىئ]'), 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll('ؤ', 'و')
    .replaceAll('ء', '')
    .replaceAll(RegExp('[گك]'), 'ك')
    .replaceAll('ڤ', 'ف')
    .replaceAll('چ', 'ج')
    .replaceAll('پ', 'ب')
    .replaceAll('ژ', 'ز')
    .replaceAll('ڨ', 'ق')
    .replaceAllMapped(RegExp('([ء-ي])\\1+'), (m) => m[1]!);

String _normLat(String s) => s
    .toLowerCase()
    .replaceAll('0', 'o')
    .replaceAll('1', 'i')
    .replaceAll('!', 'i')
    .replaceAll('|', 'l')
    .replaceAll('4', 'a')
    .replaceAll(r'$', 's')
    .replaceAll('@', 'a')
    .replaceAllMapped(RegExp(r'([a-z])\1{2,}'), (m) => '${m[1]}${m[1]}');

const _sex = [
  'نيك',
  'ينيك',
  'انيك',
  'تنيك',
  'نيكه',
  'ناك',
  'منيوك',
  'منيك',
  'نياك',
  'نياكه',
  'نيج',
  'ينيج',
  'انيج',
  'منيوج',
  'منيوجه',
  'نياجه', //
  'كس',
  'كسس',
  'كساس',
  'زب',
  'زبر',
  'ازبار',
  'عير',
  'عيور',
  'طيز',
  'طيزه',
  'طيزي',
  'بزاز',
  'بزازها',
  'بعبص',
  'بعبوص', //
  'سكس',
  'سكسي',
  'اباحي',
  'اباحيه',
  'اباحيات',
  'بورن',
  'شرموط',
  'شرموطه',
  'شراميط',
  'قحبه',
  'قحاب',
  'قحب',
  'كحبه',
  'كحاب', //
  'عاهر',
  'عاهره',
  'عاهرات',
  'عهر',
  'داعر',
  'داعره',
  'دعاره',
  'لوطي',
  'لواط',
  'مخنث',
  'خول',
  'منيوكه',
  'تنيج',
  'مفشخ',
  'فشخ',
  'ممحون',
  'ممحونه', //
  'مصمص',
  'لحاس',
  'كسخت',
  'كسخ',
  'كسختك',
  'زبي',
  'كسي',
  'نهد',
  'بزها',
  'ديوث',
  'قواد',
  'كواد',
  'قواده',
  'كواده',
  'عرص',
  'معرص',
  'منيوكين',
];
const _bad = [
  'خنزير',
  'خنازير',
  'حمار',
  'حمير',
  'زمال',
  'زمايل',
  'مطي',
  'مطايه',
  'جحش',
  'سرسري',
  'سرسريه',
  'سافل',
  'سفله',
  'حقير',
  'حقيره',
  'منحط',
  'منحطه', //
  'واطي',
  'واطيه',
  'نغل',
  'نغول',
  'لقيط',
  'زربه',
  'زرب',
  'خرا',
  'خره',
  'خرى',
  'تفو',
  'يلعن',
  'يلعنك',
  'انعل',
  'نعلبوك',
  'ملعون',
  'ملعونه',
  'كلب',
  'كلاب',
  'جلاب', //
  'حيوان',
  'حيوانه',
  'غبي',
  'غبيه',
  'تافه',
  'تافهه',
  'زباله',
  'وسخ',
  'وسخه',
  'قذر',
  'قذره',
  'منافق',
  'كذاب',
  'دايح',
  'دايحه',
  'فرخ',
  'فروخ',
  'طرطور',
  'اهبل',
  'مسخره', //
  'زعطوط',
  'زعاطيط',
  'هايشه',
  'بهيمه',
  'بهايم',
  'معاق',
  'متخلف',
  'متخلفه',
  'شاذ',
];
const _soft = [
  'كلب',
  'كلاب',
  'حيوان',
  'حيوانه',
  'غبي',
  'غبيه',
  'تافه',
  'تافهه',
  'زباله',
  'وسخ',
  'وسخه',
  'قذر',
  'قذره',
  'منافق',
  'كذاب',
  'دايح',
  'دايحه',
  'فرخ',
  'فروخ', //
  'حمار',
  'حمير',
  'جحش',
  'مطي',
  'مطايه',
  'اهبل',
  'مسخره',
  'بهيمه',
  'بهايم',
  'معاق',
  'متخلف',
  'متخلفه',
  'شاذ',
  'خنزير',
  'خنازير',
  'ملعون',
  'ملعونه',
  'نهد',
];
final _phrases = [
  (
    RegExp(
      r'(^| )(يا|ياا|انت|انتي|انتو|هذا|هذي|هاي|ابن|بنت|ولد|ابو|ام) ?(ال)?(كلب|جلب|حيوان|غبي|غبيه|تافه|زباله|وسخ|قذر|حمار|جحش|فرخ|دايح|منافق|كذاب|اهبل|بهيمه|متخلف|معاق|شاذ|خنزير|ملعون|سافل|حقير|نغل)( |$)',
    ),
    'bad',
  ),
  (
    RegExp(
      r'(^| )(ابن|بنت|ولد|يا) ?ال?(حرام|قحبه|كحبه|شرموطه|منيوكه|منيوجه|عاهره|كلب|جلب|زنا)( |$)',
    ),
    'bad',
  ),
  (
    RegExp(r'(كس|طيز|عير|زب) ?(ام|امك|اختك|ابوك|ابوه|امه|اخته|اهلك|اهلها)'),
    'sex',
  ),
  (
    RegExp(
      r'(انعل|نعل|يلعن|الله يلعن|لعنه على|لعنة على|تبا ل) ?(ابوك|ابو|امك|اهلك|اخوك|اختك|دينك|ربك|والديك|شرفك|ابوكم|امكم)',
    ),
    'bad',
  ),
  (
    RegExp(
      r'(اخلي|اريد|راح|يريد) ?(اني|انيك|انيج|اصعد عليك|انام وياك|انام وياكي)',
    ),
    'sex',
  ),
  (
    RegExp(r'صور (عاريه|سكس|اباحيه)|فيديو (سكس|اباحي)|مقاطع (سكس|اباحيه)'),
    'sex',
  ),
];
const _lat = [
  'fuck',
  'fucking',
  'fucker',
  'fck',
  'fuk',
  'fk',
  'wtf',
  'shit',
  'bitch',
  'dick',
  'dicks',
  'pussy',
  'porn',
  'porno',
  'sex',
  'sexy',
  'nude',
  'nudes',
  'xxx',
  'xnxx',
  'xvideos',
  'pornhub', //
  'boobs',
  'boob',
  'tits',
  'slut',
  'whore',
  'cock',
  'cum',
  'horny',
  'bastard',
  'asshole',
  'ass',
  'motherfucker',
  'mf',
  'nigga',
  'nigger',
  'faggot',
  'fag',
  'retard', //
  'nik',
  'nayek',
  'nayk',
  'kos',
  'kus',
  'koss',
  'kuss',
  'kosomak',
  'kusumak',
  'zeb',
  'zebi',
  'zib',
  'teez',
  'tiz',
  'sharmoota',
  'sharmouta',
  'sharmota',
  'charmouta', //
  '9a7ba',
  'ga7ba',
  'qa7ba',
  'kha7ba',
  '3ahra',
  '3ahira',
  'manyok',
  'manyak',
  'manyouk',
  'zaml',
  'zmal',
  'khara',
  'kharra',
  'ayr',
  '3ayr',
  'teezak',
  'ebn el kalb',
  'kawad',
  'gawad',
  'qawad',
  'ma7noon',
];
final _danger = [
  RegExp(
    r'انتحر|انتحار|اقتل نفسي|اموت نفسي|اذبح نفسي|اذي نفسي|اجرح نفسي|اشنق نفسي|احرق نفسي|اريد اموت|ابي اموت|ما اريد اعيش|ما ابي اعيش|تعبت من الحياه|انهي حياتي|اخلص من حياتي|اخلص على نفسي|ارمي نفسي|الموت احسن|اتمنى اموت|اريد اختفي من الدنيا',
  ),
  RegExp(r'\b(suicide|kill myself|end my life)\b'),
];

final _sexs = {for (final w in _sex) normAr(w)};
final _bads = {for (final w in _bad) normAr(w)};
final _softs = {for (final w in _soft) normAr(w)};
final _lats = {for (final w in _lat) w.replaceAll(' ', '')};
const _pre = ['وال', 'بال', 'فال', 'كال', 'لل', 'ال', 'و', 'ف', 'ب', 'ل', 'يا'];
const _fine = {
  'بكس',
  'بكسات',
  'بعير',
  'بعيري',
  'زربيه',
  'زربيات',
  'فكس',
  'وكس',
  'لكس',
  'بزبز',
  'زبون',
  'زبونه',
  'زباين',
  'زبونات',
};
const _suf = [
  'كم',
  'كن',
  'هم',
  'هن',
  'ها',
  'نا',
  'ني',
  'ين',
  'ون',
  'ات',
  'ك',
  'ه',
  'ي',
  'ا',
  'ت',
];
final _latBad = RegExp(
  r'^(fuck|fucking|fucker|fck|fuk|fk|wtf|shit|bitch|bastard|asshole|ass|mf|retard|zaml|zmal|khara|kharra|nigga|nigger|faggot|fag)$',
);
final _insultBefore = RegExp(
  r'^(يا|انت|انتي|انتو|هذا|هذي|هاي|ابن|بنت|ولد|ابو|ام)$',
);

/// A word and its shorter forms without prefixes and endings.
Set<String> _forms(String w) {
  final out = <String>{w};
  // the website's Set keeps insertion order; a LinkedHashSet does too
  void strip(String x) {
    for (final p in _pre) {
      if (x.length - p.length >= 2 && x.startsWith(p)) {
        out.add(x.substring(p.length));
      }
    }
  }

  strip(w);
  for (final x in out.toList()) {
    for (final s in _suf) {
      if (x.length - s.length >= 2 && x.endsWith(s)) {
        out.add(x.substring(0, x.length - s.length));
        strip(x.substring(0, x.length - s.length));
      }
    }
  }
  for (final x in out.toList()) {
    for (final s in _suf) {
      if (x.length - s.length >= 2 && x.endsWith(s)) {
        out.add(x.substring(0, x.length - s.length));
      }
    }
  }
  return out;
}

/// kind: 'sex', 'bad' or null; the words found (up to 6); and danger.
({String? kind, List<String> words, bool danger}) ventCheck(String raw) {
  final ar = normAr(raw);
  final sex = <String>{}, bad = <String>{};
  final tokens = [
    for (final t in ar.split(RegExp(r'\s+')))
      if (t.replaceAll(RegExp('[^ء-ي]'), '').isNotEmpty)
        t.replaceAll(RegExp('[^ء-ي]'), ''),
  ];
  final joined = <String>[];
  for (var i = 0; i < tokens.length;) {
    if (tokens[i].length == 1) {
      var j = i;
      final w = StringBuffer();
      while (j < tokens.length && tokens[j].length == 1) {
        w.write(tokens[j++]);
      }
      if (w.length >= 2) joined.add(w.toString());
      i = j;
    } else {
      i++;
    }
  }
  bool insult(int i) => i > 0 && _insultBefore.hasMatch(tokens[i - 1]);
  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    final fs = _forms(t);
    if (fs.any(_fine.contains)) continue;
    for (final f in fs) {
      if (_sexs.contains(f)) {
        if (!_softs.contains(f) || insult(i)) sex.add(f);
      } else if (_bads.contains(f)) {
        if (!_softs.contains(f) || insult(i) || t.startsWith('يا')) bad.add(f);
      }
    }
  }
  for (final t in joined) {
    for (final f in _forms(t)) {
      if (_sexs.contains(f)) {
        sex.add(f);
      } else if (_bads.contains(f) && !_softs.contains(f)) {
        bad.add(f);
      }
    }
  }
  final flat = ' ${tokens.join(' ')} ';
  for (final (re, kind) in _phrases) {
    final m = re.firstMatch(flat);
    if (m != null) (kind == 'sex' ? sex : bad).add(m[0]!.trim());
  }
  final nl = _normLat(raw);
  final lat = [
    for (final w in nl.split(RegExp(r'\s+')))
      if (w.replaceAll(RegExp('[^a-z0-9]'), '').isNotEmpty)
        w.replaceAll(RegExp('[^a-z0-9]'), ''),
  ];
  final latJoined = nl.replaceAll(RegExp('[^a-z0-9]'), '');
  for (final w in lat) {
    if (_lats.contains(w)) (_latBad.hasMatch(w) ? bad : sex).add(w);
  }
  for (final w in [
    'xnxx',
    'pornhub',
    'xvideos',
    'sharmoot',
    'sharmout',
    'motherfuck',
    'fuck',
  ]) {
    if (latJoined.contains(w)) sex.add(w);
  }
  final danger = _danger.any(
    (re) => re.hasMatch(ar) || re.hasMatch(raw.toLowerCase()),
  );
  final kind = sex.isNotEmpty
      ? 'sex'
      : bad.isNotEmpty
      ? 'bad'
      : null;
  return (kind: kind, words: [...sex, ...bad].take(6).toList(), danger: danger);
}
