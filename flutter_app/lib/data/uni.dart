// حاسبة القبول (website js/uni.js): a college's cut-off at a university is
// the college's base mark + the university's offset, plus the "outside" mark
// when the university is not in the student's province. The panel can
// override any number in admission/{base, off, outside, pmin, fee, note};
// the defaults below are the website's estimates. Private (أهلي) colleges
// have one national minimum each and a yearly fee.
import 'dart:math';

typedef UniCollege = ({
  String id,
  String name,
  double base,
  String icon,
  int color,
  String grp,
});
typedef UniUni = ({
  String id,
  String name,
  String prov,
  double off,
  List<String>? only,
});

const uniOutside = 1.2;
const uniSafe = 0.5, uniNear = -0.5;

const List<UniCollege> uniColleges = [
  (
    id: 'med',
    name: 'الطب',
    base: 98.2,
    icon: 'stethoscope',
    color: 0xFFDC2626,
    grp: 'med',
  ),
  (
    id: 'dent',
    name: 'طب الأسنان',
    base: 97.3,
    icon: 'smile',
    color: 0xFF0EA5E9,
    grp: 'med',
  ),
  (
    id: 'pharm',
    name: 'الصيدلة',
    base: 96.4,
    icon: 'pill',
    color: 0xFF16A34A,
    grp: 'med',
  ),
  (
    id: 'lab',
    name: 'التحليلات المرضية',
    base: 91,
    icon: 'test-tube',
    color: 0xFF9333EA,
    grp: 'med',
  ),
  (
    id: 'nurs',
    name: 'التمريض',
    base: 89.5,
    icon: 'heart-pulse',
    color: 0xFFE11D48,
    grp: 'med',
  ),
  (
    id: 'vet',
    name: 'الطب البيطري',
    base: 86,
    icon: 'paw-print',
    color: 0xFFB45309,
    grp: 'med',
  ),
  (
    id: 'e_pet',
    name: 'هندسة النفط',
    base: 93,
    icon: 'fuel',
    color: 0xFF0F172A,
    grp: 'eng',
  ),
  (
    id: 'e_bio',
    name: 'الهندسة الطبية',
    base: 92,
    icon: 'activity',
    color: 0xFFDB2777,
    grp: 'eng',
  ),
  (
    id: 'e_comp',
    name: 'هندسة الحاسوب والاتصالات',
    base: 91,
    icon: 'cpu',
    color: 0xFF2563EB,
    grp: 'eng',
  ),
  (
    id: 'e_elec',
    name: 'الهندسة الكهربائية',
    base: 90.5,
    icon: 'zap',
    color: 0xFFEAB308,
    grp: 'eng',
  ),
  (
    id: 'e_arch',
    name: 'الهندسة المعمارية',
    base: 89,
    icon: 'building-2',
    color: 0xFF7C3AED,
    grp: 'eng',
  ),
  (
    id: 'e_civ',
    name: 'الهندسة المدنية',
    base: 88,
    icon: 'construction',
    color: 0xFFEA580C,
    grp: 'eng',
  ),
  (
    id: 'e_mech',
    name: 'الهندسة الميكانيكية',
    base: 87.5,
    icon: 'cog',
    color: 0xFF475569,
    grp: 'eng',
  ),
  (
    id: 'cs',
    name: 'علوم الحاسوب',
    base: 84,
    icon: 'monitor',
    color: 0xFF0891B2,
    grp: 'sci',
  ),
  (
    id: 's_bio',
    name: 'علوم الأحياء',
    base: 78,
    icon: 'leaf',
    color: 0xFF22C55E,
    grp: 'sci',
  ),
  (
    id: 's_chem',
    name: 'الكيمياء',
    base: 74,
    icon: 'flask-conical',
    color: 0xFFEC4899,
    grp: 'sci',
  ),
  (
    id: 's_math',
    name: 'الرياضيات',
    base: 70,
    icon: 'sigma',
    color: 0xFF8B5CF6,
    grp: 'sci',
  ),
  (
    id: 's_phys',
    name: 'الفيزياء',
    base: 70,
    icon: 'atom',
    color: 0xFF06B6D4,
    grp: 'sci',
  ),
  (
    id: 'law',
    name: 'القانون',
    base: 83,
    icon: 'scale',
    color: 0xFF1E40AF,
    grp: 'hum',
  ),
  (
    id: 'econ',
    name: 'الإدارة والاقتصاد',
    base: 72,
    icon: 'briefcase',
    color: 0xFF0D9488,
    grp: 'hum',
  ),
  (
    id: 'edu',
    name: 'التربية للعلوم الصرفة',
    base: 66,
    icon: 'graduation-cap',
    color: 0xFF6366F1,
    grp: 'hum',
  ),
  (
    id: 'agri',
    name: 'الزراعة',
    base: 60,
    icon: 'sprout',
    color: 0xFF65A30D,
    grp: 'hum',
  ),
  (
    id: 'pe',
    name: 'التربية البدنية',
    base: 60,
    icon: 'dumbbell',
    color: 0xFFF97316,
    grp: 'hum',
  ),
];

