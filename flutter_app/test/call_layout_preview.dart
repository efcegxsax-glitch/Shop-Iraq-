import 'package:academy_app/data/calls.dart';
import 'package:academy_app/widgets/call_layer.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Audio extends Fake implements rtc.MediaStream {}

void main(){
 testWidgets('Review rendered call layouts', (t) async{
   t.view.devicePixelRatio=1;
   t.view.physicalSize=const Size(440,956);
   addTearDown(t.view.reset);
   final font=FontLoader('Tajawal');
   for (final name in ['Regular','Medium','Bold','ExtraBold']){
     font.addFont(rootBundle.load('assets/fonts/Tajawal-$name.ttf'));
   }
   await font.load();
   await (FontLoader('BaghdadClock')..addFont(rootBundle.load('assets/fonts/DMSans_400Regular.ttf'))).load();
   await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
   const key=ValueKey('frame');
   final k=Calls.instance;
   final c=Call('caller','me','user','مصطفى عصام','')..st='on'..secs=1494..level=.65..spk=true..stream=_Audio();
   k.debugShow(c);
   await t.pumpWidget(MaterialApp(
    theme:ThemeData(fontFamily:'Tajawal'),
    home:Builder(builder:(context)=>MediaQuery(
     data:MediaQuery.of(context).copyWith(
      padding:const EdgeInsets.only(top:59,bottom:32),viewPadding: const EdgeInsets.only(top:59,bottom:32)),
     child:const RepaintBoundary(key:key,child:Directionality(textDirection:TextDirection.rtl,
      child:CallLayer(child:Scaffold(backgroundColor:Color(0xFF0B2630),body:SafeArea(child:Center(child:Text('المحادثة'))))))),
    )),
   ));
   Future<void> capture(String name,[int ms=800])async{
     k.debugShow(c);
     await t.pump();
     await t.pump(Duration(milliseconds:ms));
     final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
     await expectLater(boundary.toImage(pixelRatio:2.5),matchesGoldenFile('renders/$name.png'));
   }
   await capture('active');
   c.muted=true;
   await capture('mute');
   c..muted=false..secs=1500..pts=10;
   await capture('reward',730);
   c.min=true;
   await capture('fold',330);
   await capture('mini');
   c..min=false..st='in';
   await capture('incoming');
   t.view.physicalSize=const Size(320,568);
   c..st='on'..muted=true..otherMuted=true..otherName='حسن عبد الله هاشم كاظم عبد الستار';
   await capture('short');
   t.view.physicalSize=const Size(844,390);
   await capture('wide');
   k.debugShow(null);
   await t.pumpAndSettle();
 });
}
