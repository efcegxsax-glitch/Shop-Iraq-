import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart' show arabicNumber;
import '../data/wallet_ops.dart';
import '../widgets/gift_stage.dart';
import 'gift_camera_page.dart';

const _white = Colors.white;
const _mint = Color(0xff86f4bf);
const _gold = Color(0xffffdb88);
const _secondary = Color(0xffbde0d5);
const _ink = Color(0xff053c30);

class GiftPage extends StatefulWidget {
  const GiftPage({super.key, this.pick = pickGiftCodes});
  final GiftPicker pick;

  @override
  State<GiftPage> createState() => _GiftPageState();
}

class _GiftPageState extends State<GiftPage> with TickerProviderStateMixin {
  final _wallet = WalletOps.instance;
  late final _owner = _wallet.db.uid;
  late final _idle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );
  late final _reward = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2500),
  );
  int? _balance;
  PointReceipt? _receipt;
  String? _error;
  String? _hint;
  bool _busy = false, _checking = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadBalance());
  }

  Future<void> _loadBalance() async {
    if (_owner == null) return;
    try {
      final value = await _wallet.db.get('users/$_owner/points');
      if (mounted &&
          _owner == _wallet.db.uid &&
          _balance == null &&
          _receipt == null) {
        setState(() => _balance = value is num ? value.toInt() : 0);
      }
    } catch (_) {
      // An unavailable initial balance must not block a subsequent scan.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion();
  }

  void _motion() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _idle.stop();
      if (_receipt != null) _reward.value = 1;
    } else if (_receipt == null && !_idle.isAnimating) {
      _idle.repeat();
    }
  }

  @override
  void dispose() {
    _idle.dispose();
    _reward.dispose();
    super.dispose();
  }

  void _problem(String title, String hint) {
    setState(() {
      _error = title;
      _hint = hint;
    });
  }

  Future<void> _read({required bool camera}) async {
    if (_busy) return;
    final owner = _owner;
    if (owner == null || owner != _wallet.db.uid) {
      _problem('سجّل دخولك من جديد', 'ارجع للمزيد وافتح باركود هدية بحسابك.');
      return;
    }
    setState(() => _busy = true);
    try {
      final values = camera
          ? await Navigator.of(context).push<List<String>>(
              MaterialPageRoute(
                builder: (_) => GiftCameraPage(pick: widget.pick),
                fullscreenDialog: true,
              ),
            )
          : await widget.pick();
      if (!mounted ||
          values == null ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      if (values.isEmpty) {
        _problem('ما لكيت باركود', 'اختار صورة واضحة يبين بيها الرمز كله.');
        return;
      }
      if (values.length > 1) {
        _problem(
          'أكو أكثر من باركود',
          'خلّي رمز واحد بس بالصورة حتى تستلم الهدية الصح.',
        );
        return;
      }
      setState(() {
        _error = null;
        _hint = null;
        _checking = true;
      });
      final receipt = await _wallet.redeemGift(values.single, owner: owner);
      if (!mounted) return;
      if (owner != _wallet.db.uid) throw PointCodeIssue.signIn;
      _idle.stop();
      setState(() {
        _receipt = receipt;
        _balance = receipt.balance;
      });
      if (MediaQuery.disableAnimationsOf(context)) {
        _reward.value = 1;
      } else {
        _reward.forward(from: 0);
      }
    } on PointCodeIssue catch (issue) {
      if (!mounted) return;
      final (title, hint) = switch (issue) {
        PointCodeIssue.used => (
          'هذا الباركود مستخدم',
          'كل باركود ينصرف مرّة وحدة. جرّب رمز ثاني.',
        ),
        PointCodeIssue.mine => (
          'استلمت هذي الهدية من قبل',
          'نقاطها بحسابك، تلكاها بسجل المعاملات بالمحفظة.',
        ),
        PointCodeIssue.invalid || PointCodeIssue.missing => (
          'باركود غير صالح',
          'تأكّد إنّه باركود هدية من أكادمي.',
        ),
        PointCodeIssue.signIn => (
          issue.message,
          'ارجع للمزيد وافتح باركود هدية بحسابك.',
        ),
        PointCodeIssue.unconfirmed => (
          'ما تأكد الاستلام',
          'تأكّد من النت وراجع رصيدك قبل ما تعيد المحاولة.',
        ),
      };
      _problem(title, hint);
    } catch (_) {
      if (mounted) {
        _problem(
          'ما كدرت أقرأ الصورة',
          'تأكّد من إذن الصور واختار صورة واضحة للباركود.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _checking = false;
        });
      }
    }
  }

  void _again() {
    setState(() => _receipt = null);
    _reward.reset();
    _motion();
  }

  Widget _header() => Row(
    children: [
      IconButton(
        tooltip: 'رجوع',
        onPressed: () => Navigator.maybePop(context),
        style: IconButton.styleFrom(
          backgroundColor: Colors.white10,
          side: const BorderSide(color: Colors.white12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: const Icon(
          Icons.arrow_back_ios_new_rounded,
          size: 19,
          color: _white,
        ),
      ),
      const SizedBox(width: 10),
      const Expanded(
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'باركود هدية',
              style: TextStyle(
                color: _white,
                fontSize: 21,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Flexible(
        child: AnimatedBuilder(
          animation: _reward,
          builder: (context, _) {
            final receipt = _receipt;
            final credit = const Interval(
              .54,
              .94,
              curve: Curves.easeInOut,
            ).transform(_reward.value);
            final n = receipt == null
                ? _balance
                : receipt.balance - (receipt.points * (1 - credit)).round();
            return FittedBox(
              fit: BoxFit.scaleDown,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .065),
                  border: Border.all(
                    color: credit > 0 && credit < 1 ? _gold : Colors.white24,
                  ),
                  borderRadius: BorderRadius.circular(32),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const GiftCoin(size: 25),
                    const SizedBox(width: 7),
                    Text(
                      n == null ? '—' : arabicNumber(n),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: _gold,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      'نقطة',
                      style: TextStyle(
                        color: _secondary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ],
  );

  Widget _action(
    String label,
    IconData icon,
    VoidCallback tap, {
    bool primary = true,
  }) => FilledButton.icon(
    onPressed: _busy ? null : tap,
    icon: Icon(icon, size: 25),
    label: Text(
      label,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
    ),
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(62),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      backgroundColor: primary ? _mint : Colors.white.withValues(alpha: .06),
      foregroundColor: primary ? _ink : _white,
      disabledBackgroundColor: Colors.white12,
      disabledForegroundColor: Colors.white60,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide(color: primary ? _mint : Colors.white24),
    ),
  );

  Widget _success(PointReceipt receipt, double side) {
    return Column(
      key: const ValueKey('received'),
      children: [
        GiftStage(clock: _reward, reward: true, side: side),
        FadeTransition(
          opacity: _reward.drive(CurveTween(curve: const Interval(.09, .32))),
          child: Column(
            children: [
              const Text(
                'مبروك، استلمت هديّتك!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 25,
                  color: _white,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '+${arabicNumber(receipt.points)}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: 62,
                        height: 1.25,
                        fontWeight: FontWeight.w900,
                        color: _gold,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Text(
                      'نقطة',
                      style: TextStyle(
                        fontSize: 25,
                        color: _gold,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .05),
                  border: Border.all(color: Colors.white12),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'رصيدك الجديد',
                        style: TextStyle(
                          color: _secondary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 22),
                      Text(
                        arabicNumber(receipt.balance),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 21,
                          color: _mint,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const GiftCoin(size: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        _action('تم', Icons.check_rounded, _again),
        _note('انضافت النقاط لرصيدك'),
      ],
    );
  }

  Widget _body(double side) {
    final receipt = _receipt;
    if (receipt != null) return _success(receipt, side);
    if (_checking) {
      return const Column(
        key: ValueKey('checking'),
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 56,
            child: CircularProgressIndicator(color: _mint, strokeWidth: 3),
          ),
          SizedBox(height: 26),
          Text(
            'نتحقّق من الهدية',
            style: TextStyle(
              color: _white,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      );
    }
    final failed = _error != null;
    return Column(
      key: ValueKey(_error ?? 'ready'),
      children: [
        if (failed)
          SizedBox(
            height: side * .83,
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(30),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: .06),
                  border: Border.all(color: _gold, width: 3),
                  boxShadow: const [
                    BoxShadow(color: Color(0x30ffba48), blurRadius: 54),
                  ],
                ),
                child: const Icon(
                  Icons.history_rounded,
                  color: _gold,
                  size: 78,
                ),
              ),
            ),
          )
        else
          GiftStage(clock: _idle, reward: false, side: side),
        const SizedBox(height: 12),
        Text(
          _error ?? 'هديّة بانتظارك',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: failed ? 25 : 32,
            fontWeight: FontWeight.w900,
            color: _white,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _hint ?? 'امسح باركود أكادمي حتى تستلم نقاطك',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _secondary, fontSize: 16, height: 1.55),
        ),
        const SizedBox(height: 32),
        _action(
          failed ? 'مسح باركود ثاني' : 'مسح بالكاميرا',
          Icons.qr_code_scanner_rounded,
          () => _read(camera: true),
        ),
        const SizedBox(height: 14),
        _action(
          'اختيار من الاستوديو',
          Icons.photo_library_outlined,
          () => _read(camera: false),
          primary: false,
        ),
        _note('كل باركود ينصرف مرّة وحدة'),
      ],
    );
  }

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 14),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.verified_user_outlined, size: 17, color: _mint),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(color: _secondary, fontSize: 14),
          ),
        ),
      ],
    ),
  );

  Widget _content(BuildContext context, BoxConstraints bounds) {
    final maxSide = bounds.maxWidth.clamp(184.0, 398.0);
    final side = (bounds.maxHeight - (_receipt == null ? 340 : 372)).clamp(
      184.0,
      maxSide,
    );
    return SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: bounds.maxHeight),
        child: Center(
          child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 270),
            switchInCurve: Curves.easeOutCubic,
            child: _body(side),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: const Color(0xff041c1d),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -.32),
            radius: .79,
            colors: [Color(0xff0c604c), Color(0xff052c29), Color(0xff041c1d)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 490),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Column(
                  children: [
                    _header(),
                    Expanded(child: LayoutBuilder(builder: _content)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
