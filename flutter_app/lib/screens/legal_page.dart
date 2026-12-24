import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/legal_text.dart';
import '../widgets/common.dart';

const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

/// شروط الاستخدام or سياسة الخصوصية, shown inside the app.
class LegalPage extends StatelessWidget {
  final bool privacy;
  const LegalPage({super.key, this.privacy = false});

  @override
  Widget build(BuildContext context) {
    final items = privacy ? privacyText : termsText;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 30),
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(
              6,
              MediaQuery.paddingOf(context).top + 6,
              12,
              20,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [_ink, AppColors.greenDark, AppColors.green],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'رجوع',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: _gold,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: AkIcon(
                    privacy ? Icons.shield_outlined : Icons.gavel_rounded,
                    color: _ink,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    privacy ? 'سياسة الخصوصية' : 'شروط الاستخدام',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final (k, t) in items) _line(k, t)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(String k, String t) => switch (k) {
    't' => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        t,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w900,
          color: _ink,
        ),
      ),
    ),
    'h' => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Row(
        children: [
          Container(
            width: 5,
            height: 20,
            decoration: BoxDecoration(
              color: AppColors.copper,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: _ink,
              ),
            ),
          ),
        ],
      ),
    ),
    'li' => Padding(
      padding: const EdgeInsets.only(bottom: 6, right: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 9),
            child: CircleAvatar(radius: 3, backgroundColor: AppColors.copper),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(height: 1.7))),
        ],
      ),
    ),
    _ => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(t, style: const TextStyle(height: 1.7)),
    ),
  };
}
