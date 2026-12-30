import 'dart:math' as m;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';

const companions=['مشمش','لوز','توت','زمرد'];
enum PetAct { idle,hello,love,snack,level,magic,play,dress }
enum PetItem { berry,cookie,scarf,crown,cap }

// Pet-local X points right, Y up and Z towards the player.
// Each joint owns a rigid, orthonormal basis. All normals are transformed
// with the joint so light stays on the left as the model turns around.
const _pi=m.pi;
double _sat(double x)=>x.clamp(0.0,1.0);
double _ease(double x)=>Curves.easeInOut.transform(_sat(x));
double _pulse(double x)=>m.sin(_pi*_sat(x));
const _one=_Vec(1,0,0),_two=_Vec(0,1,0),_three=_Vec(0,0,1),_zero=_Vec(0,0,0);
class _Vec{
  final double x,y,z;
  const _Vec(this.x,this.y,this.z);
  _Vec operator +(_Vec b)=>_Vec(x+b.x,y+b.y,z+b.z);
  _Vec operator -(_Vec b)=>_Vec(x-b.x,y-b.y,z-b.z);
  _Vec operator *(double v)=>_Vec(x*v,y*v,z*v);
  _Vec get unit=>this*(1/m.sqrt(m.max(.000001,x*x+y*y+z*z)));
}
class _Joint{
  final _Vec at,x,y,z;
  const _Joint([this.at=_zero,this.x=_one,this.y=_two,this.z=_three]);
  _Vec turn(_Vec v)=>x*v.x + y*v.y + z*v.z;
  _Vec point(double a,double b,double c)=>at+x*a+y*b+z*c;
  _Joint move(double a,double b,double c)=>_Joint(point(a,b,c),x,y,z);
  _Joint yaw(double r){final c=m.cos(r),s=m.sin(r);return _Joint(at,x*c-z*s,y,x*s+z*c);}
  _Joint roll(double r){final c=m.cos(r),s=m.sin(r);return _Joint(at,x*c+y*s,y*c-x*s,z);}
  _Joint nod(double r){final c=m.cos(r),s=m.sin(r);return _Joint(at,x,y*c+z*s,z*c-y*s);}
}
int _tint(int one,int two,double t){
  final a=_sat(t);
  int channel(int i)=>(((one>>i)&255)*(1-a)+((two>>i)&255)*a).round();
  return (channel(16)<<16)|(channel(8)<<8)|channel(0);
}
int _shade(int rgb,_Vec normal,double ao,double gloss){
  final n=normal.unit;
  final l=(-.48*n.x+.74*n.y+.47*n.z);
  final soft=_sat(.58+.50*l);
  final edge=m.pow(1-_sat(n.z),3).toDouble();
  final spec=m.pow(_sat(-.32*n.x+.44*n.y+.838*n.z),24)*gloss;
  final rim=(.1+.23*_sat(n.y+.1))*edge;
  final a=(.50+.56*soft+.04*n.y)*ao;
  final shade=1-soft;
  int ch(int c,double b,double warm)=>((c*a*(1-shade*warm)+b*shade)*(1-rim)+255*(rim+spec)).round().clamp(0,255);
  return 0xff000000|(ch((rgb>>16)&255,29,0)<<16)|(ch((rgb>>8)&255,16,.15)<<8)|ch(rgb&255,31,.075);
}
typedef _Skin=int Function(double x,double y,double z);
class _Sculpture{
  final Canvas canvas;
  final Offset anchor;
  final double scale;
  final bool small;
  final positions=<double>[],depths=<double>[],colors=<int>[];
  final faces=<int>[];
  final order=<int>[];
  // Keep the parts of each articulated joint together at contact seams.
  int layer=0;
  _Sculpture(this.canvas,this.anchor,this.scale):small=scale<30;
  int add(_Vec v,int color){
    // Weak perspective keeps very small thumbnails readable.
    final q=scale*8/(8-v.z);
    positions.add(anchor.dx+v.x*q);positions.add(anchor.dy-v.y*q);
    depths.add(v.z);colors.add(color);return colors.length-1;
  }
  void tri(int a,int b,int c,{bool both=false}){
    final i=a*2,j=b*2,k=c*2;
    final winding=(positions[j]-positions[i])*(positions[k+1]-positions[i+1])-(positions[k]-positions[i])*(positions[j+1]-positions[i+1]);
    if(!both&&winding>=0){return;}
    final z=layer*500000+((depths[a]+depths[b]+depths[c])*15000).round();
    order.add((z<<20)|faces.length);
    faces.add(a);faces.add(b);faces.add(c);
  }
  void flush(){
    if(order.isEmpty){return;}
    order.sort();
    final indices=Uint16List(order.length*3);
    int n=0;
    for(final key in order){
      final i=key&0xfffff;
      indices[n++]=faces[i];indices[n++]=faces[i+1];indices[n++]=faces[i+2];
    }
    assert(colors.length<65536);
    final mesh=ui.Vertices.raw(ui.VertexMode.triangles,Float32List.fromList(positions),
      colors:Int32List.fromList(colors),indices:indices);
    canvas.drawVertices(mesh,BlendMode.modulate,Paint()..color=Colors.white);
    mesh.dispose();
  }
  // Parametric ellipsoids, tapered ears, tails and fabric. The longitudinal
  // derivative of the taper is included in the surface normal.
  void bulb(_Joint j,double w,double h,double d,int color,{int rings=8,int steps=16,
    double taper=0,double gloss=.026,double ao=1,_Skin? skin,double shadeTop=0}){
    final nr=small?m.max(4,rings*2~/3):rings;
    final ns=small?m.max(7,steps*2~/3):steps;
    final start=colors.length;
    for(int r=0;r<=nr;r++){
      final lat=_pi*(r/nr-.5);
      final ny=m.sin(lat),rad=m.cos(lat),f=1-taper*ny;
      for(int s=0;s<ns;s++){
        final lng=2*_pi*s/ns;
        final nx=m.sin(lng)*rad,nz=m.cos(lng)*rad;
        final norm=j.turn(_Vec(nx/w,(ny*f+rad*rad*taper)/h,nz/d));
        final rgb=skin?.call(nx,ny,nz)??color;
        final v=j.point(w*nx*f,h*ny,d*nz*f);
        add(v,_shade(rgb,norm,ao*(1-shadeTop*_sat(ny+.23)),gloss));
      }
      if(r==0)continue;
      for(int s=0;s<ns;s++){
        final i=start+(r-1)*ns+s,k=start+(r-1)*ns+(s+1)%ns;
        tri(i,k,k+ns);tri(i,k+ns,i+ns);
      }
    }
  }
  void bead(_Joint j,double r,int color,{double ao=1})=>bulb(j,r,r,r,color,steps:10,rings:6,ao:ao);
  void disk(_Joint j,double w,double h,int color,{int points=24,double shine=.04,double inner=1}){
    final mid=add(j.at,0xff000000|_tint(color,0xffffff,shine));
    for(int i=0;i<points;i++){
      final a=i*_pi*2/points;
      final r=i.isOdd?inner:1.0;
      add(j.point(m.cos(a)*w*r,m.sin(a)*h*r,0),0xff000000|color);
    }
    for(int i=0;i<points;i++){
      tri(mid,mid+i+1,mid+1+(i+1)%points,both:true);
    }
  }
}
const _cream=0xfff5dc,_pink=0xff8e88,_toast=0xf79737;
const _choc=0x5b2c21,_mint=0x20b9a0,_gold=0xffc025,_red=0xe44239;
class _Friend extends _Sculpture{
  final int kind;
  final double time,yaw,effect,growth;
  final PetAct act;
  final PetItem? wear;
  final bool cookie,headOnly;
  _Friend(super.canvas,super.anchor,super.scale,this.kind,this.time,this.yaw,this.act,this.effect,this.growth,this.wear,this.cookie,this.headOnly);
  bool get cat=>kind==0;
  bool get bun=>kind==1;
  bool get bird=>kind==2;
  bool get gem=>kind==3;
  int get fur=>const [_toast,0xfff1e1,0x366bb2,0x37cdb6][kind];
  int get pale=>const [_cream,0xfffafa,0xfffdf0,0xc9ffcc][kind];
  int get accent=>const [0xd7591d,0xffac9c,0x1c448b,0x087b81][kind];
  int get feet=>bird?0xffad26:fur;
  late final wave=act==PetAct.hello?_pulse(effect)*m.sin(effect*_pi*6):0.0;
  late final hop=switch(act){
    PetAct.hello=>_pulse(effect*2.35)*.35,
    PetAct.love=>_pulse(effect*1.6)*.27,
    PetAct.magic||PetAct.level=>_pulse((effect-.08)*1.36)*.72,
    PetAct.play=>_pulse((effect-.32)*2.75)*.64,
    PetAct.dress=>_pulse(effect*1.66)*.24,
    _=>0.0};
  late final chewing=act==PetAct.snack?_sat((effect-.38)*18)*_sat((1-effect)*7):0.0;
  late final smile=act==PetAct.love?_pulse(effect):chewing;
  late final squint=m.max(smile,_pulse(((time+1.22)%3.69-.1)/.131));
  double get hw=>bird?1.03:1.136;
  double get hh=>bird?1.02:.98;
  double get hd=>bird? 0.904:.892;
  void draw(){
    final sway=m.sin(time*2.65),breath=m.sin(time*3.45);
    final roll=act==PetAct.hello?-.116*_pulse(effect):.038*sway;
    final spin=(act==PetAct.level||act==PetAct.magic)? 0.54*m.sin(effect*_pi*2)*_pulse(effect):0.0;
    final angle=(yaw+spin+.058*m.sin(time*1.85)).clamp(-.59,.59);
    final view=const _Joint().move(0,hop,.0).nod(.115).yaw(angle);
    final body=view.move(0,.68+.018*breath+.105*growth,0).roll(roll*.49);
    final head=body.move(0,1.227+.031*breath+.094*growth,.015)
      .yaw(.118*m.sin(time*1.68)+wave*.13)
      .roll(roll+.115*smile+.042*m.cos(time*1.1))
      .nod(-.085+.165*m.sin(effect*23)*chewing+.04*sway);
    if(!headOnly){
      back(body,sway);
      torso(body,view);
    }
    face(head);
    if(wear==PetItem.crown||wear==PetItem.cap){
      layer=52;
      final start=act==PetAct.dress? 0.85*(1-_ease(effect*2.6)):0.0;
      hat(head.move(0,hh-.064+start,.036).roll(-.129).nod(.493),wear!);
    }
    flush();
  }
  void back(_Joint body,double s){
    if(cat||gem){
      const count=32,steps=16;
      final start=colors.length;
      _Vec axis(double f)=>_Vec(.41+.944*m.sin(f*1.72)+.154*m.sin(f*3.8+time*3)*f,
          -.22+f*f*(1.43+.26*growth)+.132*f*s,-.35-.10*m.sin(f*_pi)+.15*f*m.sin(time*2));
      for(int i=0;i<=count;i++){
        final f=i/count;
        final dir=(axis(f+.001)-axis(f-.001)).unit;
        final x=_Vec(dir.y,-dir.x,0).unit;
        final cap=_sat((f-.914)/.086);
        final r=(.177+.035*m.sin(f*_pi)+.018*growth)*m.sqrt(1-cap*cap);
        for(int k=0;k<steps;k++){
          final a=k*2*_pi/steps;
          final n=x*m.cos(a)+_three*m.sin(a);
          final v=axis(f)+n*r;
          final color=f>.79?pale:f>.4&&f<.514||f>.601&&f<.68?accent:fur;
          add(body.point(v.x,v.y,v.z),_shade(color,body.turn(n+dir*cap),1,.033));
        }
        if(i>0){
          final j=start+(i-1)*steps;
          for(int k=0;k<steps;k++){
            final a=j+k,b=j+(k+1)%steps;
            tri(a,b,b+steps,both:true);
            tri(a,b+steps,a+steps,both:true);
          }
        }
      }
    }
    if(bun)bulb(body.move(.24,.02,-.87),.34,.33,.34,0xffffff);
    if(gem){
      for(final sign in [-1.0,1.0]){
        final w=body.move(sign*.48,.5,-.5).yaw(sign*(.35+.31*m.sin(6*time)));
        for(int i=0;i<4;i++){
          bulb(w.move(sign*(.43+i*.08),.41-.196*i,0).roll(sign*(-.8-.21*i)),.172,.77-.077*i,.083,
            i==0?0x20a794:0x9ef6c5,taper:.41);
        }
        bead(w.move(sign*.68,.39,.04),.085,_gold);
      }
    }
  }
  void torso(_Joint body,_Joint view){
    layer=10;
    bulb(body,.805,.79+.112*growth,.657,fur,taper:.20,steps:28,rings:16,shadeTop:.39);
    layer=11;
    bulb(body.move(0,-.133,.441),.559,.569,.263,pale,steps:28,rings:18,shadeTop:.28);
    for(final sign in [-1.0,1.0]){
      layer=19;
      final foot=view.move(sign*.465,.232+hop*.1,.454).roll(sign*.12).yaw(sign*.21);
      bulb(foot,.342,.249,.384,bird?feet:pale,steps:26,rings:15);
      if(!bird){
        layer=20;
        for(final x in [-.11,.11]){
          bulb(foot.move(x,-.016,.367),.012,.041,.014,bun?0xe09996:0xe8b482,steps:8,rings:5);
        }
      }
      layer=12;
      final hello=sign>0&&act==PetAct.hello?_pulse(_sat(effect*1.7))+.77*_pulse(_sat((effect-.3)*1.42)):0.0;
      final lift=sign<0&&act==PetAct.play?_pulse((effect-.19)*2.36):0.0;
      final hug=smile*.87+chewing*.17;
      final f=m.max(hello,lift).clamp(0.0,1.0);
      final swing=sign*(.31+f*1.91+wave*.24-.78*hug+.06*m.sin(time*3));
      final arm=body.move(sign*.586,.228,.30).roll(swing).nod(-.235-.946*hug-.31*f);
      bulb(arm.move(0,-.25,0),bird? 0.17:.207,bird? 0.53:.414,.211,fur,shadeTop:.31);
      layer=13;
      final wrist=arm.move(0,-.528,.056);
      bulb(wrist,.22,.231,.223,bird?accent:pale);
      layer=14;
      if(!bird&&f>.22){
        bulb(wrist.move(0,-.015,.213),.106,.083,.034,_pink,steps:10);
        for(int k=-1;k<=1;k++){
          bulb(wrist.move(k*.096,-.120+.023*k.abs(),.159),.039,.049,.036,_pink,steps:8);
        }
      }
    }
    if(wear==PetItem.scarf){
      layer=22;
      final c=body.move(0,.27,.085);
      bulb(c,.887,.228,.751,0x06785f,steps:28,rings:11);
      layer=23;
      bulb(c.move(-.235,-.284,.723).roll(-.47),.14,.37,.084,0x03846c,steps:14);
      for(final k in [-1.0,1.0]){
        bulb(c.move(k*.184,-.064,.781).roll(.13*k),.18,.154,.08,_mint);
      }
      layer=24;
      bulb(c.move(0,-.075,.855),.135,.14,.074,_gold);
    }
  }
  double surface(double x,double y)=>hd*m.sqrt(m.max(.004,1-x*x/(hw*hw)-y*y/(hh*hh)));
  // A curved patch follows the face, including around the cheeks and brow.
  void patch(_Joint h,double x,double y,double w,double r,int color,{double lift=.014,
    double slant=0,double taper=0, double glow=0,int count=20,int layers=3}){
    final s=m.sin(slant),c=m.cos(slant);
    final first=colors.length;
    for(int k=0;k<=layers;k++){
      final f=k/layers;
      for(int i=0;i<count;i++){
        final a=i*_pi*2/count;
        final q=m.cos(a)*w*f*(1-taper*m.sin(a)*f),b=m.sin(a)*r*f;
        final u=x+c*q-s*b,v=y+s*q+c*b;
        final z=surface(u,v);
        final n=h.turn(_Vec(u/hw/hw,v/hh/hh,z/hd/hd));
        final rgb=glow!=0?_tint(color,fur,m.pow(f,2).toDouble()*glow):color;
        add(h.point(u,v,z+lift),_shade(rgb,n,1,0));
      }
      if(k==0)continue;
      for(int i=0;i<count;i++){
        final prev=first+(k-1)*count,idx=prev+i,next=prev+(i+1)%count;
        tri(idx,idx+count,next+count);
        if(k>1)tri(idx,next+count,next);
      }
    }
  }
  void strokeFace(_Joint h,double x,double y,double width,double bend,double thick,int color,{double offset=.03,int steps=9}){
    final start=colors.length;
    for(int i=0;i<=steps;i++){
      final t=i*2/steps-1;
      for(final sign in [-1.0,1.0]){
        final u=x+t*width,b=y+bend*(1-t*t)+sign*thick*(1-.56*t*t);
        final v=h.point(u,b,surface(u,b)+offset);
        add(v,0xff000000|color);
      }
      final j=start+2*i;
      if(i>0){tri(j-2,j,j+1);tri(j-2,j+1,j-1);}
    }
  }
  void face(_Joint h){
    for(final sign in [-1.0,1.0]){
      layer=25;
      final twitch=.115*_pulse((time%2.97-.31)/.36)+wave*.06;
      if(cat){
        final e=h.move(sign*.74,.657,-.072).roll(-sign*(.544+twitch));
        bulb(e,.414,.649,.287,fur,taper:.50,steps:20,rings:15);
        layer=26;
        bulb(e.move(0,.092,.115),.263,.438,.158,accent,taper:.48,steps:21,rings:15);
        layer=27;
        bulb(e.move(0,.079,.152),.233,.417,.165,_pink,taper:.48,steps:18,rings:14);
      }else if(bun){
        final e=h.move(sign*.448,.678,-.129).roll(-sign*(.205+twitch+.135*m.sin(time*3+sign)));
        bulb(e.move(0,.497,0),.278,.78,.237,fur,taper:-.126,steps:18,rings:16);
        layer=26;
        bulb(e.move(0,.529,.142),.164,.62,.119,_pink,steps:17,rings:14);
      }else if(gem){
        final e=h.move(sign*.757,.548,-.036).roll(-sign*(.88+twitch));
        bulb(e.move(0,.199,0),.246,.565,.151,0x199787,taper:.32,steps:18);
        layer=26;
        bulb(e.move(0,.192,.038),.156,.419,.13,0x87f1bc,taper:.5);
        layer=27;
        final horn=h.move(sign*.53,.832,-.043).roll(-sign*.32);
        bulb(horn.move(0,.13,0),.174,.397,.154,0xffc133,taper:.508,rings:13);
        bulb(horn.move(0,.074,0),.2,.046,.191,0xffdd6a);
      }else{
        bulb(h.move(sign*.115,.94,0).roll(-sign*.59),.094,.247,.097,fur);
      }
    }
    layer=30;
    bulb(h,hw,hh,hd,fur,steps:small?42:80,rings:small?22:48,skin:(x,y,z){
      final mid=(bird? 0.52:bun?-.30:cat?-.22:-.38);
      final curve=bird? 0.98*x.abs()-1.87*x*x:.126*m.cos(x*5.6)-.154*x*x;
      final amount=_sat((mid-y+curve)*8.75+(z-.5)*.9)*_sat((z-.19)*4);
      return _tint(fur,pale,amount);
    });
    layer=31;
    if(cat){
      for(int i=-1;i<=1;i++){
        patch(h,.206*i,.750+.045*i.abs(),.073,i==0? 0.196:.128,0xe0641d,slant:i*.1,layers:5);
      }
    }
    if(gem){
      for(int i=-1;i<=1;i++){
        patch(h,.155*i,.607-.085*i.abs(),i==0? 0.08:.049,i==0? 0.122:.075,0xffde6b,taper:.28);
      }
    }
    for(final sign in [-1.0,1.0]){
      layer=31;
      if(cat){
        for(final y in [.022,.178]){
          patch(h,sign*.935,y,.121,.043,0xe17126,slant:sign*.21);
        }
      }
      if(!bird){strokeFace(h,sign*.476,.292,.085,.037,.022,gem?0x176965:bun?0xce8274:0x8f441b);}
      patch(h,sign*.742,-.211,.157,.098,bird?0xff897e:0xff7771,glow:bird? 0.13:.78,layers:6);
      layer=32;
      if(!small){
        patch(h,sign*.761,-.179,.035,.013,0xffddbd,lift:.026);
      }
      layer=33;
      eye(h,sign);
    }
    layer=36;
    if(bird){
      bulb(h.move(0,-.20,hd+.042),.165,.112,.153,0xffac11,taper:-.19);
      layer=37;
      bulb(h.move(0,-.168,hd+.098),.151,.071,.121,0xffc340);
    }else{
      if(gem){
        patch(h,0,-.285,.387,.227,pale,lift:.023);
        layer=37;
        for(final sign in [-1.0,1.0]){
          patch(h,sign*.091,-.178,.031,.045,0x17644e,lift:.034);
        }
      }else{
        patch(h,0,-.246,.416,.196,pale,lift:.022);
        layer=37;
        bulb(h.move(0,-.146,hd+.038),.088,.066,.063,bun?0xf27979:_choc,taper:-.39,gloss:.15);
      }
      layer=38;
      if(smile>.30||act==PetAct.hello&&effect<.67||gem){
        final y=gem?-.312:-.291;
        patch(h,0,y,.139,.087+smile*.02,0x542328,lift:.050,taper:-.39);
        layer=39;
        patch(h,0,y-.045,.079,.041,0xff8792,lift:.062);
      }else{
        for(final sign in [-1.0,1.0]){
          strokeFace(h,sign*.087,-.223,.086,-.054,.018,0x572b23,offset:.051);
        }
        if(bun)patch(h,0,-.275,.037,.047,0xffffff,lift:.061);
      }
      if(cat&&!small){
        for(final sign in [-1.0,1.0]){
          for(int i=0;i<3;i++){
            patch(h,sign*(.249+.066*(i%2)),-.209-.072*(i~/2),.014,.014,0xcf9558,lift:.034,count:9);
          }
        }
      }
    }
  }
  void eye(_Joint h,double s){
    final x=s*(bird? 0.386:.464),y=bird?-.006:-.014;
    final brown=gem?0x143a42:bird?0x162846:0x351e21;
    final open=1-_ease(squint);
    if(open<.18){
      strokeFace(h,x,y-.019,.131,.072,.034,brown,offset:.037,steps:14);return;
    }
    final e=h.move(x,y,surface(x,y)+.026).yaw(s*.286);
    bulb(e,.175,.208*open,.09,brown,steps:22,rings:14,gloss:0,skin:(a,b,c){
      return _tint(brown,gem?0x39ccb9:bird?0x418dc4:0xc07932,_sat(-b)*.85);
    });
    layer=34;
    bulb(e.move(0,.023*open,.04),.143,.167*open,.077,0x1d1720,steps:19,rings:11,gloss:.04);
    layer=35;
    bulb(e.move(-.047,.092*open,.112),.051,.057*open,.021,0xfffefa,steps:13,rings:9);
    bulb(e.move(.061,-.055*open,.112),.023,.024*open,.016,0xfff8dd,steps:10);
  }
  void hat(_Joint j,PetItem item){
    if(item==PetItem.crown){
      bulb(j,.506,.17,.436,0xf6a01a,steps:32,rings:16);
      for(int i=0;i<7;i++){
        final a=i*_pi*2/7;
        final q=j.yaw(a).move(0,.208,.352).nod(.233);
        bulb(q,.184,.212,.071,0xffc52e,taper:.67,gloss:.185);
        bead(q.move(0,.213,0),.058,0xffe785);
        bulb(q.move(0,-.146,.055),.069,.067,.045,i.isEven?_mint:_red,gloss:.24);
      }
      bulb(j.move(0,-.103,0),.504,.056,.456,0xffd860,steps:32);
      layer+=1;
      bulb(j.move(0,.055,.434),.086,.091,.044,0x088478,gloss:.22);
    }else{
      bulb(j.move(0,.092,0),.679,.332,.61,0x185b86,taper:.082,steps:24,rings:12);
      layer+=1;
      bulb(j.move(0,.03,.392),.687,.071,.483,0x3192bc,steps:23);
      layer+=1;
      bead(j.move(0,.429,0),.076,0xffd060);
      bead(j.move(0,.269,.561),.084,_gold);
    }
  }
}

