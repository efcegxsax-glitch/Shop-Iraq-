import 'package:akadmy/data.dart';
import 'package:akadmy/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Arabic counts and times', () {
    expect(newsCount(1), 'خبر واحد');
    expect(newsCount(2), 'خبرين');
    expect(newsCount(6), '6 أخبار');
    expect(newsCount(14), '14 خبر');
    final now = DateTime.now().millisecondsSinceEpoch;
    expect(timeAgo(now - 2 * 86400000 - 1000), 'قبل يومين');
    expect(timeAgo(now - 86400000 - 1000), 'قبل يوم');
  });

  test('a news without its own picture gets the default one', () {
    final n = News.fromJson('1', {'title': 'جلسة مجلس النواب', 'image': 'http://x'});
    expect(n.image, isNull);
    expect(n.fallbackAsset, 'assets/news/parliament.jpg');
    expect(News.fromJson('2', {'isUrgent': true}).fallbackAsset, 'assets/news/urgent.jpg');
  });

  testWidgets('eight tabs, the same as the live app', (t) async {
    await t.pumpWidget(const AkadmyApp());
    for (final name in ['الرئيسية', 'الملازم', 'العطل', 'الأوائل', 'المعلم', 'المتجر', 'الرسائل', 'حسابي']) {
      expect(find.text(name), findsWidgets);
    }
  });
}
