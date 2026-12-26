extends RefCounted
## Модели для камеры персонажа. Один меш на каждую подвижную часть.
const X=Vector3.RIGHT
const Y=Vector3.UP
const Z=Vector3.BACK
const DARK=Color("15191c")
const METAL=Color("383f44")
const STEEL=Color("626d71")
const GRAPHITE=Color("262b2c")
const RUBBER=Color("1c211f")
const OLIVE=Color("706b48")
const CLOTH=Color("6b7052")
const PALM=Color("4a4b39")
const TAN=Color("9e8a61")
const RED=Color("e84423")
const CREAM=Color("efe3c9")
const BLUE=Color("31afd3")
const SKIN=Color("ca9069")
const SHADER="""
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
 vec3 N=normalize(NORMAL);
 if(dot(VIEW,N)<0.) N=-N;
 vec3 L=normalize(vec3(-.48,.78,.62));
 float nd=clamp(dot(N,L),-.6,1.);
 vec3 H=normalize(VIEW+L);
 float glint=max(dot(N,H),.0);
 float rim=pow(1.-clamp(dot(N,VIEW),0.,1.),3.);
 vec2 uv=vec2(local.x+.7*local.z,local.y+.3*local.z);
 float grain1=texture(grain,uv*.0028).g;
 float rough=texture(grain,uv*.0101).r;
 vec3 paint=COLOR.rgb;
 float strength=.5;
 if(UV.x>.5){
   strength=.05;
   if(UV.x<1.5){
    vec2 weave=.08*(2.*uv+floor(uv.y*.27));
    float aa=max(fwidth(weave.x),fwidth(weave.y));
    float plaid=sin(6.283*weave.x)*sin(6.283*weave.y);
    paint*=1.+.11*plaid*(1.-smoothstep(.15,.55,aa));
   }else if(UV.x<2.5){
    vec2 grid=floor(uv*.11);
    vec2 cover=floor(grid*.18)*.035+grid*.0022;
    float islands=texture(grain,cover).r*.52+texture(grain,grid*.00145).r*.48;
    paint=mix(paint,vec3(.24,.26,.18),smoothstep(.3,.34,islands));
    paint=mix(paint,vec3(.49,.43,.28),smoothstep(.383,.408,islands));
    paint=mix(paint,vec3(.20,.20,.14),smoothstep(.455,.49,texture(grain,grid*.0011).r));
   }else if(UV.x>3.5){
    strength=0.;
   }
 }
 float light=.67+.42*nd;
 vec3 bounce=vec3(.09,.12,.17)*(max(.0,N.y)+.3);
 vec3 tint=paint*(vec3(light)+bounce)*(.66+.4*grain1+.53*rough);
 vec3 spec=vec3(.78,.89,.98)*(pow(glint,33.)*.49+rim*.36+pow(glint,5.)*.095);
 ALBEDO=UV.x>3.5?paint:tint+strength*spec*(.4+rough);
}
"""
var points:=PackedVector3Array()
var normals:=PackedVector3Array()
var rgb:=PackedColorArray()
var uv:=PackedVector2Array()
var indices:=PackedInt32Array()
var mat:=ShaderMaterial.new()
var kind:=0
func _init():
 mat.shader=Shader.new()
 mat.shader.code=SHADER
 mat.set_shader_parameter("grain",preload("res://assets/pad/asphalt.jpg"))
func mesh()->MeshInstance3D:
 var a:=[]
 a.resize(Mesh.ARRAY_MAX)
 a[Mesh.ARRAY_VERTEX]=points
 a[Mesh.ARRAY_COLOR]=rgb
 a[Mesh.ARRAY_NORMAL]=normals
 a[Mesh.ARRAY_TEX_UV]=uv
 a[Mesh.ARRAY_INDEX]=indices
 var m:=ArrayMesh.new()
 m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
 m.surface_set_material(0,mat)
 var node:=MeshInstance3D.new()
 node.mesh=m
 node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 points.clear()
 normals.clear()
 rgb.clear()
 uv.clear()
 indices.clear()
 kind=0
 return node
