import 'package:academy_app/screens/section_pages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the timers have their own group in المزيد', () {
    final g = moreSections.firstWhere((s) => s.$1 == 'المؤقتات');
    expect(
      [for (final i in g.$3) i.title],
      [
        'قطار الدراسة',
        'ضوّي العراق',
        'شناشيل',
        'غرفتي',
        'مطر بغداد',
        'شباك العاصفة',
        'ساعة الحصاد',
        'بوصلة الدراسة',
        'المؤقت',
        'وضع التركيز',
        'بغداد تنوّر بدراستك',
        'إعدادات المؤقتات',
      ],
    );
    final all = [for (final s in moreSections) ...s.$3.map((i) => i.title)];
    for (final t in [
      'قطار الدراسة',
      'ضوّي العراق',
      'شناشيل',
      'غرفتي',
      'مطر بغداد',
      'شباك العاصفة',
      'ساعة الحصاد',
      'بوصلة الدراسة',
      'المؤقت',
      'وضع التركيز',
    ]) {
      expect(all.where((x) => x == t).length, 1, reason: t);
    }
    expect(moreSections.indexOf(g), 1); // right after دراستي
  });
}