const List<UniUni> uniUnis = [
  (id: 'bgd', name: 'جامعة بغداد', prov: 'بغداد', off: 0.6, only: null),
  (id: 'nah', name: 'جامعة النهرين', prov: 'بغداد', off: 0.5, only: null),
  (id: 'mus', name: 'الجامعة المستنصرية', prov: 'بغداد', off: 0.3, only: null),
  (
    id: 'tec',
    name: 'الجامعة التكنولوجية',
    prov: 'بغداد',
    off: 0.3,
    only: [
      'e_pet',
      'e_bio',
      'e_comp',
      'e_elec',
      'e_arch',
      'e_civ',
      'e_mech',
      'cs',
      's_chem',
      's_phys',
      's_math',
    ],
  ),
  (id: 'bsr', name: 'جامعة البصرة', prov: 'البصرة', off: 0.2, only: null),
  (id: 'mos', name: 'جامعة الموصل', prov: 'نينوى', off: 0.2, only: null),
  (id: 'kuf', name: 'جامعة الكوفة', prov: 'النجف', off: 0.2, only: null),
  (id: 'bab', name: 'جامعة بابل', prov: 'بابل', off: 0, only: null),
  (id: 'ker', name: 'جامعة كربلاء', prov: 'كربلاء', off: 0, only: null),
  (id: 'qad', name: 'جامعة القادسية', prov: 'القادسية', off: -0.1, only: null),
  (id: 'dhq', name: 'جامعة ذي قار', prov: 'ذي قار', off: -0.2, only: null),
  (id: 'anb', name: 'جامعة الأنبار', prov: 'الأنبار', off: -0.2, only: null),
  (id: 'tik', name: 'جامعة تكريت', prov: 'صلاح الدين', off: -0.2, only: null),
  (id: 'krk', name: 'جامعة كركوك', prov: 'كركوك', off: -0.3, only: null),
  (id: 'dya', name: 'جامعة ديالى', prov: 'ديالى', off: -0.3, only: null),
  (id: 'was', name: 'جامعة واسط', prov: 'واسط', off: -0.3, only: null),
  (id: 'mys', name: 'جامعة ميسان', prov: 'ميسان', off: -0.5, only: null),
  (id: 'mth', name: 'جامعة المثنى', prov: 'المثنى', off: -0.5, only: null),
];

/// college id -> (minimum average, yearly fee in million IQD)
const Map<String, (double, double)> uniPrivDefaults = {
  'med': (92, 12),
  'dent': (90, 9),
  'pharm': (88, 7),
  'lab': (80, 3.5),
  'nurs': (75, 2.5), //
  'e_pet': (75, 4),
  'e_bio': (72, 3.5),
  'e_comp': (70, 3),
  'e_elec': (70, 3),
  'e_arch': (70, 3.5),
  'e_civ': (70, 3),
  'e_mech': (70, 3),
  'cs': (65, 2),
  'law': (70, 2),
  'econ': (60, 1.5),
};

const uniGroups = [
  ('med', 'المجموعة الطبية'),
  ('eng', 'الهندسة'),
  ('sci', 'العلوم والحاسوب'),
  ('hum', 'كليات ثانية'),
];