func face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,color:Color):
 var i:=points.size()
 var n:=(b-a).cross(c-a).normalized()
 if n==Vector3.ZERO:return
 var v:=Vector2(kind,0.)
 points.append_array([a,b,c,d])
 normals.append_array([n,n,n,n])
 rgb.append_array([color,color,color,color])
 uv.append_array([v,v,v,v])
 indices.append_array([i,i+1,i+2,i,i+2,i+3])
func box(p:Vector3,d:Vector3,c:Color,r:=Basis.IDENTITY):
 var x:=r.x*d.x*.5
 var y:=r.y*d.y*.5
 var z:=r.z*d.z*.5
 for i in 2:
  var s:=1.-2.*i
  var q:=p+z*s
  face(q-x-y,q+x-y,q+x+y,q-x+y,c)
  q=p+y*s
  face(q-x-z,q+x-z,q+x+z,q-x+z,c)
  q=p+x*s
  face(q-z-y,q+z-y,q+z+y,q-z+y,c)
func slab(p:Vector3,d:Vector3,c:Color,bevel:=3.,r:=Basis.IDENTITY):
 # Скруглённые рёбра вдоль оси Z.
 var x:=d.x*.5
 var y:=d.y*.5
 var b:=minf(minf(x,y)*.92,bevel)
 var corners:=[Vector2(x-b,y),Vector2(x,y-b),Vector2(x,-y+b),Vector2(x-b,-y),Vector2(b-x,-y),Vector2(-x,b-y),Vector2(-x,y-b),Vector2(b-x,y)]
 var z:=r.z*d.z*.5
 for i in 8:
  var a:Vector3=r.x*corners[i].x+r.y*corners[i].y
  var h:Vector3=r.x*corners[(i+1)%8].x+r.y*corners[(i+1)%8].y
  var tint:=c if i%2 else c.lightened(.044)
  face(p+a-z,p+h-z,p+h+z,p+a+z,tint)
  if i%2==0:
   var u:Vector3=r.x*corners[(i+2)%8].x+r.y*corners[(i+2)%8].y
   for s in [-1,1]:
    var k:=p+z*float(s)
    face(k,k+a,k+h,k+u,c)
func tube(a:Vector3,b:Vector3,r:float,c:Color,r2:=-1.,n:=10,flat:=1.):
 var f:=(b-a).normalized()
 var x:=Y.cross(f).normalized() if absf(f.y)<.96 else X.cross(f).normalized()
 var y:=f.cross(x)*flat
 if r2<0.:r2=r
 for i in n:
  var t:=TAU*i/n
  var v:=x*cos(t)+y*sin(t)
  var w:=x*cos(t+TAU/n)+y*sin(t+TAU/n)
  face(a+v*r,a+w*r,b+w*r2,b+v*r2,c)
  if i%2==0:
   var u:=x*cos(t+2.*TAU/n)+y*sin(t+2.*TAU/n)
   face(a,a+v*r,a+w*r,a+u*r,c)
   face(b,b+v*r2,b+w*r2,b+u*r2,c)
func ring(p:Vector3,rad:float,width:float,depth:float,col:Color,flat:=1.,n:=16):
 var dz:=Z*(depth*.5)
 for i in n:
  var a:=TAU*i/n
  var b:=TAU*(i+1)/n
  var v:=X*cos(a)+Y*flat*sin(a)
  var w:=X*cos(b)+Y*flat*sin(b)
  var x:=p+v*rad
  var y:=p+w*rad
  face(x-dz,y-dz,y+dz,x+dz,col)
  face(x+dz,y+dz,y+dz-w*width,x+dz-v*width,col)
  face(x-dz,y-dz,y-dz-w*width,x-dz-v*width,col)
  face(x-dz-v*width,y-dz-w*width,y+dz-w*width,x+dz-v*width,col.darkened(.29))