// The same rig is used on the beach, in the picker and in the island view.
class PetPortrait extends StatelessWidget{
  final int kind;
  final double size;
  final PetItem? item;
  final bool toy;
  const PetPortrait({super.key,this.kind=0,this.size=64,this.item,this.toy=false});
  @override Widget build(BuildContext context)=>RepaintBoundary(child:CustomPaint(
    size:Size.square(size),painter:PetPaint(kind:kind,item:item,portrait:true,toy:toy)));
}
class PetPaint extends CustomPainter{
  final int kind;
  final bool portrait,toy,cookie;
  final PetAct act;
  final double time,effect,growth,angle,focus,switchScale;
  final PetItem? item;
  PetPaint({required this.kind,this.time=0,this.effect=1,this.growth=0,this.angle=0,
    this.focus=1,this.switchScale=1,this.act=PetAct.idle,this.portrait=false,this.toy=false,
    this.item,this.cookie=false});
  @override bool shouldRepaint(covariant PetPaint old)=>!portrait||old.kind!=kind||old.item!=item;
  @override void paint(Canvas c,Size size){
    final w=size.width,h=size.height;
    if(portrait){
      if(item!=null||toy){
        _gift(c,Offset(w*.5,h*.52),w*.61,item,toy);
      }else{
        final q=w*(kind==1? 0.263:.305);
        _Friend(c,Offset(w*.5,h*(kind==1? 0.60:.553)+q*1.80),q,kind,0,.01,PetAct.idle,1,0,null,false,true).draw();
      }
      return;
    }
    final a=Offset.lerp(Offset(w*.411,h*.581),Offset(w*.5,h*.587),focus)!;
    final unit=m.min(w/5.22,h/10.9);
    final q=unit*(.22+.78*focus)*(kind==1? 0.877:1.0)*(.931+.188*growth)*switchScale;
    if(q<=.2)return;
    final f=_Friend(c,a,q,kind,time,angle,act,effect,growth,item,cookie,false);
    final magic=act==PetAct.level||act==PetAct.magic;
    final flash=magic?_pulse(effect):0.0;
    final center=a-Offset(0,q*1.76);
    if(flash>0){
      c.drawCircle(center,q*3,Paint()..shader=ui.Gradient.radial(center,q*3,
        [Color.lerp(const Color(0xffffc84f),const Color(0xfffff9c6),flash)!.withValues(alpha:flash),
        const Color(0x00fff698)]));
      for(int i=0;i<18;i++){
        final a=_pi*2*i/18+time*.49;
        final n=q*(i.isEven?3.13:2.56);
        c.drawPath(Path()..moveTo(center.dx,center.dy)..relativeLineTo(n*m.cos(a),n*m.sin(a))
          ..lineTo(center.dx+n*m.cos(a+.13),center.dy+n*m.sin(a+.13))..close(),
          Paint()..color=Colors.white.withValues(alpha:.28*flash));
      }
    }
    final radius=q*1.45*(1-f.hop*.25);
    c.save();c.translate(a.dx,a.dy-q*.043);c.scale(1,.263);
    c.drawCircle(Offset.zero,radius,Paint()..shader=ui.Gradient.radial(Offset.zero,radius,
      [const Color(0xa5334624).withValues(alpha:.65-f.hop*.45),const Color(0x59314320),const Color(0x00354930)],const [0,.55,1]));c.restore();
    f.draw();
    if(act==PetAct.play&&effect<1){
      final p=effect;
      final x=(-2.98+3.05*m.sin(p*_pi))*(1.15-.34*m.sin(p*_pi));
      final y=.36+1.57*_pulse((p-.06)*2)+1.31*_pulse((p-.56)*2.4);
      c.save();c.translate(a.dx+q*x,a.dy-q*y);c.rotate(-p*14);
      _gift(c,Offset.zero,q*.57,null,true);c.restore();
    }
    if(act==PetAct.snack&&effect<.56){
      final d=_ease(effect/.56),b=Offset.lerp(a+Offset(q*1.22,q*.85),a+Offset(q*.1,-q*1.8),d)!;
      _gift(c,b-Offset(0,q*.5*m.sin(d*_pi)),q*(.95-.88*d),cookie?PetItem.cookie:PetItem.berry,false);
    }
    if(act==PetAct.love||act==PetAct.snack||act==PetAct.hello||magic||act==PetAct.dress){
      final rand=m.Random(821);
      final total=magic?48:9;
      for(int i=0;i<total;i++){
        final x=(i.isEven?-1:1)*(.86+rand.nextDouble()*.91);
        final y=.72+rand.nextDouble()*1.94;
        final z=(effect-(act==PetAct.snack? 0.32:.0)-rand.nextDouble()*.34)/(act==PetAct.snack? 0.33:.65);
        if(z<=0||z>=1)continue;
        final r=_pulse(z)*q*(magic? 0.097:.14);
        final p=a+Offset(x*q*(.78+.35*z),-q*(y+1.48*z));
        c.save();c.translate(p.dx,p.dy);c.rotate(.24*m.sin(i*13+time*4));c.scale(r);
        if(!magic&&act!=PetAct.dress&&i%3!=1){
          c.drawPath(Path()..moveTo(0,.87)..cubicTo(-1.92,-.32,-.57,-1.41,0,-.57)
            ..cubicTo(.57,-1.41,1.92,-.32,0,.87)..close(),Paint()..color=const Color(0xffff4e6c));
          c.drawCircle(const Offset(-.43,-.35),.137,Paint()..color=const Color(0xffffcfca));
        }else{
          c.drawPath(Path()..moveTo(0,-1.32)..quadraticBezierTo(.08,-.1,.94,0)..quadraticBezierTo(.08,.1,0,1.3)
            ..quadraticBezierTo(-.08,.1,-.94,0)..quadraticBezierTo(-.08,-.1,0,-1.32),Paint()..color=i.isEven?Colors.white:const Color(0xffffdb49));
        }
        c.restore();
      }
    }
  }
  void _gift(Canvas c,Offset p,double size,PetItem? item,bool toy){
    final g=_Friend(c,p,size,0,0,0,PetAct.idle,1,0,null,false,false);
    final j=const _Joint().nod(.22).yaw(.19).roll(-.113);
    if(toy){
      g.bulb(j,.654,.654,.654,0xff554e,steps:30,rings:18,skin:(x,y,z){
        if(y.abs()>.892)return 0xfffff6d2;
        return const [0xe54635,0xffebbc,0xfdb426,0xfff6dd,0x34b999,0xebeeb5][((m.atan2(x,z)*6/_pi).floor())%6];
      },gloss:.19);
    }else if(item==PetItem.berry){
      g.bulb(j.move(0,-.07,0),.51,.61,.495,0xff3436,taper:-.32,steps:28,rings:16,gloss:.108);
      for(int k=0;k<5;k++){
        g.bulb(j.yaw(1.256*k).move(0,.486,.203).nod(2.14),.102,.296,.066,0x54b73f,taper:.33);
      }
      g.bulb(j.move(.032,.544,0).roll(-.258),.063,.184,.065,0x2c9429);
      for(int i=0;i<4;i++){
        for(int k=0;k<5;k++){
          final r=-.48+i*.24,b=(r+.07)/.61;
          final f=.496*m.sqrt(1-b*b)*(1+.32*b);
          g.bulb(j.yaw((k-2)*.58+i%2*.24).move(0,r,f),.024,.042,.026,0xffffc2,steps:8,rings:5);
        }
      }
    }else if(item==PetItem.cookie){
      final b=j.roll(.35);
      g.bulb(b,.62,.62,.19,0xf7ac48,steps:29,rings:14);
      for(int i=0;i<11;i++){
        final a=i*2.4,d=.54*m.sqrt(i/11);
        g.bulb(b.move(m.cos(a)*d,m.sin(a)*d,.184*m.sqrt(1-d*d/.39)),.073,.071,.04,0x6d361e);
      }
    }else if(item==PetItem.scarf){
      for(final s in [-1.0,1.0]){
        g.bulb(j.move(s*.19,-.265,-.086).roll(s*.45),.153,.367,.095,0x078264);
        g.bulb(j.move(s*.345,.105,.036).roll(s*.17),.338,.287,.175,_mint);
      }
      g.bulb(j,.207,.213,.239,_gold,gloss:.19);
    }else{
      g.hat(j.move(0,-.12,0),item!);
    }
    g.flush();
  }
}
