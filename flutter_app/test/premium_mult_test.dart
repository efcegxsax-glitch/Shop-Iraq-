import 'package:academy_app/data/points.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final p = Points.instance;
  final later = DateTime.now().millisecondsSinceEpoch + 86400000 * 10;
  tearDown(() => p.debugRead = null);

  Future<int> mult(Object? premium, Object? cfg) {
    p.debugRead = (path) async {
      if (path.startsWith('premium/')) return premium;
      if (path == 'premCfg') return cfg;
      return null;
    };
    return p.debugPremiumMult();
  }

  test('premium doubles the timers\' points', () async {
    expect(await mult({'until': later}, {'price': 500}), 2);
    expect(await mult({'until': later}, {'mult': 3}), 3);
    // given for good by the panel
    expect(await mult({'at': 1}, null), 2);
  });

  test('no premium, an ended one, or the panel switched ×2 off', () async {
    expect(await mult(null, {}), 1);
    expect(await mult({'until': 1000}, {}), 1);
    expect(
      await mult(
        {'until': later},
        {
          'f': {'mult': false},
        },
      ),
      1,
    );
  });

  test('premium is read with the student\'s sign-in, not as a guest', () async {
    final asked = <String>[];
    p.debugRead = (path) async {
      asked.add(path);
      return path.startsWith('premium/') ? {'until': later} : {};
    };
    expect(await p.debugPremiumMult(), 2);
    expect(asked.first, startsWith('premium/'));
  });

  test('a refused read counts as no premium, never an error', () async {
    p.debugRead = (path) async => throw Exception('read 401');
    expect(await p.debugPremiumMult(), 1);
  });
}
