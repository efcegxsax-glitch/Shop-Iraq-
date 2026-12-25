import 'package:material_ui/material_ui.dart';

import '../data/account_delete.dart';
import '../data/auth.dart';
import '../widgets/common.dart';

/// حذف حسابي نهائياً: the warning, the owner confirmed again (the password,
/// or the same Google / Apple / Facebook account), then the deletion.
class DeleteAccountPage extends StatefulWidget {
  /// For tests: the sign-in ways instead of asking Firebase.
  final List<String>? ways;
  const DeleteAccountPage({super.key, this.ways});

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  final _pass = TextEditingController();
  List<String>? _ways;
  bool _busy = false;
  String _err = '';

  bool get _byPassword => _ways == null || _ways!.contains('password');
  String get _social => (_ways ?? const []).firstWhere(
    (w) => w != 'password',
    orElse: () => 'google.com',
  );

  @override
  void initState() {
    super.initState();
    if (widget.ways != null) {
      _ways = widget.ways;
    } else {
      Auth.instance.signInWays().then((w) {
        if (mounted) setState(() => _ways = w.isEmpty ? ['password'] : w);
      });
    }
  }

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    if (_byPassword && _pass.text.isEmpty) {
      setState(() => _err = 'اكتب كلمة السر');
      return;
    }
    setState(() {
      _busy = true;
      _err = '';
    });
    final who = await Auth.instance.confirmOwner(
      password: _byPassword ? _pass.text : null,
      provider: _byPassword ? null : _social,
    );
    if (who != null) {
      if (mounted) {
        setState(() {
          _busy = false;
          _err = who;
        });
      }
      return;
    }
    final err = await deleteMyAccount();
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _err = err;
      });
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        icon: const Icon(
          Icons.check_circle_rounded,
          color: AppColors.green,
          size: 40,
        ),
        title: const Text('انحذف حسابك', textAlign: TextAlign.center),
        content: const Text(
          'انحذفت معلوماتك من المنصة. شكراً لأنك جنت ويانا، وبالتوفيق بدراستك.',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.green),
            onPressed: () => Navigator.pop(c),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final names = {
      'google.com': 'Google',
      'apple.com': 'Apple',
      'facebook.com': 'Facebook',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('حذف حسابي')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              const Icon(
                Icons.person_remove_rounded,
                size: 56,
                color: AppColors.red,
              ),
              const SizedBox(height: 10),
              const Text(
                'حذف حسابي نهائياً',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              const Text(
                'ما يرجع بعد ما ينحذف',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.red.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  'راح تنحذف معلوماتك ونقاطك ورصيدك ودرجاتك ومهامك وجلساتك وأصدقاؤك ومحادثاتك من قائمتك. الرسائل اللي دزيتها لغيرك تبقى عنده مثل أي تطبيق مراسلة.',
                  style: TextStyle(height: 1.6),
                ),
              ),
              const SizedBox(height: 16),
              if (_ways == null)
                const Center(
                  child: CircularProgressIndicator(color: AppColors.red),
                )
              else if (_byPassword)
                TextField(
                  key: const Key('del-pass'),
                  controller: _pass,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  decoration: InputDecoration(
                    labelText: 'اكتب كلمة السر للتأكيد',
                    filled: true,
                    fillColor: AppColors.card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onSubmitted: (_) => _go(),
                )
              else
                Text(
                  'للتأكيد، راح نطلب منك تختار حساب ${names[_social] ?? 'Google'} نفسه اللي داخل بيه.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted),
                ),
              if (_err.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  _err,
                  key: const Key('del-err'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.red),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('del-go'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.red,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _busy || _ways == null ? null : _go,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.delete_forever_rounded),
                label: Text(_busy ? 'جاي ينحذف' : 'احذف حسابي'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: const Text('لا، رجعني'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
