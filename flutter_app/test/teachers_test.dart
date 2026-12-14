import 'package:academy_app/screens/teachers_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('channels are parsed and checked like the website', () {
    final yt = parseChannels({
      'a': {
        'id': 'UCPNNntWqHsaKkUavnFRkYzQ',
        'n': 'حسين',
        's': 'الفيزياء',
        'o': 2,
      },
      'b': {
        'id': 'UCc79PeNIhSunHobfSgWAEng',
        'n': 'رفل',
        's': 'العربي',
        'o': 1,
      },
      'bad': {'id': 'not-a-channel', 'n': 'x'},
    }, youtube: true);
    expect(yt.map((c) => c.name), ['رفل', 'حسين']);
    final tg = parseChannels({
      'x': {'u': 'teacher_mh', 'n': 'حسين'},
      'y': {'u': '1bad', 'n': 'no'},
    }, youtube: false);
    expect(tg.single.id, 'teacher_mh');
  });
}