func rifle()->MeshInstance3D:
 # Ствольная коробка, нижний цевьевой кожух и поворотный целик.
 slab(Vector3(0,37,-64),Vector3(65,57,260),METAL,7.)
 slab(Vector3(0,71,-67),Vector3(61,32,269),GRAPHITE,12.)
 slab(Vector3(0,44,72),Vector3(69,72,17),DARK,11.)
 slab(Vector3(0,45,82),Vector3(49,52,5),METAL,9.)
 slab(Vector3(0,58,87),Vector3(28,15,7),GRAPHITE,4.)
 box(Vector3(0,61,91),Vector3(19,3,2),STEEL)
 tube(Vector3(0,18,77),Vector3(0,9,272),21.,RUBBER,19.)
 slab(Vector3(0,23,214),Vector3(60,66,156),GRAPHITE,17.)
 slab(Vector3(0,53,213),Vector3(54,16,154),METAL,7.)
 for i in 6:box(Vector3(0,61,159+i*18),Vector3(33,2,2),DARK)
 slab(Vector3(0,-38,0),Vector3(41,52,118),RUBBER,7.,Basis(X,1.42))
 box(Vector3(0,-41,-55),Vector3(14,7,69),DARK)
 box(Vector3(0,-18,-86),Vector3(14,45,7),DARK)
 box(Vector3(0,-4,-42),Vector3(10,27,6),STEEL,Basis(X,.32))
 # Верхняя планка и прицел с проёмом.
 slab(Vector3(0,86,-185),Vector3(27,10,488),METAL,2.)
 for i in 37:
  var z:=52-i*13
  slab(Vector3(0,93,z),Vector3(35,8,7.3),METAL,2.)
  if i%4==0:box(Vector3(11,97.3,z),Vector3(4,.6,1.7),STEEL)
 slab(Vector3(0,101,16),Vector3(44,13,44),DARK,3.)
 slab(Vector3(0,111,12),Vector3(29,15,10),GRAPHITE)
 ring(Vector3(0,136,12),19.,5.,12.,DARK)
 ring(Vector3(0,136,18.3),18.,2.,1.,STEEL)
 slab(Vector3(0,21,-333),Vector3(75,58,245),RUBBER,13.)
 for i in [-1,1]:
  var x:=float(i)
  tube(Vector3(x*17,110,15),Vector3(x*26,110,15),9.,METAL,9.,12)
  tube(Vector3(x*25,110,15),Vector3(x*28,110,15),6.,DARK)
  box(Vector3(x*21,118,15),Vector3(5,35,9),METAL)
  box(Vector3(x*21,133,20),Vector3(3.2,3.8,1),CREAM)
  box(Vector3(x*31.8,54,-58),Vector3(4,13,160),GRAPHITE)
  for z in [36.,-24.,-78.,-151.,-180.]:
   tube(Vector3(x*32,33,z),Vector3(x*35,33,z),3.7,STEEL)
  for j in 9:
   box(Vector3(x*37.5,23,-235-j*24),Vector3(3,10,18),DARK)
   box(Vector3(x*28,54,-235-j*24),Vector3(6,14,17),DARK)
  for z in [-221.,-327.,-439.]:
   box(Vector3(x*38,18,z),Vector3(6,41,11),METAL)
  box(Vector3(x*37,11,45),Vector3(7,9,14),STEEL)
 # Боковая крышка и механические детали.
 box(Vector3(34,59,-91),Vector3(5,19,116),DARK)
 box(Vector3(43,54,-78),Vector3(24,7,18),METAL)
 tube(Vector3(49,54,-81),Vector3(57,54,-76),7.,STEEL)
 box(Vector3(36,41,-57),Vector3(4,8,139),STEEL,Basis(X,-.12))
 tube(Vector3(-33,53,-36),Vector3(-36,53,-36),7.,GRAPHITE)
 box(Vector3(-34,42,-3),Vector3(3,4,36),Color("899193"))
 for k in 6:box(Vector3(-34,31,9-k*4),Vector3(4,3.5,1.4),Color("7c8784"))
 # Газовая трубка и передняя стойка.
 tube(Vector3(0,40,-160),Vector3(0,40,-645),15.,GRAPHITE,13.,12)
 tube(Vector3(0,72,-201),Vector3(0,72,-485),15.,METAL,14.)
 for z in [-203.,-315.,-441.,-477.,-564.]:
  tube(Vector3(0,40,z),Vector3(0,40,z-16),21.,DARK)
 slab(Vector3(0,72,-497),Vector3(28,64,23),METAL)
 slab(Vector3(0,104,-499),Vector3(36,16,19),GRAPHITE)
 for s in [-1.,1.]:
  box(Vector3(16*s,122,-499),Vector3(4,30,11),METAL,Basis(Z,-s*.2))
 tube(Vector3(0,101,-499),Vector3(0,134,-499),3.5,DARK,2.)
 tube(Vector3(0,133,-499),Vector3(0,136,-499),2.,Color("ffce59"))
 tube(Vector3(0,40,-622),Vector3(0,40,-702),22.,METAL,20.,12)
 for i in 4:tube(Vector3(0,40,-638-16*i),Vector3(0,40,-644-16*i),22.,DARK)
 return mesh()
