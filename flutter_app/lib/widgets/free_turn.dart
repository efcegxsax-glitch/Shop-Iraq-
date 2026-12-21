import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The app stays upright, but the timers can turn sideways: while one of
/// these is on screen the phone may rotate, and back to upright after.
class FreeTurn extends StatefulWidget {
  final Widget child;
  const FreeTurn({super.key, required this.child});

  /// How many are open now (a timer can open another page on top).
  static int open = 0;

  @override
  State<FreeTurn> createState() => _FreeTurnState();
}

class _FreeTurnState extends State<FreeTurn> {
  @override
  void initState() {
    super.initState();
    if (FreeTurn.open++ == 0 && !kIsWeb) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
  }

  @override
  void dispose() {
    if (--FreeTurn.open == 0 && !kIsWeb) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
