import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/honors.dart';
import '../data/honor_store.dart';
import '../data/models.dart' show arabicNumber;
import '../data/mods.dart';
import '../data/profile_media.dart';
import '../data/profile_gifts.dart';
import '../data/profile_photo.dart';
import '../data/stages.dart';
import '../data/student_friends.dart';
import '../widgets/ak_icon.dart';
import '../widgets/common.dart';
import '../widgets/honor_art.dart';
import '../widgets/phoenix.dart';
import '../widgets/profile_pictures.dart';
import '../widgets/report_sheet.dart';
import '../widgets/vip.dart';
import 'account_pages.dart' show Avatar, LoginPage;
import 'chat_pages.dart' show ChatThreadPage;
import 'honor_gallery.dart';
import 'profile_editor.dart';
import 'profile_gift_gallery.dart';
import 'send_profile_gift.dart';
import 'profile_viewer.dart';

Future<void> openStudent(
  BuildContext context, {
  required String uid,
  required String name,
  String avatar = '',
  String grade = '',
}) async {
  if (!validStudent(uid)) return;
  final auth = Auth.instance;
  if (!auth.signedIn) {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
    if (!context.mounted || !auth.signedIn) return;
  }
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) =>
          StudentProfile(uid: uid, name: name, avatar: avatar, grade: grade),
    ),
  );
}

/// For student lists where tapping the row already has another action.
class StudentAvatar extends StatelessWidget {
  final String uid, name, avatar;
  final double size;
  const StudentAvatar({
    super.key,
    required this.uid,
    required this.name,
    required this.avatar,
    required this.size,
  });
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => openStudent(context, uid: uid, name: name, avatar: avatar),
    child: PhxAvatar(
      uid: uid,
      diameter: size,
      child: Avatar(uid: uid, src: avatar, name: name, size: size),
    ),
  );
}

/// Public surface only. Never accepts another student's private account map.
class StudentProfile extends StatefulWidget {
  final String uid, name, avatar, grade;
  final HonorBook? sample;
  final ProfileMedia? sampleMedia;
  final FriendState? sampleRelation;
  final ProfileGifts? sampleGifts;
  const StudentProfile({
    super.key,
    required this.uid,
    required this.name,
    this.avatar = '',
    this.grade = '',
    @visibleForTesting this.sample,
    @visibleForTesting this.sampleMedia,
    @visibleForTesting this.sampleRelation,
    @visibleForTesting this.sampleGifts,
  });
  @override
  State<StudentProfile> createState() => _StudentProfileState();
}

class _StudentProfileState extends State<StudentProfile> {
  final _auth = Auth.instance;
  final _hub = HonorStore.instance;
  late final String? _viewer = _auth.uid;
  late String _name = widget.name,
      _savedAvatar = widget.avatar,
      _grade = widget.grade;
  String get _id => widget.uid;
  ValueListenable<ProfileMedia?>? _feed;
  ProfileMedia? get _media => _demo ? widget.sampleMedia : _feed?.value;
  String get _avatar => _media?.avatar?.url ?? _savedAvatar;
  void _mediaChanged() {
    if (_active) setState(() {});
  }

  bool get _demo => widget.sample != null;
  bool get _owner => _demo ? widget.sampleRelation == null : _viewer == _id;
  late HonorBook? _book = widget.sample;
  late FriendState? _rel = widget.sampleRelation;
  bool _busy = false, _error = false, _preview = false;
  int _request = 0;
  bool get _active => mounted && (_demo || _viewer == _auth.uid);
  StudentFriends get _friend => StudentFriends(_viewer!, _id);
  @override
  void initState() {
    super.initState();
    if (!_demo) {
      _auth.addListener(_guard);
      if (_owner) _hub.personal.addListener(_sync);
      _load();
    }
  }

  void _guard() {
    if (!mounted || _viewer == _auth.uid) return;
    setState(() {
      _book = null;
      _error = true;
    });
  }

  void _sync() {
    final now = _hub.personal.value;
    if (now != null && _active) setState(() => _book = now);
  }

  @override
  void dispose() {
    if (!_demo) {
      _feed?.removeListener(_mediaChanged);
      _auth.removeListener(_guard);
      if (_owner) _hub.personal.removeListener(_sync);
    }
    super.dispose();
  }