func magazine()->MeshInstance3D:
 for j in 3:
  var r:=Basis(X,float(j)*.25-.03)
  var p:Vector3=[Vector3(0,-28,0),Vector3(0,-87,-6),Vector3(0,-142,-26)][j]
  slab(p,Vector3(47,64,90),GRAPHITE,5.,r)
  for side in [-1.,1.]:
   var x:=float(side)
   for i in 3:box(p+r*Vector3(23*x,0,-29+28*i),Vector3(6,62,7),METAL,r)
   box(p+r*Vector3(x*24,-22,0),Vector3(6,9,89),METAL,r)
 slab(Vector3(0,-169,-40),Vector3(54,16,102),RUBBER,4.,Basis(X,.47))
 return mesh()
static func grenade()->Node3D:
 var builder:=new()
 var model:=builder.bomb()
 model.scale=Vector3.ONE*.001
 return model
func bomb()->MeshInstance3D:
 tube(-Y*58,-Y*43,20.,Color("484a2d"),33.,16)
 tube(-Y*43,Y*9,33.,OLIVE,35.,16)
 tube(Y*9,Y*34,35.,OLIVE,20.,16)
 tube(Y*2,Y*6,35.6,Color("d9b046"),35.6,16)
 tube(Y*34,Y*50,16.,DARK)
 tube(Y*46,Y*60,14.,STEEL)
 slab(Vector3(0,61,1),Vector3(51,11,25),STEEL,3.)
 box(Vector3(-32,40,1),Vector3(7,46,22),METAL,Basis(Z,-.57))
 box(Vector3(-43,-3,1),Vector3(6,58,22),STEEL,Basis(Z,.08))
 ring(Vector3(22,51,14),19.,3.,5.,STEEL)
 for i in 4:box(Vector3(0,-6-i*5,34),Vector3(16,2,1.3),CREAM)
 return mesh()
