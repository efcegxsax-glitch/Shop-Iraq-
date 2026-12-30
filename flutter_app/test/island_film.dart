import 'dart:convert';
import 'package:academy_app/main.dart' show appTheme;
import 'dart:io' as io;
import 'dart:ui' as ui;

import 'package:academy_app/screens/study_island_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter/painting.dart' as painting;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'study_island_test.dart' as support;
void main(){
 testWidgets('Island with sample sessions and a sandboxed wallet',(t)async{
   painting.debugDisableShadows=false;
   addTearDown(() {painting.debugDisableShadows=true;});
   t.view.devicePixelRatio=1;
   t.view.physicalSize=const Size(396,858);
   addTearDown(t.view.reset);
   final font=FontLoader('Tajawal');
   for (final name in ['Regular','Medium','Bold','ExtraBold']){
     font.addFont(rootBundle.load('assets/fonts/Tajawal-$name.ttf'));
   }
   await font.load();
   await (FontLoader('Marhey')..addFont(rootBundle.load('assets/fonts/Marhey-Regular.ttf'))..addFont(rootBundle.load('assets/fonts/Marhey-Bold.ttf'))).load();
   await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
   const key=ValueKey('root');

   final fake=support.FakeIslandService(level:0);
   final marker=ValueNotifier<({Offset point,double progress})?>(null);
   final app=MaterialApp(debugShowCheckedModeBanner:false,theme:appTheme(),
     builder:(context,c)=>RepaintBoundary(key:key,child:Directionality(textDirection:TextDirection.rtl,
       child:Stack(fit:StackFit.expand,children:[c!,ValueListenableBuilder(valueListenable:marker,builder:(context,v,_) {
          if(v==null)return const SizedBox.shrink();
          final r=9+22*Curves.easeOut.transform(v.progress);
          return Positioned(left:v.point.dx-r,top:v.point.dy-r,child:IgnorePointer(child:Opacity(opacity:1-v.progress,child:Container(
            width:2*r,height:2*r,decoration:BoxDecoration(shape:BoxShape.circle,color:const Color(0x40ffb554),
            border:Border.all(width:2,color:const Color(0xffffd69a)),boxShadow:const [BoxShadow(color:Color(0x26000000),blurRadius:5)])))));
       })]))),
     home:StudyIslandPage(service:fake));
   await t.pumpWidget(app);

   await t.pump();
   for(var n=0;n<4;n++){
     await t.pump();
     await t.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:190)));
   }
   await t.pump();
   await t.pump(const Duration(milliseconds:500));
   await t.pump();
   final output=io.Platform.environment['ENCODER'];
   print('CAPTURE ${output!=null}');
   final capture=output!=null&&output.isNotEmpty;
   const fps=48;
   const ratio=30/11;
   await t.runAsync(()=>io.Directory('test/renders').create(recursive:true));
   io.Process? encoder;
   Future<String>? errors;
   var seq=0;
   if(capture){
     await t.runAsync(()async{
       encoder=await io.Process.start(output,['-y','-hide_banner','-loglevel','error','-f','rawvideo','-pixel_format','rgba',
        '-video_size','1080x2340','-framerate','$fps','-i','pipe:0','-vf','scale=out_color_matrix=bt709,format=yuv420p',
        '-c:v','libx264','-preset','veryfast','-crf','16','-threads','3','-colorspace','bt709','-color_trc','bt709','-color_primaries','bt709',
        '-movflags','+faststart','-an','test/renders/Akadmy-Island.mp4']);
       errors=encoder!.stderr.transform(utf8.decoder).join();
       encoder!.stdout.drain();
     });
   }
   Future<void> snapshot(String name)async{
     print('KEYFRAME $seq $name');
     final boundary=t.renderObject<RenderRepaintBoundary>(find.byKey(key));
     await t.runAsync(()async{
       final image=await boundary.toImage(pixelRatio:ratio).timeout(const Duration(seconds:8));
       print('PAINTED $name');
       final data=await image.toByteData(format:ui.ImageByteFormat.png).timeout(const Duration(seconds:8));
       await io.File('test/renders/$name.png').writeAsBytes(data!.buffer.asUint8List());
       image.dispose();
     });
     expect(t.takeException(),isNull);print('WROTE $name');
   }
   Future<void> frame()async{
     seq++;
     if(!capture)return;
     final boundary=t.renderObject<RenderRepaintBoundary>(find.byKey(key));
     final written=await t.runAsync(()async{
       final image=await boundary.toImage(pixelRatio:ratio).timeout(const Duration(seconds:8));
       final data=await image.toByteData(format:ui.ImageByteFormat.rawRgba).timeout(const Duration(seconds:8));
       if(data!.lengthInBytes!=1080*2340*4)throw StateError('image has ${image.width}x${image.height} pixels');
       encoder!.stdin.add(data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes));
       await encoder!.stdin.flush();
       image.dispose();
       return true;
     });
     expect(written,isTrue);
   }
   Future<void> animate(double seconds,{Offset? pointer,double speed=1})async{
     final steps=(seconds*fps).round();
     if(!capture){
       marker.value=null;
       await t.pump();
       for(int i=0;i<5;i++){await t.pump(Duration(microseconds:(seconds*200000*speed).round()));}
       expect(t.takeException(),isNull);
       seq+=steps;
       return;
     }
     for(var n=0;n<steps;n++){
       final p=n/17;
       marker.value=pointer!=null&&p<1?(point:pointer,progress:p):null;
       await t.pump(Duration(microseconds:(1000000*speed/fps).round()));
       if(n%20==0){expect(t.takeException(),isNull);}
       await frame();
     }
     marker.value=null;
   }
   Future<void> press(Finder f,{double seconds=.5,double speed=1})async{
     print('PRESS $seq $f');
     expect(f,findsWidgets);
     final pos=t.getCenter(f.first);
     await t.tapAt(pos);await t.pump();
     await animate(seconds,pointer:pos,speed:speed);
   }
   Finder id(String name)=>find.byKey(Key(name));

   Future<void> orbit(double x,double y,double duration)async{
     final start=Offset(x>0?110:282,425);
     final gesture=await t.startGesture(start);
     final steps=capture?(duration*fps).round():18;
     for(int n=0;n<steps;n++){
       final value=Curves.easeInOutCubic.transform((n+1)/steps);
       final p=start+Offset(x*value,y*value);
       await gesture.moveTo(p);
       await t.pump(Duration(microseconds:(1000000*duration/steps).round()));
       await frame();
     }
     await gesture.up();
     await t.pump();
   }
   await t.tap(id('sky-day'));
   await animate(1.18);
   await snapshot('start');
   for(int i=1;i<=3;i++){
     await press(id('study'),seconds:1.74);
     await snapshot('house$i');
   }
   await orbit(-124, -35, 1.34);
   await animate(.19);
   await orbit(124, 35, 1.58);
   await animate(.33);
   await press(id('study'),seconds:1.99);
   await snapshot('light');
   await press(id('areas'),seconds:1.56);
   await snapshot('areas');
   await press(id('close-sheet'),seconds:.66);
   await press(id('shop'),seconds:1.5);
   await snapshot('store');
   await press(id('item-cherry'),seconds:1.23);
   await snapshot('purchase');
   await press(id('buy'),seconds:2.06);
   await snapshot('island');
   await press(id('shop'),seconds:.85);
   await press(id('item-bench'),seconds:.78);
   await press(id('buy'),seconds:1.88);
   await snapshot('bench');
   await press(id('sky-night'),seconds:2.22);
   await snapshot('night');
   await press(id('sky-rain'),seconds:2.16);
   await snapshot('rain');
   await press(id('sky-day'),seconds:1.03);
   await press(id('friends'),seconds:1.39);
   await snapshot('friends');
   await press(id('friend-a'),seconds:1.35);
   await snapshot('friend');
   await orbit(-85,-12,1.42);
   await animate(.38);
   await press(id('return'),seconds:1.26);
   await snapshot('finish');
   if(capture){
     final ok=await t.runAsync(()async{
       await encoder!.stdin.close();
       final code=await encoder!.exitCode;
       print(await errors!);
       return code;
     });
     expect(ok,0);
   }
   await t.pumpWidget(const SizedBox());
   marker.dispose();
 },timeout:const Timeout(Duration(minutes:18)));
}
