import 'dart:async';

import 'package:academy_app/widgets/opening_splash.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

class _Player extends VideoPlayerController {
  _Player() : super.asset(OpeningSplash.film);

  int starts = 0, plays = 0, releases = 0;
  final ready = Completer<void>();
  bool muted = false;

  @override
  Future<void> initialize() async {
    starts++;
    await ready.future;
    if (releases != 0) return;
    value = value.copyWith(
      isInitialized: true,
      duration: const Duration(milliseconds: 3800),
      size: const Size(720, 1560),
    );
  }

  @override
  Future<void> setVolume(double volume) async {
    muted = volume == 0;
  }

  @override
  Future<void> play() async {
    plays++;
    value = value.copyWith(
      isPlaying: true,
      position: const Duration(milliseconds: 16),
    );
  }

  @override
  Future<void> dispose() async {
    releases++;
    await super.dispose();
  }
}

Widget _app(_Player player, {bool reduced = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: OpeningSplash(
      controller: player,
      child: const Scaffold(body: Text('وجهة الطالب')),
    ),
  ),
);

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  await t.pump();
  expect(find.text('وجهة الطالب'), findsOneWidget);
  expect(find.byType(VideoPlayer), findsNothing);
  expect(t.takeException(), isNull);
}

void main() {
  testWidgets('muted cold start, then one handoff and no replay', (t) async {
    final p = _Player();
    await t.pumpWidget(_app(p));
    expect(find.text('وجهة الطالب'), findsNothing);
    p.ready.complete();
    await t.pump();
    await t.pump();
    expect(p.muted, isTrue);
    expect(p.plays, 1);
    expect(find.byType(VideoPlayer), findsOneWidget);
    p.value = p.value.copyWith(isCompleted: true, isPlaying: false);
    await _settle(t);
    await t.pumpWidget(_app(p));
    await t.pump(const Duration(seconds: 6));
    expect(p.releases, 1);
    expect(p.starts, 1);
    expect(find.text('وجهة الطالب'), findsOneWidget);
  });

  testWidgets('a tap skips even while loading, late initialization is harmless',
      (t) async {
    final p = _Player();
    await t.pumpWidget(_app(p));
    await t.tapAt(const Offset(80, 95));
    await _settle(t);
    p.ready.complete();
    await t.pump();
    expect(p.releases, 1);
    expect(p.plays, 0);
  });

  testWidgets('reduce motion shows a still without a decoder', (t) async {
    final p = _Player();
    await t.pumpWidget(_app(p, reduced: true));
    expect(find.byType(Image), findsOneWidget);
    expect(p.starts, 0);
    await t.pump(const Duration(milliseconds: 450));
    await _settle(t);
  });

  testWidgets('failed decoder and stalled startup both release the app',
      (t) async {
    for (final hang in [false, true]) {
      final p = _Player();
      await t.pumpWidget(_app(p));
      if (hang) {
        await t.pump(const Duration(milliseconds: 2300));
      } else {
        p.ready.completeError(StateError('decoder not available'));
        await t.pump();
      }
      await t.pump(const Duration(milliseconds: 600));
      await _settle(t);
      expect(p.releases, 1);
      if (hang) p.ready.complete();
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a decoder error after playback shows the final still', (t) async {
    final p = _Player();
    await t.pumpWidget(_app(p));
    p.ready.complete();
    await t.pump();
    await t.pump();
    p.value = p.value.copyWith(errorDescription: 'decoder unavailable');
    await t.pump();
    final image = t.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, OpeningSplash.still);
    expect(find.byType(VideoPlayer), findsNothing);
    await t.pump(const Duration(milliseconds: 550));
    await _settle(t);
    expect(p.releases, 1);
  });

  testWidgets('a stalled playhead cannot block access', (t) async {
    final p = _Player();
    await t.pumpWidget(_app(p));
    p.ready.complete();
    await t.pump();
    await t.pump(const Duration(seconds: 5));
    await _settle(t);
    expect(p.releases, 1);
  });

  testWidgets('backgrounding during launch drops the splash on resume',
      (t) async {
    final p = _Player();
    await t.pumpWidget(_app(p));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    p.ready.complete();
    await _settle(t);
    expect(p.plays, 0);
    expect(p.releases, 1);
  });
}
