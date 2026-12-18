import 'package:academy_app/data/stages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every year from sixth primary to sixth preparatory', () {
    expect(stages.first.label, 'سادس ابتدائي');
    expect(stages.length, 10);
    expect(stages.map((s) => s.id).toSet().length, 10);
    // the website's two values stay as they were
    expect(gradeLabel('scientific'), 'سادس علمي');
    expect(gradeLabel('literary'), 'سادس أدبي');
    expect(gradeLabel(''), 'سادس علمي');
    expect(gradeLabel('nonsense'), 'سادس علمي');
    expect(gradeLabel('g2m'), 'ثاني متوسط');
    expect(gradeShort('literary'), 'أدبي');
    expect(gradeShort('scientific'), 'علمي');
    expect(gradeShort('g6p'), 'سادس ابتدائي');
    expect(resStageFor('g5l'), 'fifth-literary');
    expect(resStageFor('g1m'), isNull);
    expect(twinStageFor('g4s'), 'fourth');
    expect(twinStageFor('g3m'), 'third-mid');
    expect(twinStageFor('g6p'), 'sixth-science');
  });
}
