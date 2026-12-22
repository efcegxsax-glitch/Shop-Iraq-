import 'package:material_ui/material_ui.dart';

import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import 'account_pages.dart';

void openNews(BuildContext context, News item) {
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => NewsDetailsPage(item: item)));
}

// ---------------------------------------------------------------------------
// News list: categories, search, saved stories
// ---------------------------------------------------------------------------

class NewsPage extends StatefulWidget {
  final String initialCategory;
  final String initialQuery;
  final bool showBack;

  /// Opens on the saved news only (from "حسابي").
  final bool savedOnly;
  const NewsPage({
    super.key,
    this.savedOnly = false,
    this.initialCategory = 'all',
    this.initialQuery = '',
    this.showBack = false,
  });

  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  late String _category = widget.initialCategory;
  late final _search = TextEditingController(text: widget.initialQuery);
  late bool _savedOnly = widget.savedOnly;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    final body = ListenableBuilder(
      listenable: data,
      builder: (context, _) {
        final q = _search.text.trim();
        var list = data.newsIn(_category);
        if (_savedOnly) {
          list = list.where((n) => data.isBookmarked(n.id)).toList();
        }
        if (q.isNotEmpty) {
          list = list
              .where((n) => n.title.contains(q) || n.excerpt.contains(q))
              .toList();
        }
        return RefreshIndicator(
          color: AppColors.green,
          onRefresh: data.refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              PageHeader(
                title: 'الأخبار',
                icon: Icons.newspaper_outlined,
                trailing: IconButton(
                  tooltip: 'المحفوظة',
                  onPressed: () => setState(() => _savedOnly = !_savedOnly),
                  icon: Icon(
                    _savedOnly ? Icons.bookmark : Icons.bookmark_border,
                    color: AppColors.copper,
                  ),
                ),
              ),
              SearchBox(controller: _search, onChanged: (_) => setState(() {})),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in newsCategories)
                    Builder(
                      builder: (_) {
                        final sel = c.$1 == _category;
                        return ChoiceChip(
                          label: Text(c.$2),
                          selected: sel,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _category = c.$1),
                          selectedColor: AppColors.green,
                          backgroundColor: AppColors.card,
                          side: BorderSide(
                            color: sel ? AppColors.green : AppColors.border,
                          ),
                          shape: const StadiumBorder(),
                          labelStyle: TextStyle(
                            fontFamily: 'Tajawal',
                            color: sel ? Colors.white : AppColors.text,
                            fontWeight: FontWeight.w700,
                          ),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (list.isEmpty)
                EmptyState(
                  icon: Icons.inbox_outlined,
                  text: data.loading
                      ? 'جاري التحميل...'
                      : _savedOnly
                      ? 'ما عندك أخبار محفوظة'
                      : 'ماكو أخبار هنا حالياً',
                )
              else
                for (final n in list) NewsTile(item: n),
            ],
          ),
        );
      },
    );
    if (!widget.showBack) return SafeArea(bottom: false, child: body);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
        toolbarHeight: 44,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: body,
        ),
      ),
    );
  }
}

class SearchBox extends StatelessWidget {
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String hint;
  const SearchBox({
    super.key,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.hint = 'ابحث عن خبر أو موضوع...',
  });

  @override
  Widget build(BuildContext context) => Container(
    height: 44,
    padding: EdgeInsetsDirectional.only(
      start: 12,
      end: onSubmitted != null && controller != null ? 0 : 12,
    ),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 13.5),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(
                fontSize: 12.5,
                color: AppColors.muted,
              ),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
        ),
        if (onSubmitted != null && controller != null)
          IconButton(
            tooltip: 'بحث عن خبر',
            onPressed: () => onSubmitted!(controller!.text),
            icon: const Icon(Icons.search, color: AppColors.text, size: 22),
          )
        else
          const Icon(Icons.search, color: AppColors.text, size: 22),
      ],
    ),
  );
}

