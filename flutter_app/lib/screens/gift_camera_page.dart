import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../data/gift_image/gift_image.dart';

const _formats = [BarcodeFormat.qrCode];
const _mint = Color(0xff80f2bf);

List<String> _values(BarcodeCapture? capture) => {
  for (final code in capture?.barcodes ?? const <Barcode>[])
    if (code.format == BarcodeFormat.qrCode && code.rawValue != null)
      code.rawValue!.trim(),
}.toList();

/// A cancelled picker returns null. An image without a QR returns an empty list.
/// Native still-image analysis doesn't start a camera or need camera permission.
Future<List<String>?> pickGiftCodes([ImagePicker? picker]) async {
  final photo = await (picker ?? ImagePicker()).pickImage(
    source: ImageSource.gallery,
    requestFullMetadata: false,
    maxWidth: 2048,
    maxHeight: 2048,
  );
  if (photo == null) return null;
  return {for (final v in await readQrImage(photo.path)) v.trim()}.toList();
}

typedef GiftPicker = Future<List<String>?> Function();

/// This route can only return one scan. Closing it releases the camera before
/// the wallet handles the result, including on slow network connections.
class GiftCameraPage extends StatefulWidget {
  const GiftCameraPage({super.key, this.pick = pickGiftCodes});
  final GiftPicker pick;

  @override
  State<GiftCameraPage> createState() => _GiftCameraPageState();
}

