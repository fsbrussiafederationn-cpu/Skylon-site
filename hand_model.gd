extends "res://gear_model.gd"
## Кисть моделируется один раз. Для левой руки используется отражение.
const WEB=Color("645b43")
const SUEDE=Color("847759")
const SEAM=Color("ae996e")
const GUARD=Color("383b31")
const GRIP=Color("272b27")
const FATIGUE=Color("bebeb0")
const ARM=Color("bc8468")
enum {CLOSED,STICKS,MEDIC,OPEN}

func _init():
 mat.shader=preload("res://hand_surface.gdshader")
 mat.set_shader_parameter("thread",preload("res://assets/pad/thread.png"))

# Кольца вдоль оси пальца или конечности. Продольная производная
# учитывает сужение, защипы на ткани и скругления краёв.
func _skin(path:Array,axis:=Y,count:=10,fold:=0.):
 var start:=points.size()
 for j in path.size():
  var row:Array=path[j]
  var p:Vector3=row[0]
  var tangent:Vector3=(path[mini(j+1,path.size()-1)][0]-path[maxi(j-1,0)][0]).normalized()
  var u:=axis.cross(tangent).normalized()
  var v:=tangent.cross(u)
  for i in count:
   var a:=TAU*i/count
   var co:=cos(a)
   var si:=sin(a)
   var shade:Color=row[3]
   var offset:=0.
   var depth:=0.
   if fold>0.:
    var t:=p.z
    var warp:=4.*sin(3.*a+.015*t)+6.*cos(2.*a-.026*t)
    var hem:=.24*(t+warp)+.51*sin(4.*a)
    var rib:=sin(hem)*.5+.5
    var pressure:=fold*smoothstep(42.,65.,t)
    depth=pressure*(3.3*sin(5.*a+.014*t)+2.2*sin(3.*a-.034*t)-8.*pow(rib,3.)+1.6*cos(a*8.+.025*t))
    offset=pressure*warp*.74
    shade=shade.darkened(pressure*.32*pow(rib,3.))
   elif kind==3:
    var tendon:=a+p.z*.002
    var radius:=smoothstep(41.,127.,p.z)
    depth=(1.-radius)*1.46*cos(7.*tendon)+1.78*radius*sin(tendon*3.)
    shade=shade.darkened(maxf(0.,-.032*depth))
   var radial:Vector3=u*co*(row[1]+depth)+v*si*(row[2]+depth)
   points.append(p+radial+tangent*offset)
   normals.append(radial.normalized())
   rgb.append(shade)
   uv.append(Vector2(float(kind),0.))
 for j in path.size():
  var base:=start+j*count
  for i in count:
   var id:=base+i
   var next:=base+(i+1)%count
   var prev:=base+(i+count-1)%count
   var axial:=points[id+count if j+1<path.size() else id]-points[id-count if j>0 else id]
   var normal:Vector3=(points[next]-points[prev]).cross(axial).normalized()
   if normal.dot(normals[id])<0.:normal=-normal
   normals[id]=normal
   if j>0:indices.append_array([id-count,id,next,next,id-count,next-count])

func _round(a:Vector3,b:Vector3,r:float,h:float,col:Color,axis:=Y,count:=10):
 var d:=b-a
 _skin([[a,.12,.12,col],[a+d*.11,r*.76,h*.76,col],[a+d*.33,r,h,col],
  [a+d*.68,r,h,col],[a+d*.90,r*.78,h*.78,col],[b,.12,.12,col]],axis,count)

func _cuff(z:float,depth:float,r:float,col:Color,flat:=.91):
 var e:=minf(2.,depth*.24)
 _skin([[Z*z,r-5.,r*flat-5.,col.darkened(.48)],[Z*(z+e),r,r*flat,col],
  [Z*(z+depth-e),r+.7,r*flat+.7,col],[Z*(z+depth),r-4.,r*flat-4.,col.darkened(.37)]],Y,18)

