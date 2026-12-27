import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/study_goal.dart';
import '../screens/sessions_page.dart';
import 'common.dart';
import 'subject_chip.dart';

String _mins(int m) => minutesText(m);

/// «اكو تحديث جديد»: the phone's app is older than the panel's latest.
class UpdateBanner extends StatelessWidget {
  /// For tests.
  final bool? force;
  const UpdateBanner({super.key, this.force});

  @override
  Widget build(BuildContext context) {
    final d = AppData.instance;
    final show =
        force ??
        (!kIsWeb &&
            d.updateUrl.startsWith('https://') &&
            newerVersion(d.latestVersion, appVersion));
    if (!show) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: const Color(0xFFFFF4E0),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: const Key('update-banner'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => launchUrl(
            Uri.parse(d.updateUrl),
            mode: LaunchMode.externalApplication,
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(
                  Icons.system_update_rounded,
                  color: AppColors.copper,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'اكو تحديث جديد (${d.latestVersion}). اضغط هنا حتى تحدّث التطبيق.',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const Icon(Icons.chevron_left_rounded, color: AppColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// دراستي اليوم: the exam countdown, today's minutes against the goal, the
/// streak.
class StudyTodayCard extends StatefulWidget {
  const StudyTodayCard({super.key});

  @override
  State<StudyTodayCard> createState() => _StudyTodayCardState();
}

class _StudyTodayCardState extends State<StudyTodayCard>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    StudyToday.instance.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) StudyToday.instance.load();
  }

  Future<void> _pickGoal() async {
    final s = StudyToday.instance;
    final m = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'شكد تريد تدرس كل يوم؟',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final g in goalChoices)
                    ChoiceChip(
                      key: Key('goal-$g'),
                      label: Text(_mins(g)),
                      selected: g == s.goal,
                      onSelected: (_) => Navigator.pop(c, g),
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
    if (m != null) await s.setGoal(m);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([StudyToday.instance, AppData.instance]),
    builder: (context, _) {
      final s = StudyToday.instance;
      final cd = s.countdown;
      final signed = Auth.instance.signedIn;
      final done = s.goal > 0 && s.today >= s.goal;
      if (cd == null && !signed) return const SizedBox.shrink();
      return Container(
        margin: const EdgeInsets.only(top: 12),
        key: const Key('study-today'),
        padding: const EdgeInsets.all(14),
        decoration: cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (cd != null) ...[
              Row(
                children: [
                  const Icon(
                    Icons.hourglass_bottom_rounded,
                    size: 22,
                    color: AppColors.copper,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      cd.days == 0
                          ? 'اليوم امتحانات ${cd.name}، بالتوفيق!'
                          : 'باقي ${cd.days} يوم على امتحانات ${cd.name}',
                      key: const Key('countdown'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: AppColors.copper,
                      ),
                    ),
                  ),
                ],
              ),
              if (signed) const Divider(height: 22),
            ],
            if (signed) ...[
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'دراستي اليوم',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppColors.green,
                      ),
                    ),
                  ),
                  if (s.streak > 0)
                    Container(
                      key: const Key('streak'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFEEDD),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'سلسلة ${s.streak} ${s.streak == 1 ? 'يوم' : 'أيام'}',
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: s.goal == 0 ? 0 : (s.today / s.goal).clamp(0, 1),
                  minHeight: 10,
                  backgroundColor: AppColors.chip,
                  color: done ? AppColors.copper : AppColors.green,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      done
                          ? 'خلّصت هدف اليوم (${_mins(s.today)})'
                          : '${_mins(s.today)} من ${_mins(s.goal)}',
                      key: const Key('goal-text'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    key: const Key('goal-edit'),
                    onPressed: _pickGoal,
                    child: const Text('غيّر الهدف'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SessionsPage()),
                    ),
                    child: const Text('جلساتي'),
                  ),
                ],
              ),
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: SubjectChip(),
              ),
              if (s.streak == 0 && !done)
                const Text(
                  'وصّل هدفك اليوم وتبدي سلسلتك',
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                ),
            ],
          ],
        ),
      );
    },
  );
}
