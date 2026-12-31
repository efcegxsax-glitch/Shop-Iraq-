import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/honors.dart';
import '../data/honor_store.dart';
import '../data/mods.dart';
import '../data/profile_media.dart';
import '../data/profile_photo.dart';
import '../widgets/ak_icon.dart';
import '../widgets/honor_art.dart';
import '../widgets/profile_pictures.dart';
import 'account_pages.dart' show Avatar;
import 'profile_crop.dart';

const _pine = Color(0xff0d5a42);
const _soft = Color(0xffe6f5ee);
const _ink = Color(0xff122f29);

Future<void> openProfileEditor(
  BuildContext context, {
  required String uid,
  required String name,
  required String avatar,
  HonorBook? book,
  ProfileSlot? slot,
}) async {
  if (!validStudent(uid) || Auth.instance.uid != uid) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ProfileEditor(
        uid: uid,
        name: name,
        avatar: avatar,
        book: book ?? HonorStore.instance.personal.value,
        initialSlot: slot,
      ),
    ),
  );
}

class ProfileEditor extends StatefulWidget {
  final String uid, name, avatar;
  final HonorBook? book;
  final ProfileSlot? initialSlot;
  @visibleForTesting
  final Future<ProfilePhoto?> Function(ImageSource)? samplePick;
  @visibleForTesting
  final ProfileMediaStore? sampleStore;
  const ProfileEditor({
    super.key,
    required this.uid,
    required this.name,
    required this.avatar,
    this.book,
    this.initialSlot,
    this.samplePick,
    this.sampleStore,
  });

  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  final _picks = <ProfileSlot, ProfileCrop>{};
  late final _store = widget.sampleStore ?? ProfileMediaStore.instance;
  late final _card = _store.watch(widget.uid, refresh: true);
  bool _picking = false, _saving = false;
  MediaReview? _review;
  String _id = ProfileMediaStore.newRequest();
  bool get _premium => ModStore.instance.isPremiumNow(widget.uid);
  bool get _active =>
      mounted &&
      (widget.sampleStore != null || Auth.instance.uid == widget.uid);

