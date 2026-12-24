import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/my_room_sound/room_sound.dart';

/// Per-device ambience, independent of the study/reward clock.
class BaghdadWeather extends ChangeNotifier {
  BaghdadWeather({this.silent = false});
  final bool silent;
  static const key = 'akadmy:baghdad:weather:v1';
  final _random = Random();
  SharedPreferences? _prefs;
  bool sunset = false, storm = false, sound = false, moving = true;
  double rain = .55, rainVolume = .45, power = .55;
  double thunderVolume = .45, flash = .45;
  bool _visible = true, _closed = false;
  int strike = 0;
  Timer? _next, _echo;

  Future<void> restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (_closed) return;
      _prefs = p;
      final m = jsonDecode(p.getString(key) ?? '{}');
      if (m is Map) {
        double value(String name, double fallback) {
          final v = m[name];
          return v is num ? v.toDouble().clamp(0.0, 1.0) : fallback;
        }

        sunset = m['sunset'] == true;
        sound = m['sound'] == true;
        storm = m['storm'] == true;
        moving = m['moving'] != false;
        rain = value('rain', rain);
        rainVolume = value('rainVolume', rainVolume);
        thunderVolume = value('thunderVolume', thunderVolume);
        power = value('power', power);
        flash = value('flash', flash);
      }
    } catch (_) {}
    if (!_closed) update(save: false);
  }

  void visible(bool on) {
    if (_visible == on) return;
    _visible = on;
    update(save: false);
  }

  void update({bool save = true}) {
    if (_closed) return;
    if (save) {
      unawaited(
        _prefs?.setString(
          key,
          jsonEncode({
            'sunset': sunset,
            'sound': sound,
            'storm': storm,
            'moving': moving,
            'rain': rain,
            'rainVolume': rainVolume,
            'thunderVolume': thunderVolume,
            'power': power,
            'flash': flash,
          }),
        ),
      );
    }
    if (!_visible || !storm) {
      _next?.cancel();
      _next = null;
      _echo?.cancel();
    } else {
      _next ??= Timer(const Duration(milliseconds: 1700), _strike);
    }
    if (!sound) _echo?.cancel();
    if (!silent) {
      if (sound && _visible) {
        unawaited(
          roomSoundPlay(
            storm ? 'storm' : 'rain',
            volume: rain == 0 ? 0 : rainVolume * (.55 + rain * .45),
            thunder: storm ? thunderVolume : 0,
          ),
        );
      } else {
        unawaited(roomSoundStop());
      }
    }
    notifyListeners();
  }

  void preview() {
    if (_closed || !_visible || !storm) return;
    sound = true;
    update();
    _next?.cancel();
    _strike();
  }

  void _strike() {
    if (_closed || !_visible || !storm) return;
    strike++;
    notifyListeners();
    final near = (power + (_random.nextDouble() - .5) * .22).clamp(0.0, 1.0);
    _echo?.cancel();
    if (sound && !silent) {
      _echo = Timer(
        Duration(milliseconds: (450 + 2100 * (1 - near)).round()),
        () {
          if (_visible && !_closed && storm && sound && thunderVolume > 0) {
            unawaited(roomThunder(near));
          }
        },
      );
    }
    // A stronger storm brings the strikes closer as well as more often.
    final seconds = 12 + (1 - power) * 25 + _random.nextInt(10);
    _next = Timer(Duration(seconds: seconds.round()), _strike);
  }

  @override
  void dispose() {
    _closed = true;
    _next?.cancel();
    _echo?.cancel();
    if (!silent) unawaited(roomSoundStop());
    super.dispose();
  }
}
