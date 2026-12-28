extends "res://field_mesh.gd"
## Окружение не занимает места в пулах движущейся техники и пехоты.
## Декорации сохраняются при перезапуске, не участвуют в подсчёте очков.
const Car=preload("res://vehicle.gd")
const BRICK:=Color(.89,.84,.79,.05)
const SOIL:=Color(.76,.71,.64,.34)
const LOG:=Color(.79,.68,.57,.72)
const TRUNK:="dead_tree_trunk"
const STUMP:="tree_stump_01"
const SNAG:="dead_tree_trunk_02"
const SLAG:=Color("423633")
var land
var _material:=ShaderMaterial.new()
var _flames:=ShaderMaterial.new()
var _plumes:=ShaderMaterial.new()
var _kit:Dictionary={}
var wrecks:Array[Vector3]=[]
var fallen:Array[Vector3]=[]

func blocked(p:Vector3)->bool:
 return _blocked(p)

func _ground(p:Vector3)->Vector3:
 p.y=land.ground_y(p)
 return p

func _reserve(p:Vector3,w:float,d:float):
 land.reserve_ground(Rect2(p.x-w,p.z-d,2.*w,2.*d))

func setup(course):
 land=course
 _rng.seed=907104
 _material.shader=preload("res://assets/front/scenery.gdshader")
 _material.set_shader_parameter("brick",preload("res://assets/front/broken_brick_wall.jpg"))
 _material.set_shader_parameter("mud",preload("res://assets/pad/rocky_terrain_03.jpg"))
 _material.set_shader_parameter("bark",preload("res://assets/pad/bark_brown_02.jpg"))
 _flames.shader=preload("res://assets/front/flame.gdshader")
 _plumes.shader=preload("res://assets/front/plume.gdshader")
 var weather:=FastNoiseLite.new()
 weather.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
 weather.seed=3929
 weather.frequency=.063
 weather.fractal_octaves=5
 var whorl:=weather.get_seamless_image(192,192)
 whorl.generate_mipmaps()
 var turbulence:=ImageTexture.create_from_image(whorl)
 for mat in [_flames,_plumes]:mat.set_shader_parameter("flecks",turbulence)
 _kit=Figure.meshes()
 _wreck(16.,-1.,1,.19)
 _wreck(449.,1.,0,-.08)
 _wreck(-184.,-1.,2,.11)
 _ruin(Vector3(29,0,415),0)
 _ruin(Vector3(48,0,33),1)
 _ruin(Vector3(126,0,490),2)
 _trench(Vector3(54,0,561),0)
 _trench(Vector3(53,0,148),1)
 _trench(Vector3(2,0,377),2)
 _deadfall(Vector3(54,0,579),0)
 _deadfall(Vector3(90,0,550),1)
 _deadfall(Vector3(29,0,444),2)
 _deadfall(Vector3(32,0,304),3)
 _deadfall(Vector3(14,0,132),4)
 _deadfall(Vector3(-25,0,-114),5)
 _deadfall(Vector3(55,0,-166),6)
 _deadfall(Vector3(99,0,392),7)
 _deadfall(Vector3(12,0,329),8)
 _deadfall(Vector3(-33,0,89),9)
 _kit.clear()

func _instances_node(parent:Node3D,mesh:Mesh,mat:Material,count:int,box:AABB,title:String,limit:float)->MultiMesh:
 var mm:=MultiMesh.new()
 mm.mesh=mesh
 mm.transform_format=MultiMesh.TRANSFORM_3D
 mm.instance_count=count
 for i in count:mm.set_instance_transform(i,Transform3D.IDENTITY)
 var node:=MultiMeshInstance3D.new()
 node.multimesh=mm
 node.material_override=mat
 node.custom_aabb=box
 node.visibility_range_end=limit
 node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 node.name=title
 parent.add_child(node)
 return mm

func _fire(p:Vector3):
 var anchor:=Node3D.new()
 add_child(anchor)
 anchor.position=p
 # Замкнутые объёмы пламени и дыма, не поворачиваются вслед за камерой.
 var flame:=CylinderMesh.new()
 flame.height=1.
 flame.bottom_radius=.49
 flame.top_radius=.075
 flame.radial_segments=7
 flame.rings=7
 var fire:=_instances_node(anchor,flame,_flames,23,AABB(Vector3(-3,-2,-4),Vector3(7,9,8)),"Flames",319.)
 for j in 23:
  var h:=_rng.randf_range(1.09,3.8)
  var radial:=_rng.randf_range(.73,1.39)
  var offset:=Vector3(_rng.randf_range(-1.,1.),-.53,_rng.randf_range(-1.27,1.27))
  fire.set_instance_transform(j,Transform3D(Basis.from_scale(Vector3(radial,h,radial)),offset))
 var smoke:=SphereMesh.new()
 smoke.height=2.
 smoke.radius=1.
 smoke.radial_segments=13
 smoke.rings=8
 var mm:=_instances_node(anchor,smoke,_plumes,29,AABB(Vector3(-6,-3,-9),Vector3(22,29,19)),"Smoke",652.)
 for i in 29:mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,U*1.55))

