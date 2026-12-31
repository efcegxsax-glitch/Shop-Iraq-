import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/honors.dart';
import '../data/profile_media.dart';
import '../widgets/ak_icon.dart';
import '../widgets/honor_art.dart';
import '../widgets/profile_pictures.dart';
import 'account_pages.dart' show Avatar;

class ProfileViewer extends StatefulWidget {
  const ProfileViewer({
    super.key,
    required this.name,
    required this.avatar,
    required this.book,
    required this.cover,
    required this.showCover,
    required this.animated,
    required this.paused,
    required this.tag,
  });
  final String name, avatar;
  final HonorBook book;
  final PublishedPhoto? cover;
  final bool showCover, animated, paused;
  final Object tag;

  @override
  State<ProfileViewer> createState() => _ProfileViewerState();
}

class _ProfileViewerState extends State<ProfileViewer> {
  late bool _paused = widget.paused;
  Widget _face(double size) => SizedBox.square(
    dimension: size,
    child: Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: Padding(
            padding: EdgeInsets.all(size * .018),
            child: Avatar(src: widget.avatar, name: widget.name, size: size),
          ),
        ),
        Positioned(
          left: -size * .025,
          bottom: 0,
          child: HonorArt(widget.book.rank, size: size * .39),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final size = math.min(285.0, MediaQuery.sizeOf(context).width * .7);
    final banner = widget.showCover;
    return Scaffold(
      backgroundColor: honorNight,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            colors: [Color(0xff343161), Color(0xff101832), Color(0xff081c23)],
            center: Alignment(0, -.38),
            radius: .85,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                  const Spacer(),
                  if (widget.animated &&
                      !MediaQuery.disableAnimationsOf(context))
                    IconButton(
                      tooltip: _paused ? 'تشغيل الحركة' : 'إيقاف الحركة',
                      onPressed: () => setState(() => _paused = !_paused),
                      icon: Icon(
                        _paused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                        color: Colors.white,
                      ),
                    ),
                ],
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: TickerMode(
                        enabled: !_paused,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Hero(
                              tag: widget.tag,
                              child: banner
                                  ? AspectRatio(
                                      aspectRatio: 16 / 9,
                                      child: ProfileCover(widget.cover),
                                    )
                                  : _face(size),
                            ),
                            const SizedBox(height: 24),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      widget.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 24,
                                      ),
                                    ),
                                  ),
                                  if (widget.book.badge case final h?)
                                    HonorArt(h, size: 80),
                                ],
                              ),
                            ),
                            if (!banner) ...[
                              const SizedBox(height: 36),
                              for (final (label, art) in [
                                ('لوحة الترتيب', AkArt.podium),
                                ('المحادثات', AkArt.messages),
                              ])
                                Container(
                                  padding: const EdgeInsets.all(15),
                                  margin: const EdgeInsets.fromLTRB(
                                    20,
                                    0,
                                    20,
                                    12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: .06),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: Row(
                                    children: [
                                      _face(54),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    widget.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 17,
                                                      color: Colors.white,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                    ),
                                                  ),
                                                ),
                                                if (widget.book.badge
                                                    case final h?)
                                                  HonorArt(h, size: 62),
                                              ],
                                            ),
                                            Text(
                                              label,
                                              style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      AkIcon.art(art, size: 32),
                                    ],
                                  ),
                                ),
                            ],
                          ],
                        ),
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
}
