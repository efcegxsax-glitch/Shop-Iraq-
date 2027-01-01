import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/models.dart' show arabicNumber;
import '../data/profile_gifts.dart';
import '../widgets/common.dart';
import '../widgets/gift_stage.dart';
import '../widgets/profile_gift_art.dart';
import 'account_pages.dart' show Avatar;

const _ink = Color(0xff102f28);
const _green = Color(0xff086044);

class GiftTile extends StatelessWidget {
  const GiftTile(
    this.kind, {
    super.key,
    required this.onTap,
    this.selected,
    this.animate = true,
  });
  final ProfileGift kind;
  final VoidCallback onTap;
  final bool? selected;
  final bool animate;
  @override
  Widget build(BuildContext context) {
    final compact = selected == null;
    final radius = BorderRadius.circular(compact ? 17 : 23);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        color: Colors.white,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: selected == true ? _green : kind.tint,
              width: selected == true ? 2.3 : 1,
            ),
            gradient: RadialGradient(
              center: const Alignment(0, -.3),
              radius: .83,
              colors: [
                kind.tint,
                kind.tint.withValues(alpha: .28),
                Colors.white,
              ],
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: compact ? 8 : 11,
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: Center(
                          child: ProfileGiftArt(kind, animate: animate),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          kind.title,
                          style: TextStyle(
                            fontSize: compact ? 14 : 18,
                            fontWeight: FontWeight.w900,
                            color: compact ? kind.ink : _ink,
                          ),
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: kind.tint.withValues(alpha: .53),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 4,
                              ),
                              child: _Cost(kind.price, kind.ink),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!compact)
                  PositionedDirectional(
                    start: 9,
                    top: 9,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected == true ? _green : Colors.white70,
                        border: Border.all(
                          color: selected == true
                              ? _green
                              : kind.ink.withValues(alpha: .31),
                        ),
                      ),
                      child: selected == true
                          ? const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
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

class _Cost extends StatelessWidget {
  const _Cost(this.value, this.color);
  final int value;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const GiftCoin(size: 21),
      const SizedBox(width: 6),
      Text(
        arabicNumber(value),
        textDirection: TextDirection.ltr,
        style: TextStyle(
          color: color,
          fontSize: 17,
          fontWeight: FontWeight.w900,
        ),
      ),
    ],
  );
}

class SendProfileGift extends StatefulWidget {
  const SendProfileGift({
    super.key,
    required this.gifts,
    required this.to,
    required this.name,
    required this.avatar,
  });
  final ProfileGifts gifts;
  final String to, name, avatar;
  @override
  State<SendProfileGift> createState() => _SendProfileGiftState();
}