func _wreck(z:float,sign_x:float,kind:int,turn:float):
 var p:=_ground(Vector3(land.road_x(z)+sign_x*6.86,0,z))
 wrecks.append(p)
 _reserve(p,3.23,5.67)
 var wreck:=Car.new()
 add_child(wreck)
 wreck.setup(kind)
 wreck.destroy()
 wreck.position=p
 wreck.rotation.y=turn
 wreck.name="Wreck%d"%kind
 for part in wreck.get_children():part.visibility_range_end=308.
 # Несколько прямоугольников, чтобы углы повёрнутого кузова не закрывали шоссе.
 for j in 6:
  var mid:=p+wreck.basis.z*wreck.bounds.z*(j-2.5)/6.
  var h:=wreck.bounds.y*(.63 if j==0 else .78)
  _solid(mid+U*.5*h,Vector3(wreck.bounds.x,h,wreck.bounds.z*.18))
 _fire(p+Vector3(.1,1.76 if kind==0 else 1.24,-.54))
 for j in 69:
  var q:=_ground(p+Vector3(sign_x*_rng.randf_range(-2.01,2.52),0,_rng.randf_range(-5.41,6.12)))
  var r:=_rng.randf_range(.031,.28)
  var direction:=R.rotated(U,_rng.randf_range(-PI,PI))
  var dy:=_rng.randf_range(.014,.136)
  _line(q-direction*r,q+direction*r+U*dy,r*.29,SLAG.darkened(_rng.randf_range(.1,.66)),4)
  if j%3==1:_shade(q,1.24,1.67,.61)
 for j in 17:
  var piece:=_ground(p+Vector3(_rng.randf_range(-1.61,1.61),0.,_rng.randf_range(-1.41,1.41)))
  _shade(piece,1.75,2.1,.94)
  _line(piece,piece+Vector3(.1,.046,-.06),.033,Color("f76a1b"),4)
 _flush(_material,149.,"Debris%d"%kind)

func _wall(p:Vector3,axis:Vector3,length_m:float,style:int):
 var wide:=axis.abs()
 var deep:=axis.cross(U).abs()
 var count:=ceili(length_m/.35)
 var width:=length_m/count
 for j in count:
  var t:=width*(j+.5)-length_m*.5
  var q:=p+axis*t
  var height:=3.64+.16*_rng.randi_range(-1,1)
  if style==1:height+=2.76
  if style==2:height=clampf(-t*.83+1.4+_rng.randf_range(-.74,.81),.24,3.72)
  if style==0 and t>1.3:height=clampf(4.92-t+_rng.randf_range(-.67,.66),.22,3.54)
  if style==3:height=clampf(absf(t)*.95-.52+_rng.randf_range(-.34,.83),.09,3.42)
  var door:=absf(t)<1.02 and style==0
  var window:bool=absf(absf(t)-2.84)<.8 and style<=1
  var base:=2.35 if door or window else -.57
  var col:=BRICK.darkened(.12+.22*float(style==2)+.18*absf(sin(.42*t+.43*style))+.07*_rng.randf())
  if window:_box(q+U*.18,wide*width+deep*.39+U*1.34,col,true)
  if height>base:
   _box(q+U*(base+height)*.5,wide*width+deep*.39+U*(height-base),col,true)
   if j%3==1:_box(q+U*(height+.082),wide*.29+deep*.29+U*.164,BRICK.darkened(.29),true)
  if j%4==0:_shade(_ground(q),1.31,1.49)
 if style==0:_box(p+U*2.48,wide*2.63+deep*.51+U*.26,SLAG,true)

