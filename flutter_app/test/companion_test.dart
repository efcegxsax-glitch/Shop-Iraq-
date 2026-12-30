import 'package:academy_app/screens/companion_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
void main(){
  Future<void> wait(WidgetTester t,{int steps=4})async{
    await t.pump();
    for(int i=0;i<steps;i++){await t.pump(const Duration(milliseconds:159));}
    expect(t.takeException(),isNull);
  }
  Future<void> tap(WidgetTester t,String key)async{
    await t.tap(find.byKey(Key(key)));await wait(t);
  }
  Future<void> start(WidgetTester t,Size size)async{
    t.view.devicePixelRatio=1;t.view.physicalSize=size;addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home:CompanionPage()));await wait(t);
  }
  testWidgets('Preview an item, equip or remove for free and feed',(t)async{
    await start(t,const Size(396,858));
    await tap(t,'adopt');await tap(t,'wear');await tap(t,'crown');
    expect(find.text('240'),findsOneWidget);
    await tap(t,'buy');expect(find.text('190'),findsOneWidget);
    await tap(t,'wear');await tap(t,'crown');await tap(t,'buy');
    expect(find.text('190'),findsOneWidget);
    await tap(t,'food');await tap(t,'buy');expect(find.text('185'),findsOneWidget);
    await tap(t,'pet');await tap(t,'play');
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('The rare friend unlocks with completed study and lives on the island',(t)async{
    await start(t,const Size(360,800));await tap(t,'pick3');
    await tap(t,'adopt');expect(find.byKey(const Key('pick2')),findsOneWidget);
    await tap(t,'pick0');await tap(t,'adopt');await tap(t,'session');await wait(t,steps:31);
    await tap(t,'rare');expect(find.text('زمرد'),findsOneWidget);
    await tap(t,'back');await tap(t,'open');
    await t.pumpWidget(const SizedBox());
  });
  for(final size in [const Size(320,568),const Size(810,1080)]){
    testWidgets('Picker and shop at $size',(t)async{
      await start(t,size);
      await tap(t,'pick1');await tap(t,'pick2');await tap(t,'adopt');await tap(t,'food');
      await tap(t,'cookie');await tap(t,'buy');await tap(t,'collection');
      await t.pumpWidget(const SizedBox());
    });
  }
}
