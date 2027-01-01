import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/profile_gifts.dart';
import '../widgets/ak_icon.dart';
import '../widgets/common.dart';
import '../widgets/profile_gift_art.dart';
import 'account_pages.dart' show Avatar;
import 'send_profile_gift.dart' show GiftTile;

/// Public and private albums have separate lifetimes, even for the owner
/// previewing their own page. Ask for older pages only on request.
class ProfileGiftGallery extends StatefulWidget {
  const ProfileGiftGallery({
    super.key,
    required this.gifts,
    required this.uid,
    required this.mine,
  });
  final ProfileGifts gifts;
  final String uid;
  final bool mine;
  @override
  State<ProfileGiftGallery> createState() => _GalleryState();
}

class _GalleryState extends State<ProfileGiftGallery> {
  final _items = <String, ReceivedGift>{};
  String? _cursor;
  GiftIssue? _error;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool reset = false}) async {
    if (_busy) return;
    setState(() {
      if (reset) {
        _items.clear();
        _cursor = null;
      }
      _busy = true;
      _error = null;
    });
    try {
      final batch = await widget.gifts.list(
        widget.uid,
        mine: widget.mine,
        cursor: _cursor,
      );
      if (!mounted || !widget.gifts.active) return;
      _items.addEntries(batch.gifts.map((g) => MapEntry(g.id, g)));
      _cursor = batch.next;
    } on GiftIssue catch (e) {
      _error = e;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(ReceivedGift g) async {
    if (!widget.gifts.active || _busy) return;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            ProfileGiftView(gifts: widget.gifts, gift: g, owner: widget.mine),
      ),
    );
    if (changed == true && mounted && widget.gifts.active) {
      await _load(reset: true);
    }
  }

  Widget _featured(ReceivedGift g) {
    final kind = g.kind;
    return Material(
      clipBehavior: Clip.antiAlias,
      color: kind.night,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        decoration: kind.sky,
        child: InkWell(
          onTap: () => _open(g),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Flexible(
                  flex: 8,
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: ProfileGiftArt(kind, hero: true),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  flex: 11,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        !widget.mine
                            ? 'هدية مميّزة'
                            : !g.opened
                            ? 'هدية جديدة'
                            : g.isPublic
                            ? 'آخر هدية'
                            : 'هدية خاصة',
                        style: TextStyle(
                          color: kind.accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          kind.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 22,
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        widget.mine && g.fromName != null
                            ? 'من ${g.fromName}'
                            : 'عرض الحركة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.white12,
                  child: Icon(Icons.play_arrow_rounded, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _items.values.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'معرض الهدايا',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 19,
                  color: AppColors.text,
                ),
              ),
            ),
            IconButton(
              tooltip: 'تحديث الهدايا',
              onPressed: _busy ? null : () => _load(reset: true),
              icon: const Icon(Icons.refresh_rounded, color: AppColors.green),
            ),
          ],
        ),
        if (all.isNotEmpty) ...[
          _featured(all.first),
          const SizedBox(height: 12),
          if (all.length > 1)
            GridView.builder(
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              shrinkWrap: true,
              primary: false,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: .88,
              ),
              itemCount: all.length - 1,
              itemBuilder: (c, j) {
                final g = all[j + 1];
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    GiftTile(g.kind, animate: j < 6, onTap: () => _open(g)),
                    if (widget.mine && !g.isPublic)
                      PositionedDirectional(
                        start: 5,
                        top: 5,
                        child: IgnorePointer(
                          child: Icon(
                            g.opened
                                ? Icons.lock_outline_rounded
                                : Icons.fiber_new_rounded,
                            size: 17,
                            color: g.kind.ink,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
        ] else if (!_busy && _error == null) ...[
          const SizedBox(height: 18),
          Center(child: AkIcon.art(AkArt.giftQr, size: 84)),
          const SizedBox(height: 13),
          Text(
            widget.mine
                ? 'هدايا أصدقائك راح تنحفظ هنا'
                : 'بعد ماكو هدايا معروضة',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              color: AppColors.muted,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
        if (_busy)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null) ...[
          Text(_error!.text, textAlign: TextAlign.center),
          TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
        ] else if (_cursor != null)
          TextButton(onPressed: _load, child: const Text('هدايا أقدم')),
      ],
    );
  }
}

class ProfileGiftView extends StatefulWidget {
  const ProfileGiftView({
    super.key,
    required this.gifts,
    required this.gift,
    required this.owner,
  });
  final ProfileGifts gifts;
  final ReceivedGift gift;
  final bool owner;
  @override
  State<ProfileGiftView> createState() => _ViewState();
}

class _ViewState extends State<ProfileGiftView> {
  ReceivedGift get g => widget.gift;
  bool _saving = false;
  int _replays = 0;
  GiftIssue? _error;
  bool get _mine => widget.owner && widget.gifts.active;
  bool get _new => _mine && !g.opened;

  Future<void> _save(bool show) async {
    if (_saving || !_mine) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.gifts.visibility(g.id, show: show);
      if (!mounted || !widget.gifts.active) return;
      Navigator.pop(context, true);
    } on GiftIssue catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _saving = false;
        });
      }
    }
  }

  void _replay() {
    if (_saving) return;
    setState(() => _replays++);
    HapticFeedback.selectionClick();
  }

  Widget _round(String help, IconData icon, VoidCallback fn) =>
      IconButton.filled(
        tooltip: help,
        onPressed: _saving ? null : fn,
        style: IconButton.styleFrom(
          backgroundColor: Colors.white10,
          foregroundColor: Colors.white,
        ),
        icon: Icon(icon, size: 22),
      );

  Widget _buttons() {
    final canShow = !g.isPublic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              _error!.text,
              style: const TextStyle(color: Colors.white),
              textAlign: TextAlign.center,
            ),
          ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: g.kind.accent,
            foregroundColor: const Color(0xff102f28),
            minimumSize: const Size(0, 55),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: _saving
              ? null
              : _new
              ? () => _save(true)
              : () => Navigator.pop(context),
          icon: Icon(
            _new ? Icons.visibility_outlined : Icons.arrow_back_rounded,
          ),
          label: Text(
            _saving
                ? 'لحظة...'
                : _new
                ? 'عرض بملفي'
                : 'رجوع للملف',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
        ),
        if (_mine)
          TextButton(
            onPressed: _saving ? null : () => _save(!_new && canShow),
            child: Text(
              _new
                  ? 'احتفاظ خاص'
                  : canShow
                  ? 'عرض بملفي'
                  : 'احتفاظ خاص',
              style: TextStyle(
                color: g.kind.accent,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          )
        else
          const SizedBox(height: 14),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Auth.instance,
    builder: (context, _) {
      if (!widget.gifts.active || !_mine && !g.isPublic) {
        return Scaffold(
          appBar: AppBar(),
          body: Center(child: Text(GiftIssue.account.text)),
        );
      }
      final reduced = MediaQuery.disableAnimationsOf(context);
      final note = _mine ? g.note : null;
      return PopScope(
        canPop: !_saving,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: g.kind.night,
            body: DecoratedBox(
              decoration: g.kind.sky,
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, b) {
                    final side = (b.maxHeight * .482)
                        .clamp(212.0, b.maxWidth.clamp(212, 468))
                        .toDouble();
                    return SingleChildScrollView(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: b.maxHeight,
                            maxWidth: 500,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  9,
                                  16,
                                  0,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    _round(
                                      'إغلاق',
                                      Icons.close_rounded,
                                      () => Navigator.pop(context),
                                    ),
                                    _round(
                                      'إعادة الحركة',
                                      Icons.replay_rounded,
                                      _replay,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                _new ? 'وصلتك هدية!' : 'معرض الهدايا',
                                style: const TextStyle(
                                  fontSize: 27,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              GestureDetector(
                                onTap: _replay,
                                behavior: HitTestBehavior.opaque,
                                child: SizedBox.square(
                                  dimension: side,
                                  child: ProfileGiftArt(
                                    g.kind,
                                    key: ValueKey(_replays),
                                    hero: true,
                                    reveal: _new || _replays > 0,
                                  ),
                                ),
                              ),
                              TweenAnimationBuilder<double>(
                                key: ValueKey('details-$_replays'),
                                duration: reduced
                                    ? Duration.zero
                                    : Duration(
                                        milliseconds: _new || _replays > 0
                                            ? 1400
                                            : 240,
                                      ),
                                tween: Tween(begin: 0, end: 1),
                                curve: _new || _replays > 0
                                    ? const Interval(
                                        .65,
                                        1,
                                        curve: Curves.easeOutCubic,
                                      )
                                    : Curves.easeOut,
                                builder: (_, f, child) => Opacity(
                                  opacity: f,
                                  child: Transform.translate(
                                    offset: Offset(0, (1 - f) * 18),
                                    child: child,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 22,
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        g.kind.title,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Color(0xffffdf96),
                                          fontSize: 29,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      if (_mine && g.fromName != null)
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Avatar(
                                              uid: g.fromUid,
                                              src: '',
                                              name: g.fromName!,
                                              size: 36,
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                'من ${g.fromName}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 18,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      if (note != null)
                                        Container(
                                          width: double.infinity,
                                          margin: const EdgeInsets.fromLTRB(
                                            10,
                                            20,
                                            10,
                                            0,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: .075,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              18,
                                            ),
                                            border: Border.all(
                                              color: Colors.white12,
                                            ),
                                          ),
                                          padding: const EdgeInsets.all(18),
                                          child: Text(
                                            note,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 17,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      if (!_new)
                                        Text(
                                          _mine
                                              ? (g.isPublic
                                                    ? 'معروضة بملفك، الإهداء خاص'
                                                    : 'هدية خاصة إلك')
                                              : 'اضغط على الهدية لإعادة الحركة',
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            height: 2.2,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  17,
                                  20,
                                  5,
                                ),
                                child: _buttons(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
