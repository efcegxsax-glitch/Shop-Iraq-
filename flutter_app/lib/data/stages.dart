/// The school years a student can pick, from سادس ابتدائي to سادس إعدادي.
///
/// Sixth preparatory keeps the website's two values ('scientific',
/// 'literary') so old accounts, the website and the admin panel read them
/// as before; the other years are new values the website shows as they are.
typedef Stage = ({String id, String label, String group});

const stages = <Stage>[
  (id: 'g6p', label: 'سادس ابتدائي', group: 'الابتدائية'),
  (id: 'g1m', label: 'أول متوسط', group: 'المتوسطة'),
  (id: 'g2m', label: 'ثاني متوسط', group: 'المتوسطة'),
  (id: 'g3m', label: 'ثالث متوسط', group: 'المتوسطة'),
  (id: 'g4s', label: 'رابع علمي', group: 'الإعدادية'),
  (id: 'g4l', label: 'رابع أدبي', group: 'الإعدادية'),
  (id: 'g5s', label: 'خامس علمي', group: 'الإعدادية'),
  (id: 'g5l', label: 'خامس أدبي', group: 'الإعدادية'),
  (id: 'scientific', label: 'سادس علمي', group: 'الإعدادية'),
  (id: 'literary', label: 'سادس أدبي', group: 'الإعدادية'),
];

const stageGroups = ['الابتدائية', 'المتوسطة', 'الإعدادية'];

bool isStage(String g) => stages.any((s) => s.id == g);

/// The year's name; an empty or unknown value reads as سادس علمي, as the
/// website does.
String gradeLabel(String g) => stages
    .firstWhere((s) => s.id == g, orElse: () => stages[stages.length - 2])
    .label;

/// The short name on a leaderboard row: علمي / أدبي for sixth, else the year.
String gradeShort(String g) => g == 'literary'
    ? 'أدبي'
    : !isStage(g) || g == 'scientific'
    ? 'علمي'
    : gradeLabel(g);

/// The study material's stage for this year, if it has one.
String? resStageFor(String g) => switch (g) {
  'literary' => 'sixth-literary',
  'g5s' => 'fifth-science',
  'g5l' => 'fifth-literary',
  'scientific' || '' => 'sixth-science',
  _ => null,
};

/// The study twin's stage for this year (its list goes down to ثالث متوسط).
String twinStageFor(String g) => switch (g) {
  'literary' => 'sixth-literary',
  'g5s' => 'fifth-science',
  'g5l' => 'fifth-literary',
  'g4s' || 'g4l' => 'fourth',
  'g3m' => 'third-mid',
  _ => 'sixth-science',
};
