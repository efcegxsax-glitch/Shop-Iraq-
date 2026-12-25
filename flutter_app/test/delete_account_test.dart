import 'package:academy_app/data/account_delete.dart';
import 'package:academy_app/screens/delete_account_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// حذف حسابي: what the deletion removes, and its page.
void main() {
  test('every record of the account, in a safe order', () {
    final p = deletePaths(
      uid: 'u1',
      user: {'studentNumber': '123456', 'phone': '07701234567'},
      friends: {'f1': true, 'f2': true},
      chats: {'c1': {}},
      flightActive: {
        'f': 'fl1',
        'sh': true,
        'oa': 30.5,
        'oo': 47.8,
        'da': 33.3,
        'do': 44.4,
      },
      flightHistory: {
        'fl0': {'sh': false, 'oa': 1, 'oo': 1, 'da': 2, 'do': 2},
      },
      deviceId: 'dev123dev123dev1',
    );
    // the other side of friends and chats first
    expect(p.take(3), ['friends/f1/u1', 'friends/f2/u1', 'userChats/c1/u1']);
    // a shared flight: its map cells, then its owner record
    final owner = p.indexOf('flightOwners/fl1');
    expect(owner, greaterThan(3));
    expect(
      p.sublist(3, owner).every((x) => x.startsWith('flightGrid/')),
      isTrue,
    );
    expect(p.any((x) => x.contains('fl0')), isFalse, reason: 'not shared');
    for (final o in ownedPaths) {
      expect(p, contains('${o}u1'));
    }
    expect(p, contains('studyLog/u1'));
    expect(p, contains('flightHistory/u1'));
    expect(p, contains('numIndex/123456'));
    expect(p.where((x) => x.startsWith('phoneIndex/')), hasLength(1));
    // the account last, then the phone's link
    expect(p.sublist(p.length - 2), [
      'users/u1',
      'deviceOwners/dev123dev123dev1',
    ]);
    expect(p.toSet(), hasLength(p.length));
  });

  test('a bare account', () {
    final p = deletePaths(uid: 'u2');
    expect(p.last, 'users/u2');
    expect(p.where((x) => x.startsWith('numIndex/')), isEmpty);
  });

  Widget page(List<String> ways) => MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: DeleteAccountPage(ways: ways),
    ),
  );

  testWidgets('a password account: the password, asked again', (t) async {
    await t.pumpWidget(page(['password']));
    expect(find.byKey(const Key('del-pass')), findsOneWidget);
    await t.tap(find.byKey(const Key('del-go')));
    await t.pump();
    expect(find.text('اكتب كلمة السر'), findsOneWidget);
    expect(find.textContaining('جلساتك'), findsOneWidget);
  });

  testWidgets('a Google account: no password, the same Google', (t) async {
    await t.pumpWidget(page(['google.com']));
    expect(find.byKey(const Key('del-pass')), findsNothing);
    expect(find.textContaining('Google'), findsOneWidget);
    await t.tap(find.text('لا، رجعني'));
    await t.pump();
  });
}
