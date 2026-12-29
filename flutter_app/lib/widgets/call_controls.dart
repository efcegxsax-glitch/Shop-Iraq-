part of 'call_layer.dart';

class _Header extends StatelessWidget {
  const _Header({required this.call, required this.onQuality});
  final Call call;
  final VoidCallback onQuality;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18),
    child: Row(
      children: [
        SizedBox.square(
          dimension: 48,
          child: call.st == 'in'
              ? null
              : IconButton(
                  tooltip: 'تصغير',
                  onPressed: Calls.instance.minimize,
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: .075),
                    side: const BorderSide(color: Colors.white12),
                  ),
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: _ice,
                    size: 28,
                  ),
                ),
        ),
        Expanded(
          child: Center(
            child: TextButton(
              onPressed: Calls.instance.toggleCode,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_rounded, size: 16, color: _mint),
                    const SizedBox(width: 7),
                    Text('مشفّرة بين الطرفين', style: _font(16.5)),
                  ],
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'جودة الاتصال',
          onPressed: onQuality,
          icon: Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.ltr,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (int i = 0; i < 3; i++)
                Container(
                  width: 4.5,
                  height: 6 + i * 5.5,
                  margin: const EdgeInsets.symmetric(horizontal: 1.7),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: i >= call.q
                        ? Colors.white24
                        : call.q == 1
                        ? _coral
                        : _mint,
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF38232D),
        border: Border.all(color: const Color(0x55FF8582)),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: const Color(0xFFFFA69E)),
          const SizedBox(width: 7),
          Text(label, style: _font(14, color: const Color(0xFFFFC2B9))),
        ],
      ),
    ),
  );
}

