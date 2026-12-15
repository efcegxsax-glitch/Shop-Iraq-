import 'package:academy_app/data/notes_store.dart';
import 'package:academy_app/screens/duel_page.dart';
import 'package:academy_app/screens/notes_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget w) => MaterialApp(
  home: Directionality(textDirection: TextDirection.rtl, child: w),
);

void main() {
  testWidgets('notebook: draw with a finger, undo, redo, keep it', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.binding.setSurfaceSize(const Size(430, 900));
    await NtSet.load();
    NtSet.v['tool'] = 'pen';
    final n = <String, dynamic>{
      'id': ntUid(),
      'title': '',
      'ts': 1,
      'pages': [ntNewPage()],
    };
    await t.pumpWidget(_app(NoteEditor(note: n)));
    await t.pump();
    final objs = (n['pages'] as List).first['objs'] as List;
    expect(objs, isEmpty);

    final g = await t.startGesture(
      const Offset(120, 300),
      kind: PointerDeviceKind.touch,
    );
    for (var i = 1; i <= 12; i++) {
      await g.moveTo(Offset(120 + i * 12.0, 300 + (i.isEven ? 3 : -3)));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await t.pump();
    expect(objs.length, 1);
    expect(objs.first['t'], 's');
    expect(objs.first['k'], 'pen');
    expect((objs.first['p'] as List).length, greaterThan(5));

    await t.tap(find.byTooltip('تراجع'));
    await t.pump();
    expect(objs, isEmpty);
    await t.tap(find.byTooltip('إعادة'));
    await t.pump();
    expect(objs.length, 1);

    // it is kept on the phone after the short wait
    await t.pump(const Duration(milliseconds: 1300));
    await t.pumpAndSettle();
    final all = await NoteStore.instance.all();
    expect(all.length, 1);
    expect(((all.first['pages'] as List).first['objs'] as List).length, 1);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('notebook list opens empty', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(_app(const NotesPage()));
    await t.pumpAndSettle();
    expect(find.text('دفتر جديد'), findsOneWidget);
    expect(find.textContaining('دفترك الأول'), findsOneWidget);
  });

  testWidgets('duel lobby and a match against the computer', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.binding.setSurfaceSize(const Size(430, 1200));
    await t.pumpWidget(_app(const DuelPage()));
    await t.pump();
    expect(find.text('ابحث عن منافس'), findsOneWidget);
    expect(find.text('منوّع'), findsOneWidget);
    await t.tap(find.text('تدرّب ضد الحاسوب'));
    await t.pump();
    expect(find.text('VS'), findsOneWidget);
    // the real clock drives the match; leave before it starts
    await t.binding.setSurfaceSize(null);
  });
}
