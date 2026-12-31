import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../screens/web_page.dart';

/// App colours
class AppColors {
  static const bg = Color(0xFFF7F5F1);
  static const card = Color(0xFFFFFFFF);
  static const border = Color(0xFFECE6DE);
  static const green = Color(0xFF1C5B3A);
  static const greenDark = Color(0xFF154A2F);
  static const greenLight = Color(0xFFE3EEE5);
  static const copper = Color(0xFFB4622D);
  static const copperLight = Color(0xFFF7E6D8);
  static const text = Color(0xFF2A2622);
  static const muted = Color(0xFF7D7268);
  static const alertBg = Color(0xFFF5E1D8);
  static const red = Color(0xFFD9573B);
  static const chip = Color(0xFFF2EEE8);
}

/// The app's messenger and navigator, for notes shown from anywhere
/// (the lecture reminder).
final appMessengerKey = GlobalKey<ScaffoldMessengerState>();
final appNavigatorKey = GlobalKey<NavigatorState>();

/// Shown on the welcome screen, so a report says which build it came from.
const appVersion = '1.0.110';

/// The app on the web: the link shared with friends (invites, rooms, duels).
const appSiteUrl = 'https://efcegxsax-glitch.github.io/Asiacell-Iraq-/akadmy/';

/// The old website. The app never opens it; only the 3D room's pictures
/// are still read from there.
const oldSiteUrl = 'https://efcegxsax-glitch.github.io/Shop-Iraq-/';

/// A link to the old website (any of its pages), which the app won't open.
bool isOldSite(String url) {
  final u = url.trim().toLowerCase();
  return u.startsWith(oldSiteUrl.toLowerCase()) ||
      u.startsWith('http://efcegxsax-glitch.github.io/shop-iraq-') ||
      u == 'https://efcegxsax-glitch.github.io/shop-iraq-';
}

/// Opens a link inside the app on phones, in a new tab on the web.
Future<void> openLink(
  BuildContext context,
  String url, {
  String title = '',
}) async {
  if (url.isEmpty || isOldSite(url)) return;
  if (kIsWeb) {
    await launchUrl(Uri.parse(url), webOnlyWindowName: '_blank');
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => WebPage(url: url, title: title),
    ),
  );
}

final _imgCache = <String, Uint8List>{};

/// Shows a news/banner image: a web address, a base64 "data:" image
/// (the admin panel stores uploads that way), or a local asset.
class NetImage extends StatelessWidget {
  final String src;
  final BoxFit fit;
  final String fallbackAsset;
  final Alignment alignment;

  /// Shown instead of [fallbackAsset] when the image can't load.
  final Widget? fallbackWidget;
  const NetImage(
    this.src, {
    super.key,
    this.fit = BoxFit.cover,
    this.fallbackAsset = 'assets/images/news_ministry.png',
    this.alignment = Alignment.center,
    this.fallbackWidget,
  });

  @override
  Widget build(BuildContext context) {
    Widget fallback() =>
        fallbackWidget ??
        Image.asset(fallbackAsset, fit: fit, alignment: alignment);
    if (src.startsWith('data:image')) {
      final bytes = _imgCache.putIfAbsent(src, () {
        try {
          return base64Decode(src.substring(src.indexOf(',') + 1));
        } catch (_) {
          return Uint8List(0);
        }
      });
      if (bytes.isEmpty) return fallback();
      return Image.memory(
        bytes,
        fit: fit,
        alignment: alignment,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback(),
      );
    }
    if (src.startsWith('assets/')) {
      return Image.asset(
        src,
        fit: fit,
        alignment: alignment,
        errorBuilder: (_, _, _) => fallback(),
      );
    }
    if (src.startsWith('http')) {
      return Image.network(
        src,
        fit: fit,
        alignment: alignment,
        errorBuilder: (_, _, _) => fallback(),
        loadingBuilder: (c, child, p) =>
            p == null ? child : Container(color: AppColors.chip),
      );
    }
    return fallback();
  }
}