func _ruin(origin:Vector3,variant:int):
 var p:=_ground(origin)
 _reserve(p,7.88,6.8)
 _wall(p+Z*4.25,R,10.43,0)
 # Обломки плит повторяют уклон почвы, через дверной проём остаётся проход.
 for ix in 8:
  for iz in 6:
   var tile:=_ground(p+Vector3((ix-3.5)*1.31,0.,(iz-2.5)*1.39))
   _box(tile-U*.073,Vector3(1.3,.334,1.38),Color("6d6459").darkened(_rng.randf_range(.0,.21)))
   if ix%2==0 and iz%2==0:_shade(tile+U*.079,2.48,2.66,.84)
 _wall(p-Z*4.25,R,10.43,1 if variant!=1 else 2)
 _wall(p-R*5.4,Z,8.85,2 if variant!=2 else 1)
 _wall(p+R*5.4,Z,8.85,3)
 var chimney:=p+Vector3(-3.87,0,-3.04)
 _box(chimney+U*3.97,Vector3(1.41,8.93,1.31),BRICK.darkened(.29),true)
 _box(chimney+U*8.15,Vector3(1.57,.23,1.48),SLAG,true)
 _box(chimney+U*8.44,Vector3(1.17,.04,1.07),DARK)
 for i in 6:
  var start:=p+Vector3(-4.66+1.63*i,3.31,-4.21)
  var end:=start+Vector3(0,_rng.randf_range(-2.4,.15),_rng.randf_range(1.65,4.32))
  if variant==1:
   start.z=p.z+4.21
   end.z=p.z*2.-end.z
  if variant==1 and i>=3:continue
  _line(start,end,.154,SLAG,4)
  for n in 4:
   var edge:=start.lerp(end,.13+.14*n)+U*.119
   var length:=_rng.randf_range(.71,1.21)
   _line(edge-R*.765,edge+R*length,.084,LOG.darkened(.57),4)
  for j in 8:_solid(start.lerp(end,(j+.5)/8.),Vector3(.239,.25,.49))
 for side in [-1,1]:
  var t:=float(side)
  for j in 14:
   var debris:=_ground(p+R*(4.41*t+_rng.randf_range(-.72,.72))+Z*_rng.randf_range(-3.17,3.43))
   var b:=Vector3(.48*t,.19+.52*_rng.randf(),.72*sin(j))
   _line(debris,debris+b,.26,BRICK.darkened(_rng.randf_range(.18,.37)),5)
   _solid(debris+b*.5,Vector3(.69,b.y+.24,.68))
   _shade(debris,1.63,1.72,.94)
 for j in 193:
  var point:=p+Vector3(_rng.randf_range(-6.48,6.5),0,_rng.randf_range(-5.94,5.76))
  if absf(point.x-p.x)<1.2:continue
  var q:=_ground(point)
  var r:=_rng.randf_range(.084,.34)
  var c:=BRICK.darkened(_rng.randf_range(.01,.29)) if j%2==0 else Color("89583f")
  _line(q+U*.012,q+Vector3(r*1.4,r*.61,r*.53*sin(j)),r*.43,c,4)
  if j%3==0:_shade(q,.76,.59)
 for i in 4:
  _prop(BLOCK,p+Vector3(-4.2,-.12,-1.7+.9*i),i*.25)
 _place_props("Breach%d"%variant)
 _flush(_material,351.,"Ruin%d"%variant)

# Ход сообщения повторяет рельеф. Бруствер имеет наклонную насыпь,
# стенка из брёвен удерживает землю со стороны свободного прохода.
func _bank(p:Vector3,s:float):
 var x:=R*s
 var curb:=p+x*1.23
 var a:=_ground(curb-Z*.636)
 var b:=_ground(curb+Z*.636)
 var h:=1.48+_rng.randf_range(-.12,.18)
 var u:=a+U*h
 var v:=b+U*h
 var slope:=x*2.28
 var side:=SOIL.darkened(_rng.randf_range(.04,.22))
 _quad(u,v,v+x*.64,u+x*.64,side)
 _quad(u+x*.64,v+x*.64,_ground(b+slope)-U*.13,_ground(a+slope)-U*.13,side)
 _quad(a-U*.12,b-U*.12,v,u,side.darkened(.37))
 _solid((a+b)*.5+U*(h*.5-.09)+x*.45,Vector3(1.11,h+.15,1.08))
 _solid((a+b)*.5+U*.32+x*1.39,Vector3(.82,.84,1.08))
 for j in 7:
  var offset:=U*(.05+j*.206)-x*.05
  _line(a+offset,b+offset,.115,LOG.darkened(.12+.18*sin(float(j))),5)
 _line(a-x*.18-U*.09,u-x*.18+U*.11,.091,SLAG)
 for edge in [0,1]:
  var q:=a if edge==0 else b
  _quad(q+U*h,q+U*h+x*.64,_ground(q+slope)-U*.19,q-U*.12,side.darkened(.22))
 if _rng.randf()>.33:
  var top:=(u+v)*.5+x*.34
  var tint:=Color("847359").darkened(_rng.randf()*.29)
  _line(top-Z*.51,top+Z*.51,.211,tint,7)
  _solid(top,Vector3(.43,.39,.95))