class _Dock extends StatelessWidget {
  const _Dock({required this.call, required this.calm});
  final Call call;
  final bool calm;
  @override
  Widget build(BuildContext context) {
    final k = Calls.instance;
    final incoming = call.st == 'in';
    return LayoutBuilder(
      builder: (context, box) {
        final size = (box.maxHeight * .58).clamp(48.0, 76.0);
        Widget action(
          String title,
          IconData icon,
          VoidCallback? tap, {
          bool? on,
          Color? tone,
          bool danger = false,
        }) {
          final diameter = danger || incoming ? size * 1.21 : size;
          final selected = on == true;
          final fill = danger ? _coral : tone ?? _mint;
          final strong = danger || incoming;
          final colors = strong
              ? (danger
                    ? const [
                        Color(0xFFFF7770),
                        Color(0xFFFD504D),
                        Color(0xFFE83440),
                      ]
                    : const [
                        Color(0xFF6EFFCE),
                        Color(0xFF20D494),
                        Color(0xFF12A578),
                      ])
              : selected
              ? [Color.lerp(fill, Colors.white, .43)!, fill, fill]
              : const [Color(0xFF2A3E4A), Color(0xFF1D303B), Color(0xFF182A35)];
          final duration = calm
              ? Duration.zero
              : const Duration(milliseconds: 215);
          return Expanded(
            child: Semantics(
              label: title,
              button: true,
              toggled: on,
              enabled: tap != null,
              onTap: tap,
              excludeSemantics: true,
              child: InkWell(
                onTap: tap,
                borderRadius: BorderRadius.circular(52),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      height: size * 1.23,
                      child: Center(
                        child: AnimatedContainer(
                          duration: duration,
                          curve: Curves.easeOutCubic,
                          width: diameter,
                          height: diameter,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: colors,
                            ),
                            border: Border.all(
                              color: strong || selected
                                  ? Colors.white38
                                  : Colors.white12,
                            ),
                            boxShadow: [
                              BoxShadow(
                                blurRadius: 20,
                                offset: const Offset(0, 4),
                                color: fill.withValues(
                                  alpha: strong
                                      ? .22
                                      : selected
                                      ? .14
                                      : 0,
                                ),
                              ),
                              BoxShadow(
                                spreadRadius: strong ? 5 : 0,
                                color: fill.withValues(alpha: strong ? .08 : 0),
                              ),
                            ],
                          ),
                          child: AnimatedSwitcher(
                            duration: duration,
                            child: Icon(
                              icon,
                              key: ValueKey(icon),
                              size: diameter * .51,
                              color: selected
                                  ? _ink
                                  : tap == null
                                  ? Colors.white54
                                  : Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: size * .14),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            title,
                            maxLines: 1,
                            style: _font(
                              size * .235,
                              color: danger
                                  ? const Color(0xFFFFD8D6)
                                  : selected
                                  ? fill
                                  : _ice,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Padding(
          padding: EdgeInsets.symmetric(horizontal: box.maxWidth * .066),
          child: Row(
            children: [
              if (incoming)
                action('رد', Icons.call_rounded, k.accept)
              else
                action(
                  call.muted ? 'إلغاء الكتم' : 'كتم الصوت',
                  call.muted ? Icons.mic_off_outlined : Icons.mic_none_rounded,
                  call.stream == null ? null : k.toggleMute,
                  on: call.muted,
                  tone: _ice,
                ),
              action(
                incoming ? 'رفض' : 'إنهاء',
                Icons.call_end_rounded,
                incoming ? k.decline : k.hangup,
                danger: true,
              ),
              if (!incoming && !kIsWeb)
                action(
                  'مكبّر الصوت',
                  Icons.volume_up_outlined,
                  k.toggleSpeaker,
                  on: call.spk,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _MiniActions extends StatelessWidget {
  const _MiniActions(this.c, {required this.expand});
  final Call c;
  final VoidCallback expand;
  @override
  Widget build(BuildContext context) {
    final k = Calls.instance;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(38),
        border: Border.all(color: _mint.withValues(alpha: .28)),
      ),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'إنهاء المكالمة',
            onPressed: k.hangup,
            style: IconButton.styleFrom(
              backgroundColor: _coral,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.call_end_rounded),
          ),
          IconButton(
            tooltip: c.muted ? 'إلغاء الكتم' : 'كتم الصوت',
            onPressed: c.stream == null ? null : k.toggleMute,
            style: IconButton.styleFrom(
              backgroundColor: c.muted ? _ice : Colors.white10,
              foregroundColor: c.muted ? _ink : _ice,
              disabledForegroundColor: c.muted ? _ink : Colors.white38,
            ),
            icon: Icon(
              c.muted ? Icons.mic_off_outlined : Icons.mic_none_rounded,
              size: 22,
            ),
          ),
          Expanded(
            child: Semantics(
              label: 'تكبير المكالمة',
              button: true,
              child: InkWell(
                onTap: expand,
                child: LayoutBuilder(
                  builder: (_, box) => Align(
                    alignment: Alignment.centerLeft,
                    child: box.maxWidth >= 234
                        ? const Padding(
                            padding: EdgeInsets.only(left: 14),
                            child: Icon(
                              Icons.fullscreen_rounded,
                              color: _dim,
                              size: 25,
                            ),
                          )
                        : const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Reward extends StatelessWidget {
  const _Reward({required this.call, required this.win, required this.calm});
  final Call call;
  final AnimationController win;
  final bool calm;

  @override
  Widget build(BuildContext context) {
    final remain = callBlockS - call.secs % callBlockS;
    final total = call.pts;
    final earned = total == callBlockPts
        ? 'جمعت $total نقاط'
        : 'جمعت $total نقطة';
    return FittedBox(
      fit: BoxFit.contain,
      child: AnimatedBuilder(
        animation: win,
        builder: (_, _) {
          final active = win.isAnimating;
          final progress = active ? 1.0 : 1 - remain / callBlockS;
          final burst = active && !calm ? win.value : 0.0;
          return Semantics(
            liveRegion: active,
            child: CustomPaint(
              foregroundPainter: _Sparkles(burst),
              child: Container(
                width: 380,
                height: 107,
                padding: const EdgeInsets.fromLTRB(22, 12, 19, 16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF152735),
                      Color(0xFF132834),
                      Color(0xFF243435),
                    ],
                  ),
                  border: Border.all(
                    color: active ? _gold : const Color(0x485F988E),
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          CustomPaint(
                            size: const Size.square(50),
                            painter: _Coin(burst),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      active
                                          ? 'ربحت $callBlockPts نقاط!'
                                          : 'نقاط المكالمة',
                                      style: _font(
                                        active ? 20 : 18.5,
                                        color: active ? _gold : _ice,
                                        weight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      active
                                          ? 'انضافت لرصيدك'
                                          : total > 0
                                          ? earned
                                          : 'كل ${callBlockS ~/ 60} دقيقة',
                                      style: _font(
                                        15,
                                        color: active ? _ice : _dim,
                                        weight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (active)
                            const Icon(
                              Icons.check_circle_outline_rounded,
                              color: _mint,
                              size: 36,
                            )
                          else
                            SizedBox(
                              width: 99,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '+$callBlockPts',
                                          textDirection: TextDirection.ltr,
                                          style: _font(
                                            20,
                                            color: _gold,
                                            digits: true,
                                            weight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                        Text(
                                          'نقاط',
                                          style: _font(
                                            17,
                                            color: _gold,
                                            weight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      'بعد ${callClock(remain).padLeft(5, '0')}',
                                      style: _font(
                                        15,
                                        color: const Color(0xFFDBEBEA),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 7),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: progress, end: progress),
                      duration: calm
                          ? Duration.zero
                          : const Duration(milliseconds: 440),
                      curve: Curves.easeInOut,
                      builder: (_, value, _) => SizedBox(
                        height: 7,
                        child: Stack(
                          alignment: Alignment.centerRight,
                          children: [
                            Container(
                              height: 4.5,
                              decoration: BoxDecoration(
                                color: Colors.white12,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                            FractionallySizedBox(
                              widthFactor: value,
                              child: Container(
                                height: 4.5,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(5),
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFFFFE8A2),
                                      _gold,
                                      Color(0xFFF89C35),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Align(
                              alignment: Alignment(1 - 2 * value, 0),
                              child: const DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xFFFFEAA2),
                                  boxShadow: [
                                    BoxShadow(color: _gold, blurRadius: 6),
                                  ],
                                ),
                                child: SizedBox.square(dimension: 7),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The app-wide call layer sits above the navigator. Keep details inside it
/// so closing a call cannot leave a modal route over the next chat.
class _Details extends StatelessWidget {
  const _Details({
    required this.call,
    required this.quality,
    required this.onClose,
    required this.calm,
  });
  final Call call;
  final bool quality, calm;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final q = call.st == 'reconnect'
        ? 'جارٍ إعادة الاتصال'
        : call.st != 'on'
        ? 'بانتظار الاتصال'
        : call.q == 3
        ? 'ممتازة'
        : call.q == 2
        ? 'جيدة'
        : 'ضعيفة';
    return Material(
      color: Colors.black54,
      child: Stack(
        children: [
          ModalBarrier(
            onDismiss: onClose,
            dismissible: true,
            semanticsLabel: 'إغلاق التفاصيل',
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: calm ? 1.0 : 0.0, end: 1),
              duration: const Duration(milliseconds: 295),
              curve: Curves.easeOutCubic,
              builder: (_, v, child) => FractionalTranslation(
                translation: Offset(0, 1 - v),
                child: child,
              ),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 530),
                padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                decoration: const BoxDecoration(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                  color: Color(0xFF112D37),
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          quality
                              ? Icons.network_check
                              : Icons.lock_outline_rounded,
                          size: 32,
                          color: _mint,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          quality ? 'جودة الاتصال' : 'رمز الأمان',
                          style: _font(24),
                        ),
                        const SizedBox(height: 15),
                        if (quality)
                          Text(
                            call.net?.text ?? q,
                            style: _font(18, color: _mint),
                            textAlign: TextAlign.center,
                          )
                        else ...[
                          Text(
                            call.code.isEmpty ? 'يطلع بعد ما يرد' : call.code,
                            textDirection: call.code.isEmpty
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                            style: _font(
                              24,
                              color: _mint,
                              digits: call.code.isNotEmpty,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'قارن الرمز ويا الطرف الثاني حتى تتأكدون من أمان المكالمة.',
                            style: _font(15, color: _dim),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: _mint,
                            ),
                            onPressed: onClose,
                            child: Text('تم', style: _font(18, color: _ink)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