class _SendProfileGiftState extends State<SendProfileGift> {
  final _note = TextEditingController();
  int? _balance;
  ProfileGift? _choice;
  GiftOrder? _pending;
  GiftIssue? _issue;
  bool _confirm = false, _sending = false, _sent = false;
  bool get _active => mounted && widget.gifts.active;
  bool get _short =>
      _choice != null && _balance != null && _balance! < _choice!.price;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _balance = null;
      _issue = null;
    });
    try {
      final n = await widget.gifts.balance();
      if (_active) setState(() => _balance = n);
    } on GiftIssue catch (e) {
      if (mounted) setState(() => _issue = e);
    }
  }

  Future<void> _back() async {
    if (_sending) return;
    if (_pending != null) {
      // Closing this screen discards the ID used to retry the same purchase.
      final leave = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('بعد ما تأكّد الإرسال'),
          content: const Text(
            'يمكن الهدية وصلت وانخصمت النقاط. إذا تطلع، راجع سجل المحفظة قبل ما ترسلها مرّة ثانية.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('خروج'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('أبقى هنا'),
            ),
          ],
        ),
      );
      if (leave != true || !mounted) return;
    }
    if (!_confirm || _sent || _pending != null) {
      Navigator.of(context).pop();
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _confirm = false;
      _issue = null;
    });
  }

  Future<void> _continue() async {
    if (!_active || _sending || _sent || _choice == null || _balance == null) {
      return;
    }
    if (!_confirm) {
      setState(() => _confirm = true);
      return;
    }
    if (_short && _pending == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final order = _pending ??= GiftOrder(widget.to, _choice!, _note.text);
    setState(() {
      _sending = true;
      _issue = null;
    });
    try {
      final n = await widget.gifts.send(order);
      if (!_active) return;
      setState(() {
        _sent = true;
        _balance = n;
        _pending = null;
      });
      HapticFeedback.mediumImpact();
    } on GiftIssue catch (e) {
      if (!mounted) return;
      setState(() {
        _issue = e;
        if (e != GiftIssue.uncertain) _pending = null;
      });
      if (e == GiftIssue.balance) await _load();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _recipient(double size) =>
      Avatar(name: widget.name, uid: widget.to, src: widget.avatar, size: size);
  Widget _top(String title, {bool dark = false}) => Row(
    children: [
      IconButton.filledTonal(
        tooltip: 'رجوع',
        onPressed: _sending ? null : _back,
        style: IconButton.styleFrom(
          backgroundColor: dark ? Colors.white12 : const Color(0xffeff5f1),
          foregroundColor: dark ? Colors.white : _ink,
        ),
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
      ),
      Expanded(
        child: Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: dark ? Colors.white : _ink,
            fontSize: 21,
          ),
        ),
      ),
      const SizedBox(width: 48),
    ],
  );
  Widget _picker(double w) => Padding(
    key: const ValueKey('shop'),
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _top('إرسال هدية'),
        const SizedBox(height: 17),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xff0c604a), Color(0xff07382f)],
            ),
            borderRadius: BorderRadius.circular(21),
          ),
          child: Row(
            children: [
              _recipient(w < 350 ? 39 : 48),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'إلى',
                      style: TextStyle(color: Color(0xffd0e9dd)),
                    ),
                    Text(
                      widget.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'رصيدك',
                      style: TextStyle(color: Color(0xffd0e9dd)),
                    ),
                    if (_balance case final n?)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _Cost(n, const Color(0xffffdf93)),
                      )
                    else if (_issue != null)
                      const Text(
                        'غير متاح',
                        style: TextStyle(color: Colors.white),
                      )
                    else
                      const LinearProgressIndicator(),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 21),
        const Text(
          'اختار هديتك',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: _ink,
          ),
        ),
        const SizedBox(height: 12),
        for (int row = 0; row < 2; row++) ...[
          SizedBox(
            height: (w * .55).clamp(191, 243).toDouble(),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final k in ProfileGift.values.skip(2 * row).take(2)) ...[
                  if (k.index.isOdd) const SizedBox(width: 12),
                  Expanded(
                    child: GiftTile(
                      k,
                      key: ValueKey(k),
                      selected: k == _choice,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _choice = k);
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 13),
        ],
        _actions(),
      ],
    ),
  );
  Widget _line(String label, int n, {bool bold = false}) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: TextStyle(
            color: bold ? _green : AppColors.muted,
            fontSize: 16,
            fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
          ),
        ),
      ),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: _Cost(n, bold ? _green : _ink),
        ),
      ),
    ],
  );
  Widget _preview(ProfileGift k, double w) => Column(
    key: const ValueKey('preview'),
    children: [
      Container(
        width: double.infinity,
        decoration: k.sky,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            _top('معاينة الهدية', dark: true),
            SizedBox.square(
              dimension: (w * .71).clamp(188, 306).toDouble(),
              child: ProfileGiftArt(k, hero: true),
            ),
            const SizedBox(height: 21),
          ],
        ),
      ),
      Transform.translate(
        offset: const Offset(0, -23),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 21, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                k.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _recipient(34),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'إلى ${widget.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _green,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 31),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'كلمة لصديقك',
                    style: TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  Text('اختياري', style: TextStyle(color: AppColors.muted)),
                ],
              ),
              const SizedBox(height: 9),
              TextField(
                controller: _note,
                readOnly: _pending != null,
                maxLength: GiftOrder.maxNote,
                minLines: 1,
                maxLines: 2,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(GiftOrder.maxNote),
                ],
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  hintText: 'اكتب إهداءك هنا',
                  suffixIcon: const Icon(
                    Icons.edit_outlined,
                    color: _green,
                    size: 19,
                  ),
                  filled: true,
                  fillColor: const Color(0xfff5f8f6),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xfff0f7f3),
                  borderRadius: BorderRadius.circular(18),
                ),
                padding: const EdgeInsets.all(16),
                child: _balance == null
                    ? const LinearProgressIndicator()
                    : Column(
                        children: [
                          _line('رصيدك الحالي', _balance!),
                          const Divider(height: 24),
                          if (!_short)
                            _line(
                              'رصيدك بعد الإرسال',
                              _balance! - k.price,
                              bold: true,
                            )
                          else
                            _line('تحتاج بعد', k.price - _balance!, bold: true),
                        ],
                      ),
              ),
              const SizedBox(height: 16),
              _actions(),
            ],
          ),
        ),
      ),
    ],
  );
  Widget _actions() {
    final failed = _issue != null && _balance == null;
    final uncertain = _issue == GiftIssue.uncertain;
    final label = failed
        ? 'تحديث الرصيد'
        : !_confirm
        ? 'معاينة الهدية'
        : uncertain
        ? 'إعادة المحاولة لنفس الهدية'
        : 'إرسال بـ ${arabicNumber(_choice!.price)} نقطة';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_issue != null || _short)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              _issue?.text ??
                  'رصيدك ما يكفي، تحتاج بعد ${arabicNumber(_choice!.price - _balance!)} نقطة',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.red,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        FilledButton(
          key: const Key('gift-continue'),
          onPressed: _sending
              ? null
              : failed
              ? _load
              : _choice == null || _balance == null || (_confirm && _short)
              ? null
              : _continue,
          style: FilledButton.styleFrom(
            backgroundColor: _green,
            minimumSize: const Size(0, 56),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: _sending
              ? const SizedBox.square(
                  dimension: 23,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        failed
                            ? Icons.refresh_rounded
                            : _confirm
                            ? Icons.send_rounded
                            : Icons.visibility_outlined,
                        size: 21,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(
            _confirm
                ? 'كلمة الإهداء تبقى بينكم'
                : 'تتأكد من التفاصيل قبل ما تنخصم النقاط',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _success() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          SizedBox.square(dimension: 210, child: ProfileGiftArt(_choice!)),
          const Icon(Icons.check_circle_rounded, color: _green, size: 45),
          const SizedBox(height: 12),
          Text(
            'وصلت هديتك لـ${widget.name}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: _ink,
            ),
          ),
          const SizedBox(height: 19),
          const Text('رصيدك الجديد'),
          const SizedBox(height: 7),
          _Cost(_balance!, _green),
          const SizedBox(height: 28),
          FilledButton(onPressed: _back, child: const Text('تم')),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Auth.instance,
    builder: (context, _) {
      if (!widget.gifts.active) {
        return Scaffold(
          appBar: AppBar(),
          body: Center(child: Text(GiftIssue.account.text)),
        );
      }
      final dark = _confirm && !_sent;
      return PopScope(
        canPop: !_sending && (!_confirm || _sent),
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _back();
        },
        child: Scaffold(
          backgroundColor: Colors.white,
          body: AnnotatedRegion<SystemUiOverlayStyle>(
            value: dark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            child: ColoredBox(
              color: dark ? _choice!.night : Colors.white,
              child: SafeArea(
                bottom: false,
                child: ColoredBox(
                  color: Colors.white,
                  child: SafeArea(
                    top: false,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 500),
                        child: _sent
                            ? _success()
                            : LayoutBuilder(
                                builder: (context, b) => SingleChildScrollView(
                                  key: ValueKey(_confirm),
                                  child: _confirm
                                      ? _preview(_choice!, b.maxWidth)
                                      : _picker(b.maxWidth),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
