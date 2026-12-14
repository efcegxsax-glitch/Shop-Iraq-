import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'data.dart';

class HomePage extends StatefulWidget {
  final Api api;
  const HomePage({super.key, required this.api});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<News>? news;
  List<String> ticker = [];
  Announcement? announcement;
  bool annClosed = false;
  Object? error;
  String cat = 'all';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await Future.wait([widget.api.news(), widget.api.ticker(), widget.api.announcement()]);
      if (!mounted) return;
      setState(() {
        news = r[0] as List<News>;
        ticker = r[1] as List<String>;
        announcement = r[2] as Announcement?;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final list = (news ?? []).where((n) => cat == 'all' || n.category == cat).toList();
    return CustomScrollView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      slivers: [
        CupertinoSliverRefreshControl(onRefresh: load),
        SliverAppBar(
          pinned: true,
          backgroundColor: c.surface.withValues(alpha: .94),
          surfaceTintColor: Colors.transparent,
          toolbarHeight: 64,
          titleSpacing: 16,
          title: Row(children: [
            ClipOval(child: Image.asset('assets/icons/logo.png', width: 40, height: 40)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('أكـادمي السادس', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.onSurface)),
                Text('أخبار وزارة التربية أولاً بأول', style: TextStyle(fontSize: 12, color: c.onSurfaceVariant)),
              ]),
            ),
          ]),
          actions: [
            _RoundIcon(icon: Icons.notifications_none_rounded, onTap: () => _soon(context, 'الإشعارات')),
            const SizedBox(width: 8),
            _RoundIcon(icon: Icons.menu_rounded, onTap: () => _soon(context, 'المزيد')),
            const SizedBox(width: 12),
          ],
        ),
        if (announcement != null && !annClosed)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: _Box(
                color: c.primary.withValues(alpha: .08),
                child: Row(children: [
                  Icon(Icons.circle, size: 8, color: c.primary),
                  const SizedBox(width: 10),
                  Expanded(child: Text(announcement!.text, style: TextStyle(color: c.primary, fontSize: 14, height: 1.5))),
                  IconButton(onPressed: () => setState(() => annClosed = true), icon: const Icon(Icons.close_rounded, size: 18), tooltip: 'إخفاء'),
                ]),
              ),
            ),
          ),
        if (ticker.isNotEmpty) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 0), child: _Ticker(items: ticker))),
        SliverPersistentHeader(pinned: true, delegate: _ChipsHeader(cat: cat, onPick: (v) => setState(() => cat = v))),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(children: [
              Text('أحدث الأخبار', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.onSurface)),
              const Spacer(),
              if (news != null) Text(newsCount(list.length), style: TextStyle(color: c.onSurfaceVariant, fontSize: 13)),
            ]),
          ),
        ),
        if (error != null && news == null)
          SliverFillRemaining(hasScrollBody: false, child: _Empty(icon: Icons.wifi_off_rounded, title: 'تعذر تحميل الأخبار', body: 'تأكد من الاتصال وجرّب مرة ثانية', action: 'إعادة المحاولة', onAction: load))
        else if (news == null)
          SliverList.builder(itemCount: 4, itemBuilder: (_, __) => const _Skeleton())
        else if (list.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: _Empty(icon: Icons.inbox_outlined, title: 'لا توجد أخبار حالياً', body: 'لم يتم نشر أي أخبار في هذا القسم بعد'))
        else
          SliverList.separated(
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: NewsCard(n: list[i])),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 110)),
      ],
    );
  }

  void _soon(BuildContext context, String what) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$what ينتقل بالمرحلة الجاية'), behavior: SnackBarBehavior.floating, margin: const EdgeInsets.fromLTRB(16, 0, 16, 100)));
  }
}

class _RoundIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _RoundIcon({required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.surfaceContainerHighest,
      shape: const CircleBorder(),
      child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: Padding(padding: const EdgeInsets.all(9), child: Icon(icon, size: 22, color: c.onSurface))),
    );
  }
}

class _Box extends StatelessWidget {
  final Widget child;
  final Color? color;
  const _Box({required this.child, this.color});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
        decoration: BoxDecoration(color: color ?? Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
        child: child,
      );
}

/// The urgent strip: one headline at a time, sliding up every few seconds; a tap shows them all in a sheet.
class _Ticker extends StatefulWidget {
  final List<String> items;
  const _Ticker({required this.items});
  @override
  State<_Ticker> createState() => _TickerState();
}