func _finger(j:int,mode:int):
 var y:=28.-j*18.6
 var drop:=absf(j-1.25)
 var z:=-3.+drop*2.
 var rad:=10.2-.76*drop
 var k:=Vector3(46,y,z)
 var ink:=WEB.darkened(j*.028)
 # Смещение суставов средних фаланг меняется с формой захвата.
 var bend:=Vector3(38,y,-28+drop*3.)
 var joint:=Vector3(14,y-1,-40+drop*3.)
 var tip:=Vector3(-11,y-4,-28+drop*3.)
 if mode==STICKS:
  bend+=Vector3(0,0,-12)
  joint+=Vector3(0,0,-17)
  tip+=Vector3(-9,0,-14)
 if mode==OPEN:
  var length:float=[79.,89.,82.,65.][j]
  bend=Vector3(43,y+(1-j)*3.,-length*.44)
  joint=Vector3(37,y+(1-j)*6.,-length*.75)
  tip=Vector3(27,y+(1-j)*10.,-length)
 if mode==MEDIC:
  bend=Vector3(30,y-2,-21+drop*2.)
  joint=Vector3(8,y-5,-24)
  tip=Vector3(-14,y-6,-6)
 var finger:=[
  [k+Z*17.,14.,rad*1.1,GUARD],
  [k+Z*4.,14.,rad*1.15,ink],
  [k.lerp(bend,.37),12.8,rad*1.04,ink],
  [k.lerp(bend,.77),10.4,rad*.94,GUARD],
  [bend.lerp(k.lerp(joint,.5),.09),11.3,rad,ink],
  [bend.lerp(joint,.23),10.5,rad*.98,ink],
  [bend.lerp(joint,.46),10.1,rad*.94,ink],
  [bend.lerp(joint,.65),9.2,rad*.93,GUARD],
  [joint.lerp(bend.lerp(tip,.5),.11),9.8,rad*.97,GRIP],
  [joint.lerp(tip,.57),9.4,rad*.92,GRIP],
  [joint.lerp(tip,.87),6.2,rad*.67,GRIP],
  [tip,.13,.13,GRIP]]
 _skin(finger,Y,10)
 # Мягкие сегментированные накладки на костяшках.
 var a:=k+X*11.7
 _round(a+Z*14.,a-Z*13.,6.4,rad*.95,GRIP,Y,8)
 _round(a+Z*9.+X*4.,a-Z*9.+X*4.,3.2,rad*.68,WEB,Y,8)
 for l in [-1,1]:
  var ridge:=a+Vector3(7.,0,l*3.)
  tube(ridge-Y*4.8,ridge+Y*4.8,.7,SEAM,.7,4)

