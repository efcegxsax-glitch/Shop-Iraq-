import 'dart:convert';
import 'dart:ui' as ui;
import 'package:academy_app/data/admin_check.dart';
import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/shop_store.dart';
import 'package:academy_app/data/shop_checkout.dart';
import 'package:academy_app/screens/shop_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'akadmy_library_test.dart' show FakeCheckout;

void main(){
 testWidgets('Library review with local sample covers only', (t) async{
   t.view.devicePixelRatio=1;
   t.view.physicalSize=const Size(405,880);
   addTearDown(t.view.reset);
   final font=FontLoader('Tajawal');
   for (final name in ['Regular','Medium','Bold','ExtraBold']){
     font.addFont(rootBundle.load('assets/fonts/Tajawal-$name.ttf'));
   }
   await font.load();
   await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
   const key=ValueKey('frame');
   final s=ShopStore.instance;
   SharedPreferences.setMockInitialValues({});
   AdminCheck.debugValue=false;
   Auth.instance.uid='student';
   final names=['الأحياء','الفيزياء','الرياضيات','الكيمياء'];
   final colors=[0xff00544a,0xff1a3263,0xff8d3b27,0xff47346b];
   final icons=[Icons.eco_outlined,Icons.bolt_rounded,Icons.architecture,Icons.science_outlined];
   final covers=<String>[];
   for(int i=0;i<4;i++){
     final accent=Color(colors[i]);
     await t.pumpWidget(MaterialApp(theme:ThemeData(fontFamily:'Tajawal'),home:Scaffold(body:Center(child:RepaintBoundary(key:key,child:
       SizedBox.square(dimension:320,child:Center(child:Transform.rotate(angle:-.08,child:
         Container(width:185,height:255,clipBehavior:Clip.antiAlias,decoration:BoxDecoration(
           borderRadius:BorderRadius.circular(7),boxShadow:const [BoxShadow(color:Color(0x40000000),blurRadius:16,offset:Offset(0,11))],
           gradient:LinearGradient(colors:[accent,Color.lerp(accent,Colors.black,.42)!],begin:Alignment.topLeft,end:Alignment.bottomRight)),
           child:Stack(alignment:Alignment.center,children:[
             for(final r in [158.0,190.0,220.0,250.0,290.0])
               Positioned(top:150-r/2,child:Container(width:r,height:r,decoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(color:const Color(0x35ebd7a6))))),
             Positioned(left:8,top:0,bottom:0,child:Container(width:3,color:Colors.black26)),
             Positioned(right:0,top:0,bottom:0,child:Container(width:4,color:Colors.white30)),
             Column(mainAxisAlignment:MainAxisAlignment.center,children:[
               const Text('أكاديمي',style:TextStyle(color:Color(0xffffd285),fontSize:17,fontWeight:FontWeight.w800)),
               Text(names[i],style:const TextStyle(color:Colors.white,fontSize:32,fontWeight:FontWeight.w800)),
               const SizedBox(height:22),
               Icon(icons[i],size:89,color:const Color(0xffffd285)),
               const SizedBox(height:20),
               const Text('السادس العلمي',style:TextStyle(color:Colors.white,fontSize:15,fontWeight:FontWeight.bold)),
             ]),
           ]))))))))));
     await t.pumpAndSettle();
     final boundary=t.renderObject<RenderRepaintBoundary>(find.byKey(key));
     final data=await t.runAsync(()async=> (await boundary.toImage(pixelRatio:1.75)).toByteData(format:ui.ImageByteFormat.png));
     covers.add('data:image/png;base64,${base64Encode(data!.buffer.asUint8List())}');
   }
   s.setSample(cats:[{'id':'s','n':'الملازم'},{'id':'t','n':'الكتب'}],items:[
     for(var i=0;i<4;i++){'id':'m$i','cat':i%2==0?'s':'t','n':['ملزمة الأحياء','كتاب الفيزياء','ملزمة الرياضيات','كتاب الكيمياء'][i],
     'img':covers[i],'pd':[6500,8000,10000,4500][i]}
   ]);
   s.cart={'m0':1};
   Widget app(Widget page)=>MaterialApp(
    theme:ThemeData(fontFamily:'Tajawal',colorSchemeSeed:const Color(0xff1c5b3a)),
    builder:(context,c)=>RepaintBoundary(key:key,child:Directionality(textDirection:TextDirection.rtl,child:c!)),home:page);
   Future<void> capture(String name)async{
     await t.pumpAndSettle();
     await t.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:600)));
     await t.pumpAndSettle();
     final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
     await expectLater(boundary.toImage(pixelRatio:2.5),matchesGoldenFile('renders/$name.png'));
   }
   await t.pumpWidget(app(const AkadmyLibraryPage()));
   await capture('library');
   await t.pumpWidget(const SizedBox());
   await t.pumpWidget(app(CartPage(checkout:FakeCheckout()..state=const ShopWallet(false,100000),sampleProfile:const {})));
   await capture('cart');
   await t.tap(find.text('إكمال الطلب'));
   await t.pumpAndSettle();
   await t.drag(find.byType(ListView).last,const Offset(0,-600));
   await capture('checkout');
   await t.pumpWidget(const SizedBox());
   await t.pumpWidget(app(CartPage(checkout:FakeCheckout()..state=const ShopWallet(true,100000),sampleProfile:const {})));
   await t.pumpAndSettle();
   await t.tap(find.text('إكمال الطلب'));
   await t.pumpAndSettle();
   await t.drag(find.byType(ListView).last,const Offset(0,-600));
   await t.pumpAndSettle();
   await t.tap(find.text('65,000 نقطة'));
   await capture('premium');
   await t.pumpWidget(const SizedBox());
   await t.pumpWidget(app(const ShopPage(tab:'shop')));
   await capture('shop');
   await t.pumpWidget(const SizedBox());
 });
}
