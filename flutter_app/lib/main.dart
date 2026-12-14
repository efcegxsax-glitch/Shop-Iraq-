import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data.dart';
import 'home.dart';
import 'theme.dart';

void main() => runApp(const AkadmyApp());

class AkadmyApp extends StatelessWidget {
  const AkadmyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'أكـادمي السادس',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const RootShell(),
    );
  }
}

/// The eight tabs of the live app, in the same order.
class TabDef {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  const TabDef(this.label, this.icon, this.activeIcon);
}

const tabs = [
  TabDef('الرئيسية', Icons.home_outlined, Icons.home_rounded),
  TabDef('الملازم', Icons.menu_book_outlined, Icons.menu_book_rounded),
  TabDef('العطل', Icons.calendar_month_outlined, Icons.calendar_month_rounded),
  TabDef('الأوائل', Icons.emoji_events_outlined, Icons.emoji_events_rounded),
  TabDef('المعلم', Icons.auto_awesome_outlined, Icons.auto_awesome),
  TabDef('المتجر', Icons.storefront_outlined, Icons.storefront_rounded),
  TabDef('الرسائل', Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded),
  TabDef('حسابي', Icons.person_outline_rounded, Icons.person_rounded),
];

class RootShell extends StatefulWidget {
  const RootShell({super.key});
  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int index = 0;
  final api = Api();

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(api: api),
      for (final t in tabs.skip(1)) ComingSoon(title: t.label, icon: t.activeIcon),
    ];
    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: FloatingTabBar(
        index: index,
        onTap: (i) => setState(() => index = i),
      ),
    );
  }
}

/// A floating dock like the live app's, eight equal places.
class FloatingTabBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const FloatingTabBar({super.key, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final narrow = MediaQuery.sizeOf(context).width < 390;
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: c.surface.withValues(alpha: .96),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: c.outlineVariant.withValues(alpha: .5), width: .5),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .12), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: _TabButton(
                  def: tabs[i],
                  on: i == index,
                  narrow: narrow,
                  onTap: () => onTap(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  final TabDef def;
  final bool on;
  final bool narrow;
  final VoidCallback onTap;
  const _TabButton({required this.def, required this.on, required this.narrow, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final color = on ? c.primary : c.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: on,
      label: def.label,
      child: InkResponse(
        onTap: onTap,
        radius: 28,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: narrow ? 34 : 40,
              height: 28,
              decoration: BoxDecoration(
                color: on ? c.primary.withValues(alpha: .12) : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(on ? def.activeIcon : def.icon, size: narrow ? 20 : 22, color: color),
            ),
            const SizedBox(height: 3),
            Text(
              def.label,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: TextStyle(fontSize: narrow ? 9 : 10, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// The tabs that are not moved yet: they say so plainly, the web app keeps working meanwhile.
class ComingSoon extends StatelessWidget {
  final String title;
  final IconData icon;
  const ComingSoon({super.key, required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return CupertinoPageScaffold(
      backgroundColor: c.surface,
      child: CustomScrollView(
        slivers: [
          CupertinoSliverNavigationBar(
            largeTitle: Text(title),
            backgroundColor: c.surface.withValues(alpha: .92),
            border: null,
          ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 56, color: c.primary),
                  const SizedBox(height: 14),
                  Text('$title ينتقل للنسخة الجديدة بالمرحلة الجاية',
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text('لحد ذاك الوقت تشتغل بالتطبيق الحالي مثل ما هي.',
                      textAlign: TextAlign.center, style: TextStyle(color: c.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