func glove_pose(mode:int)->ArrayMesh:
 kind=1
 _skin([[Vector3(46,-26,68),9.,10.,GRIP],
  [Vector3(45,-25,54),31.,34.,GRIP],[Vector3(44,-20,44),33.,36.,GUARD],
  [Vector3(44,-10,32),28.,40.,WEB],[Vector3(43,-5,18),24.,43.,SUEDE],
  [Vector3(44,-3,6),21.,41.,WEB],[Vector3(44,-2,-9),12.,34.,GRIP]],Y,16)
 for j in 4:_finger(j,mode)
 # Вставка на тыльной стороне и контрастный шов.
 _round(Vector3(61,1,7),Vector3(67,-13,44),6.,29.,GUARD,Y)
 for j in 4:
  var a:=Vector3(66,20-j*12,13)
  _round(a,a+Vector3(5,-9,24),2.,4.7,WEB,Y,8)
 for j in 6:
  var a:=Vector3(66.-absf(j-2.5),20-j*8.,12)
  tube(a,a-Y*4.,.65,SEAM,.65,4)
 # Большой палец с усиленной внутренней частью. У пульта кончик
 # ложится на головку стика. Для аптечки палец двигается отдельно.
 if mode!=MEDIC:
  var base:=Vector3(30,8,47)
  var mid:=Vector3(10,28,44)
  var next:=Vector3(-12,33,34)
  var end:=Vector3(-25,29,13)
  if mode==STICKS:
   base=Vector3(22,0,58)
   mid=Vector3(4,17,75)
   next=Vector3(-12,33,86)
   end=Vector3(-26,38,70)
   _round(base+Vector3(10,4,11),mid+Vector3(-2,3,14),9.,3.7,GUARD,Z,9)
   for j in 3:
    var seam:=base.lerp(mid,.29+.23*j)+Vector3(4,4,17)
    tube(seam-X*3.-Y*3.,seam+X*3.+Y*3.,.75,SUEDE,.75,5)
  if mode==OPEN:
   mid=Vector3(7,33,36)
   next=Vector3(-14,50,31)
   end=Vector3(-30,56,17)
  _skin([[Vector3(50,-17,40),16.,23.,GUARD],[Vector3(44,-6,48),23.,20.,GUARD],
   [base,19.,17.,WEB],[base.lerp(mid,.55),16.,15.,WEB],[mid,15.,14.,SUEDE],
   [mid.lerp(next,.4),14.,14.,WEB],[next,13.,13.,GUARD],[next.lerp(end,.48),12.,12.,GRIP],
   [next.lerp(end,.81),8.,9.,GRIP],[end,.2,.2,GRIP]],Z,12)
 return _take()

func _thumb_shape(pressed:bool)->ArrayMesh:
 kind=1
 var knuckle:=Vector3(43,38,47) if pressed else Vector3(34,42,30)
 var middle:=Vector3(26,52,30) if pressed else Vector3(29,60,25)
 var end:=Vector3(9,53,15) if pressed else Vector3(19,72,17)
 var pad:=Vector3(4,39,4) if pressed else Vector3(5,80,5)
 var root:=Vector3(41,10,42)
 _skin([[Vector3(43,-9,37),14.,13.,WEB],[root,21.,18.,WEB],
  [root.lerp(knuckle,.62),18.,17.,WEB],
  [knuckle.lerp(root.lerp(middle,.5),.17),17.,16.,SUEDE],
  [knuckle.lerp(middle,.48),15.,16.,WEB],[middle.lerp(knuckle.lerp(end,.5),.13),14.,15.,WEB],
  [middle.lerp(end,.5),14.,14.,WEB],[end.lerp(middle.lerp(pad,.5),.19),14.,14.,GUARD],
  [end.lerp(pad,.55),13.,14.,GRIP],[pad,13.,13.,GRIP],
  [pad+Vector3(-5,-3,-4),10.,11.,GRIP],[pad+Vector3(-8,-5,-7),6.,7.,GRIP],
  [pad+Vector3(-9,-7,-9),.3,.3,GRIP]],Z,16)
 _round(root+Z*15.,knuckle+Z*12.,10.,5.,GUARD,Z,9)
 for j in 3:
  var seam:=root.lerp(knuckle,.25+.18*j)+Z*18.
  tube(seam-X*4.,seam+X*4.,.76,SUEDE,.76,5)
 return _take()

# Две одинаковые сетки позволяют двигать суставы без замены всей кисти.
func _motion(original:ArrayMesh,final_pose:ArrayMesh)->ArrayMesh:
 var target:=final_pose.surface_get_arrays(0)
 for k in Mesh.ARRAY_MAX:
  if k not in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT]:target[k]=null
 var result:=ArrayMesh.new()
 result.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
 result.add_blend_shape("bend")
 result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,original.surface_get_arrays(0),[target])
 result.surface_set_material(0,mat)
 result.custom_aabb=original.get_aabb().merge(final_pose.get_aabb())
 return result

func moving_grip()->ArrayMesh:
 return _motion(glove_pose(CLOSED),glove_pose(OPEN))

