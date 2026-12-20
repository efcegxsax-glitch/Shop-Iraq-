import 'package:academy_app/widgets/tablet_scale.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('phones stay as they are, tablets grow within a limit', () {
    expect(TabletScale.factorFor(const Size(390, 844)), 1);
    expect(TabletScale.factorFor(const Size(844, 390)), 1);
    expect(
      TabletScale.factorFor(const Size(820, 1180)),
      closeTo(820 / 620, 1e-9),
    );
    expect(
      TabletScale.factorFor(const Size(1180, 820)),
      closeTo(820 / 620, 1e-9),
    );
    expect(TabletScale.factorFor(const Size(1024, 1366)), 1.45);
  });

  Future<(Size, int)> run(WidgetTester t, Size screen) async {
    t.view.physicalSize = screen * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    late Size seen;
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        builder: (c, child) => TabletScale(enabled: true, child: child!),
        home: Builder(
          builder: (c) {
            seen = MediaQuery.sizeOf(c);
            return Scaffold(
              body: Align(
                alignment: Alignment.bottomRight,
                child: TextButton(
                  onPressed: () => taps++,
                  child: const Text('زر'),
                ),
              ),
            );
          },
        ),
      ),
    );
    await t.tap(find.text('زر'));
    await t.pump();
    return (seen, taps);
  }

  testWidgets('a phone lays out at its own size', (t) async {
    final (size, taps) = await run(t, const Size(390, 844));
    expect(size, const Size(390, 844));
    expect(taps, 1);
  });

  testWidgets('an iPad lays out as a big phone, and taps still land', (
    t,
  ) async {
    final (size, taps) = await run(t, const Size(820, 1180));
    expect(size.width, closeTo(620, .01));
    expect(size.height, closeTo(1180 * 620 / 820, .01));
    expect(taps, 1);
    // the button really sits in the bottom right corner of the screen
    final r = t.getRect(find.text('زر'));
    expect(r.right, greaterThan(780));
    expect(r.bottom, greaterThan(1140));
  });
}