  Future<void> _load() async {
    if (_demo || !_active || _viewer == null || !validStudent(_id)) return;
    final seq = ++_request;
    try {
      final rel = _owner ? null : await _friend.status();
      if (!_active || seq != _request) return;
      if (rel == FriendState.blocked || ModStore.instance.isBanned(_id)) {
        setState(() {
          _rel = rel;
          _book = null;
          _error = false;
        });
        return;
      }
      _feed?.removeListener(_mediaChanged);
      _feed = ProfileMediaStore.instance.watch(_id, refresh: true)
        ..addListener(_mediaChanged);
      final r = await Future.wait<dynamic>([
        _auth.getAs('leaderboard/$_id').catchError((_) => null),
        _hub.load(_id),
      ]);
      if (!_active || seq != _request) return;
      final data = r.first;
      setState(() {
        _rel = rel;
        if (data is Map) {
          if (data['name'] is String &&
              data['name'].toString().trim().isNotEmpty) {
            _name = data['name'];
          }
          if (data['avatar'] is String) _savedAvatar = data['avatar'];
          if (data['grade'] is String) _grade = data['grade'];
        }
        _book = r.last as HonorBook;
        _error = false;
      });
    } catch (_) {
      if (_active && seq == _request) setState(() => _error = true);
    }
  }