func _trench(p:Vector3,idx:int):
 _reserve(p,6.1,13.)
 for j in 22:
  var center:=p+Vector3(.83*sin(j*.39),0,(j-10.5)*1.07)
  if j not in [6,7,8]:_bank(center,-1.)
  if j not in [14,15,16]:_bank(center,1.)
  for i in 4:
   var plank:=_ground(center+Z*.264*(i-1.5))
   _box(plank,Vector3(1.47,.182,.258),LOG.darkened(_rng.randf_range(.12,.34)))
   if i==0:_shade(plank+U*.084,1.85,1.83,.68)
  if j in [3,4,5,17,18]:
   var top:=_ground(center)+U*2.3
   for side in [-1.,1.]:
    var base:=_ground(center+R*float(side))
    _line(base,top+R*float(side),.093,WOOD)
    _solid(base+U*1.12,Vector3(.18,2.32,.19))
   for i in 4:
    var beam:=top+Z*(i-1.5)*.298
    _line(beam-R*1.49,beam+R*1.49,.148,LOG.darkened(.35),7)
   _solid(top,Vector3(3.21,.266,1.16))
  if j==7 or j==15:
   var dump:=_ground(center+R*(-2.54 if j==7 else 2.55)-Z*.89)
   _prop(CRATE,dump)
   _prop(CRATE,dump+U*.301,.058)
   _prop(CAN,dump+Z*.5,.41)
 _place_props("Supplies%d"%idx)
 _flush(_material,217.,"Trench%d"%idx)

func _fallen(p:Vector3,angle:float):
 var actor:=Figure.new()
 add_child(actor)
 actor.assemble(_kit)
 actor.position=_ground(p)
 var face:=Z.rotated(U,angle)
 actor.pose(0.,0.,0.,face,face)
 actor.knock_down(-face+R*.34)
 actor.finish_fall()
 # Поза рассчитана в локальной плоскости. Наклоняем её вместе с тенью и
 # обронённым предметом, чтобы они лежали на склоне, а не над ним.
 var ground_x:=_ground(p+R*.6)-_ground(p-R*.6)
 var ground_z:=_ground(p+Z*.6)-_ground(p-Z*.6)
 var normal:=ground_z.cross(ground_x).normalized()
 actor.basis=Basis(Quaternion(U,normal))*actor.basis
 actor.name="Fallen%d"%fallen.size()
 for part in actor.find_children("*","MeshInstance3D",true,false):part.visibility_range_end=66.
 fallen.append(actor.position)

func _logpiece(p:Vector3,angle:float,length_m:float,large:bool):
 var edge:=R.rotated(U,angle)*length_m*.5
 var a:=_ground(p-edge)
 var b:=_ground(p+edge)
 var rise:=atan2(b.y-a.y,length_m)
 var height:=1.1 if large else 1.53
 var scale3:=Vector3(a.distance_to(b)/(4.05 if large else 3.04),height,height)
 var center:=(a+b)*.5-U*(.17 if large else .021)
 _prop(SNAG if large else TRUNK,center,angle,scale3,false,rise)
 var sections:=ceili(length_m/.44)
 for i in sections:
  var ground:=a.lerp(b,(i+.5)/sections)
  if i%2==0:_shade(ground,.93,.87,.92)
  _solid(ground+U*.19,Vector3(.47,.39,.47))
 var root:=_ground(a-edge.normalized()*.58)-U*.1
 _prop(STUMP,root,angle,Vector3.ONE*1.34,false)
 _solid(root+U*.24,Vector3(.73,.58,.73))

func _deadfall(p:Vector3,idx:int):
 _reserve(p,6.2,6.3)
 var angle:=float(idx)*2.02
 var x:=R.rotated(U,angle)
 var z:=Z.rotated(U,angle)
 _logpiece(p+z*2.36,angle+.34+sin(idx)*.44,6.64,true)
 _logpiece(p-x-z*2.,angle-.62,5.55,false)
 var stem:=_ground(p+x*3.77+z*.56)
 _line(stem-U*.18,stem+U*3.1,.283,LOG.darkened(.52),9)
 _solid(stem+U*1.54,Vector3(.52,3.18,.52))
 for j in 8:
  var branch:=R.rotated(U,TAU*j/8.)
  var stem_top:=stem+U*3.03+branch*.192
  _line(stem_top,stem_top+branch*.058+U*_rng.randf_range(.11,.83),.065,WOOD,4)
 for j in 9:
  var wood:=_ground(stem+R*_rng.randf_range(-1.,1.)+Z*_rng.randf_range(-1.6,1.6))
  _line(wood,wood+Vector3(.65,.069,.5*sin(j)),.053,SLAG,4)
 if idx%3!=1:
  var where:=p+z*.15
  _fallen(where,angle+.75+.36*sin(idx))
  _prop(CRATE,_ground(p+x*1.88),angle+.51)
 _place_props("Timber%d"%idx,109.)
 _flush(_material,132.,"Stump%d"%idx)
