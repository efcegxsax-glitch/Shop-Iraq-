import 'dart:typed_data';

import 'package:academy_app/widgets/alarm/alarm_wav.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('alarm wav: a valid loud 2 s mono clip', () {
    final b = alarmWav();
    expect(String.fromCharCodes(b.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(b.sublist(8, 12)), 'WAVE');
    expect(b.length, 44 + 22050 * alarmRoundMs ~/ 1000 * 2);
    final d = b.buffer.asByteData();
    var peak = 0;
    for (var i = 44; i < b.length; i += 2) {
      final v = d.getInt16(i, Endian.little).abs();
      if (v > peak) peak = v;
    }
    expect(peak, greaterThan(20000));
    // the end of the round is quiet, so the loop has a gap
    expect(d.getInt16(b.length - 2, Endian.little), 0);
  });
}