class _GiftCameraPageState extends State<GiftCameraPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final _camera = MobileScannerController(autoStart: false, formats: _formats);
  late final _beam = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1450),
  );
  bool _reading = false, _returned = false, _active = true, _failed = false;

  @override
  void initState() {
    super.initState();
    prepareQrReader();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _beam.stop();
      _beam.value = .5;
    } else if (!_beam.isAnimating) {
      _beam.repeat(reverse: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) {
      if (_camera.value.hasCameraPermission) unawaited(_start());
    } else if (_camera.value.isRunning) {
      unawaited(_stop());
    }
  }

  Future<void> _start() async {
    if (!mounted ||
        _returned ||
        !_active ||
        _reading ||
        _camera.value.isStarting ||
        _camera.value.isRunning) {
      return;
    }
    if (_failed) setState(() => _failed = false);
    try {
      await _camera.start();
      if (mounted && (!_active || _reading || _returned)) await _stop();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _stop() async {
    try {
      await _camera.stop();
    } catch (_) {
      // The OS may have already released the camera on backgrounding.
    }
  }

  void _finish(List<String> values) {
    if (!mounted || _returned || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _returned = true;
    unawaited(_stop());
    Navigator.pop(context, values);
  }

  Future<void> _gallery() async {
    if (_reading || _returned) return;
    setState(() => _reading = true);
    await _stop();
    if (!mounted || _returned) return;
    try {
      final values = await widget.pick();
      if (values != null) {
        _finish(values);
        return;
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ما كدرت أفتح الصورة، جرّب صورة ثانية')),
        );
      }
    }
    if (!mounted) return;
    setState(() => _reading = false);
    if (_camera.value.hasCameraPermission) await _start();
  }

  Future<void> _torch() async {
    try {
      await _camera.toggleTorch();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('الفلاش مو متاح حالياً')));
      }
    }
  }

  @override
  void dispose() {
    _returned = true;
    WidgetsBinding.instance.removeObserver(this);
    _beam.dispose();
    unawaited(_camera.dispose());
    super.dispose();
  }

  Widget _control(
    String label,
    IconData icon,
    VoidCallback? press, {
    bool selected = false,
  }) => TextButton(
    onPressed: _reading ? null : press,
    style: TextButton.styleFrom(
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.white38,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: selected ? _mint : Colors.white12,
            border: Border.all(color: Colors.white24),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(icon, size: 25, color: selected ? Colors.black : null),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      ],
    ),
  );
  Widget _heading(double top) => Positioned(
    top: top + 6,
    left: 12,
    right: 12,
    child: Row(
      children: [
        IconButton(
          tooltip: 'إغلاق',
          onPressed: () {
            _returned = true;
            Navigator.pop(context);
          },
          icon: const Icon(Icons.close_rounded, color: Colors.white),
          style: IconButton.styleFrom(backgroundColor: Colors.white12),
        ),
        const Expanded(
          child: Text(
            'مسح الباركود',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 48),
      ],
    ),
  );

  Widget _cameraProblem(EdgeInsets padding, bool denied) => Positioned(
    top: padding.top + 64,
    bottom: padding.bottom + 126,
    left: 26,
    right: 26,
    child: Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography_outlined, size: 54, color: _mint),
            const SizedBox(height: 16),
            Text(
              denied
                  ? 'فعّل إذن الكاميرا لأكادمي من إعدادات الجهاز، أو اختار صورة من الاستوديو.'
                  : 'ما كدرت أشغّل الكاميرا. جرّب مرّة ثانية أو اختار صورة من الاستوديو.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                height: 1.6,
              ),
            ),
            TextButton(
              onPressed: () async {
                await _stop();
                await _start();
              },
              child: const Text(
                'إعادة المحاولة',
                style: TextStyle(color: _mint),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _overlay(
    MobileScannerState state,
    EdgeInsets padding,
    Rect window,
    double h,
    bool compact,
  ) {
    final denied =
        state.error?.errorCode == MobileScannerErrorCode.permissionDenied;
    final unavailable = state.error != null || _failed;
    final showFrame = !_reading && !unavailable && state.isRunning;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (showFrame)
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: _ScanFrame(window, _beam)),
            ),
          )
        else
          const ColoredBox(color: Color(0xff052823)),
        _heading(padding.top),
        if (showFrame) ...[
          Positioned(
            left: 18,
            right: 18,
            bottom: h - window.top + (compact ? 10 : 24),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'خلّي الباركود داخل المربّع',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          if (!compact)
            Positioned(
              left: 10,
              right: 10,
              top: window.bottom + 18,
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xc007251f),
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                    child: Text(
                      'نبحث عن الباركود',
                      style: TextStyle(
                        color: _mint,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ] else if (unavailable && !_reading)
          _cameraProblem(padding, denied)
        else
          const Center(child: CircularProgressIndicator(color: _mint)),
        Positioned(
          left: 10,
          right: 10,
          bottom: padding.bottom + (compact ? 10 : 30),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (!unavailable)
                _control(
                  'الفلاش',
                  state.torchState == TorchState.on
                      ? Icons.flash_on_rounded
                      : Icons.flash_off_rounded,
                  !showFrame || state.torchState == TorchState.unavailable
                      ? null
                      : _torch,
                  selected: state.torchState == TorchState.on,
                ),
              _control('الاستوديو', Icons.photo_library_outlined, _gallery),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: const Color(0xff052823),
      body: LayoutBuilder(
        builder: (context, bounds) {
          final w = bounds.maxWidth, h = bounds.maxHeight;
          final usable = h - padding.vertical;
          final compact = usable < 610;
          final side = math.max(
            0.0,
            math.min(math.min(w - 52, 370.0), usable - (compact ? 238 : 320)),
          );
          final window = Rect.fromCenter(
            center: Offset(w / 2, padding.top + usable * .47),
            width: side,
            height: side,
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(
                controller: _camera,
                useAppLifecycleState: false,
                scanWindow: kIsWeb ? null : window,
                errorBuilder: (_, _) => const SizedBox.shrink(),
                placeholderBuilder: (_) => const SizedBox.shrink(),
                onDetectError: (_, _) {
                  if (mounted && !_returned && !_reading) {
                    setState(() => _failed = true);
                    unawaited(_stop());
                  }
                },
                onDetect: (result) {
                  if (_reading ||
                      _failed ||
                      _returned ||
                      !_active ||
                      result.barcodes.isEmpty) {
                    return;
                  }
                  _finish(_values(result));
                },
              ),
              ValueListenableBuilder(
                valueListenable: _camera,
                builder: (context, state, _) =>
                    _overlay(state, padding, window, h, compact),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ScanFrame extends CustomPainter {
  _ScanFrame(this.window, this.beam) : super(repaint: beam);
  final Rect window;
  final Animation<double> beam;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(window, const Radius.circular(26));
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(hole);
    canvas.drawPath(
      mask,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xf3021818), Color(0x85021d19), Color(0xed011a17)],
        ).createShader(Offset.zero & size),
    );
    final paint = Paint()
      ..color = _mint
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.save();
    canvas.translate(window.center.dx, window.center.dy);
    final r = window.width / 2;
    for (var i = 0; i < 4; i++) {
      canvas.drawPath(
        Path()
          ..moveTo(-r, -r + 50)
          ..lineTo(-r, -r + 26)
          ..quadraticBezierTo(-r, -r, -r + 26, -r)
          ..lineTo(-r + 50, -r),
        paint,
      );
      canvas.rotate(math.pi / 2);
    }
    canvas.restore();
    canvas.clipRRect(hole);
    final y =
        window.top +
        window.height * (.04 + .92 * Curves.easeInOut.transform(beam.value));
    final trail = Rect.fromLTRB(window.left, y - 36, window.right, y);
    canvas.drawRect(
      trail,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x0000ff96), Color(0x7700ff96)],
        ).createShader(trail),
    );
    canvas.drawLine(
      Offset(window.left, y),
      Offset(window.right, y),
      paint..strokeWidth = 2.2,
    );
  }

  @override
  bool shouldRepaint(_ScanFrame old) =>
      window != old.window || beam != old.beam;
}