class _TickerState extends State<_Ticker> {
  int i = 0;
  Timer? t;
  bool paused = false;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(milliseconds: 3800), (_) {
      if (!paused && mounted && widget.items.length > 1) setState(() => i = (i + 1) % widget.items.length);
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.error.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _all(context),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: c.error, borderRadius: BorderRadius.circular(10)),
              child: const Text('عاجل', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                transitionBuilder: (w, a) => SlideTransition(position: Tween(begin: const Offset(0, .6), end: Offset.zero).animate(a), child: FadeTransition(opacity: a, child: w)),
                child: Text(widget.items[i % widget.items.length], key: ValueKey(i), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              ),
            ),
            Icon(Icons.chevron_left_rounded, color: c.error),
          ]),
        ),
      ),
    );
  }

  void _all(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => StatefulBuilder(
        builder: (context, set) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text('عاجل · ${widget.items.length == 1 ? 'خبر واحد' : widget.items.length == 2 ? 'خبرين' : '${widget.items.length} أخبار'}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded, color: c.error),
              title: Text(paused ? 'تشغيل الشريط' : 'إيقاف الشريط'),
              onTap: () { setState(() => paused = !paused); set(() {}); },
            ),
            for (final s in widget.items)
              ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.circle, size: 8, color: c.error), title: Text(s, style: const TextStyle(height: 1.5))),
          ],
        ),
      ),
    );
  }
}

class _ChipsHeader extends SliverPersistentHeaderDelegate {
  final String cat;
  final ValueChanged<String> onPick;
  _ChipsHeader({required this.cat, required this.onPick});
  @override
  double get minExtent => 56;
  @override
  double get maxExtent => 56;
  @override
  bool shouldRebuild(_ChipsHeader o) => o.cat != cat;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) {
    final c = Theme.of(context).colorScheme;
    return Container(
      color: c.surface,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        children: [
          for (final k in categories)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(k.$2),
                selected: cat == k.$1,
                onSelected: (_) => onPick(k.$1),
                showCheckmark: false,
                shape: const StadiumBorder(),
                side: BorderSide.none,
                backgroundColor: c.surfaceContainerHighest,
                selectedColor: c.onSurface,
                labelStyle: TextStyle(fontWeight: FontWeight.w600, color: cat == k.$1 ? c.surface : c.onSurface),
              ),
            ),
        ],
      ),
    );
  }
}

class NewsCard extends StatelessWidget {
  final News n;
  const NewsCard({super.key, required this.n});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => NewsPage(n: n))),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Hero(tag: 'img-${n.id}', child: ClipRRect(borderRadius: BorderRadius.circular(12), child: NewsImage(n: n, width: 104, height: 96))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.45)),
                if (n.excerpt.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(n.excerpt, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.onSurfaceVariant, height: 1.45)),
                ],
                const SizedBox(height: 6),
                Row(children: [
                  if (n.urgent) Text('عاجل · ', style: TextStyle(color: c.error, fontWeight: FontWeight.w700, fontSize: 12)),
                  Text(categoryName(n.category), style: TextStyle(color: c.primary, fontWeight: FontWeight.w600, fontSize: 12)),
                  const Spacer(),
                  Text(timeAgo(n.id), style: TextStyle(color: c.onSurfaceVariant, fontSize: 12)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class NewsImage extends StatelessWidget {
  final News n;
  final double? width;
  final double height;
  const NewsImage({super.key, required this.n, this.width, required this.height});
  @override
  Widget build(BuildContext context) {
    final fb = Image.asset(n.fallbackAsset, width: width, height: height, fit: BoxFit.cover);
    if (n.image == null) return fb;
    return Image.network(n.image!, width: width, height: height, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fb);
  }
}

class NewsPage extends StatelessWidget {
  final News n;
  const NewsPage({super.key, required this.n});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 260,
          backgroundColor: c.surface,
          surfaceTintColor: Colors.transparent,
          flexibleSpace: FlexibleSpaceBar(background: Hero(tag: 'img-${n.id}', child: NewsImage(n: n, height: 300))),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 40),
          sliver: SliverList.list(children: [
            Text(n.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.45)),
            const SizedBox(height: 8),
            Text('${n.source} · ${timeAgo(n.id)}', style: TextStyle(color: c.onSurfaceVariant)),
            const SizedBox(height: 16),
            Text(n.content.isNotEmpty ? n.content : n.excerpt, style: const TextStyle(fontSize: 17, height: 1.8)),
          ]),
        ),
      ]),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(height: 116, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(18))),
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;
  const _Empty({required this.icon, required this.title, required this.body, this.action, this.onAction});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 32, 32, 120),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 48, color: c.onSurfaceVariant),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(body, textAlign: TextAlign.center, style: TextStyle(color: c.onSurfaceVariant)),
        if (action != null) ...[const SizedBox(height: 16), FilledButton(onPressed: onAction, child: Text(action!))],
      ]),
    );
  }
}
