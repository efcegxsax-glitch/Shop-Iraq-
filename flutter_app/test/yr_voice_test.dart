import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/yr_voice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const now = 1000000000;

  test('only fresh rows with a session count as on the line', () {
    final r = yrVoiceFresh({
      'a': {'n': 'علي', 's': 'x1', 'at': now - 1000},
      'b': {'n': 'زينب', 's': 'x2', 'at': now - yrVoiceStale - 1},
      'c': {'n': 'حسن', 'at': now},
      'd': 'bad',
    }, now);
    expect(r.keys, ['a']);
    expect(yrVoiceFresh(null, now), isEmpty);
  });

  test('inbox: unread messages, oldest first', () {
    final box = {
      'b': {
        'k2': {'t': 'ice', 'd': '{}', 'at': 30, 's': 's'},
        'k1': {'t': 'offer', 'd': 'v=0', 'at': 10, 's': 's'},
      },
      'c': {
        'k3': {'t': 'bye', 'd': '', 'at': 20, 's': 's'},
      },
    };
    final l = yrVoiceInbox(box, {'c/k3'});
    expect(l.map((m) => m['key']), ['b/k1', 'b/k2']);
    expect(l.first['from'], 'b');
    expect(l.first['k'], 'k1');
    expect(yrVoiceInbox('x', {}), isEmpty);
  });

  test('presence from the room poll before joining', () {
    Auth.instance.uid = 'me';
    addTearDown(() => Auth.instance.uid = null);
    final v = YrVoice('r1', now: () => now);
    var n = 0;
    v.addListener(() => n++);
    v.presence({
      'a': {'n': 'علي', 's': 'x', 'at': now},
    });
    expect(v.peers.keys, ['a']);
    expect(v.joined, isFalse);
    expect(v.stateOf('me'), 'me');
    expect(v.stateOf('a'), 'new');
    expect(n, 1);
    v.dispose();
  });
}
