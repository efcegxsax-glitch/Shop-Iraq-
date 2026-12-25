import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/study_log.dart';
import 'package:academy_app/screens/tutor_page.dart';
import 'package:academy_app/screens/voice_page.dart';
import 'package:academy_app/widgets/embed/g3d.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeApi implements VoiceApi {
  final calls = <Map<String, dynamic>>[];
  bool mic = true;
  (int, Map) Function(Map<String, dynamic>) answer = (b) => (200, const {});
  @override
  Future<(int, Map)> post(Map<String, dynamic> body) async {
    calls.add(body);
    return answer(body);
  }

  @override
  Future<bool> askMic() async => mic;
}

void main() {
  late FakeApi api;
  late List<Map> toPage;
  late void Function(Map) fromPage;

  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: VoicePage(
            api: api,
            view: (G3dLink link, void Function(Map) on) {
              link.attach(toPage.add);
              fromPage = on;
              return const SizedBox(key: Key('fake-3d'));
            },
          ),
        ),
      ),
    );
    await t.pump();
  }

  setUp(() {
    api = FakeApi();
    toPage = [];
    StudyLog.instance.subject = 'الفيزياء';
  });

  testWidgets('loaded: the page is told the minutes left today', (t) async {
    api.answer = (b) => (200, {'on': true, 'left': 420, 'min': 10});
    await open(t);
    expect(find.byKey(const Key('fake-3d')), findsOneWidget);
    fromPage({'t': 'ok'});
    await t.pump();
    expect(api.calls.single['mode'], 'voiceleft');
    expect(toPage.single, {
      't': 'info',
      'left': 420,
      'on': true,
      'teacher': voiceTeacher,
    });
  });

  testWidgets('a call: token in, the real seconds back out', (t) async {
    api.answer = (b) => b['mode'] == 'voicestart'
        ? (
            200,
            {
              'token': 'auth_tokens/x',
              'model': 'm',
              'sec': 600,
              'id': 'cab12cd34',
            },
          )
        : (200, const {'ok': true});
    await open(t);
    fromPage({'t': 'start'});
    await t.pump();
    expect(api.calls.single['mode'], 'voicestart');
    expect(api.calls.single['sub'], 'الفيزياء');
    expect(toPage.single['t'], 'token');
    expect(toPage.single['token'], 'auth_tokens/x');
    expect(toPage.single['id'], 'cab12cd34');
    // a stale end from another call does nothing
    fromPage({'t': 'end', 'id': 'cother000', 'used': 5});
    await t.pump();
    expect(api.calls.length, 1);
    fromPage({'t': 'end', 'id': 'cab12cd34', 'used': 73.6});
    await t.pump();
    expect(api.calls.last, {'mode': 'voiceend', 'id': 'cab12cd34', 'used': 74});
    // leaving after the call ended sends nothing more
    await t.pumpWidget(const SizedBox());
    expect(api.calls.length, 2);
  });

  testWidgets('leaving in the middle of a call ends it', (t) async {
    api.answer = (b) => b['mode'] == 'voicestart'
        ? (200, {'token': 't', 'model': 'm', 'sec': 60, 'id': 'cab12cd35'})
        : (200, const {});
    await open(t);
    fromPage({'t': 'start'});
    await t.pump();
    await t.pumpWidget(const SizedBox());
    expect(api.calls.last['mode'], 'voiceend');
    expect(api.calls.last['id'], 'cab12cd35');
  });

  testWidgets('no mic: no call is asked for', (t) async {
    api.mic = false;
    await open(t);
    fromPage({'t': 'start'});
    await t.pump();
    expect(api.calls, isEmpty);
    expect(toPage.single, {'t': 'fail', 'e': 'mic'});
  });

  for (final (code, err, want) in [
    (429, 'limit', 'limit'),
    (403, 'off', 'off'),
    (401, 'signin', 'signin'),
    (429, 'slow_down', 'server'),
    (503, 'no_key', 'server'),
  ]) {
    testWidgets('refused $code $err -> $want', (t) async {
      api.answer = (b) => (code, {'error': err});
      await open(t);
      fromPage({'t': 'start'});
      await t.pump();
      expect(toPage.single, {'t': 'fail', 'e': want});
    });
  }

  testWidgets('the credits open', (t) async {
    await open(t);
    await t.tap(find.byKey(const Key('voice-credits')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Elvaerwyn'), findsOneWidget);
    await t.tap(find.text('تمام'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('voice-credits-text')), findsNothing);
  });

  testWidgets('the 3D page could not load', (t) async {
    await open(t);
    fromPage({'t': 'fail', 'e': 'x'});
    await t.pump();
    expect(find.byKey(const Key('voice-fail')), findsOneWidget);
  });

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('the tutor opens the call ${w.toInt()}', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Auth.instance.uid = 'me';
      addTearDown(() => Auth.instance.uid = null);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: TutorPage(seed: []),
          ),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byTooltip('مكالمة صوتية ويا $voiceTeacher'), findsOneWidget);
      await t.scrollUntilVisible(
        find.byKey(const Key('voice-call-card')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.drag(find.byType(ListView), const Offset(0, -150));
      await t.pump();
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const Key('voice-call-card')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      // no WebView in tests: the page says where it works
      expect(find.byKey(const Key('voice-none')), findsOneWidget);
      await t.tap(find.byKey(const Key('voice-back')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('voice-call-card')), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
