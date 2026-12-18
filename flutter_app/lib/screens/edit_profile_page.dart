import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as im;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../widgets/common.dart';
import 'account_pages.dart' show Avatar;
import 'auth_pages.dart' show GovField, authDeco, authSubmit;
import 'chat_pages.dart' show filterBadWords;

/// A square JPEG of the middle of [bytes], [px] wide, as a data URL.
/// The website keeps a 480 px photo in the student's record and a 96 px
/// copy on the leaderboard; the same sizes here.
String? squareJpeg(Uint8List bytes, int px, int quality) {
  final src = im.decodeImage(bytes);
  if (src == null) return null;
  final m = min(src.width, src.height);
  final crop = im.copyCrop(
    src,
    x: (src.width - m) ~/ 2,
    y: (src.height - m) ~/ 2,
    width: m,
    height: m,
  );
  final flat = im.Image(width: px, height: px);
  im.fill(flat, color: im.ColorRgb8(255, 255, 255));
  im.compositeImage(
    flat,
    im.copyResize(
      crop,
      width: px,
      height: px,
      interpolation: im.Interpolation.average,
    ),
  );
  return 'data:image/jpeg;base64,${base64Encode(im.encodeJpg(flat, quality: quality))}';
}

/// "تعديل معلوماتي": photo, name, governorate and grade, saved to the same
/// places the website saves them (users, pub, leaderboard), so the website,
/// the leaderboard and friends' lists all show the change.
class EditProfilePage extends StatefulWidget {
  final Map user;

  /// For tests: called with the writes instead of sending them.
  final Future<bool> Function(
    Map<String, dynamic> mine,
    Map<String, dynamic> lb,
  )?
  sampleSave;
  const EditProfilePage({super.key, required this.user, this.sampleSave});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  late final _name = TextEditingController(
    text: '${widget.user['fullName'] ?? ''}',
  );
  late String gov = '${widget.user['governorate'] ?? ''}';
  late String grade = widget.user['grade'] == 'literary'
      ? 'literary'
      : 'scientific';
  String? _photo, _thumb; // a new photo, not saved yet
  bool _busy = false, _preparing = false;
  String? _error;

  String get _oldPhoto => '${widget.user['avatar'] ?? ''}';

