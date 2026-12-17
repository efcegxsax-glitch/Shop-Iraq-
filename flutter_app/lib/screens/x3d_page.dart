import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';
import '../widgets/embed/g3d.dart';

/// رسومات الأحياء 3D and الفيزياء التفاعلية 3D: the website's own 3D pages
/// (js/bio/*, js/phys.js and js/phys/*) through web/bio3d.html and
/// web/phys3d.html — an iframe on the web, a WebView on phones — so the
/// drawings, simulations, laws, activities and quizzes stay exactly the
/// website's. The app draws the title bar; its back button goes back inside
/// the page first (a drawing → the list, a chapter → the chapters).
const x3dPages = {
  'bio': (file: 'bio3d.html', title: 'رسومات الأحياء 3D', sub: 'السادس العلمي'),
  'phys': (
    file: 'phys3d.html',
    title: 'الفيزياء التفاعلية 3D',
    sub: 'السادس العلمي',
  ),
};

const _akadmy = 'https://efcegxsax-glitch.github.io/Asiacell-Iraq-/akadmy/';

class X3dPage extends StatefulWidget {
  const X3dPage({super.key, required this.kind});
  final String kind;
  @override
  State<X3dPage> createState() => _X3dPageState();
}

class _X3dPageState extends State<X3dPage> {
  final link = G3dLink();
  late String title = x3dPages[widget.kind]!.title;
  late String sub = x3dPages[widget.kind]!.sub;
  Widget? view;
  bool closing = false;

  @override
  void initState() {
    super.initState();
    final f = x3dPages[widget.kind]!.file;
    view = g3dView(src: kIsWeb ? f : '$_akadmy$f', link: link, onMsg: _msg);
  }

  void _msg(Map m) {
    if (!mounted) return;
    if (m['t'] == 'title') {
      setState(() {
        title = '${m['a'] ?? ''}'.trim().isEmpty ? title : '${m['a']}';
        sub = '${m['b'] ?? ''}';
      });
    } else if (m['t'] == 'close') {
      _close();
    }
  }

  /// Leaves the page (PopScope lets it go once [closing] is drawn).
  void _close() {
    if (!mounted) return;
    setState(() => closing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  /// Back: inside the page first; the page says "close" from its first
  /// screen.
  void _back() {
    if (view == null || !link.attached) {
      _close();
      return;
    }
    link.send({'t': 'back'});
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: closing || view == null,
    onPopInvokedWithResult: (did, _) {
      if (!did) _back();
    },
    child: Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
        leading: IconButton(
          tooltip: 'رجوع',
          onPressed: _back,
          icon: const Icon(Icons.arrow_forward),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            if (sub.isNotEmpty)
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
          ],
        ),
      ),
      body:
          view ??
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const EmptyState(
                    icon: Icons.view_in_ar_outlined,
                    text: 'العرض ثلاثي الأبعاد يحتاج التطبيق على التلفون أو الموقع',
                  ),
                  FilledButton(
                    onPressed: () => openLink(
                      context,
                      '$_akadmy${x3dPages[widget.kind]!.file}',
                      title: title,
                    ),
                    child: const Text('افتحها'),
                  ),
                ],
              ),
            ),
          ),
    ),
  );
}
