import 'package:material_ui/material_ui.dart';

import '../data/study_log.dart';
import 'common.dart';

/// «📚 شنو تدرس؟»: the subject the next study minutes go under (جلساتي).
class SubjectChip extends StatelessWidget {
  const SubjectChip({super.key});

  static Future<void> pick(BuildContext context) async {
    final log = StudyLog.instance;
    final r = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.card,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .8,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'شنو تدرس هسه؟',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              const Text(
                'دقايق كل المؤقتات تنحسب لهاي المادة بجلساتي',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final s in studySubjects)
                    ChoiceChip(
                      key: Key('sub-$s'),
                      label: Text(s),
                      selected: s == log.subject,
                      onSelected: (_) => Navigator.pop(c, s),
                    ),
                  ChoiceChip(
                    key: const Key('sub-none'),
                    label: const Text('بدون مادة'),
                    selected: log.subject.isEmpty,
                    onSelected: (_) => Navigator.pop(c, ''),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (r != null) await log.setSubject(r);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: StudyLog.instance.subjectChanged,
    builder: (context, sub, _) => ActionChip(
      key: const Key('subject-chip'),
      avatar: const Icon(Icons.menu_book_rounded, size: 18),
      label: Text(sub.isEmpty ? 'شنو تدرس؟ اختار المادة' : 'المادة: $sub'),
      onPressed: () => pick(context),
    ),
  );
}
