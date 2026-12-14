import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Paints a picture of [w]×[h] pixels with [draw] and returns it as PNG bytes
/// (the website draws the same cards on a canvas).
Future<Uint8List?> paintPng(
  int w,
  int h,
  void Function(Canvas c, Size s) draw,
) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  draw(c, Size(w.toDouble(), h.toDouble()));
  final img = await rec.endRecording().toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data?.buffer.asUint8List();
}

/// Draws one line of text; [align] is where [x] sits: right edge, centre or left edge.
void paintText(
  Canvas c,
  String text,
  double x,
  double baseline, {
  double size = 40,
  FontWeight weight = FontWeight.w700,
  Color color = Colors.white,
  TextAlign align = TextAlign.center,
  TextDirection dir = TextDirection.rtl,
  double maxWidth = 2000,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: size,
        fontWeight: weight,
        color: color,
      ),
    ),
    textDirection: dir,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth);
  final top =
      baseline - tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  final left = switch (align) {
    TextAlign.right => x - tp.width,
    TextAlign.left => x,
    _ => x - tp.width / 2,
  };
  tp.paint(c, Offset(left, top));
}

/// Shares the picture with the phone's share sheet, or downloads it where
/// the browser cannot share files. Returns false when it could not.
Future<bool> sharePng(Uint8List png, String name, {String? text}) async {
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(png, mimeType: 'image/png', name: name)],
        fileNameOverrides: [name],
        text: text,
        downloadFallbackEnabled: true,
      ),
    );
    return true;
  } catch (_) {
    return false;
  }
}
