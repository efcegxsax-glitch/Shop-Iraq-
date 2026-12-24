import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/app_data.dart';
import '../data/models.dart';
import '../data/push.dart';
import '../widgets/common.dart';
import 'news_pages.dart';

// The bell: the same notifications the website shows (notifications node),
// with the same filters (all, urgent, unread). Swipe to delete or mark read;
// the choice is kept on this phone, as on the website.

const _typeColor = {
  'urgent': Color(0xFFEF4444),
  'announcement': Color(0xFF3B82F6),
  'circular': Color(0xFF22C55E),
  'update': Color(0xFFF59E0B),
  'reminder': Color(0xFF8B5CF6),
  'general': Color(0xFF64748B),
};

const _typeIcon = {
  'urgent': Icons.campaign_outlined,
  'announcement': Icons.description_outlined,
  'circular': Icons.apartment_outlined,
  'update': Icons.event_outlined,
  'reminder': Icons.schedule,
  'holiday': Icons.calendar_month_outlined,
  'weather': Icons.wb_cloudy_outlined,
  'general': Icons.desktop_windows_outlined,
};

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  String filter = 'all';

  @override
  Widget build(BuildContext context) {
    final data = AppData.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
        title: const Text(
          'الإشعارات',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'إعدادات الإشعارات',
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const PushSettingsPage())),
            icon: const AkIcon(Icons.tune),
          ),
          IconButton(
            tooltip: 'تعليم الكل مقروء',
            onPressed: () => data.markNotifsRead(data.notifications),
            icon: const Icon(Icons.done_all),
          ),
          IconButton(
            tooltip: 'حذف الكل',
            onPressed: _clearAll,
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: data,
        builder: (context, _) {
          var list = data.notifications;
          if (filter == 'urgent') {
            list = list.where((n) => n.type == 'urgent').toList();
          } else if (filter == 'unread') {
            list = list.where((n) => !data.isNotifRead(n)).toList();
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: Row(
                      children: [
                        _chip('all', 'الكل'),
                        _chip('urgent', 'عاجل'),
                        _chip(
                          'unread',
                          data.unreadNotifs > 0
                              ? 'غير مقروء (${arabicDigits(data.unreadNotifs)})'
                              : 'غير مقروء',
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: list.isEmpty
                        ? EmptyState(
                            icon: Icons.notifications_off_outlined,
                            text: data.loading
                                ? 'جاري التحميل…'
                                : 'ماكو إشعارات هنا',
                          )
                        : RefreshIndicator(
                            onRefresh: data.refresh,
                            child: ListView.builder(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                              itemCount: list.length + 1,
                              itemBuilder: (_, i) => i == list.length
                                  ? const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: Text(
                                        'اسحب الإشعار لليمين لتعليمه مقروء، ولليسار للحذف',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: AppColors.muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    )
                                  : _tile(list[i]),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _chip(String id, String label) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: filter == id,
      onSelected: (_) => setState(() => filter = id),
      selectedColor: AppColors.green,
      backgroundColor: AppColors.chip,
      showCheckmark: false,
      side: BorderSide.none,
      labelStyle: TextStyle(
        fontFamily: 'Tajawal',
        fontWeight: FontWeight.w700,
        color: filter == id ? Colors.white : AppColors.text,
      ),
    ),
  );

  Widget _tile(AppNotification n) {
    final data = AppData.instance;
    final read = data.isNotifRead(n);
    final color = _typeColor[n.type] ?? _typeColor['general']!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Dismissible(
        key: ValueKey(n.key),
        // RTL: start-to-end is a swipe to the left
        background: _swipeBg(
          AppColors.red,
          Icons.delete_outline,
          'حذف',
          AlignmentDirectional.centerStart,
        ),
        secondaryBackground: _swipeBg(
          AppColors.green,
          Icons.done_all,
          'تم القراءة',
          AlignmentDirectional.centerEnd,
        ),
        confirmDismiss: (dir) async {
          if (dir == DismissDirection.endToStart) {
            data.markNotifsRead([n]);
            return false;
          }
          return true;
        },
        onDismissed: (_) {
          data.deleteNotifs([n]);
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('تم حذف الإشعار')));
        },
        child: Material(
          color: read ? AppColors.card : Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _open(n),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: read ? AppColors.border : color.withValues(alpha: .45),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: color.withValues(alpha: .12),
                    child: AkIcon(
                      _typeIcon[n.type] ?? Icons.notifications_none,
                      color: color,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              n.src == 'tg'
                                  ? 'من التلكرام'
                                  : notifTypeLabel[n.type] ?? 'إشعار',
                              style: TextStyle(
                                color: color,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              timeAgo(n.date),
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 11.5,
                              ),
                            ),
                            if (!read) ...[
                              const SizedBox(width: 6),
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          n.title,
                          style: TextStyle(
                            fontWeight: read
                                ? FontWeight.w600
                                : FontWeight.w800,
                            color: AppColors.text,
                            height: 1.4,
                          ),
                        ),
                        if (n.description.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            n.description,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 13,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _swipeBg(
    Color c,
    IconData icon,
    String label,
    AlignmentDirectional align,
  ) => Container(
    alignment: align,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    decoration: BoxDecoration(
      color: c,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkIcon(icon, color: Colors.white),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
      ],
    ),
  );

  void _open(AppNotification n) {
    final data = AppData.instance;
    data.markNotifsRead([n]);
    final news = data.newsById(n.key);
    if (news != null) {
      openNews(context, news);
      return;
    }
    // not a news story: show the whole text
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(c).size.height * .8,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                notifTypeLabel[n.type] ?? 'إشعار',
                style: const TextStyle(
                  color: AppColors.copper,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              SelectableText(
                n.title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              SelectableText(
                n.description,
                style: const TextStyle(fontSize: 15, height: 1.8),
              ),
              const SizedBox(height: 10),
              Text(
                timeAgo(n.date),
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _clearAll() async {
    final data = AppData.instance;
    if (data.notifications.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('لا توجد إشعارات')));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف كل الإشعارات؟'),
        content: const Text('راح تنحذف من هذا الجهاز بس.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('نعم، احذف الكل'),
          ),
        ],
      ),
    );
    if (ok == true) data.deleteNotifs(data.notifications);
  }
}

/// إعدادات الإشعارات: whether the phone may show them at all, and every kind
/// the student can switch off (the website's openNotifPreferences). The
/// choice follows the account (npref/{uid}), like on the website.
class PushSettingsPage extends StatelessWidget {
  const PushSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final push = Push.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
        title: const Text(
          'إعدادات الإشعارات',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListenableBuilder(
        listenable: push,
        builder: (context, _) {
          final allOn = pushKinds.every((k) => push.isOn(k.key));
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 30),
            children: [
              if (push.supported) _PhoneCard(allowed: push.allowed),
              if (!push.supported)
                const _Note(
                  'إشعارات الموبايل تشتغل من تطبيق أكاديمي على الأندرويد. '
                  'اختياراتك هنا تنحفظ بحسابك وتمشي على كل أجهزتك.',
                ),
              const SizedBox(height: 10),
              Container(
                decoration: cardDecoration(),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    children: [
                      SwitchListTile(
                        value: allOn,
                        activeThumbColor: AppColors.green,
                        title: const Text(
                          'كل الإشعارات',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          allOn ? 'كلها شغالة' : 'شغّلها كلها مرة وحدة',
                        ),
                        onChanged: (v) => push.set(null, v),
                      ),
                      for (final k in pushKinds) ...[
                        const Divider(height: 1, color: AppColors.border),
                        SwitchListTile(
                          key: ValueKey('pn_${k.key}'),
                          value: push.isOn(k.key),
                          activeThumbColor: AppColors.green,
                          title: Text(
                            k.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            k.sub,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.muted,
                            ),
                          ),
                          onChanged: (v) => push.set(k.key, v),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PhoneCard extends StatelessWidget {
  final bool? allowed;
  const _PhoneCard({required this.allowed});

  @override
  Widget build(BuildContext context) {
    final ok = allowed == true;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: ok ? AppColors.greenLight : AppColors.alertBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: AkIcon(
              ok ? Icons.notifications_active : Icons.notifications_off,
              color: ok ? AppColors.green : AppColors.red,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ok ? 'الإشعارات مفعّلة' : 'الإشعارات مطفية بالتلفون',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  ok
                      ? 'توصلك حتى لو التطبيق مسدود'
                      : 'فعّلها حتى يوصلك خبر العطلة والرسائل وانت طالع',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          if (!ok)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.green),
              onPressed: () => Push.instance.ask(settings: allowed == false),
              child: const Text('فعّلها'),
            ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: cardDecoration(),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13.5,
        color: AppColors.muted,
        height: 1.5,
      ),
    ),
  );
}