/// Picks a local picture for a news category when the story has none.
String categoryAsset(String category) => switch (category) {
  'schools' => 'assets/images/news_school.png',
  'results' => 'assets/images/results.png',
  'exams' => 'assets/images/schedules.png',
  'admission' || 'grants' => 'assets/images/admission.png',
  _ => 'assets/images/news_ministry.png',
};

class Tag extends StatelessWidget {
  final String text;
  const Tag(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    decoration: BoxDecoration(
      color: AppColors.copperLight,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: AppColors.copper,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// Title row at the top of the inner pages
class PageHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget? trailing;
  const PageHeader({
    super.key,
    required this.title,
    required this.icon,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
    child: Row(
      children: [
        Icon(icon, color: AppColors.copper, size: 26),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.green,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Column(
      children: [
        Icon(icon, size: 48, color: AppColors.muted.withValues(alpha: .6)),
        const SizedBox(height: 10),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, fontSize: 15),
        ),
      ],
    ),
  );
}

BoxDecoration cardDecoration({double radius = 18}) => BoxDecoration(
  color: AppColors.card,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: const Color(0x0F2A2622)),
  boxShadow: const [
    BoxShadow(color: Color(0x0A2A2622), blurRadius: 14, offset: Offset(0, 4)),
  ],
);

/// Text that is never cut off: when it doesn't fit its box in [maxLines]
/// lines, the font shrinks step by step (down to about half) until all of
/// it shows. With room to spare it is just a normal [Text].
class FullText extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final int? maxLines;
  const FullText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.textDirection,
    this.maxLines = 1,
  });

  static const _steps = [1.0, .92, .85, .78, .7, .62, .55, .5];

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    final dir = textDirection ?? Directionality.of(context);
    final size = base.fontSize ?? 14;
    return LayoutBuilder(
      builder: (context, box) {
        var pick = _steps.last;
        if (!box.hasBoundedWidth) {
          pick = 1;
        } else {
          for (final k in _steps) {
            final tp = TextPainter(
              text: TextSpan(
                text: data,
                style: base.copyWith(fontSize: size * k),
              ),
              textDirection: dir,
              textAlign: textAlign ?? TextAlign.start,
              textScaler: scaler,
              maxLines: maxLines,
            )..layout(maxWidth: box.maxWidth);
            final fits =
                !tp.didExceedMaxLines &&
                tp.width <= box.maxWidth + .5 &&
                (!box.hasBoundedHeight || tp.height <= box.maxHeight + .5);
            tp.dispose();
            if (fits) {
              pick = k;
              break;
            }
          }
        }
        return Text(
          data,
          style: base.copyWith(fontSize: size * pick),
          textAlign: textAlign,
          textDirection: textDirection,
          overflow: pick == _steps.last ? TextOverflow.ellipsis : null,
        );
      },
    );
  }
}

/// A screen that must show all of itself at once (no scrolling, nothing cut):
/// laid out at the phone's width and, when taller than the screen, made a
/// little smaller to fit. With [fill], a shorter screen stretches its
/// [Spacer]s / [Expanded]s to the bottom of the screen.
class FitScreen extends StatelessWidget {
  final Widget child;
  final bool fill;
  const FitScreen({super.key, required this.child, this.fill = true});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final page = SizedBox(
        width: box.maxWidth,
        child: fill
            ? ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: IntrinsicHeight(child: child),
              )
            : child,
      );
      // a short wide screen (a phone on its side): shrinking it all to fit
      // would make it tiny, so it scrolls instead
      if (box.maxHeight < 500 && box.maxWidth > box.maxHeight) {
        return SingleChildScrollView(child: page);
      }
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topCenter,
        child: page,
      );
    },
  );
}

/// Still on screen: open, or beside another app in a split screen (the
/// other half has the touch), not gone to the background.
bool appOnScreen(AppLifecycleState s) =>
    s == AppLifecycleState.resumed || s == AppLifecycleState.inactive;