func glove(side:float)->MeshInstance3D:
 kind=1
 var s:=side
 # Анатомия кисти в локальной системе захвата. Запястье на (s*46,-34,47).
 slab(Vector3(42*s,-4,19),Vector3(41,82,70),PALM,15.,Basis(Y,-s*.2))
 tube(Vector3(45*s,-38,55),Vector3(43*s,-13,28),35.,RUBBER,36.)
 slab(Vector3(62*s,-5,15),Vector3(11,63,38),OLIVE,4.)
 for j in 4:
  var y:=28.-j*18.
  var off:=absf(j-1.3)*3.1
  var a:=Vector3(48*s,y,8)
  var b:=Vector3(39*s,y,-26+off)
  var c:=Vector3(13*s,y-1,-40+off)
  var d:=Vector3(-9*s,y-3,-32+off)
  var tan:=TAN.darkened(j*.035)
  tube(a,b,13.,OLIVE,11.,8)
  tube(b,c,11.,PALM,9.,8)
  tube(c,d,9.,RUBBER,8.,8)
  slab(a+Vector3(7*s,-2,-9),Vector3(17,16,24),RUBBER,6.,Basis(Y,s*.23))
  slab(a+Vector3(15*s,-2,-8),Vector3(4,11,17),tan,1.,Basis(Y,s*.23))
  tube(b-X*s*4,b+X*s*5,10.,OLIVE,10.,8)
  box(Vector3(67*s,y-5,16),Vector3(4,4,26),RUBBER)
 # Большой палец с накладкой.
 tube(Vector3(44*s,-6,37),Vector3(13*s,27,45),19.,OLIVE,15.)
 tube(Vector3(13*s,27,45),Vector3(-14*s,34,32),15.,PALM,13.)
 tube(Vector3(-14*s,34,32),Vector3(-23*s,30,17),12.,RUBBER,11.)
 box(Vector3(48*s,-13,54),Vector3(31,35,6),CLOTH,Basis(X,.19))
 for i in 3:box(Vector3(48*s,-23+i*7,58-i),Vector3(27,2,2),TAN)
 return mesh()
func sleeve()->MeshInstance3D:
 kind=1
 tube(Vector3.ZERO,Z*32,36.,RUBBER,38.,14)
 tube(Z*9,Z*21,38.,PALM,40.,14)
 kind=2
 tube(Z*28,Z*79,42.,CLOTH,57.,14)
 tube(Z*76,Z*145,57.,CLOTH,65.,14)
 tube(Z*142,Z*258,65.,CLOTH,74.,14)
 tube(Z*255,Z*370,74.,CLOTH,70.,14)
 kind=1
 tube(Z*21,Z*44,46.,PALM,48.,14)
 tube(Z*42,Z*47,49.,OLIVE,49.,14)
 for j in 4:
  var p:=Z*(84+55*j)
  var d:=Vector3(6*sin(j*4.),-3,11)
  tube(p-d,p,54+5.*j,CLOTH,61+5.*j,14)
  tube(p,p+d,61+5.*j,PALM,56.+5*j,14)
 return mesh()
func forearm()->MeshInstance3D:
 kind=3
 tube(Z*2,Z*77,32.,SKIN,39.,18,.92)
 tube(Z*77,Z*205,39.,SKIN,51.,18,.92)
 tube(Z*205,Z*272,51.,SKIN,49.,18,.92)
 kind=1
 tube(-Z*6,Z*21,36.,RUBBER,37.,16)
 tube(Z*17,Z*27,37.,OLIVE,38.,16)
 tube(Z*40,Z*61,39.,RUBBER,40.,16)
 slab(Vector3(0,37,51),Vector3(33,8,26),STEEL,3.)
 slab(Vector3(0,41,51),Vector3(28,4,22),DARK,3.)
 for i in 7:box(Vector3(i*3-9,43,51),Vector3(1,1,6 if i%2 else 11),Color("84c8a9"))
 kind=2
 tube(Z*232,Z*388,64.,CLOTH,77.,14)
 kind=1
 for i in 3:tube(Z*(222+26*i),Z*(244+26*i),61.+i*5,OLIVE,65.+i*5,16)
 return mesh()
func leg()->MeshInstance3D:
 kind=2
 tube(Z*8,Z*133,68.,CLOTH,77.,16,.93)
 tube(Z*125,Z*379,77.,CLOTH,96.,16,.93)
 tube(Z*379,Z*513,96.,CLOTH,98.,16,.94)
 kind=1
 for i in 2:
  var a:=Z*(40+i*61)
  tube(a,a+Z*28,75.+i*5,PALM,79.+i*5,16)
 slab(Vector3(0,65,84),Vector3(128,39,119),RUBBER,18.,Basis(X,-.1))
 slab(Vector3(0,85,81),Vector3(108,20,104),OLIVE,9.,Basis(X,-.1))
 for j in 4:box(Vector3(0,94,58+j*16),Vector3(80-4*j,10,7),PALM,Basis(X,-.1))
 kind=2
 tube(Z*30,-Z*153,63.,CLOTH,49.,14)
 kind=1
 tube(-Z*110,-Z*193,55.,RUBBER,44.,14)
 slab(Vector3(0,4,-202),Vector3(104,120,81),RUBBER,24.)
 slab(Vector3(0,64,-207),Vector3(105,155,72),PALM,22.,Basis(X,-.16))
 for j in 5:box(Vector3(0,14+j*16,-158-j*2),Vector3(74,7,9),OLIVE,Basis(Z,(-1. if j%2 else 1.)*.16))
 return mesh()
