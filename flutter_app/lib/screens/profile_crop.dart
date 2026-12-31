import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/profile_photo.dart';
import '../widgets/ak_icon.dart';
import '../widgets/common.dart';
import '../widgets/profile_pictures.dart';
import 'gems_page.dart' show PremiumPage;

const _mint = Color(0xff8cf2d4);
const _night = Color(0xff081c29);

class ProfileCropPage extends StatefulWidget {
  final ProfileSlot slot;
  final ProfilePhoto photo;
  final Widget avatar;
  const ProfileCropPage({
    super.key,
    required this.slot,
    required this.photo,
    required this.avatar,
  });

  @override
  State<ProfileCropPage> createState() => _ProfileCropPageState();
}

class _ProfileCropPageState extends State<ProfileCropPage> {
  late ProfileCrop crop = ProfileCrop(widget.photo, widget.slot);
  late ProfileCrop start;
  late Offset focal;
  bool get avatar => widget.slot == ProfileSlot.avatar;

  Widget _window(double width) {
    final h = width / widget.slot.aspect;
    Offset fraction(Offset p) => Offset(p.dx / width, p.dy / h);
    final picture = GestureDetector(
      key: const Key('media-window'),
      behavior: HitTestBehavior.opaque,
      onScaleStart: (d) {
        start = crop;
        focal = fraction(d.localFocalPoint);
      },
      onScaleUpdate: (d) => setState(() {
        crop = start.transform(focal, fraction(d.localFocalPoint), d.scale);
      }),
      child: PhotoWindow(crop, guides: !avatar),
    );
    return SizedBox(
      width: width,
      height: h + (avatar ? 0 : 42),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: h,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black26,
                border: Border.all(color: Colors.white70, width: 2),
                borderRadius: BorderRadius.circular(avatar ? width : 20),
              ),
              clipBehavior: Clip.antiAlias,
              child: picture,
            ),
          ),
          if (!avatar)
            Positioned(
              right: 18,
              bottom: 0,
              child: IgnorePointer(child: widget.avatar),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final moving = widget.photo.animated;
    final width = math.min(
      avatar ? 320.0 : 500.0,
      MediaQuery.sizeOf(context).width - 32,
    );
    return Scaffold(
      backgroundColor: _night,
      appBar: AppBar(
        backgroundColor: _night,
        foregroundColor: Colors.white,
        title: Text(
          avatar ? 'ضبط الصورة' : 'ضبط الغلاف',
          style: const TextStyle(color: Colors.white),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 532),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'اسحب الصورة وكبّرها بإصبعين حتى تضبطها',
                          style: TextStyle(color: Colors.white, fontSize: 16),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 28),
                        _window(width),
                        const SizedBox(height: 24),
                        Text(
                          avatar
                              ? (moving
                                    ? 'صورة متحرّكة مجانية'
                                    : 'صورة ثابتة مجانية')
                              : (moving
                                    ? 'غلاف متحرّك  ·  برميوم'
                                    : 'غلاف ثابت مجاني'),
                          style: TextStyle(
                            color: widget.photo.needsPremium(widget.slot)
                                ? const Color(0xffffd994)
                                : _mint,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Row(
                            children: [
                              const Icon(
                                Icons.remove_rounded,
                                color: Colors.white,
                              ),
                              Expanded(
                                child: Slider(
                                  key: const Key('media-zoom'),
                                  value: crop.zoom,
                                  min: 1,
                                  max: 4,
                                  activeColor: _mint,
                                  onChanged: (z) => setState(
                                    () => crop = ProfileCrop(
                                      widget.photo,
                                      widget.slot,
                                      zoom: z,
                                      center: crop.rect.center,
                                    ),
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.add_rounded,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(
                            () => crop = ProfileCrop(widget.photo, widget.slot),
                          ),
                          child: const Text(
                            'إعادة الضبط',
                            style: TextStyle(color: _mint),
                          ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          key: const Key('media-accept'),
                          onPressed: () => Navigator.pop(context, crop),
                          style: FilledButton.styleFrom(
                            backgroundColor: _mint,
                            foregroundColor: AppColors.greenDark,
                            minimumSize: const Size.fromHeight(54),
                          ),
                          icon: const AkIcon(Icons.check_rounded),
                          label: Text(
                            avatar ? 'اعتماد الصورة' : 'اعتماد الغلاف',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Selecting animation for a cover takes the student to the existing
/// subscription page. Merely opening it never grants access.
class MotionCoverOffer extends StatelessWidget {
  final ProfilePhoto photo;
  final Widget avatar;
  const MotionCoverOffer({
    super.key,
    required this.photo,
    required this.avatar,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _night,
    appBar: AppBar(
      backgroundColor: _night,
      foregroundColor: Colors.white,
      centerTitle: true,
      title: const Text('غلاف متحرّك', style: TextStyle(color: Colors.white)),
    ),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(18),
            children: [
              Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 42),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(23),
                      child: AspectRatio(
                        aspectRatio: ProfileSlot.cover.aspect,
                        child: PhotoWindow(
                          ProfileCrop(photo, ProfileSlot.cover),
                        ),
                      ),
                    ),
                  ),
                  Positioned(bottom: 0, right: 12, child: avatar),
                  Positioned(
                    bottom: 4,
                    left: 12,
                    child: AkIcon.art(AkArt.premium, size: 32),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              const Text(
                'خلّي غلافك ينبض بالحركة',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'اختار غلاف متحرّك من الاستوديو وخلي كل من يزور ملفك يشوفه.',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 17,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 22),
              for (final (label, paid) in [
                ('الصورة الشخصية المتحرّكة', false),
                ('الغلاف الثابت', false),
                ('الغلاف المتحرّك', true),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(
                    children: [
                      AkIcon.art(paid ? AkArt.premium : AkArt.check, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      Text(
                        paid ? 'برميوم' : 'مجاني',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: paid ? const Color(0xffffd790) : _mint,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PremiumPage()),
                  );
                  if (context.mounted) Navigator.pop(context, true);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xffffda8d),
                  foregroundColor: _night,
                  minimumSize: const Size.fromHeight(54),
                ),
                child: const Text(
                  'عرض اشتراك البرميوم',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text(
                  'اختيار غلاف ثابت',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
