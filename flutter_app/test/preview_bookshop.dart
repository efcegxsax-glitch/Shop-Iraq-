import 'dart:convert';
import 'package:academy_app/main.dart' show appTheme;
import 'dart:io' as io;
import 'dart:ui' as ui;
import 'package:academy_app/data/admin_check.dart';
import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/points.dart';
import 'package:academy_app/data/shop_store.dart';
import 'package:academy_app/screens/shop_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter/painting.dart' as painting;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Future<List<String>> coverArt()async{
  final file=await io.File('test/shelf_covers.webp').readAsBytes();
  final codec=await ui.instantiateImageCodec(file);
  final atlas=(await codec.getNextFrame()).image;
  final w=atlas.width/3,h=atlas.height/2;
  final covers=<String>[];
  for(var i=0;i<6;i++){
    final rec=ui.PictureRecorder();
    final canvas=Canvas(rec);
    final src=Rect.fromLTWH((i%3)*w+3,(i~/3)*h+3,w-6,h-6);
    canvas.drawImageRect(atlas,src,const Rect.fromLTWH(0,0,340,510),Paint()..filterQuality=FilterQuality.high);
    final page=await rec.endRecording().toImage(340,510);
    final data=await page.toByteData(format:ui.ImageByteFormat.png);
    covers.add('data:image/png;base64,${base64Encode(data!.buffer.asUint8List())}');
    page.dispose();
  }
  atlas.dispose();
  codec.dispose();
  return covers;
}