  @override
  void initState() {
    super.initState();
    if (widget.initialSlot case final slot?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_active) _select(slot);
      });
    }
  }

  void _say(String text) {
    if (!mounted || !_active) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<ProfilePhoto?> _pick(ImageSource source) async {
    if (widget.samplePick != null) return widget.samplePick!(source);
    // Deliberately omit imageQuality and maxWidth: native resizing can
    // silently replace the animation with a still before the review.
    final file = await ImagePicker().pickImage(
      source: source,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    if (await file.length() > ProfilePhoto.maxPicked) {
      throw const FormatException('size');
    }
    return ProfilePhoto.picked(await file.readAsBytes());
  }

  Future<void> _select(
    ProfileSlot slot, {
    ImageSource source = ImageSource.gallery,
  }) async {
    if (!_active || _picking || _saving) return;
    setState(() => _picking = true);
    bool again = false;
    try {
      final photo = await _pick(source);
      if (!mounted || !_active || photo == null) return;
      if (photo.needsPremium(slot) && !_premium) {
        final joined = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) =>
                MotionCoverOffer(photo: photo, avatar: _portrait(92)),
          ),
        );
        if (!_active || joined == null) return;
        if (!joined) {
          again = true;
          return;
        }
        await ModStore.instance.refresh();
        if (!_active || !_premium) {
          _say('الغلاف المتحرّك يحتاج اشتراك برميوم فعّال');
          return;
        }
      }
      if (!mounted || !_active) return;
      final selection = await Navigator.push<ProfileCrop>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ProfileCropPage(slot: slot, photo: photo, avatar: _portrait(92)),
        ),
      );
      if (!_active || selection == null) return;
      setState(() {
        _picks[slot] = selection;
        _id = ProfileMediaStore.newRequest();
      });
    } on FormatException catch (e) {
      _say(switch (e.message) {
        'size' => 'اختار صورة حجمها لحد 12 ميغابايت',
        'frames' => 'الحركة طويلة أو دقتها عالية، جرّب صورة أخف',
        'dimensions' => 'دقّة الصورة عالية كلش، جرّب نسخة أصغر',
        _ => 'الصورة ما تنفتح، جرّب غيرها',
      });
    } on PlatformException {
      _say('ما گدرنا نفتح الصور، تأكّد من صلاحيات التطبيق');
    } catch (_) {
      _say('ما گدرنا نقرأ الصورة، جرّب صورة ثانية');
    } finally {
      if (mounted) setState(() => _picking = false);
      if (again && _active) await _select(slot);
    }
  }

  Future<void> _save() async {
    if (!_active || _saving || _picking || _picks.isEmpty) return;
    setState(() => _saving = true);
    final result = await _store.submit(
      uid: widget.uid,
      requestId: _id,
      picks: Map.unmodifiable(_picks),
      premium: _premium,
    );
    if (!mounted || !_active) return;
    setState(() {
      _saving = false;
      _review = result;
      if (result.decision == MediaDecision.rejected ||
          result.decision == MediaDecision.pending ||
          result.decision == MediaDecision.approved) {
        _picks.clear();
        _id = ProfileMediaStore.newRequest();
      }
    });
    if (result.decision == MediaDecision.approved) {
      HapticFeedback.lightImpact();
      await Future<void>.delayed(const Duration(milliseconds: 1050));
      if (mounted && _active && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    }
  }

  Widget _image(ProfileSlot slot, double size) {
    final crop = _picks[slot];
    if (crop != null) return PhotoWindow(crop);
    final card = _card.value;
    if (slot == ProfileSlot.cover) return ProfileCover(card?.cover);
    return Avatar(
      src: card?.avatar?.url ?? widget.avatar,
      name: widget.name,
      size: size,
    );
  }

  Widget _portrait(double size) => SizedBox.square(
    dimension: size,
    child: Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: ClipOval(child: _image(ProfileSlot.avatar, size - 6)),
          ),
        ),
        if (widget.book case final b?)
          Positioned(
            left: -3,
            bottom: -3,
            child: HonorArt(b.rank, size: size * .42),
          ),
      ],
    ),
  );

  Widget _preview() => ClipRRect(
    borderRadius: BorderRadius.circular(23),
    child: ColoredBox(
      color: Colors.white,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: ProfileSlot.cover.aspect,
                child: _image(ProfileSlot.cover, 0),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 124, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 20,
                              color: _ink,
                            ),
                          ),
                        ),
                        if (widget.book?.badge case final h?)
                          HonorArt(h, size: 62),
                      ],
                    ),
                    if (widget.book case final b?)
                      Text(
                        b.rank.title,
                        style: const TextStyle(
                          color: Color(0xff955410),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Positioned(bottom: 26, right: 12, child: _portrait(99)),
        ],
      ),
    ),
  );

  Widget _item(ProfileSlot slot) {
    final avatar = slot == ProfileSlot.avatar;
    final busy = _picking || _saving;
    final compact =
        MediaQuery.sizeOf(context).width < 380 ||
        MediaQuery.textScalerOf(context).scale(16) > 17;
    final price = FittedBox(
      fit: BoxFit.scaleDown,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: avatar ? _soft : const Color(0xfffff0d2),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!avatar) AkIcon.art(AkArt.premium, size: 19),
              Text(
                avatar ? 'مجاناً' : 'المتحرّك برميوم',
                style: TextStyle(
                  fontSize: 12,
                  color: avatar ? _pine : const Color(0xff89510a),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xffdde8e2)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(avatar ? 50 : 11),
                child: SizedBox(
                  width: avatar ? 50 : 60,
                  height: 50,
                  child: _image(slot, 50),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      slot.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: _ink,
                      ),
                    ),
                    Text(
                      avatar
                          ? 'ثابتة أو متحرّكة، الكل يشوفها'
                          : 'الغلاف الثابت مجاني',
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xff526f65),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              if (!compact)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: price,
                ),
            ],
          ),
          if (compact)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: price,
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                  key: Key('select-${slot.name}'),
                  onPressed: busy ? null : () => _select(slot),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    backgroundColor: const Color(0xffeff7f3),
                    foregroundColor: _pine,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Row(
                    children: [
                      AkIcon.art(AkArt.camera, size: 25),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'اختيار من الاستوديو',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_left_rounded),
                    ],
                  ),
                ),
              ),
              if (avatar)
                IconButton(
                  tooltip: 'صوّر هسه',
                  onPressed: busy
                      ? null
                      : () => _select(slot, source: ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined, color: _pine),
                ),
              if (_picks.containsKey(slot))
                IconButton(
                  tooltip: 'تراجع عن الاختيار',
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          _picks.remove(slot);
                          _id = ProfileMediaStore.newRequest();
                        }),
                  icon: const Icon(Icons.undo_rounded, color: _pine),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _form() => ListView(
    key: const Key('media-form'),
    padding: const EdgeInsets.all(16),
    children: [
      _preview(),
      const SizedBox(height: 16),
      _item(ProfileSlot.avatar),
      const SizedBox(height: 12),
      _item(ProfileSlot.cover),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: _soft,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AkIcon.art(AkArt.moderator, size: 31),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'خصوصية وأمان الصور',
                    style: TextStyle(
                      color: _pine,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'عند الحفظ، نرسل الصورة الأصلية للسيرفر حتى نفحصها بكل لقطاتها قبل النشر. المحتوى الجنسي ينحجب ويتسجّل إنذار على الحساب.',
                    style: TextStyle(
                      color: Color(0xff34594d),
                      fontSize: 14,
                      height: 1.48,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 19),
      if (_picking) const LinearProgressIndicator(),
      FilledButton.icon(
        key: const Key('media-save'),
        onPressed: _picks.isEmpty || _picking ? null : _save,
        style: _actionStyle,
        icon: const Icon(Icons.check_rounded),
        label: const Text('حفظ التغييرات'),
      ),
    ],
  );

  ButtonStyle get _actionStyle => FilledButton.styleFrom(
    minimumSize: const Size.fromHeight(54),
    backgroundColor: _pine,
    foregroundColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
    textStyle: Theme.of(context).textTheme.labelLarge
        ?.copyWith(fontSize: 17, fontWeight: FontWeight.w800),
  );

  Widget _outcome() {
    final decision = _review?.decision;
    final denied = decision == MediaDecision.rejected;
    final warned = _review?.warned == true;
    final slot = _review?.slot;
    final color = denied ? const Color(0xffae3526) : _pine;
    final (title, detail, icon) = switch (decision) {
      null => (
        'جاري فحص الصورة',
        'نفحص المحتوى قبل ما يظهر للطلاب.\nالفحص يشمل كل لقطات الصورة المتحرّكة.',
        Icons.shield_outlined,
      ),
      MediaDecision.approved => (
        'انحفظت التغييرات',
        'هسه الكل يگدر يشوفها على ملفك.',
        Icons.check_rounded,
      ),
      MediaDecision.rejected => (
        slot == ProfileSlot.cover ? 'انحجب الغلاف' : 'انحجبت الصورة',
        '${warned ? 'تأكّد وجود محتوى جنسي ممنوع.' : 'الصورة ما اجتازت المراجعة.'}\n${slot == ProfileSlot.cover ? 'غلافك السابق باقي ظاهر للطلاب.' : 'صورتك السابقة باقية ظاهرة للطلاب.'}',
        Icons.priority_high_rounded,
      ),
      MediaDecision.pending => (
        'الصورة قيد المراجعة',
        'الصورة السابقة تبقى ظاهرة لحد ما تكتمل المراجعة. تگدر ترجع لملفك.',
        Icons.schedule_rounded,
      ),
      MediaDecision.premium => (
        'الغلاف المتحرّك للبرميوم',
        'اختار غلاف ثابت مجاناً أو فعّل الاشتراك.',
        Icons.workspace_premium_rounded,
      ),
      MediaDecision.unavailable => (
        'تعذّر تأكيد الفحص',
        'ما وصلنا تأكيد من خدمة الصور. تأكّد من النت وجرّب مرّة ثانية.',
        Icons.cloud_off_rounded,
      ),
    };
    final done = decision == MediaDecision.approved;
    return Center(
      key: ValueKey(decision?.name ?? 'saving'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 30),
        child: Column(
          children: [
            Container(
              width: 184,
              height: 184,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: .07),
              ),
              padding: const EdgeInsets.all(17),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .11),
                      shape: BoxShape.circle,
                    ),
                  ),
                  if (_saving) ...[
                    Padding(
                      padding: const EdgeInsets.all(11),
                      child: ClipOval(child: PhotoWindow(_picks.values.first)),
                    ),
                    const CircularProgressIndicator(
                      color: _pine,
                      strokeWidth: 4,
                    ),
                  ] else
                    Icon(icon, color: color, size: 88),
                ],
              ),
            ),
            const SizedBox(height: 40),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 26,
                color: _ink,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 13),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(
                height: 1.65,
                fontSize: 17,
                color: Color(0xff556b66),
                fontWeight: FontWeight.w600,
              ),
            ),
            if (warned)
              Container(
                margin: const EdgeInsets.only(top: 26),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xffffeee7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_rounded, color: color),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'تسجّل إنذار على حسابك',
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (!_saving && !done) ...[
              const SizedBox(height: 46),
              if (decision != MediaDecision.pending)
                FilledButton(
                  onPressed: () {
                    setState(() => _review = null);
                    if (denied && slot != null) _select(slot);
                  },
                  style: _actionStyle,
                  child: Text(
                    denied
                        ? (slot == ProfileSlot.cover
                              ? 'اختيار غلاف ثاني'
                              : 'اختيار صورة ثانية')
                        : 'رجوع للتعديل',
                  ),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  'رجوع للملف',
                  style: TextStyle(
                    color: _pine,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([Auth.instance, _card]),
    builder: (context, _) {
      if (!_active) {
        return Scaffold(
          appBar: AppBar(),
          body: const Center(child: Text('تغيّر الحساب، افتح ملفك من جديد')),
        );
      }
      final editing = !_saving && _review == null;
      return PopScope(
        canPop: !_saving,
        child: Scaffold(
          backgroundColor: editing ? const Color(0xfff3f7f5) : Colors.white,
          appBar: editing
              ? AppBar(
                  title: const Text(
                    'تعديل الملف',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  backgroundColor: const Color(0xfff3f7f5),
                  foregroundColor: _ink,
                  centerTitle: true,
                )
              : null,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 330),
                  switchInCurve: Curves.easeOutCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween(
                        begin: const Offset(0, .04),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: editing ? _form() : _outcome(),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
