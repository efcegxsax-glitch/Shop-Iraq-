import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/honors.dart';
import '../data/honor_store.dart';
import '../data/models.dart' show arabicNumber;
import '../data/mods.dart';
import '../data/stages.dart';
import '../data/student_friends.dart';
import '../widgets/ak_icon.dart';
import '../widgets/common.dart';
import '../widgets/honor_art.dart';
import '../widgets/phoenix.dart';
import '../widgets/report_sheet.dart';
import '../widgets/vip.dart';
import 'account_pages.dart' show Avatar, LoginPage;
import 'chat_pages.dart' show ChatThreadPage;
import 'honor_gallery.dart';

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
      child: Avatar(src: avatar, name: name, size: size),
    ),
  );
}

/// Public surface only. Never accepts another student's private account map.
class StudentProfile extends StatefulWidget {
  final String uid, name, avatar, grade;
  final HonorBook? sample;
  final FriendState? sampleRelation;
  const StudentProfile({
    super.key,
    required this.uid,
    required this.name,
    this.avatar = '',
    this.grade = '',
    @visibleForTesting this.sample,
    @visibleForTesting this.sampleRelation,
  });
  @override
  State<StudentProfile> createState() => _StudentProfileState();
}

class _StudentProfileState extends State<StudentProfile> {
  final _auth = Auth.instance;
  final _hub = HonorStore.instance;
  late final String? _viewer = _auth.uid;
  late String _name = widget.name,
      _avatar = widget.avatar,
      _grade = widget.grade;
  String get _id => widget.uid;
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
          if (data['avatar'] is String) _avatar = data['avatar'];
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
              'رتّب شاراتك',
              Icons.push_pin_rounded,
              _busy ? null : () => _gallery(edit: true),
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
      FriendState.friends => ('أصدقاء', Icons.how_to_reg_rounded),
      _ => ('إضافة صديق', Icons.person_add_alt_1_rounded),
    };
    return Row(
      children: [
        Expanded(
          flex: 6,
          child: _button(
            _busy ? 'لحظة...' : s,
            icon,
            _busy || _rel == FriendState.friends ? null : _changeFriend,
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
  Widget _cover(HonorBook b) {
    final w = math.min(540.0, MediaQuery.sizeOf(context).width),
        diameter = math.min(150.0, w * .34);
    final top = MediaQuery.paddingOf(context).top;
    final bottom = top + 150;
    final phx = ModStore.instance.hasPhx(_id);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
      child: ColoredBox(
        color: Colors.white,
        child: Stack(
          children: [
            SizedBox(
              width: double.infinity,
              height: bottom + 24,
              child: Image.asset(
                'assets/images/baghdad_night-wide.webp',
                fit: BoxFit.cover,
                cacheWidth: 1120,
              ),
            ),
            Positioned(
              top: top + 4,
              left: 13,
              right: 13,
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
                      () => showReportSheet(
                        context,
                        type: 'user',
                        targetUid: _id,
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.only(top: bottom),
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 17, 18, 19),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsetsDirectional.only(start: diameter + 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ModName(
                            uid: _id,
                            name: _name,
                            maxLines: 2,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: AppColors.text,
                            ),
                            showHonor: false,
                            trailing: [
                              if (b.badge case final h?)
                                GestureDetector(
                                  onTap: () => _detail(h),
                                  child: HonorArt(h, size: w < 367 ? 64 : 76),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          GestureDetector(
                            onTap: () => _detail(b.rank),
                            child: Text(
                              b.rank.title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: Color(0xff875315),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (isStage(_grade))
                      Text(
                        gradeLabel(_grade),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    const Divider(height: 27),
                    Row(
                      children: [
                        _stat('${b.dates.length}', 'شارة', onTap: _gallery),
                        if (b.minutes != null)
                          _stat(arabicNumber(b.minutes! ~/ 60), 'ساعة دراسة'),
                        _stat(arabicNumber(b.earned), 'نقطة مكتسبة'),
                        if (b.friends != null)
                          _stat(arabicNumber(b.friends!), 'صديق'),
                      ],
                    ),
                    const SizedBox(height: 19),
                    _actions(),
                  ],
                ),
              ),
            ),
            Positioned(
              top: bottom - diameter * .54,
              right: 13,
              child: GestureDetector(
                onTap: () => _detail(b.rank),
                child: phx
                    ? SizedBox(
                        width: diameter,
                        height: diameter,
                        child: Center(
                          child: PhxAvatar(
                            uid: _id,
                            diameter: diameter * .32,
                            child: _face(diameter * .32),
                          ),
                        ),
                      )
                    : HonorArt(b.rank, size: diameter, portrait: _face(95)),
              ),
            ),
          ],
        ),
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
      final last = b.history.first;
      return Scaffold(
        backgroundColor: const Color(0xfff4f7f5),
        body: RefreshIndicator(
          onRefresh: _load,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(
                  bottom: MediaQuery.paddingOf(context).bottom + 19,
                ),
                children: [
                  _cover(b),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _title('معرض الشارات', 'عرض الكل', _gallery),
                        _shelf(b),
                        const SizedBox(height: 11),
                        _title('المسيرة الدراسية', 'كل الإنجازات', _history),
                        Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(21),
                          child: InkWell(
                            onTap: () => _detail(last),
                            borderRadius: BorderRadius.circular(21),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                children: [
                                  HonorArt(
                                    last,
                                    size: last.kind == HonorKind.points
                                        ? 92
                                        : 64,
                                    portrait: _face(72),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          last.title,
                                          style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        Text(
                                          honorDate(b.dates[last]),
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_left_rounded,
                                    color: AppColors.muted,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
