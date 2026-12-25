import 'dart:convert';
import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import 'g3d_link.dart';
export 'g3d_link.dart';

/// The website's 3D room (g3d_room.html) in an iframe in the web build; it
/// talks with postMessage.
Widget? g3dView({
  required String src,
  required G3dLink link,
  required void Function(Map msg) onMsg,
  bool mic = false,
}) => _G3dFrame(src: src, link: link, onMsg: onMsg, mic: mic);

class _G3dFrame extends StatefulWidget {
  final String src;
  final G3dLink link;
  final void Function(Map msg) onMsg;
  final bool mic;
  const _G3dFrame({
    required this.src,
    required this.link,
    required this.onMsg,
    this.mic = false,
  });
  @override
  State<_G3dFrame> createState() => _G3dFrameState();
}

class _G3dFrameState extends State<_G3dFrame> {
  web.HTMLIFrameElement? f;
  late final JSFunction _on = ((web.MessageEvent e) {
    final w = f?.contentWindow;
    final src = e.source;
    if (w == null || src == null || !src.strictEquals(w).toDart) return;
    final d = e.data.dartify();
    if (d is Map && d['g3d'] is String) {
      try {
        final v = jsonDecode(d['g3d'] as String);
        if (v is Map) widget.onMsg(v);
      } catch (_) {}
    }
  }).toJS;

  @override
  void initState() {
    super.initState();
    web.window.addEventListener('message', _on);
    widget.link.attach((m) {
      f?.contentWindow?.postMessage({'g3dIn': jsonEncode(m)}.jsify(), '*'.toJS);
    });
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _on);
    widget.link.attach(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    key: ValueKey(widget.src),
    tagName: 'iframe',
    onElementCreated: (e) {
      final x = e as web.HTMLIFrameElement;
      x.src = widget.src;
      x.style.border = '0';
      x.style.width = '100%';
      x.style.height = '100%';
      x.allow = widget.mic ? 'microphone; autoplay; fullscreen' : 'fullscreen';
      f = x;
    },
  );
}