/// Math.round(x*10)/10 (JS rounds halves up, also for negatives)
double uniR1(num x) => (x * 10 + 0.5).floorToDouble() / 10;
String uniFmt(num x) => uniR1(x).toStringAsFixed(1);
String uniFee(num m) =>
    '${m >= 1 ? '${_trim(uniR1(m))} مليون' : '${(m * 1000).round()} ألف'} دينار';
String _trim(double v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

double _num(Object? v, double d) {
  if (v is num && v.isFinite) return v.toDouble();
  final p = double.tryParse('${v ?? ''}');
  return p != null && p.isFinite ? p : d;
}

typedef UniPriv = ({double min, double fee, double m, String st});
typedef UniAt = ({
  String uid,
  String un,
  String prov,
  bool home,
  double cut,
  double m,
  double o,
  String st,
});
typedef UniRow = ({
  UniCollege c,
  List<UniAt> unis,
  String st,
  UniAt? pick,
  UniAt? easiest,
  double gap,
  UniPriv? priv,
  UniPriv? alt,
});

Map<String, UniPriv> uniPriv(double avg, Map cfg) {
  final pmin = cfg['pmin'] is Map ? cfg['pmin'] as Map : const {};
  final fee = cfg['fee'] is Map ? cfg['fee'] as Map : const {};
  final out = <String, UniPriv>{};
  for (final c in uniColleges) {
    final d = uniPrivDefaults[c.id];
    if (d == null || pmin[c.id] == 0) continue;
    final min = uniR1(_num(pmin[c.id], d.$1)), m = uniR1(avg - min);
    out[c.id] = (
      min: min,
      fee: _num(fee[c.id], d.$2),
      m: m,
      st: m >= 0 ? 'safe' : 'hard',
    );
  }
  return out;
}

/// Every college with each university's cut-off for this student
/// (website _uniCalc).
List<UniRow> uniCalc({
  required double avg,
  required String gov,
  required bool priv,
  Map cfg = const {},
}) {
  final pv = uniPriv(avg, cfg);
  if (priv) {
    return [
      for (final c in uniColleges)
        if (pv[c.id] case final p?)
          (
            c: c,
            unis: const <UniAt>[],
            st: p.st,
            pick: null,
            easiest: null,
            gap: uniR1(-p.m),
            priv: p,
            alt: null,
          ),
    ];
  }
  final base = cfg['base'] is Map ? cfg['base'] as Map : const {};
  final off = cfg['off'] is Map ? cfg['off'] as Map : const {};
  final outside = _num(cfg['outside'], uniOutside);
  const rank = {'safe': 2, 'maybe': 1, 'hard': 0};
  return [
    for (final c in uniColleges)
      () {
        final bs = _num(base[c.id], c.base);
        final unis = <UniAt>[
          for (final u in uniUnis)
            if (u.only == null || u.only!.contains(c.id))
              () {
                final home = u.prov == gov, o = _num(off[u.id], u.off);
                final cut = uniR1(bs + o + (home ? 0 : outside)),
                    m = uniR1(avg - cut);
                return (
                  uid: u.id,
                  un: u.name,
                  prov: u.prov,
                  home: home,
                  cut: cut,
                  m: m,
                  o: o,
                  st: m >= uniSafe ? 'safe' : (m >= uniNear ? 'maybe' : 'hard'),
                );
              }(),
        ];
        // stable sort: home first, then the strongest university
        final idx = [for (var i = 0; i < unis.length; i++) i]
          ..sort((a, b) {
            final h = (unis[b].home ? 1 : 0) - (unis[a].home ? 1 : 0);
            if (h != 0) return h;
            final o = unis[b].o.compareTo(unis[a].o);
            return o != 0 ? o : a.compareTo(b);
          });
        final sorted = [for (final i in idx) unis[i]];
        final st = sorted.fold(
          'hard',
          (a, u) => rank[u.st]! > rank[a]! ? u.st : a,
        );
        final pick = sorted.where((u) => u.st == st).firstOrNull;
        final easiest = sorted.reduce((a, u) => u.cut < a.cut ? u : a);
        return (
          c: c,
          unis: sorted,
          st: st,
          pick: pick,
          easiest: easiest,
          gap: uniR1(easiest.cut - avg),
          priv: null,
          alt: pv[c.id],
        );
      }(),
  ];
}

double uniClampAvg(num v) => uniR1(min(100, max(50, v)));
