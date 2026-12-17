import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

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

  Widget _pill(Call c) => Positioned(
    top: MediaQuery.paddingOf(context).top + 8,
    left: 0,
    right: 0,
    child: Center(
      child: Material(
        color: AppColors.green,
        borderRadius: BorderRadius.circular(30),
        elevation: 6,
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: Calls.instance.maximize,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.call, color: Colors.white, size: 18),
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
                  style: const TextStyle(color: Colors.white70),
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
          colors: [Color(0xFF0E2A20), Color(0xFF15412F), Color(0xFF0B1F18)],
        ),
      ),
      child: SafeArea(child: child),
    ),
  );

  Widget _orb(Call? c, String name, String avatar, {bool ringing = false}) {
    const size = 132.0;
    return SizedBox(
      width: 260,
      height: 260,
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
                        width: size + t * 120,
                        height: size + t * 120,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.copperLight.withValues(
                              alpha: (1 - t) * .5,
                            ),
                            width: 2,
                          ),
                        ),
                      );
                    },
                  ),
              // the far side's voice makes the halo grow
              Container(
                width: size + 18 + talk * 50,
                height: size + 18 + talk * 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.green.withValues(alpha: .25 + talk * .35),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.copper,
                ),
                child: Avatar(src: avatar, name: name, size: size),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(IconData ic, String t, {Color color = Colors.white24}) =>
      Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ic, size: 15, color: Colors.white),
            const SizedBox(width: 5),
            Text(
              t,
              style: const TextStyle(color: Colors.white, fontSize: 12.5),
            ),
          ],
        ),
      );

  Widget _round(
    IconData ic,
    String label,
    VoidCallback? f, {
    Color color = Colors.white24,
    bool on = false,
    double level = 0,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Stack(
        alignment: Alignment.center,
        children: [
          if (level > .05)
            Container(
              width: 66 + level * 18,
              height: 66 + level * 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .15),
              ),
            ),
          SizedBox(
            width: 66,
            height: 66,
            child: Material(
              shape: const CircleBorder(),
              color: on ? Colors.white : color,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: f,
                child: Icon(
                  ic,
                  size: 28,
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
        style: const TextStyle(color: Colors.white70, fontSize: 12.5),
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
            color: i < q
                ? (q == 1 ? AppColors.red : Colors.white)
                : Colors.white24,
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
                    onPressed: k.minimize,
                    icon: const Icon(
                      Icons.keyboard_arrow_down,
                      color: Colors.white,
                      size: 30,
                    ),
                  )
                else
                  const SizedBox(width: 48),
                Expanded(
                  child: Center(
                    child: TextButton.icon(
                      onPressed: k.toggleCode,
                      icon: const Icon(
                        Icons.lock,
                        size: 14,
                        color: Colors.white70,
                      ),
                      label: const Text(
                        'مشفّرة بين الطرفين',
                        style: TextStyle(color: Colors.white70, fontSize: 12.5),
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
                margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    const Text(
                      'رمز الأمان',
                      style: TextStyle(color: Colors.white70, fontSize: 12.5),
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
                  const SizedBox(height: 10),
                  _orb(c, c.otherName, c.otherAvatar, ringing: ringing),
                  Text(
                    c.otherName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    status,
                    textDirection: c.st == 'on'
                        ? TextDirection.ltr
                        : TextDirection.rtl,
                    style: TextStyle(
                      color: c.st == 'reconnect'
                          ? AppColors.copperLight
                          : Colors.white70,
                      fontSize: 16,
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
                      margin: const EdgeInsets.fromLTRB(40, 18, 40, 0),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 38,
                            height: 38,
                            child: CircularProgressIndicator(
                              value: 1 - left / callBlockS,
                              strokeWidth: 4,
                              color: AppColors.copperLight,
                              backgroundColor: Colors.white12,
                            ),
                          ),
                          const SizedBox(width: 10),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 26),
            child: c.st == 'in'
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _round(
                        Icons.call_end,
                        'رفض',
                        k.decline,
                        color: AppColors.red,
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
            const Icon(Icons.call_end, color: Colors.white54, size: 56),
            const SizedBox(height: 14),
            Text(
              k.bye! + (k.byeSecs > 0 ? ' · ${callClock(k.byeSecs)}' : ''),
              style: const TextStyle(color: Colors.white, fontSize: 18),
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
