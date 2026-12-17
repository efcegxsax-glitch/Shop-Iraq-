import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

/// Google's embeddable map in an iframe (the web build).
Widget? webIframe(String src) => HtmlElementView.fromTagName(
  key: ValueKey(src),
  tagName: 'iframe',
  onElementCreated: (e) {
    final f = e as web.HTMLIFrameElement;
    f.src = src;
    f.style.border = '0';
    f.style.width = '100%';
    f.style.height = '100%';
    f.referrerPolicy = 'no-referrer-when-downgrade';
  },
);