/// A news story as a row (lists)
class NewsTile extends StatelessWidget {
  final News item;
  const NewsTile({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openNews(context, item),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: cardDecoration(radius: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 96,
                    height: 80,
                    child: NetImage(
                      item.image,
                      fallbackAsset: categoryAsset(item.category),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (item.isUrgent) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.red,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                'عاجل',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            categoryLabel(item.category),
                            style: const TextStyle(
                              color: AppColors.copper,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.title,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.access_time,
                            size: 14,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            timeAgo(item.date),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                            ),
                          ),
                          const Spacer(),
                          ReactSummary(newsId: item.id),
                          const SizedBox(width: 8),
                          ListenableBuilder(
                            listenable: data,
                            builder: (_, _) => InkResponse(
                              onTap: () => data.toggleBookmark(item.id),
                              child: Icon(
                                data.isBookmarked(item.id)
                                    ? Icons.bookmark
                                    : Icons.bookmark_border,
                                size: 20,
                                color: data.isBookmarked(item.id)
                                    ? AppColors.copper
                                    : AppColors.muted,
                              ),
                            ),
                          ),
                        ],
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

// ---------------------------------------------------------------------------
// One story
// ---------------------------------------------------------------------------

class NewsDetailsPage extends StatelessWidget {
  final News item;
  const NewsDetailsPage({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
        title: const Text(
          'تفاصيل الخبر',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          ListenableBuilder(
            listenable: data,
            builder: (_, _) => IconButton(
              onPressed: () => data.toggleBookmark(item.id),
              icon: Icon(
                data.isBookmarked(item.id)
                    ? Icons.bookmark
                    : Icons.bookmark_border,
                color: AppColors.copper,
              ),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: NetImage(
                    item.image,
                    fallbackAsset: categoryAsset(item.category),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Tag(categoryLabel(item.category)),
                  const Spacer(),
                  const Icon(
                    Icons.access_time,
                    size: 16,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    timeAgo(item.date),
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SelectableText(
                item.title,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              if (item.excerpt.isNotEmpty)
                SelectableText(
                  item.excerpt,
                  style: const TextStyle(
                    fontSize: 16,
                    color: AppColors.text,
                    height: 1.8,
                  ),
                ),
              const SizedBox(height: 16),
              ReactBar(newsId: item.id),
              const SizedBox(height: 16),
              Text(
                'المصدر: ${item.source}',
                style: const TextStyle(color: AppColors.muted),
              ),
              if (item.link.isNotEmpty) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () =>
                      openLink(context, item.link, title: 'رابط الخبر'),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('فتح الرابط'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.copper,
                    textStyle: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Reactions (like, love, laugh, sad, angry), shared with the website
// ---------------------------------------------------------------------------
List<MapEntry<String, int>> _reactList(String id) {
  final c = AppData.instance.reactCounts[id] ?? const {};
  return [
    for (final t in reactTypes)
      if ((c[t] ?? 0) > 0) MapEntry(t, c[t]!),
  ]..sort((a, b) => b.value.compareTo(a.value));
}

/// The small "icons + number" on a news card.
class ReactSummary extends StatelessWidget {
  final String newsId;
  const ReactSummary({super.key, required this.newsId});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppData.instance,
    builder: (_, _) {
      final list = _reactList(newsId);
      if (list.isEmpty) return const SizedBox.shrink();
      final total = list.fold<int>(0, (a, e) => a + e.value);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            list.take(3).map((e) => reactEmoji[e.key]).join(),
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(width: 3),
          Text(
            arabicDigits(total),
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );
    },
  );
}

/// The bar in the story page: my reaction + every count.
class ReactBar extends StatelessWidget {
  final String newsId;
  const ReactBar({super.key, required this.newsId});

  Future<void> _pick(BuildContext context) async {
    if (!Auth.instance.signedIn) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('سجّل دخولك حتى تتفاعل')));
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const LoginPage()));
      return;
    }
    final data = AppData.instance;
    final mine = data.myReacts[newsId];
    final type = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final t in reactTypes)
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.pop(c, t),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: mine == t ? AppColors.greenLight : null,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Text(
                          reactEmoji[t]!,
                          style: const TextStyle(fontSize: 34),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          reactLabel[t]!,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (type == null) return;
    final ok = await data.react(newsId, type);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ما انحسب تفاعلك، حاول مرة ثانية')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppData.instance,
    builder: (_, _) {
      final mine = AppData.instance.myReacts[newsId];
      final list = _reactList(newsId);
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: cardDecoration(),
        child: Row(
          children: [
            OutlinedButton(
              onPressed: () => _pick(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: mine == null
                    ? AppColors.text
                    : AppColors.green,
                backgroundColor: mine == null ? null : AppColors.greenLight,
                side: const BorderSide(color: AppColors.border),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  mine == null
                      ? const Icon(Icons.add_reaction_outlined, size: 20)
                      : Text(
                          reactEmoji[mine]!,
                          style: const TextStyle(fontSize: 18),
                        ),
                  const SizedBox(width: 6),
                  Text(mine == null ? 'تفاعل' : reactLabel[mine]!),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: list.isEmpty
                  ? const Text(
                      'كن أول من يتفاعل',
                      style: TextStyle(color: AppColors.muted),
                    )
                  : Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final e in list)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.chip,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${reactEmoji[e.key]} ${arabicDigits(e.value)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      );
    },
  );
}
