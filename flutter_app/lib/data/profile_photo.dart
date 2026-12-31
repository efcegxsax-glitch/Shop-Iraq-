import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as im;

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
    // The callback is the one way to the size that a browser has too
    // (ImageDescriptor.width throws there).
    int w = 0, h = 0;
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: (a, b) {
        (w, h) = (a, b);
        return ui.TargetImageSize(width: math.min(a, 128));
      },
    );
    try {
      if (w < 1 || h < 1 || w * h > 50000000) {
        throw const FormatException('dimensions');
      }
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
  }

  static const maxPicked = 48 * 1024 * 1024, _side = 2880, _light = 3 << 20;

  /// What the student picked, ready for the editor and the server. A moving
  /// picture goes exactly as it is. A still that is heavy, or of a kind the
  /// server doesn't read (HEIC, BMP), becomes a JPEG on the phone first.
  static Future<ProfilePhoto> picked(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > maxPicked) {
      throw const FormatException('size');
    }
    int w = 0, h = 0;
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: (a, b) {
        (w, h) = (a, b);
        final k = _side / math.max(a, b);
        return k >= 1
            ? const ui.TargetImageSize()
            : ui.TargetImageSize(
                width: math.max(1, (a * k).round()),
                height: math.max(1, (b * k).round()),
              );
      },
    );
    try {
      final known = _known(bytes);
      if (codec.frameCount > 1) {
        if (!known) throw const FormatException('kind');
        return await decode(bytes);
      }
      if (known && bytes.length <= _light && math.max(w, h) <= _side) {
        return await decode(bytes);
      }
      if (w * h > 120000000) throw const FormatException('dimensions');
      final image = (await codec.getNextFrame()).image;
      try {
        final raw = await image.toByteData();
        return await decode(
          await compute(_jpeg, (
            raw!.buffer.asUint8List(),
            image.width,
            image.height,
          )),
        );
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  // JPEG, PNG, GIF, WebP: what the server's own reader opens
  static bool _known(Uint8List b) {
    bool at(int i, List<int> s) =>
        b.length >= i + s.length &&
        List.generate(s.length, (k) => b[i + k] == s[k]).every((x) => x);
    return at(0, [0xff, 0xd8, 0xff]) ||
        at(0, [0x89, 0x50, 0x4e, 0x47]) ||
        at(0, [0x47, 0x49, 0x46, 0x38]) ||
        (at(0, [0x52, 0x49, 0x46, 0x46]) && at(8, [0x57, 0x45, 0x42, 0x50]));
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

Uint8List _jpeg((Uint8List, int, int) a) {
  final (rgba, w, h) = a;
  final src = im.Image.fromBytes(
    width: w,
    height: h,
    bytes: rgba.buffer,
    numChannels: 4,
  );
  final flat = im.Image(width: w, height: h);
  im.fill(flat, color: im.ColorRgb8(255, 255, 255));
  im.compositeImage(flat, src);
  return im.encodeJpg(flat, quality: 90);
}
