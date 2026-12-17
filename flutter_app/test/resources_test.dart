import 'dart:convert';

import 'package:academy_app/screens/resources_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final sample = <Map>[
    {
      'id': 3,
      'title': 'ملزمة الكيمياء',
      'stage': 'sixth-science',
      'subject': 'الكيمياء',
      'downloads': 1500,
      'isOfficial': true,
      'fileSize': '2 MB',
    },
    {
      'id': 5,
      'title': 'ملزمة الفيزياء',
      'stage': 'sixth-science',
      'subject': 'physics',
      'downloads': 20,
    },
    {
      'id': 4,
      'title': 'ملزمة التاريخ',
      'stage': 'sixth-literary',
      'subject': 'التاريخ',
      'downloads': 90,
    },
  ];

  test('filter by stage, subject and sort', () {
    expect(resFilter(sample, stage: 'sixth-science').map((r) => r['id']), [
      5,
      3,
    ]);
    expect(
      resFilter(
        sample,
        stage: 'sixth-science',
        sort: 'downloads',
      ).map((r) => r['id']),
      [3, 5],
    );
    expect(
      resFilter(
        sample,
        stage: 'sixth-science',
        sort: 'official',
      ).map((r) => r['id']),
      [3],
    );
    expect(
      resFilter(
        sample,
        stage: 'sixth-science',
        subject: 'chemistry',
      ).map((r) => r['id']),
      [3],
    );
    expect(
      resFilter(
        sample,
        stage: 'sixth-science',
        subject: 'physics',
      ).map((r) => r['id']),
      [5],
    );
    expect(resFilter(sample, stage: 'sixth-literary').length, 1);
    expect(resSubjects['sixth-literary']!.length, 8);
    expect(resSubjects['fifth-literary']!.length, 6);
  });

  test('count format', () {
    expect(resCount(999), '999');
    expect(resCount(1000), '1K');
    expect(resCount(1500), '1.5K');
  });

  test('pdf from a data url', () async {
    final pdf = await resFetchPdf({
      'fileUrl': 'data:application/pdf;base64,${base64Encode([1, 2, 3])}',
    });
    expect(pdf, [1, 2, 3]);
    expect(await resFetchPdf({'fileUrl': ''}), isNull);
  });

  testWidgets('page lists, filters and opens a booklet', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ResourcesPage(grade: 'scientific', sample: sample),
        ),
      ),
    );
    await t.pump();
    expect(find.text('ملزمة الكيمياء'), findsOneWidget);
    expect(find.text('ملزمة الفيزياء'), findsOneWidget);
    expect(find.text('ملزمة التاريخ'), findsNothing);
    expect(find.text('1.5K'), findsOneWidget);
    await t.tap(find.text('الكيمياء').first);
    await t.pump();
    expect(find.text('ملزمة الفيزياء'), findsNothing);
    await t.tap(find.text('سادس أدبي'));
    await t.pump();
    expect(find.text('ملزمة التاريخ'), findsOneWidget);
    await t.tap(find.text('ملزمة التاريخ'));
    await t.pumpAndSettle();
    expect(find.text('معلومات إضافية'), findsOneWidget);
    expect(find.text('السادس أدبي'), findsOneWidget);
  });
}
