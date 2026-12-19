import 'package:academy_app/screens/flight_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a flight from Baghdad to Basra: wizard, take-off, HUD, sheet', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(430, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: FlightPage(skipGate: true),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('خلّي دراستك رحلة'), findsOneWidget);
    await t.tap(find.text('ابدأ رحلة جديدة'));
    await t.pump(const Duration(milliseconds: 500));
    final fields = find.byType(TextField);
    await t.tap(fields.at(0));
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('بغداد').last);
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(fields.at(1));
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('البصرة').last);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('449 كم'), findsOneWidget);
    await t.dragUntilVisible(
      find.text('ابدأ الرحلة'),
      find.byKey(const ValueKey('wizard')),
      const Offset(0, -200),
    );
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('ابدأ الرحلة'));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('الوقت المتبقي'), findsOneWidget);
    expect(find.text('بغداد'), findsWidgets);
    // the sheet: open, close, and a tap on the map
    await t.tapAt(const Offset(215, 488));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.tapAt(const Offset(215, 300));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final ex = t.takeException();
    if (ex != null) debugPrint('$ex ${(ex as dynamic).diagnostics.join("\n")}');
    expect(ex, isNull);
    // leave cleanly (the ticker and the timers stop)
    await t.pumpWidget(const SizedBox());
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('new flight home fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: FlightPage(skipGate: true),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('BOARDING PASS'), findsOneWidget);
      expect(find.text('ابدأ رحلة جديدة'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the gate asks a guest to sign in', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(320 * 3, 700 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: FlightPage()));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('سجّل دخولك حتى تبدأ رحلتك'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