func thumb()->MeshInstance3D:
 var node:=MeshInstance3D.new()
 node.mesh=_motion(_thumb_shape(false),_thumb_shape(true))
 node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 return node

func _take()->ArrayMesh:
 var instance:=mesh()
 var resource:=instance.mesh as ArrayMesh
 instance.free()
 return resource

func combat_sleeve()->MeshInstance3D:
 kind=5
 _cuff(-6.,33.,36.,GRIP)
 _cuff(2.,18.,38.,GUARD)
 _cuff(6.,4.,38.5,WEB)
 _cuff(17.,9.,39.,GRIP)
 # Скручивание, складки и шов манжеты.
 kind=2
 var rings:=[]
 for i in 42:
  var z:=37.+i*8.32
  var r:=42.+17.*smoothstep(42.,82.,z)+14.*smoothstep(94.,250.,z)
  var ao:=smoothstep(39.,63.,z)
  rings.append([Z*z,r,r*.93,FATIGUE.darkened(.53-.53*ao)])
 _skin(rings,Y,19,1.)
 kind=5
 _cuff(20.,27.,47.,GUARD)
 _cuff(22.,22.,47.5,WEB)
 _cuff(24.,2.,47.8,SUEDE)
 # Стяжка на запястье.
 _round(Vector3(-26,38,32),Vector3(26,38,32),12.,9.,GRIP,Y,10)
 _round(Vector3(-24,43,32),Vector3(24,43,32),10.,6.,WEB,Y,10)
 for sign in [-1,1]:
  for j in 7:
   var x:float=(j-3)*5.
   var a:=Vector3(x,48.8-absf(x)*.15,32+sign*7)
   tube(a-X*1.5,a+X*1.5,.63,SEAM,.63,4)
 kind=0
 tube(Vector3(3,47,32),Vector3(3,50,32),7.,GRIP,6.,12)
 tube(Vector3(3,50,32),Vector3(3,51.2,32),5.7,STEEL,4.,12)
 tube(Vector3(3,51.2,32),Vector3(3,51.5,32),3.7,GUARD,3.6,10)
 return mesh()

func bare_arm()->MeshInstance3D:
 kind=3
 var rings:=[]
 for i in 26:
  var z:float=i*9.5
  var r:=32.+17.*smoothstep(-2.,180.,z)+1.1*sin(z*.049)
  var ao:=smoothstep(23.,39.,z)*(1.-smoothstep(195.,224.,z))*(.64+.36*smoothstep(5.,22.,absf(z-52.)))
  rings.append([Z*z+X*(2.*sin(.024*z)),r,r*.90,ARM.darkened(.34-.34*ao)])
 _skin(rings,Y,24)
 kind=1
 _cuff(-10.,31.,37.,GRIP)
 _cuff(13.,12.,38.,WEB)
 _cuff(39.,26.,41.5,GRIP)
 _cuff(44.,16.,42.,GUARD)
 kind=0
 slab(Vector3(0,37,51),Vector3(39,10,32),STEEL,4.)
 slab(Vector3(0,41,51),Vector3(35,8,28),DARK,5.)
 for i in 7:box(Vector3(i*3-9,45,51),Vector3(1,1,6 if i%2 else 11),Color("84c8a9"))
 kind=2
 rings=[]
 for i in 18:
  var z:=250.+i*9.9
  var r:=60.+16.*smoothstep(232.,320.,z)
  rings.append([Z*z,r,r*.925,FATIGUE])
 _skin(rings,Y,19,.86)
 _skin([[Z*216.,46.,39.,FATIGUE.darkened(.5)],[Z*214.,55.,51.,FATIGUE.darkened(.34)],
  [Z*217.,62.,57.,FATIGUE],[Z*230.,63.,58.,FATIGUE],[Z*236.,61.,57.,FATIGUE.darkened(.25)]],Y,20)
 _cuff(233.,24.,67.,FATIGUE)
 _cuff(253.,18.,70.,FATIGUE)
 return mesh()