func band(black:bool)->MeshInstance3D:
 kind=1
 var c:=RUBBER if black else Color("c47536")
 ring(Vector3.ZERO,52.,7.,53. if black else 34.,c,.96,24)
 ring(Z*14,53.,6.,6.,PALM if black else Color("df9957"),.96,24)
 if black:
  ring(-Z*21,53.,8.,5.,OLIVE,.96,24)
  slab(Vector3(0,50,0),Vector3(62,11,50),GRAPHITE,4.)
  box(Vector3(0,56,0),Vector3(40,5,39),PALM)
  for sign_x in [-1,1]:box(Vector3(sign_x*28,61,0),Vector3(6,19,37),DARK)
  box(Vector3(-17,58,2),Vector3(14,4,36),CREAM)
  box(Vector3(43,37,3),Vector3(17,3,44),RED,Basis(Z,-.72))
 else:
  ring(-Z*5,53.,8.,6.,Color("9b502d"),.96,24)
  slab(Vector3(0,51,0),Vector3(39,7,33),STEEL,2.)
  box(Vector3(0,56,0),Vector3(29,6,25),c)
  for i in 3:box(Vector3(-9+8*i,59,0),Vector3(3,2,14),DARK)
 return mesh()
func syringe()->MeshInstance3D:
 tube(Y*23,Y*45,1.5,STEEL)
 tube(Y*42,Y*58,4.,BLUE,6.)
 tube(Y*57,Y*139,12.,Color("cbe4e6"),12.,14)
 tube(Y*57,Y*64,13.,BLUE,13.,14)
 for i in 10:box(Vector3(-2,70+6*i,12),Vector3(10 if i%2==0 else 6,1.7,1),Color("345867"))
 box(Vector3(0,137,0),Vector3(48,5,27),CREAM)
 tube(Y*122,Y*134,12.7,BLUE)
 box(Vector3(-2,107,13),Vector3(15,5,1.5),RED)
 box(Vector3(-2,107,13),Vector3(5,15,1.5),RED)
 return mesh()
func controller()->MeshInstance3D:
 slab(Vector3.ZERO,Vector3(230,136,51),GRAPHITE,16.)
 for i in [-1.,1.]:
  var x:=float(i)
  slab(Vector3(x*101,-27,0),Vector3(59,158,78),RUBBER,14.,Basis(Z,x*.16))
  tube(X*(x*61),X*(x*61)+Z*32,38.,DARK,36.,16)
  ring(X*(x*61)+Z*34,37.,4.,5.,STEEL)
  tube(X*(x*61)+Z*28,X*(x*61)+Y*4+Z*63,5.,STEEL,6.)
  tube(X*(x*61)+Y*4+Z*57,X*(x*61)+Y*4+Z*68,12.,RED)
  tube(X*(x*66)+Y*58,X*(x*82)+Y*175,7.,RUBBER,6.)
  box(Vector3(x*75,65,0),Vector3(30,18,16),METAL)
 box(Y*(-39)+Z*28,Vector3(95,40,8),DARK)
 box(Y*(-39)+Z*33,Vector3(84,30,3),Color("4b967c"))
 for i in 7:box(Vector3(-31+i*10,-39,36),Vector3(6,8+i*2,3),Color("a7ffdb"))
 tube(Y*30+Z*24,Y*30+Z*34,9.,Color("bbd575"))
 return mesh()
