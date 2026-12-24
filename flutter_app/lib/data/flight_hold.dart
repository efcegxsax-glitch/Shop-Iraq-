import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'study_block.dart';

/// رحلة الطالب الجوية and the study sessions (study_block.dart): the plane
/// flies on (others see it on the map), but its minutes count only up to a
/// stop every [blockMax] minutes; from a «كمّل» they count again. One asleep
/// on a 12-hour flight gets 90 minutes, not 12 hours.
///
/// Times are the flight's own (ms since it took off).
class FlightHold {
  final String fid;

  /// Where the counted part started, where it stops, and what was counted
  /// before it.
  int seg, next, got;
  FlightHold(this.fid, {this.seg = 0, int? next, this.got = 0})
    : next = next ?? blockMax * 60000;

  static const key = 'isp_fl_hold';

  /// At a stop: the minutes don't count until «كمّل».
  bool waiting(int el, int du) => next < du && el >= next;

  /// «كمّل» at [at] (the flight's time).
  void more(int at) {
    if (at < next) return;
    got += next - seg;
    seg = at;
    next = at + blockMax * 60000;
  }

  /// The minutes (ms) counted by [el].
  int counted(int el) => got + math.max(0, math.min(el, next) - seg);

  Map<String, Object?> toJson() => {
    'fid': fid,
    'seg': seg,
    'next': next,
    'got': got,
  };

  static FlightHold? fromJson(Object? j) {
    if (j is! Map || j['fid'] is! String) return null;
    int n(String k) => j[k] is num ? (j[k] as num).toInt() : 0;
    return FlightHold(
      j['fid'] as String,
      seg: n('seg'),
      next: n('next'),
      got: n('got'),
    );
  }

  static Future<FlightHold?> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      return fromJson(jsonDecode(p.getString(key) ?? 'null'));
    } catch (_) {
      return null;
    }
  }

  Future<void> save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(key, jsonEncode(toJson()));
    } catch (_) {}
  }
}
