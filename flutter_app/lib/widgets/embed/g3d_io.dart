import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'g3d_link.dart';
export 'g3d_link.dart';

/// The website's 3D room (g3d_room.html) in a WebView on phones. Null where
/// there is no WebView (desktop, tests): the caller shows its own room.
Widget? g3dView({
  required String src,
  required G3dLink link,
  required void Function(Map msg) onMsg,
  bool mic = false,
}) {
  if (WebViewPlatform.instance == null) return null;
  return _G3dWeb(src: src, link: link, onMsg: onMsg, mic: mic);
}

class _G3dWeb extends StatefulWidget {
  final String src;
  final G3dLink link;
  final void Function(Map msg) onMsg;

  /// The page may use the microphone (المكالمة الصوتية); only our own page asks.
  final bool mic;
  const _G3dWeb({
    required this.src,
    required this.link,
    required this.onMsg,
    this.mic = false,
  });
  @override
  State<_G3dWeb> createState() => _G3dWebState();
}

class _G3dWebState extends State<_G3dWeb> {
  late final WebViewController c;

  @override
  void initState() {
    super.initState();
    c =
        WebViewController(
            onPermissionRequest: (r) =>
                widget.mic &&
                    r.types.every(
                      (t) => t == WebViewPermissionResourceType.microphone,
                    )
                ? r.grant()
                : r.deny(),
          )
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(const Color(0xFF1A1430))
          ..addJavaScriptChannel(
            'G3D',
            onMessageReceived: (m) {
              try {
                final v = jsonDecode(m.message);
                if (v is Map) widget.onMsg(v);
              } catch (_) {}
            },
          )
          ..loadRequest(Uri.parse(widget.src));
    widget.link.attach(
      (m) => c
          .runJavaScript('window.g3d && g3d(${jsonEncode(jsonEncode(m))})')
          .catchError((_) {}),
    );
  }

  @override
  void dispose() {
    widget.link.attach(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: c);
}
