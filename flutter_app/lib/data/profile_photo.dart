import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

enum ProfileSlot {
  avatar('الصورة الشخصية', 1),
  cover('غلاف الملف', 16 / 9);

  final String title;
  final double aspect;
  const ProfileSlot(this.title, this.aspect);
}

/// Fractions of the *oriented* original. Both the editor and the server
/// apply this same window to every frame. Never flatten a GIF for upload.
class ProfilePhoto {
  final Uint8List bytes;
  final int width, height, frames;
  static const maxBytes = 12 * 1024 * 1024;
  const ProfilePhoto._(this.bytes, this.width, this.height, this.frames);
  bool get animated => frames > 1;
  bool needsPremium(ProfileSlot slot) => slot == ProfileSlot.cover && animated;

  static Future<ProfilePhoto> decode(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const FormatException('size');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final image = await ui.ImageDescriptor.encoded(buffer);
      try {
        final w = image.width, h = image.height;
        if (w < 1 || h < 1 || w * h > 50000000) {
          throw const FormatException('dimensions');
        }
        final codec = await image.instantiateCodec(
          targetWidth: math.min(w, 128),
        );
        try {
          final n = codec.frameCount;
          if (n < 1 || n > 350 || n * w * h > 350000000) {
            throw const FormatException('frames');
          }
          final first = await codec.getNextFrame();
          first.image.dispose();
          return ProfilePhoto._(bytes, w, h, n);
        } finally {
          codec.dispose();
        }
      } finally {
        image.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  ui.Size visible(ProfileSlot slot, double zoom) {
    final ratio = slot.aspect * height / width;
    return ui.Size(
      math.min(1.0, ratio) / zoom,
      math.min(1.0, 1 / ratio) / zoom,
    );
  }
}

class ProfileCrop {
  final ProfilePhoto photo;
  final ProfileSlot slot;
  final ui.Rect rect;
  final double zoom;

  ProfileCrop(
    this.photo,
    this.slot, {
    this.zoom = 1,
    ui.Offset center = const ui.Offset(.5, .5),
  }) : rect = _crop(photo.visible(slot, zoom), center),
       assert(zoom >= 1 && zoom <= 4);

  static ui.Rect _crop(ui.Size size, ui.Offset p) => ui.Rect.fromLTWH(
    (p.dx - size.width / 2).clamp(0.0, 1 - size.width),
    (p.dy - size.height / 2).clamp(0.0, 1 - size.height),
    size.width,
    size.height,
  );

  // The point under the fingers stays in place while zooming.
  ProfileCrop transform(ui.Offset start, ui.Offset current, double scale) {
    final next = (zoom * scale).clamp(1.0, 4.0);
    final v = photo.visible(slot, next);
    return ProfileCrop(
      photo,
      slot,
      zoom: next,
      center: ui.Offset(
        rect.left + start.dx * rect.width + (.5 - current.dx) * v.width,
        rect.top + start.dy * rect.height + (.5 - current.dy) * v.height,
      ),
    );
  }

  Map<String, Object> get descriptor => {
    'x': rect.left,
    'y': rect.top,
    'width': rect.width,
    'height': rect.height,
    'animated': photo.animated,
    'bytes': photo.bytes.length,
  };
}
