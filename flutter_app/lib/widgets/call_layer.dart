import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'ak_icon.dart';
import '../data/calls.dart';
import '../screens/account_pages.dart' show Avatar;
import 'common.dart';

/// The call screen over the whole app (website calls.js _clRender): ringing,
/// answering, the timer, mute, speaker, the security code, the points ring, a
/// small pill while minimised, and a goodbye line at the end.
class CallLayer extends StatefulWidget {
  const CallLayer({super.key, required this.child});
  final Widget child;
  @override
  State<CallLayer> createState() => _CallLayerState();
}

class _CallLayerState extends State<CallLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();
  StreamSubscription? _toasts;

  @override
  void initState() {
    super.initState();
    _toasts = Calls.instance.toasts.stream.listen(
      (t) => appMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(t)),
      ),
    );
  }

  @override
  void dispose() {
    _toasts?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Calls.instance,
    builder: (context, _) {
      final k = Calls.instance;
      final c = k.cur;
      return Stack(
        children: [
          widget.child,
          if (c != null && c.min && c.st != 'in')
            _pill(c)
          else if (c != null)
            Positioned.fill(child: _screen(c))
          else if (k.bye != null)
            Positioned.fill(child: _byeScreen(k)),
        ],
      );
    },
  );

  static const _gold = Color(0xFFE9C987);

  Widget _pill(Call c) => Positioned(
    top: MediaQuery.paddingOf(context).top + 8,
    left: 0,
    right: 0,
    child: Center(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: Calls.instance.maximize,
          child: Ink(
            padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F3523), AppColors.green],
              ),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: _gold.withValues(alpha: .7)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 14,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _pulse,
                  builder: (_, child) => Container(
                    padding: EdgeInsets.all(2 + 2 * _pulse.value),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _gold.withValues(alpha: .3 * (1 - _pulse.value)),
                    ),
                    child: child,
                  ),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: _gold,
                    ),
                    child: const Icon(
                      Icons.call,
                      color: AppColors.greenDark,
                      size: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  c.otherName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  c.st == 'on' ? callClock(c.secs) : '...',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: _gold,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _bg({required Widget child}) => Material(
    color: Colors.transparent,
    child: Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0B2219), Color(0xFF15412F), Color(0xFF0A1C15)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(top: -120, left: -80, child: _ringDeco(320, .08)),
          Positioned(bottom: -140, right: -100, child: _ringDeco(360, .06)),
          SafeArea(child: child),
        ],
      ),
    ),
  );

  Widget _ringDeco(double d, double a) => Container(
    width: d,
    height: d,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: _gold.withValues(alpha: a), width: 26),
    ),
  );

  Widget _orb(Call? c, String name, String avatar, {bool ringing = false}) {
    const size = 128.0;
    return SizedBox(
      width: 270,
      height: 250,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (_, _) {
          final talk = c?.level ?? 0;
          return Stack(
            alignment: Alignment.center,
            children: [
              if (ringing)
                for (var i = 0; i < 3; i++)
                  Builder(
                    builder: (_) {
                      final t = (_pulse.value + i / 3) % 1;
                      return Container(
                        width: size + t * 130,
                        height: size + t * 130,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _gold.withValues(alpha: (1 - t) * .55),
                            width: 2,
                          ),
                        ),
                      );
                    },
                  ),
              // the far side's voice makes the halo grow
              Container(
                width: size + 22 + talk * 56,
                height: size + 22 + talk * 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      _gold.withValues(alpha: .18 + talk * .3),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [_gold, AppColors.copper],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .35),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Avatar(src: avatar, name: name, size: size),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(IconData ic, String t, {Color? color}) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: color ?? Colors.white.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: .12)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkIcon(ic, size: 15, color: Colors.white),
        const SizedBox(width: 5),
        Text(t, style: const TextStyle(color: Colors.white, fontSize: 12.5)),
      ],
    ),
  );

  Widget _round(
    IconData ic,
    String label,
    VoidCallback? f, {
    Color? color,
    bool on = false,
    double level = 0,
    double size = 64,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Stack(
        alignment: Alignment.center,
        children: [
          if (level > .05)
            Container(
              width: size + level * 18,
              height: size + level * 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _gold.withValues(alpha: .2),
              ),
            ),
          SizedBox(
            width: size,
            height: size,
            child: Material(
              shape: const CircleBorder(),
              color: on ? _gold : color ?? Colors.white.withValues(alpha: .12),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: f,
                child: AkIcon(
                  ic,
                  size: size * .43,
                  color: on ? AppColors.greenDark : Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        label,
        style: TextStyle(
          color: Colors.white.withValues(alpha: .8),
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );

  Widget _bars(int q) => Row(
    textDirection: TextDirection.ltr,
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      for (var i = 0; i < 3; i++)
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          width: 4,
          height: 6.0 + i * 5,
          decoration: BoxDecoration(
            color: i < q ? (q == 1 ? AppColors.red : _gold) : Colors.white24,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ],
  );

  Widget _screen(Call c) {
    final k = Calls.instance;
    final ringing = c.st == 'out' || c.st == 'in';
    final status =
        const {
          'out': 'جاي يرن...',
          'in': 'مكالمة صوتية واردة',
          'connecting': 'جاي يتصل...',
          'reconnect': 'جاي يرجع الاتصال...',
        }[c.st] ??
        callClock(c.secs);
    final talking = c.st == 'on' || c.st == 'reconnect';
    final left = callBlockS - (c.secs % callBlockS);
    return _bg(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Row(
              children: [
                if (c.st != 'in')
                  IconButton(
                    tooltip: 'تصغير',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: .1),
                    ),
                    onPressed: k.minimize,
                    icon: const Icon(
                      Icons.keyboard_arrow_down,
                      color: Colors.white,
                      size: 28,
                    ),
                  )
                else
                  const SizedBox(width: 48),
                Expanded(
                  child: Center(
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: .08),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: k.toggleCode,
                      icon: const Icon(Icons.lock, size: 14, color: _gold),
                      label: const Text(
                        'مشفّرة بين الطرفين',
                        style: TextStyle(color: Colors.white, fontSize: 12.5),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 48, child: Center(child: _bars(c.q))),
              ],
            ),
          ),
          if (c.showCode)
            GestureDetector(
              onTap: k.toggleCode,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _gold.withValues(alpha: .4)),
                ),
                child: Column(
                  children: [
                    const Text(
                      'رمز الأمان',
                      style: TextStyle(color: _gold, fontSize: 12.5),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      c.code.isEmpty ? 'يطلع بعد ما يرد' : c.code,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'الصوت يروح مشفّر من تلفونك لتلفونه مباشرة، ولا أحد بالنص '
                      'يكدر يسمعه، حتى إحنا. إذا هذا الرقم نفسه عند صاحبك، '
                      'فمكالمتكم ما يسمعها غيركم.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: 6),
                  _orb(c, c.otherName, c.otherAvatar, ringing: ringing),
                  Text(
                    c.otherName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: c.st == 'on'
                          ? _gold.withValues(alpha: .16)
                          : Colors.white.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      status,
                      textDirection: c.st == 'on'
                          ? TextDirection.ltr
                          : TextDirection.rtl,
                      style: TextStyle(
                        color: c.st == 'reconnect'
                            ? AppColors.copperLight
                            : c.st == 'on'
                            ? _gold
                            : Colors.white70,
                        fontSize: 16,
                        fontWeight: c.st == 'on'
                            ? FontWeight.w900
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (c.otherMuted && c.st == 'on')
                    _chip(Icons.mic_off, 'كاتم الصوت'),
                  if (c.net != null && talking)
                    _chip(
                      Icons.network_check,
                      c.net!.text,
                      color: c.net!.lvl == 'lost'
                          ? AppColors.red.withValues(alpha: .7)
                          : AppColors.copper.withValues(alpha: .7),
                    ),
                  if (talking)
                    Container(
                      margin: const EdgeInsets.fromLTRB(32, 18, 32, 0),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            _gold.withValues(alpha: .16),
                            Colors.white.withValues(alpha: .05),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _gold.withValues(alpha: .3)),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 42,
                            height: 42,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox.expand(
                                  child: CircularProgressIndicator(
                                    value: 1 - left / callBlockS,
                                    strokeWidth: 4,
                                    color: _gold,
                                    backgroundColor: Colors.white12,
                                  ),
                                ),
                                const Icon(
                                  Icons.stars_rounded,
                                  color: _gold,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '+$callBlockPts نقاط بعد ${callClock(left)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'جمعت بهذي المكالمة: ${c.pts}',
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .07),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: Colors.white.withValues(alpha: .1)),
            ),
            child: c.st == 'in'
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _round(
                        Icons.call_end,
                        'رفض',
                        k.decline,
                        color: AppColors.red,
                        size: 70,
                      ),
                      AnimatedBuilder(
                        animation: _pulse,
                        builder: (_, child) => Transform.translate(
                          offset: Offset(
                            0,
                            -6 * math.sin(_pulse.value * 2 * math.pi).abs(),
                          ),
                          child: child,
                        ),
                        child: _round(
                          Icons.call,
                          'رد',
                          k.accept,
                          color: const Color(0xFF22A45D),
                          size: 70,
                        ),
                      ),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      if (!kIsWeb)
                        _round(
                          Icons.volume_up,
                          'السماعة',
                          k.toggleSpeaker,
                          on: c.spk,
                        ),
                      _round(
                        c.muted ? Icons.mic_off : Icons.mic,
                        c.muted ? 'مكتوم' : 'كتم',
                        c.stream == null ? null : k.toggleMute,
                        on: c.muted,
                        level: c.muted ? 0 : c.myLevel,
                      ),
                      _round(
                        Icons.call_end,
                        'إنهاء',
                        k.hangup,
                        color: AppColors.red,
                        size: 70,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _byeScreen(Calls k) => IgnorePointer(
    child: _bg(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .08),
                border: Border.all(
                  color: _gold.withValues(alpha: .4),
                  width: 2,
                ),
              ),
              child: const Icon(Icons.call_end, color: _gold, size: 44),
            ),
            const SizedBox(height: 16),
            Text(
              k.bye! + (k.byeSecs > 0 ? ' · ${callClock(k.byeSecs)}' : ''),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (k.byePts > 0)
              _chip(
                Icons.stars,
                'ربحت ${k.byePts} نقطة من المكالمة',
                color: AppColors.copper,
              ),
          ],
        ),
      ),
    ),
  );
}
