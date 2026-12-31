import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/profile_media.dart';
import '../data/profile_photo.dart';
import '../data/photo_files/photo_files.dart';

/// A published photo. Its link never changes what it shows, so the phone
/// keeps the file and doesn't fetch it again (photo_files).
class PublishedImage extends StatelessWidget {
  final PublishedPhoto photo;
  final int width;
  final Widget fallback;
  final ImageFrameBuilder? frame;
  const PublishedImage(
    this.photo, {
    super.key,
    required this.width,
    required this.fallback,
    this.frame,
  });

  @override
  Widget build(BuildContext context) => Image(
    image: ResizeImage(photoFile(photo.url), width: width),
    fit: BoxFit.cover,
    frameBuilder: frame,
    errorBuilder: (_, _, _) => fallback,
  );
}

/// The fallback is the existing Baghdad artwork, including for students
/// who haven't chosen a cover or whose media hasn't been published yet.
class ProfileCover extends StatelessWidget {
  final PublishedPhoto? cover;
  const ProfileCover(this.cover, {super.key});

  @override
  Widget build(BuildContext context) {
    Widget fallback() => Image.asset(
      'assets/images/baghdad_night-wide.webp',
      fit: BoxFit.cover,
      cacheWidth: 1120,
    );
    if (cover == null) return fallback();
    return RepaintBoundary(
      child: PublishedImage(
        cover!,
        width: 1280,
        frame: (_, child, frame, sync) => sync
            ? child
            : Stack(
                fit: StackFit.expand,
                children: [
                  fallback(),
                  AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: const Duration(milliseconds: 280),
                    child: child,
                  ),
                ],
              ),
        fallback: fallback(),
      ),
    );
  }
}

/// Private preview only. Position the actual multi-frame image rather than
/// taking a screenshot of the crop. Match the output aspect in smaller cards.
class PhotoWindow extends StatelessWidget {
  final ProfileCrop crop;
  final bool guides;
  const PhotoWindow(this.crop, {super.key, this.guides = false});

  @override
  Widget build(BuildContext context) {
    final photo = crop.photo, rect = crop.rect;
    final ratio = math.min(1.0, 1800 / math.max(photo.width, photo.height));
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, box) {
          final width = math.max(
            box.maxWidth,
            box.maxHeight * crop.slot.aspect,
          );
          final height = width / crop.slot.aspect;
          final w = width / rect.width, h = height / rect.height;
          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: (box.maxWidth - width) / 2 - w * rect.left,
                  top: (box.maxHeight - height) / 2 - h * rect.top,
                  width: w,
                  height: h,
                  child: Image.memory(
                    photo.bytes,
                    fit: BoxFit.fill,
                    cacheWidth: math.max(1, (photo.width * ratio).round()),
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) =>
                        const Center(child: Icon(Icons.broken_image_outlined)),
                  ),
                ),
                if (guides) const CustomPaint(painter: _Grid()),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Grid extends CustomPainter {
  const _Grid();
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Colors.white38
      ..strokeWidth = .8;
    for (final i in [1 / 3, 2 / 3]) {
      final x = size.width * i, y = size.height * i;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => false;
}