void main(){
 testWidgets('Bookshop motion demo using a local catalogue and a mock wallet',(t)async{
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
   final s=ShopStore.instance;
   SharedPreferences.setMockInitialValues({'auth_uid':'reader','auth_refresh':'sample'});
   AdminCheck.debugValue=false;
   Points.instance.debugServer=() async=>DateTime.now().millisecondsSinceEpoch;
   var premium=true;
   Auth.instance.clientForTest=MockClient((r)async{
     if(r.url.path.endsWith('/token'))return http.Response(jsonEncode({'id_token':'sample','refresh_token':'sample','expires_in':'3600'}),200);
     if(r.method!='GET')return http.Response('null',403);
     final value=r.url.path.endsWith('points.json')?132000:r.url.path.contains('/premium/')&&premium?{'at':1}:null;
     return http.Response(jsonEncode(value),200);
   });
   await Auth.instance.restore();
   final covers=(await t.runAsync(coverArt))!;
   Future<String> sampleArt(String key) async{
      final bytes=await rootBundle.load('assets/icons/$key.webp');
      return 'data:image/webp;base64,${base64Encode(bytes.buffer.asUint8List(bytes.offsetInBytes,bytes.lengthInBytes))}';
   }
   final pictures=[covers[0],await sampleArt('notes'),await sampleArt('edit'),covers[1],covers[3],covers[4],covers[2],covers[5]];
   const names=['ملزمة الأحياء للسادس العلمي','دفتر ملاحظات سلك','قلم رصاص للرسم','كتاب الفيزياء','ملزمة الرياضيات','كتاب اللغة العربية','ملزمة الكيمياء','كتاب الإنكليزي'];
   s.setSample(cats:[{'id':'s','n':'الملازم'},{'id':'p','n':'قرطاسية'},{'id':'t','n':'الكتب'},{'id':'n','n':'الدفاتر'}],items:[
     for(var i=0;i<8;i++){'id':'m$i','cat':const ['s','n','p','t','s','t','s','t'][i],
       'n':names[i], 'd':i==1?'دفتر ١٠٠ ورقة مع غلاف مقوّى.':i==2?'قلم خشبي للكتابة والرسم.':'شرح الفصول مع أسئلة وزارية محلولة وتدريبات للمراجعة.',
       'img':pictures[i],'pd':[6500,3000,1000,8000,15000,7000,9500,5500][i]}
   ]);
   for(var i=0;i<8;i++){s.full['m$i']=pictures[i];}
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
     home:const ShopPage(tab:'shop'));
   await t.pumpWidget(app);
   Future<void> prepare()async{
     await t.pumpAndSettle();
     await t.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:550)));
     await t.pumpAndSettle();
   }
   await prepare();
   Future<void> snapshot(String name)async{
     final boundary=t.renderObject<RenderRepaintBoundary>(find.byKey(key));
     await expectLater(boundary.toImage(pixelRatio:2.5),matchesGoldenFile('renders/$name.png'));
   }
   // Draw the actual Flutter render tree at a fixed time step. Reuse still
   // frames without changing animation timing.
   final plan=<int>[];
   await t.runAsync(()=>io.Directory('movie').create(recursive:true));
   var seq=0;
   Future<void> frame(int copies)async{
     final boundary=t.renderObject<RenderRepaintBoundary>(find.byKey(key));
     final image=await boundary.toImage(pixelRatio:30/11);
     final raw=await t.runAsync(()async{
       final data=await image.toByteData(format:ui.ImageByteFormat.png);
       await io.File('movie/src$seq.png').writeAsBytes(data!.buffer.asUint8List());
       image.dispose();
       return true;
     });
     expect(raw,isTrue);
     for(var n=0;n<copies;n++){plan.add(seq);}
     seq++;
   }
   Future<void> hold(double seconds)async{
     await t.pumpAndSettle();
     await frame((48*seconds).round());
   }
   Future<void> animate(double seconds,{Offset? pointer,void Function(double t)? step})async{
     final steps=(seconds*48).round();
     for(var n=0;n<steps;n++){
       final v=(n+1)/steps;
       final p=n/18;
       if(step!=null)step(v);
       if(pointer!=null&&p<1){
         marker.value=(point:pointer,progress:p);
       }else{
         marker.value=null;
       }
       await t.pump(const Duration(microseconds:20833));
       await frame(1);
     }
     marker.value=null;
   }
   Future<void> press(Finder f,{double seconds=.5})async{
     expect(f,findsWidgets);
     final pos=t.getCenter(f.first);
     await t.tapAt(pos);
     await t.pump();
     await animate(seconds,pointer:pos);
   }

   await snapshot('entry');
   await t.tap(find.text('مكتبة أكاديمي'));
   await prepare();
   await snapshot('library');
   await hold(1.95);
   await press(find.byTooltip('حفظ').first);
   await hold(.42);
   await press(find.text('المحفوظات'));
   await hold(.85);
   await snapshot('saved');
   await press(find.text('تسوّق'));
   await hold(.4);
   await press(find.text('قرطاسية').first);
   await hold(.9);
   await snapshot('stationery');
   await press(find.byTooltip('أضف للسلة').first);
   await hold(.82);
   await press(find.text('الكل').first);
   await hold(.55);
   await press(find.byTooltip('عرض شبكي'));
   await prepare();
   await snapshot('grid');
   await hold(1.13);
   final scroller=find.descendant(of:find.byType(AkadmyLibraryPage),matching:find.byType(CustomScrollView)).first;
   final controller=t.widget<CustomScrollView>(scroller).controller!;
   final travel=controller.position.maxScrollExtent.clamp(0.0,340.0);
   await animate(1.15,step:(v)=>controller.jumpTo(travel*Curves.easeInOutCubic.transform(v)));
   await hold(.88);
   await animate(.81,step:(v)=>controller.jumpTo(travel*(1-Curves.easeInOutCubic.transform(v))));
   await hold(.6);
   await press(find.text('ملزمة الأحياء للسادس العلمي'),seconds:.55);
   await prepare();
   await snapshot('detail');
   await hold(1);
   await press(find.text('أضف للسلة').last,seconds:.65);
   await hold(.83);
   await press(find.text('عرض السلة (2)'),seconds:.55);
   await prepare();
   await snapshot('cart');
   await hold(1.55);
   await press(find.text('إكمال الطلب'),seconds:.55);
   await prepare();
   await snapshot('checkout');
   await hold(.95);
   await press(find.text('75,000 نقطة'));
   await hold(1.75);
   await snapshot('premium');
   await t.runAsync(()=>io.File('movie/plan.json').writeAsString(jsonEncode(plan)));
   await t.pumpWidget(const SizedBox());
   marker.dispose();
 },timeout:const Timeout(Duration(minutes:10)));
}
