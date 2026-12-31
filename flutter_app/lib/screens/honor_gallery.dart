import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/honors.dart';
import '../data/models.dart' show arabicNumber;
import '../widgets/ak_icon.dart';
import '../widgets/common.dart';
import '../widgets/honor_art.dart';
import 'account_pages.dart' show Avatar;

class HonorGallery extends StatefulWidget {
  const HonorGallery({
    super.key,
    required this.book,
    required this.name,
    required this.avatar,
    this.owner = false,
    this.edit = false,
  });
  final HonorBook book;
  final String name, avatar;
  final bool owner, edit;
  @override
  State<HonorGallery> createState() => _HonorGalleryState();
}

class _HonorGalleryState extends State<HonorGallery> {
  late bool _editing = widget.owner && widget.edit;
  late final _selected = widget.book.pins.toList();
  HonorBook get b => widget.book;
  int get limit => math.min(3, b.dates.length);
  Widget get face => Avatar(src: widget.avatar, name: widget.name, size: 96);

  void _tap(Honor h) {
    if (!_editing || !b.dates.containsKey(h)) {
      showHonor(context, h, book: b, portrait: face);
      return;
    }
    if (_selected.contains(h)) {
      setState(() => _selected.remove(h));
    } else if (_selected.length < limit) {
      setState(() => _selected.add(h));
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('الغي اختيار شارة حتى تبدّلها')),
        );
    }
  }

  Widget _header() {
    final badge = b.badge;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: honorGold.withValues(alpha: .30)),
        gradient: const LinearGradient(
          colors: [Color(0xff0c2a25), Color(0xff164736)],
        ),
      ),
      child: Row(
        children: _editing
            ? [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('رتّب واجهة ملفك', style: _head),
                      Text(
                        'اختار لحد $limit حسب الترتيب اللي تريده',
                        style: _faint,
                      ),
                    ],
                  ),
                ),
                if (_selected.isNotEmpty || b.pins.isNotEmpty)
                  FilledButton(
                    key: const Key('save-pins'),
                    onPressed: () => Navigator.pop(context, _selected.toList()),
                    style: FilledButton.styleFrom(
                      backgroundColor: honorGold,
                      foregroundColor: honorNight,
                    ),
                    child: Text(_selected.isEmpty ? 'تلقائي' : 'حفظ'),
                  )
                else
                  Text(
                    '${_selected.length} / $limit',
                    textDirection: TextDirection.ltr,
                    style: _head,
                  ),
              ]
            : [
                HonorArt(b.rank, size: 71, portrait: face),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _head,
                      ),
                      Text(
                        '${b.dates.length} شارة دائمة',
                        style: const TextStyle(
                          fontSize: 14,
                          color: honorGold,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                if (badge != null)
                  GestureDetector(
                    onTap: () => _tap(badge),
                    child: HonorArt(badge, size: 74),
                  ),
              ],
      ),
    );
  }

  static const _head = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w900,
    color: Colors.white,
  );
  static const _faint = TextStyle(
    fontSize: 13,
    color: Color(0xffc1d6d0),
    fontWeight: FontWeight.w600,
  );

  Widget _cell(Honor h, double w) {
    final known = b.dates.containsKey(h),
        pin = _selected.indexOf(h),
        type = h.kind;
    final sz = switch (type) {
      HonorKind.study => math.min(77.0, w * .74),
      HonorKind.rank => math.min(70.0, w * .9),
      HonorKind.points => math.min(129.0, w * .94),
    };
    final label = type == HonorKind.points ? arabicNumber(h.minimum) : h.title;
    final color = honorColor(h);
    return Semantics(
      button: true,
      selected: pin >= 0,
      label: '${h.title}، ${known ? 'مكتسبة' : 'مقفلة'}',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('honor-${h.name}'),
        onTap: () => _tap(h),
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 210),
          width: w,
          padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 6),
          decoration: BoxDecoration(
            color: pin >= 0
                ? const Color(0x19ffdd91)
                : type == HonorKind.points
                ? Colors.white.withValues(alpha: .035)
                : null,
            border: Border.all(
              color: pin >= 0
                  ? honorGold
                  : type == HonorKind.points
                  ? Colors.white12
                  : Colors.transparent,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  if (type == HonorKind.study && known)
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: color.withValues(alpha: .18),
                              blurRadius: 19,
                            ),
                          ],
                        ),
                      ),
                    ),
                  AnimatedScale(
                    duration: const Duration(milliseconds: 250),
                    scale: pin >= 0 ? 0.91 : 1,
                    curve: Curves.easeOutBack,
                    child: Opacity(
                      opacity: known ? 1 : .24,
                      child: HonorArt(
                        h,
                        size: sz,
                        portrait: face,
                        animate:
                            known &&
                            (type == HonorKind.study ||
                                h == b.rank ||
                                h == b.badge),
                      ),
                    ),
                  ),
                  if (!known)
                    const AkIcon(
                      Icons.lock_rounded,
                      size: 21,
                      color: Colors.white,
                    ),
                  if (pin >= 0)
                    Positioned(
                      top: -3,
                      right: 0,
                      child: CircleAvatar(
                        radius: 11,
                        backgroundColor: honorGold,
                        child: Text(
                          '${pin + 1}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: honorNight,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: type == HonorKind.rank ? 12.5 : 14,
                    color: known
                        ? (type == HonorKind.study
                              ? Colors.white
                              : Color.lerp(color, Colors.white, .38))
                        : Colors.white60,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(HonorKind type) {
    final items = Honor.group(type).toList();
    final count = items.where(b.dates.containsKey).length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 10),
          child: Row(
            children: [
              Flexible(flex: 6, child: Text(type.title, style: _head)),
              const SizedBox(width: 9),
              Text(
                '$count',
                style: const TextStyle(
                  color: honorGold,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(child: Divider(color: Colors.white12)),
            ],
          ),
        ),
        LayoutBuilder(
          builder: (_, box) {
            final columns = type == HonorKind.rank && box.maxWidth >= 331
                ? 5
                : 3;
            final w = (box.maxWidth - (columns - 1) * 5 - .1) / columns;
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: Wrap(
                spacing: 5,
                runSpacing: 8,
                children: [for (final h in items) _cell(h, w)],
              ),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final next = b.nextRank ?? b.nextBadge;
    return Scaffold(
      backgroundColor: honorNight,
      appBar: AppBar(
        title: Text(_editing ? 'رتّب شاراتك' : 'معرض الشارات', style: _head),
        centerTitle: true,
        backgroundColor: honorNight,
        foregroundColor: Colors.white,
        actions: [
          if (widget.owner && !_editing)
            IconButton(
              tooltip: 'رتّب شاراتك',
              icon: const AkIcon(Icons.edit_rounded),
              onPressed: () => setState(() => _editing = true),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                if (_editing)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: _header(),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                    children: [
                      if (!_editing) _header(),
                      if (next != null && widget.owner && !_editing)
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Column(
                            children: [
                              Text(
                                'باقيلك ${arabicNumber(next.minimum - b.earned)} نقطة حتى تفتح ${next.title}',
                                style: _faint,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              LinearProgressIndicator(
                                value: b.earned / next.minimum,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(6),
                                color: honorColor(next),
                                backgroundColor: Colors.white12,
                              ),
                            ],
                          ),
                        ),
                      for (final type in HonorKind.values) _section(type),
                      const SizedBox(height: 16),
                      Text(
                        _editing
                            ? 'اضغط مرة ثانية حتى تلغي الاختيار'
                            : 'تبقى الشارات حتى بعد صرف النقاط',
                        textAlign: TextAlign.center,
                        style: _faint,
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
  }
}

class HonorHistory extends StatelessWidget {
  final String name, avatar;
  final HonorBook book;
  const HonorHistory({
    super.key,
    required this.name,
    required this.avatar,
    required this.book,
  });
  @override
  Widget build(BuildContext context) {
    final entries = book.history;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('المسيرة الدراسية')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
              itemCount: entries.length + 1,
              itemBuilder: (ctx, i) {
                if (i == 0) {
                  return Container(
                    padding: const EdgeInsets.all(20),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      color: honorNight,
                    ),
                    child: Row(
                      children: [
                        HonorArt(
                          book.rank,
                          size: 90,
                          portrait: Avatar(src: avatar, name: name, size: 88),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 20,
                                ),
                              ),
                              Text(
                                '${arabicNumber(book.earned)} نقطة مكتسبة',
                                style: const TextStyle(
                                  color: honorGold,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${entries.length} شارة من بداية المسيرة',
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }
                final h = entries[i - 1];
                return Row(
                  children: [
                    Column(
                      children: [
                        Container(
                          width: 2,
                          height: 40,
                          color: i == 1 ? Colors.transparent : AppColors.border,
                        ),
                        const CircleAvatar(
                          radius: 5,
                          backgroundColor: AppColors.green,
                        ),
                        Container(
                          width: 2,
                          height: 40,
                          color: i == entries.length
                              ? Colors.transparent
                              : AppColors.border,
                        ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Card(
                        color: Colors.white,
                        elevation: 0,
                        child: InkWell(
                          onTap: () => showHonor(
                            context,
                            h,
                            book: book,
                            portrait: Avatar(src: avatar, name: name, size: 96),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 83,
                                  child: Center(
                                    child: HonorArt(
                                      h,
                                      size: h.kind == HonorKind.points
                                          ? 82
                                          : 57,
                                      portrait: Avatar(
                                        src: avatar,
                                        name: name,
                                        size: 60,
                                      ),
                                      animate: false,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        h.title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 16,
                                        ),
                                      ),
                                      Text(
                                        honorDate(book.dates[h]),
                                        style: const TextStyle(
                                          color: AppColors.muted,
                                          fontSize: 13,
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
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