  bool get _changed =>
      _photo != null ||
      _name.text.trim() != '${widget.user['fullName'] ?? ''}'.trim() ||
      gov != '${widget.user['governorate'] ?? ''}' ||
      grade != (widget.user['grade'] == 'literary' ? 'literary' : 'scientific');

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pickPhoto(ImageSource from) async {
    try {
      final f = await ImagePicker().pickImage(
        source: from,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (f == null) return;
      setState(() => _preparing = true);
      final bytes = await f.readAsBytes();
      final big = squareJpeg(bytes, 480, 80);
      final small = squareJpeg(bytes, 96, 55);
      if (!mounted) return;
      if (big == null || small == null) throw 'bad';
      setState(() {
        _photo = big;
        _thumb = small;
        _preparing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _preparing = false);
      _toast('ما كدرت أجهز الصورة، جرب صورة ثانية');
    }
  }

  Future<void> _photoSheet() async {
    final from = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.card,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'صورتك الشخصية',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              _sheetRow(
                c,
                Icons.photo_library_outlined,
                'اختار من الصور',
                ImageSource.gallery,
              ),
              const SizedBox(height: 8),
              _sheetRow(
                c,
                Icons.photo_camera_outlined,
                'صوّر هسه',
                ImageSource.camera,
              ),
            ],
          ),
        ),
      ),
    );
    if (from != null) await _pickPhoto(from);
  }

  Widget _sheetRow(BuildContext c, IconData i, String t, ImageSource s) =>
      Material(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.pop(c, s),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Icon(i, color: AppColors.green),
                const SizedBox(width: 12),
                Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      );

  Future<void> _save() async {
    final raw = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    String? e;
    if (raw.split(' ').length < 2 || raw.length < 5) {
      e = 'اكتب اسمك الثلاثي';
    } else if (raw.length > 80) {
      e = 'الاسم طويل كلش';
    } else if (gov.isEmpty) {
      e = 'اختار محافظتك';
    }
    FocusScope.of(context).unfocus();
    setState(() => _error = e);
    if (e != null) return;
    final f = filterBadWords(raw);
    final name = f.clean.trim();
    setState(() => _busy = true);
    final uid = Auth.instance.uid ?? '';
    final number = '${widget.user['studentNumber'] ?? ''}';
    // one write for the record and its public card: both or neither
    final mine = <String, dynamic>{
      'users/$uid/fullName': name,
      'users/$uid/governorate': gov,
      'users/$uid/location': gov,
      'users/$uid/grade': grade,
      'users/$uid/updatedAt': {'.sv': 'timestamp'},
      'pub/$uid/n': name.length > 80 ? name.substring(0, 80) : name,
      'pub/$uid/g': gov,
      if (number.isNotEmpty && number.length <= 12) 'pub/$uid/s': number,
      if (_photo != null) 'users/$uid/avatar': _photo,
    };
    final lb = <String, dynamic>{
      'name': name,
      'grade': grade,
      if (_thumb != null) 'avatar': _thumb,
    };
    bool ok;
    if (widget.sampleSave != null) {
      ok = await widget.sampleSave!(mine, lb);
    } else {
      ok = await Auth.instance.patchAs('', mine);
      // the leaderboard copy is a bonus: a refusal there keeps the save
      if (ok) await Auth.instance.patchAs('leaderboard/$uid', lb);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      setState(
        () => _error = 'ما انحفظت التعديلات، تأكد من النت وجرب مرة ثانية',
      );
      return;
    }
    HapticFeedback.mediumImpact();
    _toast(
      f.filtered
          ? 'انحفظت، وانحذفت كلمات مو لائقة من الاسم'
          : 'انحفظت معلوماتك ✓',
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final email = '${widget.user['email'] ?? Auth.instance.email ?? ''}';
    final phone = '${widget.user['phone'] ?? ''}';
    final number = '${widget.user['studentNumber'] ?? ''}';
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _top(top),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                child: Padding(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _card(
                        title: 'معلوماتك',
                        children: [
                          TextField(
                            controller: _name,
                            textInputAction: TextInputAction.done,
                            maxLength: 80,
                            decoration: authDeco(
                              'الاسم الثلاثي',
                              Icons.person_outline_rounded,
                            ).copyWith(counterText: ''),
                          ),
                          const SizedBox(height: 12),
                          GovField(
                            value: gov,
                            onPick: (v) => setState(() => gov = v),
                          ),
                          const SizedBox(height: 14),
                          const Padding(
                            padding: EdgeInsetsDirectional.only(
                              start: 4,
                              bottom: 8,
                            ),
                            child: Text(
                              'الفرع',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: _gradeTile(
                                  'scientific',
                                  'علمي',
                                  Icons.science_outlined,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _gradeTile(
                                  'literary',
                                  'أدبي',
                                  Icons.menu_book_outlined,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _card(
                        title: 'معلومات ثابتة',
                        note: 'هاي ما تتغير من هنا، إذا تحتاج تغيرها تواصل ويا إدارة المنصة',
                        children: [
                          if (number.isNotEmpty)
                            _fixed(Icons.tag_rounded, 'رقم الطالب', number),
                          if (phone.isNotEmpty)
                            _fixed(
                              Icons.phone_iphone_rounded,
                              'رقم الهاتف',
                              phone,
                            ),
                          if (email.isNotEmpty)
                            _fixed(
                              Icons.alternate_email_rounded,
                              'البريد',
                              email,
                            ),
                        ],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.alertBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: AppColors.red,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: AppColors.red,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _changed && !_preparing ? 1 : .45,
                        child: authSubmit('حفظ التعديلات', _busy, () {
                          if (_changed && !_preparing) _save();
                        }),
                      ),
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _changed ? 0 : 1,
                        child: const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'غيّر شي حتى تحفظه',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _top(double top) => Container(
    padding: EdgeInsets.fromLTRB(16, top + 8, 16, 18),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF2A7A50), AppColors.green, AppColors.greenDark],
      ),
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Material(
              color: Colors.white.withValues(alpha: .14),
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: 'رجوع',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                ),
              ),
            ),
            const Expanded(
              child: Text(
                'تعديل معلوماتي',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
        const SizedBox(height: 10),
        _photoPicker(),
      ],
    ),
  );

  Widget _photoPicker() {
    final shown = _photo ?? _oldPhoto;
    return Column(
      children: [
        GestureDetector(
          onTap: _busy ? null : _photoSheet,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [Color(0xFFE9C987), AppColors.copper],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .18),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                    color: AppColors.card,
                    shape: BoxShape.circle,
                  ),
                  child: _preparing
                      ? const SizedBox(
                          width: 104,
                          height: 104,
                          child: Center(
                            child: CircularProgressIndicator(
                              color: AppColors.green,
                            ),
                          ),
                        )
                      : Avatar(src: shown, name: _name.text, size: 104),
                ),
              ),
              PositionedDirectional(
                bottom: 2,
                end: 2,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.green,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.card, width: 3),
                  ),
                  child: const Icon(
                    Icons.photo_camera_rounded,
                    color: Colors.white,
                    size: 17,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : _photoSheet,
          child: Text(
            _photo != null
                ? 'صورة جديدة ✓ (تنحفظ ويا التعديلات)'
                : 'غيّر الصورة',
            style: const TextStyle(
              color: Color(0xFFE9C987),
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  Widget _card({
    required String title,
    String note = '',
    required List<Widget> children,
  }) => Container(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
    decoration: cardDecoration(radius: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, bottom: 12),
          child: Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
        ...children,
        if (note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              note,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
      ],
    ),
  );

  Widget _gradeTile(String v, String label, IconData icon) {
    final on = grade == v;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: on ? AppColors.greenLight : AppColors.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: on ? AppColors.green : AppColors.border,
          width: on ? 1.6 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => grade = v),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  on ? Icons.check_circle_rounded : icon,
                  color: on ? AppColors.green : AppColors.muted,
                  size: 20,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'سادس $label',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: on ? AppColors.green : AppColors.text,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _fixed(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: AppColors.muted, size: 18),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            textDirection: TextDirection.ltr,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 6),
        const Icon(
          Icons.lock_outline_rounded,
          color: AppColors.border,
          size: 16,
        ),
      ],
    ),
  );
}
