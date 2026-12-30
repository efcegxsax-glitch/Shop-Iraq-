import 'dart:math' as m;

import 'package:material_ui/material_ui.dart';
import '../widgets/island_scene.dart';
import '../widgets/study_pet.dart';

const _ink=Color(0xff123c36),_leaf=Color(0xff05654b),_muted=Color(0xff526f64),_foam=Color(0xffe2f5ec);
const _milk=Color(0xfffffcf2),_amber=Color(0xfff9b731);
const _shadow=[BoxShadow(color:Color(0x3d0c4158),blurRadius:19,offset:Offset(0,6))];
const _names=['فراولة','كوكيز','فيونكة','تاج ذهبي','قبعة'];
const _costs=[5,10,25,50,30];
enum _Panel { pick,home,food,outfit,study,award,island }

// Review-only state. No identity, storage or wallet calls.
class CompanionPage extends StatefulWidget{
  const CompanionPage({super.key});
  @override State<CompanionPage> createState()=>_CompanionState();
}
class _CompanionState extends State<CompanionPage> with TickerProviderStateMixin{
  late final wind=AnimationController(vsync:this,duration:const Duration(seconds:24))..repeat();
  late final move=AnimationController(vsync:this,value:1,duration:const Duration(milliseconds:2120));
  late final pop=AnimationController(vsync:this,value:1,duration:const Duration(milliseconds:463));
  late final camera=AnimationController(vsync:this,value:1,duration:const Duration(milliseconds:950));
  late final study=AnimationController(vsync:this,duration:const Duration(milliseconds:2300));
  late final motion=Listenable.merge([wind,move,pop,camera,study]);
  int points=240,sessions=4,current=0,picked=0;
  final owned=<PetItem>{};
  late final Set<int> unlocked={0,1,2};
  PetItem? worn;
  PetItem product=PetItem.berry;
  _Panel panel=_Panel.pick;
  PetAct action=PetAct.idle;
  String speech='';
  double angle=.05;
  bool selected=false,grew=false,wasCookie=false;
  bool get shopping=>panel==_Panel.outfit||panel==_Panel.food;
  int get pet=>panel==_Panel.pick||panel==_Panel.award?picked:current;
  String get name=>companions[pet];
  @override void didChangeDependencies(){
    super.didChangeDependencies();
    if(MediaQuery.disableAnimationsOf(context)){wind.stop();}else if(!wind.isAnimating){wind.repeat();}
  }
  @override void dispose(){
    wind.dispose();move.dispose();pop.dispose();camera.dispose();study.dispose();super.dispose();
  }
  void act(PetAct a,[String text='']){
    if(!mounted)return;
    setState((){action=a;speech=text;});
    move.forward(from:0);
  }
  void to(_Panel p){
    setState((){
      if(p==_Panel.pick)picked=current;
      panel=p;
      if(p==_Panel.food)product=PetItem.berry;
      if(p==_Panel.outfit)product=PetItem.scarf;
      if(p==_Panel.island){camera.reverse();}else{camera.forward();}
    });
    act(PetAct.idle);
  }
  void changePet(int i){
    if(i==picked)return;
    setState((){picked=i;angle=.024;});
    pop.forward(from:0);act(i==3?PetAct.magic:PetAct.idle);
  }
  void choose(){
    if(!unlocked.contains(picked))return;
    current=picked;selected=true;
    to(_Panel.home);act(PetAct.hello,'هلا بيك! أني $name');
  }
  void buy(){
    final cost=_costs[product.index];
    final gear=panel==_Panel.outfit;
    final remove=gear&&worn==product;
    if(!gear||!owned.contains(product)){
      if(points<cost)return;
      points-=cost;
    }
    if(gear){owned.add(product);worn=remove?null:product;}
    wasCookie=product==PetItem.cookie;
    to(_Panel.home);
    if(gear){act(PetAct.dress,remove?'خزّنتها بخزانتي':'شلون طالع؟');}
    else{act(PetAct.snack,'يا سلام، طيّبة!');}
  }
  Future<void> session()async{
    to(_Panel.study);
    await study.forward(from:0);
    if(!mounted||panel!=_Panel.study)return;
    final first=sessions==4;
    setState((){
      sessions++;
      grew=first;
      if(first)unlocked.add(3);
      panel=_Panel.home;
    });
    act(PetAct.level,first?'كبر $name وياك!':'عاشت إيدك! خلّصنا جلسة');
    if(first){
      await move.forward().orCancel.catchError((_){});
      if(!mounted||panel!=_Panel.home||action!=PetAct.level)return;
      setState((){panel=_Panel.award;picked=3;});
      pop.forward(from:0);
      act(PetAct.magic);
    }
  }
  void back(){
    if(shopping||panel==_Panel.award||panel==_Panel.study||panel==_Panel.island||panel==_Panel.pick&&selected){
      if(panel==_Panel.study)study.stop();
      to(_Panel.home);
    }else if(panel==_Panel.home){to(_Panel.island);}
    else{Navigator.of(context).maybePop();}
  }
  Widget txt(String s,double size,{Color color=_ink,bool title=false,bool white=false})=>FittedBox(fit:BoxFit.scaleDown,
    child:Text(s,maxLines:1,style:TextStyle(fontFamily:title?'Marhey':'Tajawal',fontWeight:FontWeight.w800,fontSize:size,
      height:1.27,color:white?Colors.white:color,shadows:white?[const Shadow(color:Color(0x66062b48),blurRadius:7,offset:Offset(0,2))]:null)));
  Widget gap(double h)=>SizedBox(height:h);
  Widget surface(Widget child,{double r=20,Color color=_milk,EdgeInsetsGeometry? pad,bool shadow=false,Color? edge})=>
    Container(padding:pad,decoration:BoxDecoration(borderRadius:BorderRadius.circular(r),color:color,
      boxShadow:shadow?_shadow:null,border:edge==null?null:Border.all(color:edge,width:1.7)),child:child);
  Widget tap(String id,VoidCallback? onTap,Widget child,{String? label})=>Semantics(button:true,label:label,child:
    GestureDetector(key:Key(id),behavior:HitTestBehavior.opaque,onTap:onTap,child:child));
  Widget cta(String key,String text,IconData icon,VoidCallback? fn)=>tap(key,fn,
    surface(SizedBox(height:51,child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
      Icon(icon,color:Colors.white,size:22),const SizedBox(width:7),Flexible(child:txt(text,17,color:Colors.white)),
    ])),color:fn==null?const Color(0xff64817d):_leaf,r:17));
  Widget coin({double size=23})=>Container(height:size,width:size,
    decoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(width:1.4,color:const Color(0xfff9b036)),
      gradient:const LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0xffffe265),Color(0xfff38d1b)])),
    child:Icon(Icons.star_rounded,size:size*.74,color:const Color(0xfffff9ca)));
  Widget header()=>Row(children:[
    SizedBox(width:80,child:Align(alignment:Alignment.centerRight,child:tap('back',back,
      surface(SizedBox.square(dimension:43,child:Icon(panel==_Panel.home?Icons.home_rounded:
        panel==_Panel.pick&&!selected?Icons.arrow_back_ios_new_rounded:Icons.close_rounded,
        color:_ink,size:22)),shadow:true,r:24),label:panel==_Panel.home?'جزيرتي':'رجوع'))),
    Expanded(child:txt(panel==_Panel.island?'جزيرتي الدراسية':'حيواني الدراسي',22,title:true,white:true)),
    SizedBox(width:80,child:Align(alignment:Alignment.centerLeft,child:surface(Row(mainAxisSize:MainAxisSize.min,children:[
      coin(),const SizedBox(width:6),Flexible(child:txt('$points',17)),
    ]),pad:const EdgeInsetsDirectional.fromSTEB(6,7,12,7),shadow:true))),
  ]);
  Widget tag(String text,{bool gold=false})=>surface(txt(text,13,color:gold?const Color(0xff935a10):_leaf),
    color:gold?const Color(0xffffedba):_foam,r:19,pad:const EdgeInsets.symmetric(horizontal:11,vertical:5));
  Widget line(Widget start,Widget end)=>Row(children:[
    Expanded(child:Align(alignment:AlignmentDirectional.centerStart,child:start)),
    const SizedBox(width:7),end,
  ]);
  Widget tile({required String key,required String name,required Widget image,required bool active,required VoidCallback onTap,
    bool locked=false,bool check=false,Widget? extra})=>Expanded(child:Padding(padding:const EdgeInsets.symmetric(horizontal:3.4),child:tap(key,onTap,
    AnimatedContainer(duration:const Duration(milliseconds:217),curve:Curves.easeOut,decoration:BoxDecoration(
      color:active?const Color(0xffddf5e8):locked?const Color(0xffeeeafa):Colors.white,borderRadius:BorderRadius.circular(21),
      border:Border.all(color:active?const Color(0xff1c976c):const Color(0xffeee9db),width:1.75)),
      child:Stack(alignment:Alignment.topRight,children:[
        Padding(padding:const EdgeInsets.fromLTRB(4,4,4,9),child:Column(children:[
          SizedBox(height:65,child:Center(child:FittedBox(child:image))),txt(name,15),
          if(extra!=null)...[gap(3),extra],
        ])),
        if(locked||active||check)Padding(padding:const EdgeInsets.all(4),child:CircleAvatar(radius:9.3,
          backgroundColor:locked?const Color(0xff8566b9):_leaf,child:Icon(locked?Icons.lock_rounded:Icons.check_rounded,size:12,color:Colors.white))),
      ])))));
  Widget selection(){
    final open=unlocked.contains(picked);
    return Column(mainAxisSize:MainAxisSize.min,children:[
      line(txt('اختار رفيقك',21,title:true),tag(picked==3?'رفيق نادر':'يكبر بدراستك',gold:picked==3)),
      gap(13),Row(children:[
        for(int i=0;i<4;i++)tile(key:'pick$i',name:companions[i],image:PetPortrait(kind:i,size:69),
          active:i==picked,locked:!unlocked.contains(i),onTap:()=>changePet(i)),
      ]),
      gap(15),cta('adopt',open?'اختار $name':'أكمل 5 جلسات حتى تفتح زمرد',open?Icons.pets_rounded:Icons.lock_rounded,open?choose:null),
    ]);
  }
  Widget actionCard(String key,String label,Widget image,VoidCallback doIt,Color color)=>Expanded(child:
    Padding(padding:const EdgeInsets.symmetric(horizontal:4),child:tap(key,doIt,surface(
      SizedBox(height:74,child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[image,txt(label,14)])),color:color,r:20))));
  Widget home(){
    final level=1+sessions~/5;
    final next=(level*5-sessions)*25;
    return Column(mainAxisSize:MainAxisSize.min,children:[
      Row(children:[
        tap('collection',()=>to(_Panel.pick),Row(mainAxisSize:MainAxisSize.min,children:[
          txt(name,21,title:true),const SizedBox(width:5),const Icon(Icons.expand_more_rounded,size:22,color:_ink),
        ])),const SizedBox(width:7),tag('المستوى $level',gold:true),const SizedBox(width:10),
        Expanded(child:Align(alignment:Alignment.centerLeft,child:txt('$next دقيقة للنمو',13,color:_muted))),
      ]),gap(10),
      ClipRRect(borderRadius:BorderRadius.circular(7),child:TweenAnimationBuilder<double>(
        tween:Tween(end:sessions%5/5),duration:const Duration(milliseconds:380),builder:(ctx,value,_)=>
          LinearProgressIndicator(value:value,minHeight:8,backgroundColor:const Color(0xffe3eee2),color:const Color(0xff26b784)))),
      gap(15),
      Row(children:[
        actionCard('food','أكل',const PetPortrait(item:PetItem.berry,size:47),()=>to(_Panel.food),const Color(0xffffe8df)),
        actionCard('play','نلعب',const PetPortrait(toy:true,size:47),()=>act(PetAct.play,'يلا نلعب!'),const Color(0xffe1f3ff)),
        actionCard('wear','ملابس',const PetPortrait(item:PetItem.crown,size:47),()=>to(_Panel.outfit),const Color(0xffffefc8)),
      ]),gap(15),
      cta('session','ادرس ويا $name  •  25 دقيقة',Icons.play_arrow_rounded,session),
    ]);
  }
  Widget shop(){
    final gear=panel==_Panel.outfit;
    final items=gear?[PetItem.scarf,PetItem.cap,PetItem.crown]:[PetItem.berry,PetItem.cookie];
    final pay=!owned.contains(product);
    final price=_costs[product.index];
    final enough=!pay||points>=price;
    final label=pay?(gear?'اشتري ولبّسه':'اشتري واطعمه'):worn==product?'رجّع للخزانة':'لبّسه';
    return Column(mainAxisSize:MainAxisSize.min,children:[
      line(txt(gear?'خزانة $name':'وجبة $name',20,title:true),
        pay&&enough?tag('يبقى ${points-price} نقطة'):tag(enough?'ملكك':'الرصيد ما يكفي')),
      gap(9),Row(children:[for(final p in items)tile(key:p.name,name:_names[p.index],
        image:PetPortrait(item:p,size:70),active:product==p,check:owned.contains(p),
        extra:owned.contains(p)?txt('ملكك',13,color:_leaf):Row(mainAxisAlignment:MainAxisAlignment.center,
          children:[coin(size:15),const SizedBox(width:3),txt('${_costs[p.index]}',14)]),
        onTap:(){setState(()=>product=p);if(gear)act(PetAct.dress);})]),
      gap(12),cta('buy',pay?'$label بـ $price نقطة':label,pay?Icons.shopping_bag_rounded:Icons.check_circle_rounded,enough?buy:null),
    ]);
  }
  Widget focusCard()=>AnimatedBuilder(animation:study,builder:(context,_){
    final elapsed=(study.value*25).floor();
    return Column(mainAxisSize:MainAxisSize.min,children:[
      tag('محاكاة جلسة دراسية'),gap(11),txt('ندرس سوا',21,title:true),
      gap(10),txt('$elapsed من 25 دقيقة',18,color:_leaf),gap(12),
      LinearProgressIndicator(value:study.value,color:_leaf,backgroundColor:_foam,borderRadius:BorderRadius.circular(9),minHeight:10),
      gap(10),txt('الجلسة الخامسة تفتح رفيق نادر',14,color:_muted),
    ]);
  });
  Widget award()=>Column(mainAxisSize:MainAxisSize.min,children:[
    tag('أنجزت 5 جلسات دراسية',gold:true),gap(11),
    txt('انفتح زمرد!',26,title:true),gap(5),txt('تنين نادر صار من رفاق جزيرتك',16,color:_muted),
    gap(16),cta('rare','اختار زمرد',Icons.auto_awesome_rounded,choose),
    gap(12),tap('later',back,txt('خلّيني ويا ${companions[current]}',15,color:_leaf)),
  ]);
  Widget panelCard(){
    final content=switch(panel){
      _Panel.pick=>selection(),
      _Panel.food||_Panel.outfit=>shop(),
      _Panel.home=>home(),
      _Panel.study=>focusCard(),
      _Panel.award=>award(),
      _Panel.island=>Column(mainAxisSize:MainAxisSize.min,children:[
        line(txt('$name على جزيرتك',18,title:true),tag('المستوى ${1+sessions~/5}')),
        gap(18),cta('open','اقترب من $name',Icons.pets_rounded,(){to(_Panel.home);act(PetAct.hello,'هلا برجعتك!');}),
      ]),
    };
    return KeyedSubtree(key:ValueKey(panel),child:surface(content,r:31,shadow:true,
      pad:const EdgeInsets.fromLTRB(16,17,16,16)));
  }
  Widget feedback(double f){
    final award=panel==_Panel.award;
    final tip=panel==_Panel.home&&speech.isNotEmpty&&f<.999;
    if(!tip&&!award)return const SizedBox.shrink();
    final k=award?1.0:m.min(1.0,m.min(f*8,(1-f)*6));
    return Opacity(opacity:k,child:Transform.scale(scale:.86+.14*k,child:Column(mainAxisSize:MainAxisSize.min,children:[
      surface(Row(mainAxisSize:MainAxisSize.min,children:[
        Icon(award||action==PetAct.level?Icons.auto_awesome_rounded:Icons.favorite_rounded,
          color:award||action==PetAct.level?_amber:const Color(0xffec6573),size:20),
        const SizedBox(width:7),Flexible(child:txt(award?'رفيق نادر جديد':speech,16)),
      ]),pad:const EdgeInsets.symmetric(vertical:11,horizontal:18),shadow:true,r:22),
      if(!award)Transform.translate(offset:const Offset(17,-5),child:Transform.rotate(angle:.785,child:const ColoredBox(color:_milk,child:SizedBox.square(dimension:11)))),
    ])));
  }
  @override Widget build(BuildContext context)=>Directionality(textDirection:TextDirection.rtl,child:
    Scaffold(backgroundColor:const Color(0xff5ccbdc),body:LayoutBuilder(builder:(ctx,box){
      final h=box.maxHeight,w=box.maxWidth,pad=MediaQuery.paddingOf(context);
      final footer=m.min(428.0,m.min(w-28,(h-pad.vertical)*.455));
      final bottom=pad.bottom+(h>730?21.0:10.0);
      return Stack(fit:StackFit.expand,children:[
        AnimatedBuilder(animation:camera,builder:(ctx,_)=>PetIslandBackdrop(wind:wind,focus:Curves.easeInOutCubic.transform(camera.value))),
        const IgnorePointer(child:DecoratedBox(decoration:BoxDecoration(gradient:LinearGradient(
          begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[Color(0x89052d54),Color(0x00052d54)],stops:[0,.19])))),
        AnimatedBuilder(animation:motion,builder:(ctx,_){
          final t=wind.value*24,f=move.value;
          final q=.28+.72*Curves.easeOutBack.transform(pop.value);
          final growth=panel==_Panel.award||pet==3?0.0:sessions<5?0.0:
            grew&&action==PetAct.level?Curves.easeInOut.transform(f):1.0;
          return RepaintBoundary(child:CustomPaint(size:Size.infinite,painter:PetPaint(
            kind:pet,time:t,act:action,effect:f,growth:growth,angle:angle,
            item:panel==_Panel.outfit?product:panel==_Panel.pick||panel==_Panel.award?null:worn,
            cookie:wasCookie,focus:Curves.easeInOutCubic.transform(camera.value),switchScale:q)));
        }),
        Positioned(top:h*.221,height:h*.39,left:w*.12,right:w*.12,child:GestureDetector(key:const Key('pet'),
          behavior:HitTestBehavior.opaque,onHorizontalDragUpdate:(d)=>setState(()=>angle=(angle+d.delta.dx*.007).clamp(-.58,.58)),
          onHorizontalDragEnd:(_)=>setState(()=>angle=angle.clamp(-.58,.58)),
          onTap:(){
            if(panel==_Panel.island){to(_Panel.home);act(PetAct.hello,'هلا برجعتك!');}
            else if(panel==_Panel.home||panel==_Panel.pick){act(PetAct.love,'أحب أدرس وياك!');}
          })),
        Positioned(left:16,right:16,top:pad.top+(h>720?24:8),child:header()),
        Positioned(left:24,right:24,top:h*.135,child:Center(child:AnimatedBuilder(animation:move,builder:(ctx,_)=>feedback(move.value)))),
        Positioned(left:(w-footer)/2,width:footer,bottom:bottom,child:FittedBox(alignment:Alignment.bottomCenter,child:SizedBox(width:368,child:
          AnimatedSwitcher(duration:const Duration(milliseconds:328),switchInCurve:Curves.easeOutCubic,
            switchOutCurve:Curves.easeInCubic,layoutBuilder:(cur,old)=>Stack(alignment:Alignment.bottomCenter,children:[...old,?cur]),
            transitionBuilder:(child,a)=>FadeTransition(opacity:a,child:SlideTransition(position:Tween<Offset>(begin:const Offset(0,.19),end:Offset.zero).animate(a),child:child)),
            child:panelCard())))),
      ]);
    })));
}