  void _note(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s)));
    }
  }

  Future<void> _changeFriend() async {
    final before = _rel;
    if (_busy ||
        _owner ||
        before == null ||
        before == FriendState.friends ||
        before == FriendState.blocked) {
      return;
    }
    if (before == FriendState.sent) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('تلغي طلب الصداقة؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('خليه'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('إلغاء الطلب'),
            ),
          ],
        ),
      );
      if (ok != true || !_active) return;
    }
    setState(() => _busy = true);
    try {
      final next = _demo
          ? switch (before) {
              FriendState.sent => FriendState.stranger,
              FriendState.incoming => FriendState.friends,
              _ => FriendState.sent,
            }
          : await _friend.change(before, name: _name, avatar: _avatar);
      if (!_active) return;
      setState(() => _rel = next);
      _note(switch (next) {
        FriendState.sent => 'تم إرسال طلب الصداقة',
        FriendState.stranger => 'تم إلغاء الطلب',
        FriendState.incoming => 'عندك طلب من هذا الطالب',
        FriendState.friends => 'صرتوا أصدقاء',
        FriendState.blocked => 'ما تگدر تضيف هذا الحساب',
      });
    } catch (_) {
      _note('ما تم تحديث الصداقة، جرّب مرة ثانية');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  late final ProfileGifts? _gifts = _demo
      ? widget.sampleGifts
      : (_viewer == null ? null : ProfileGifts(_viewer));

  Future<void> _sendGift() async {
    final gifts = _gifts;
    if (!_active ||
        _owner ||
        _busy ||
        _rel != FriendState.friends ||
        gifts == null ||
        !gifts.active ||
        gifts.actor == _id) {
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => SendProfileGift(
          gifts: gifts,
          to: _id,
          name: _name,
          avatar: _avatar,
        ),
      ),
    );
  }

  void _message() {
    if (_owner || _demo || _rel == FriendState.blocked || !_active) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatThreadPage(
          otherUid: _id,
          otherName: _name,
          otherAvatar: _avatar,
          otherStudentNumber: '',
        ),
      ),
    );
  }

  Future<void> _gallery({bool edit = false}) async {
    final b = _book!;
    final canEdit = _owner && !_preview;
    final result = await Navigator.push<List<Honor>>(
      context,
      MaterialPageRoute(
        builder: (_) => HonorGallery(
          book: b,
          name: _name,
          avatar: _avatar,
          owner: canEdit,
          edit: canEdit && edit,
        ),
      ),
    );
    if (result == null || !canEdit || !_active || _busy) return;
    setState(() => _busy = true);
    try {
      final saved = _demo ? b.withPins(result) : await _hub.pin(_id, result);
      if (!_active) return;
      setState(() => _book = saved);
      _note(
        _demo || _hub.published(_id)
            ? 'انحفظ ترتيب الشارات'
            : 'انحفظ الترتيب على هذا الجهاز',
      );
    } catch (_) {
      _note('ما انحفظ الترتيب، جرّب مرة ثانية');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _history() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => HonorHistory(name: _name, avatar: _avatar, book: _book!),
    ),
  );
  Widget _face(double d) => Avatar(src: _avatar, name: _name, size: d);
  void _detail(Honor h) =>
      showHonor(context, h, book: _book, portrait: _face(96));
  Widget _button(
    String label,
    IconData icon,
    VoidCallback? action, {
    bool tint = false,
  }) {
    return FilledButton(
      onPressed: action,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
        backgroundColor: tint ? AppColors.greenLight : AppColors.green,
        foregroundColor: tint ? AppColors.green : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AkIcon(icon, size: 19),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actions() {
    if (_owner) {
      if (_preview) {
        return _button(
          'رجوع لملفي',
          Icons.person_rounded,
          () => setState(() => _preview = false),
          tint: true,
        );
      }
      return Row(
        children: [
          Expanded(
            flex: 6,
            child: _button(
              'تعديل الملف',
              Icons.edit_outlined,
              _busy ? null : _edit,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 5,
            child: _button(
              'عرض كزائر',
              Icons.visibility_outlined,
              () => setState(() => _preview = true),
              tint: true,
            ),
          ),
        ],
      );
    }
    final (s, icon) = switch (_rel) {
      FriendState.sent => ('تم إرسال الطلب', Icons.check_rounded),
      FriendState.incoming => ('قبول الصداقة', Icons.person_add_alt_1_rounded),
      FriendState.friends => ('إرسال هدية', Icons.card_giftcard_rounded),
      _ => ('إضافة صديق', Icons.person_add_alt_1_rounded),
    };
    return Row(
      children: [
        Expanded(
          flex: 6,
          child: _button(
            _busy ? 'لحظة...' : s,
            icon,
            _busy
                ? null
                : _rel == FriendState.friends
                ? _sendGift
                : _changeFriend,
            tint: _rel == FriendState.sent,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 5,
          child: _button(
            'مراسلة',
            Icons.chat_bubble_outline_rounded,
            _message,
            tint: true,
          ),
        ),
      ],
    );
  }

  Widget _stat(String count, String label, {VoidCallback? onTap}) => Expanded(
    child: InkWell(
      onTap: onTap,
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              count,
              style: const TextStyle(
                color: AppColors.greenDark,
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    ),
  );
  final _faceTag = Object(), _coverTag = Object();
  bool _paused = false;
  int _tab = 0;
  bool get _editing => _owner && !_preview;
  bool get _animated =>
      _media?.avatar?.animated == true || _media?.cover?.animated == true;

  Future<void> _edit([ProfileSlot? slot]) async {
    if (!_active || !_editing || _demo) return;
    await openProfileEditor(
      context,
      uid: _id,
      name: _name,
      avatar: _avatar,
      book: _book,
      slot: slot,
    );
    if (_active) ProfileMediaStore.instance.watch(_id, refresh: true);
  }

  void _view(bool cover) {
    if (!_active) return;
    final book = _book;
    if (book == null) return;
    final animated = cover ? _media?.cover?.animated : _media?.avatar?.animated;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileViewer(
          name: _name,
          avatar: _avatar,
          book: book,
          cover: _media?.cover,
          showCover: cover,
          animated: animated == true,
          paused: _paused,
          tag: cover ? _coverTag : _faceTag,
        ),
      ),
    );
  }

  Widget _portrait(HonorBook b, double diameter) {
    final phx = ModStore.instance.hasPhx(_id);
    return SizedBox.square(
      dimension: diameter,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          GestureDetector(
            key: const Key('profile-photo'),
            onTap: () => _view(false),
            child: Hero(
              tag: _faceTag,
              child: phx
                  ? Center(
                      child: PhxAvatar(
                        uid: _id,
                        diameter: diameter * .32,
                        child: _face(diameter * .32),
                      ),
                    )
                  : Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x1705251f),
                            blurRadius: 13,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                      child: _face(diameter - 8),
                    ),
            ),
          ),
          Positioned(
            bottom: -5,
            left: -5,
            child: GestureDetector(
              onTap: () => _detail(b.rank),
              child: HonorArt(b.rank, size: diameter * .42),
            ),
          ),
          if (_editing)
            Positioned(
              bottom: 0,
              right: -2,
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                elevation: 2,
                child: IconButton(
                  tooltip: 'تغيير الصورة الشخصية',
                  onPressed: () => _edit(ProfileSlot.avatar),
                  icon: AkIcon.art(AkArt.camera, size: 24),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cover(HonorBook b) {
    final w = math.min(540.0, MediaQuery.sizeOf(context).width);
    final diameter = math.min(148.0, w * .34);
    final top = MediaQuery.paddingOf(context).top;
    final bottom = math.max(top + 122, w / ProfileSlot.cover.aspect - 24);
    final review = _media?.review;
    return ColoredBox(
      color: Colors.white,
      child: Stack(
        children: [
          SizedBox(
            width: double.infinity,
            height: bottom + 24,
            child: ClipRect(
              child: GestureDetector(
                key: const Key('profile-cover'),
                onTap: () => _view(true),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Hero(tag: _coverTag, child: ProfileCover(_media?.cover)),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x60000c1a),
                            Colors.transparent,
                            Color(0x40000b1a),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: top + 5,
            left: 12,
            right: 12,
            child: Row(
              children: [
                _round(
                  Icons.arrow_back_rounded,
                  'رجوع',
                  () => Navigator.maybePop(context),
                ),
                const Spacer(),
                if (!_owner)
                  _round(
                    Icons.flag_outlined,
                    'إبلاغ',
                    () =>
                        showReportSheet(context, type: 'user', targetUid: _id),
                  ),
              ],
            ),
          ),
          Positioned(
            top: bottom - 54,
            left: 12,
            child: Row(
              children: [
                if (_editing)
                  _round(
                    Icons.photo_camera_outlined,
                    'تغيير الغلاف',
                    () => _edit(ProfileSlot.cover),
                  ),
                if (_animated && !MediaQuery.disableAnimationsOf(context))
                  _round(
                    _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    _paused ? 'تشغيل الحركة' : 'إيقاف الحركة',
                    () => setState(() => _paused = !_paused),
                  ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: bottom),
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(27)),
              ),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsetsDirectional.only(start: diameter + 9),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: diameter * .53),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ModName(
                            uid: _id,
                            name: _name,
                            maxLines: 2,
                            showHonor: false,
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                              color: Color(0xff102e27),
                            ),
                            trailing: [
                              if (b.badge case final h?)
                                GestureDetector(
                                  onTap: () => _detail(h),
                                  child: HonorArt(h, size: w < 367 ? 60 : 74),
                                ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 9,
                            runSpacing: 3,
                            children: [
                              GestureDetector(
                                onTap: () => _detail(b.rank),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xfffff1d2),
                                    borderRadius: BorderRadius.circular(15),
                                  ),
                                  child: Text(
                                    b.rank.title,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xff875315),
                                    ),
                                  ),
                                ),
                              ),
                              if (_rel == FriendState.friends)
                                const Text(
                                  'أصدقاء',
                                  style: TextStyle(
                                    color: AppColors.green,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              if (isStage(_grade))
                                Text(
                                  gradeLabel(_grade),
                                  style: const TextStyle(
                                    color: Color(0xff576f66),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 26, color: Color(0xffe3ece6)),
                  Row(
                    children: [
                      if (b.friends != null)
                        _stat(arabicNumber(b.friends!), 'صديق'),
                      _stat('${b.dates.length}', 'شارة', onTap: _gallery),
                      if (b.minutes != null)
                        _stat(arabicNumber(b.minutes! ~/ 60), 'ساعة دراسة'),
                      _stat(arabicNumber(b.earned), 'نقطة مكتسبة'),
                    ],
                  ),
                  const SizedBox(height: 17),
                  _actions(),
                  if (_editing &&
                      review != null &&
                      (review.decision == MediaDecision.pending ||
                          review.decision == MediaDecision.rejected))
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        review.decision == MediaDecision.pending
                            ? 'صورتك قيد المراجعة، بعدها ما اننشرت.'
                            : review.warned
                            ? 'انحجبت الصورة لمحتوى جنسي وتسجّل إنذار على حسابك.'
                            : 'انرفضت الصورة وبقت السابقة.',
                        style: TextStyle(
                          color: review.decision == MediaDecision.pending
                              ? AppColors.green
                              : AppColors.red,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final (i, label) in [
                        'نظرة عامة',
                        'الشارات',
                        'الهدايا',
                        'المسيرة',
                      ].indexed)
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _tab = i),
                            child: Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      label,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: _tab == i
                                            ? AppColors.green
                                            : AppColors.muted,
                                      ),
                                    ),
                                  ),
                                ),
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 240),
                                  curve: Curves.easeOutCubic,
                                  width: _tab == i ? 56 : 0,
                                  height: 3,
                                  decoration: BoxDecoration(
                                    color: AppColors.green,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: bottom - diameter * .48,
            right: 13,
            child: _portrait(b, diameter),
          ),
        ],
      ),
    );
  }

  Widget _round(IconData i, String text, VoidCallback fn) => IconButton.filled(
    tooltip: text,
    onPressed: fn,
    style: IconButton.styleFrom(backgroundColor: Colors.black45),
    icon: AkIcon(i, color: Colors.white, size: 21),
  );
  Widget _title(String label, String link, VoidCallback fn) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w900,
            color: AppColors.text,
          ),
        ),
      ),
      TextButton(
        onPressed: fn,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(link, style: const TextStyle(fontWeight: FontWeight.w800)),
            const Icon(Icons.chevron_left_rounded, size: 18),
          ],
        ),
      ),
    ],
  );
  Widget _shelf(HonorBook b) => Container(
    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(
        colors: [Color(0xff09211e), Color(0xff174534), Color(0xff091e1e)],
      ),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final h in b.featured)
          Flexible(
            child: InkWell(
              key: ValueKey('featured-${h.name}'),
              onTap: () => _detail(h),
              child: Column(
                children: [
                  SizedBox(
                    height: 83,
                    child: LayoutBuilder(
                      builder: (_, box) {
                        final w = math.min(
                          box.maxWidth - 3,
                          h.kind == HonorKind.points ? 118.0 : 76.0,
                        );
                        return Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: honorColor(h).withValues(alpha: .17),
                                  blurRadius: 29,
                                ),
                              ],
                            ),
                            child: HonorArt(h, size: w, portrait: _face(78)),
                          ),
                        );
                      },
                    ),
                  ),
                  Container(
                    height: 6,
                    width: 76,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xff945d27),
                          Color(0xfffff0bc),
                          Color(0xffc48c3c),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        h.title,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xfffff0cd),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
  Widget _recent(Honor h) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: () => _detail(h),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              HonorArt(
                h,
                size: h.kind == HonorKind.points ? 86 : 58,
                portrait: _face(72),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      h.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      honorDate(_book!.dates[h]),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _friends(List<ProfileFriend> friends) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 16),
      const Text(
        'الأصدقاء',
        style: TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: 19,
          color: AppColors.text,
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          for (final f in friends)
            Expanded(
              child: InkWell(
                onTap: () => openStudent(context, uid: f.uid, name: f.name),
                child: Column(
                  children: [
                    Avatar(uid: f.uid, src: '', name: f.name, size: 46),
                    const SizedBox(height: 6),
                    Text(
                      f.name.split(' ').first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ],
  );

  Widget _sections(HonorBook b) {
    if (_tab == 2) {
      final gifts = _gifts;
      if (gifts == null) return const Text('معرض الهدايا');
      // Unmount the private view immediately when switching to visitor mode.
      return ProfileGiftGallery(
        key: ValueKey((_id, _editing, _request)),
        uid: _id,
        gifts: gifts,
        mine: _editing,
      );
    }
    final friends =
        _media?.friends
            .where((f) => !ModStore.instance.isBanned(f.uid))
            .toList() ??
        const <ProfileFriend>[];
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      child: Column(
        key: ValueKey(_tab),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_tab != 3) ...[
            _title('معرض الشارات', 'عرض الكل', _gallery),
            _shelf(b),
            if (_editing)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: _busy ? null : () => _gallery(edit: true),
                  icon: const Icon(Icons.push_pin_rounded, size: 17),
                  label: const Text(
                    'رتّب شاراتك',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
          ],
          if (_tab == 1)
            Wrap(
              alignment: WrapAlignment.spaceEvenly,
              runSpacing: 12,
              children: [
                for (final h in b.history)
                  InkWell(
                    onTap: () => _detail(h),
                    child: SizedBox(
                      width: 90,
                      child: Column(
                        children: [
                          SizedBox(
                            height: 86,
                            child: Center(
                              child: HonorArt(h, size: 80, portrait: _face(70)),
                            ),
                          ),
                          Text(
                            h.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          if (_tab == 0 && friends.isNotEmpty) _friends(friends),
          if (_tab != 1) ...[
            const SizedBox(height: 10),
            _title('المسيرة الدراسية', 'كل الإنجازات', _history),
            for (final h in b.history.take(_tab == 0 ? 1 : 5)) _recent(h),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ModStore.instance,
    builder: (context, _) {
      final b = _book;
      final blocked =
          _rel == FriendState.blocked || ModStore.instance.isBanned(_id);
      if (_error || blocked || b == null) {
        return Scaffold(
          appBar: AppBar(title: const Text('ملف الطالب')),
          body: Center(
            child: blocked
                ? const Text('هذا الملف غير متاح')
                : _error
                ? TextButton(
                    onPressed: _active ? _load : null,
                    child: const Text('تعذّر فتح الملف، حاول مرة ثانية'),
                  )
                : const CircularProgressIndicator(),
          ),
        );
      }
      return Scaffold(
        backgroundColor: const Color(0xfff4f7f5),
        body: RefreshIndicator(
          onRefresh: _load,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: TickerMode(
                enabled: !_paused,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.paddingOf(context).bottom + 19,
                  ),
                  children: [
                    _cover(b),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: _sections(b),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
