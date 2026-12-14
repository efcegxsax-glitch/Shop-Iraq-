import 'package:flutter_test/flutter_test.dart';
import 'package:academy_app/data/vent_filter.dart';

void main() {
  test('same answers as the website filter (js/ventfilter.js run in node)', () {
    const cases = <(String, String?, List<String>, bool)>[
      ("الكلب بالحديقة", null, [], false),
      ("يا كلب", "bad", ["كلب", "يا كلب"], false),
      ("انت غبي", "bad", ["غبي", "انت غبي"], false),
      ("ك.ل.ب", null, [], false),
      ("ك ل ب", null, [], false),
      ("هذا حمار", "bad", ["حمار", "هذا حمار"], false),
      ("يلعن ابوك", "bad", ["يلعن", "يلعن ابوك"], false),
      ("fuck you", "sex", ["fuck", "fuck"], false),
      ("f u c k", "sex", ["fuck"], false),
      ("sh1t man", "bad", ["shit"], false),
      ("سكسسسس", "sex", ["سكس"], false),
      ("زبون محترم", null, [], false),
      ("بعير بالصحراء", null, [], false),
      ("اريد اموت", null, [], true),
      ("I want to kill myself", null, [], true),
      ("الامتحان صعب وتعبت", null, [], false),
      ("وياااا غبيه", null, [], false),
      ("كَلْبٌ", null, [], false),
      ("بالسكس", "sex", ["سكس"], false),
      ("عندي بكس", null, [], false),
      ("pornhub link", "sex", ["pornhub"], false),
      ("ابن الحرام", "bad", ["ابن الحرام"], false),
      ("kos omak", "sex", ["kos"], false),
      ("مطي", null, [], false),
      ("يامطي", "bad", ["مطي"], false),
      ("الحيوان الاليف", null, [], false),
    ];
    for (final (text, kind, words, danger) in cases) {
      final r = ventCheck(text);
      expect([r.kind, r.words, r.danger], [kind, words, danger], reason: text);
    }
  });
}
