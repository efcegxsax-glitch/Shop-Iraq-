import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../widgets/common.dart';

/// غيّر كلمة السر: the current password, the new one twice.
class ChangePasswordPage extends StatefulWidget {
  /// For tests: the sign-in ways instead of asking Firebase.
  final List<String>? ways;
  const ChangePasswordPage({super.key, this.ways});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _old = TextEditingController(),
      _new = TextEditingController(),
      _again = TextEditingController();
  List<String>? _ways;
  bool _busy = false, _show = false;
  String _err = '';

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
    _old.dispose();
    _new.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    String err = '';
    if (_old.text.isEmpty) {
      err = 'اكتب كلمة السر الحالية';
    } else if (_new.text.length < 6) {
      err = 'كلمة السر الجديدة لازم 6 أحرف أو أكثر';
    } else if (_new.text != _again.text) {
      err = 'كلمة السر الجديدة مو نفسها بالمرتين';
    }
    if (err.isNotEmpty) {
      setState(() => _err = err);
      return;
    }
    setState(() {
      _busy = true;
      _err = '';
    });
    final r = await Auth.instance.changePassword(_old.text, _new.text);
    if (!mounted) return;
    if (r != null) {
      setState(() {
        _busy = false;
        _err = r;
      });
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('تغيّرت كلمة السر ✓')));
    Navigator.of(context).pop(true);
  }

  Widget _field(TextEditingController c, String label, String key) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: Key(key),
      controller: c,
      obscureText: !_show,
      enabled: !_busy,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: AppColors.card,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final noPass = _ways != null && !_ways!.contains('password');
    return Scaffold(
      appBar: AppBar(title: const Text('غيّر كلمة السر')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              const Icon(Icons.key_rounded, size: 52, color: AppColors.green),
              const SizedBox(height: 14),
              if (_ways == null)
                const Center(child: CircularProgressIndicator())
              else if (noPass)
                const Text(
                  'حسابك داخل بـ Google أو Apple أو Facebook، فما عنده كلمة سر. تدخل بنفس الحساب دائماً.',
                  key: Key('pw-none'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted, height: 1.6),
                )
              else ...[
                _field(_old, 'كلمة السر الحالية', 'pw-old'),
                _field(_new, 'كلمة السر الجديدة (6 أحرف أو أكثر)', 'pw-new'),
                _field(_again, 'اكتب الجديدة مرة ثانية', 'pw-again'),
                CheckboxListTile(
                  value: _show,
                  onChanged: (v) => setState(() => _show = v ?? false),
                  title: const Text('اظهر كلمات السر'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const Text(
                  'بعد التغيير، حسابك يطلع من كل الأجهزة الثانية، ويبقى داخل بهذا التلفون.',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                if (_err.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    _err,
                    key: const Key('pw-err'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.red),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  key: const Key('pw-go'),
                  onPressed: _busy ? null : _go,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(_busy ? 'جاي يتغيّر...' : 'غيّر كلمة السر'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
