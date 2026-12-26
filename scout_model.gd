extends Node3D
## Собственная стилизованная модель. Сетка собирается единожды для всей группы.
const FABRIC:=Color("515a47")
const VEST:=Color("394137")
const INK:=Color("181e21")
const GLOVE:=Color("292c28")
const METAL:=Color("515b60")
const STRAP:=Color("78745a")
const TAPE:=Color("e99f49")
const LENS:=Color("33919b")
const UP:=Vector3.UP
const FORWARD:=Vector3.BACK
const SIDE:=Vector3.RIGHT

class Builder:
 var points:=PackedVector3Array()
 var colors:=PackedColorArray()
 var corners:=[Vector3(-1,0,1),Vector3(1,0,1),Vector3(1,0,-1),Vector3(-1,0,-1)]
 func tri(a:Vector3,b:Vector3,c:Vector3,t:Color):
  points.append(a)
  points.append(b)
  points.append(c)
  colors.append(t)
  colors.append(t)
  colors.append(t)
 func block(center:Vector3,d:Vector3,t:Color,rounding:=.32,top:=.94,angle:=0.,twist:=0.):
  var r:=rounding
  var row:=[Vector3(-1+r,0,1),Vector3(1-r,0,1),Vector3(1,0,1-r),Vector3(1,0,-1+r),Vector3(1-r,0,-1),Vector3(-1+r,0,-1),Vector3(-1,0,-1+r),Vector3(-1,0,1-r)] if r>0. else corners
  var rot:=Basis(Vector3.FORWARD,twist)*Basis(Vector3.RIGHT,angle)
  var u:=rot.y*d.y*.5
  var center1:=center+u
  var center2:=center-u
  for i in row.size():
   var a:=rot*(Vector3(row[i])*d*.5)
   var b:=rot*(Vector3(row[(i+1)%row.size()])*d*.5)
   var light:=.28*(b-a).normalized().cross(rot.y).dot(Vector3(-.6,.6,.53))
   var wall:=t.lightened(light*.46) if light>0 else t.darkened(-light)
   tri(center2+a,center2+b,center1+b*top,wall)
   tri(center2+a,center1+b*top,center1+a*top,wall)
   tri(center1,center1+a*top,center1+b*top,t.lightened(.13))
   tri(center2,center2+a,center2+b,t.darkened(.44))
 func bake(mat:StandardMaterial3D)->ArrayMesh:
  var mesh:=ArrayMesh.new()
  var arrays:=[]
  arrays.resize(Mesh.ARRAY_MAX)
  arrays[Mesh.ARRAY_VERTEX]=points
  arrays[Mesh.ARRAY_COLOR]=colors
  mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
  mesh.surface_set_material(0,mat)
  points.clear()
  colors.clear()
  return mesh

var floor_height:=0.
var shade:MeshInstance3D
var pivot:=Node3D.new()
var chest:MeshInstance3D
var helmet:MeshInstance3D
var thighs:Array[MeshInstance3D]=[]
var shins:Array[MeshInstance3D]=[]
var soles:Array[MeshInstance3D]=[]
var motion:=0.
var crouch:=0.
var stride:=0.
var pose_time:=0.
var stance:=0.
var heading:=0.
var fallen:=false
var _active_chest:Mesh
var _relaxed_chest:Mesh
var _dropped:MeshInstance3D
var _start_pose:Array[Transform3D]=[]
var _joints:Array[Node3D]=[]
var _fall_time:=0.
var _touchdown:=.5
var _turn:=0.
var _side:=1.
var _drop_start:=Transform3D.IDENTITY
var _released:=false

static func _mat(alpha:bool=false)->StandardMaterial3D:
 var mat:=StandardMaterial3D.new()
 mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 mat.vertex_color_use_as_albedo=true
 mat.vertex_color_is_srgb=true
 mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 if alpha:mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 return mat

static func meshes()->Dictionary:
 var b:=Builder.new()
 var m:=_mat()
 var result:={}
 # Опорная точка снаряжения совпадает с тазом.
 b.block(Vector3(0,.048,0),Vector3(.357,.175,.26),FABRIC,.53)
 b.block(Vector3(0,.123,0),Vector3(.381,.085,.269),GLOVE,.42)
 b.block(Vector3(0,.125,.139),Vector3(.104,.063,.026),METAL,0.)
 b.block(Vector3(0,.275,0),Vector3(.331,.311,.248),FABRIC,.48,1.14)
 b.block(Vector3(0,.432,0),Vector3(.422,.276,.297),VEST,.45,.96)
 b.block(Vector3(0,.32,.133),Vector3(.31,.294,.075),INK,.14)
 b.block(Vector3(0,.425,.17),Vector3(.242,.067,.017),STRAP,0.)
 for j in 3:
  var x:float=(j-1)*.102
  b.block(Vector3(x,.26,.191),Vector3(.095,.175,.067),STRAP,.12)
  b.block(Vector3(x,.31,.198),Vector3(.1,.065,.076),VEST,.15)
  b.block(Vector3(x,.3,.239),Vector3(.026,.05,.009),GLOVE,0.)
 b.block(Vector3(0,.37,-.185),Vector3(.33,.384,.172),FABRIC,.35)
 b.block(Vector3(0,.292,-.27),Vector3(.284,.177,.066),VEST,.14)
 for j in 3:
  b.block(Vector3(0,.26+j*.05,-.303),Vector3(.217,.012,.006),STRAP,0.)
 b.block(Vector3(.177,.439,-.164),Vector3(.087,.157,.102),GLOVE,.13)
 b.block(Vector3(.203,.623,-.17),Vector3(.012,.242,.012),INK,0.)
 # Плечи, ремни и рукава накинуты поверх разгрузки.
 for side in [-1.,1.]:
  var x:float=side
  b.block(Vector3(x*.129,.544,.008),Vector3(.069,.069,.349),STRAP,.22,1.,.04)
  b.block(Vector3(x*.105,.368,-.272),Vector3(.031,.334,.012),GLOVE,0.)
  b.block(Vector3(x*.191,.126,-.035),Vector3(.077,.127,.148),VEST)
  b.block(Vector3(x*.213,.12,-.03),Vector3(.042,.028,.113),STRAP,0.)
 b.block(Vector3(0,.593,0),Vector3(.194,.134,.219),GLOVE,.66)
 var base_count:=b.points.size()
 for side in [-1.,1.]:
  var x:float=side
  b.block(Vector3(x*.235,.438,.056),Vector3(.141,.263,.165),FABRIC,.62,1.,-.41,-x*.12)
  b.block(Vector3(x*.238,.472,.049),Vector3(.153,.081,.178),VEST,.68,1.,-.41)
  b.block(Vector3(x*.246,.425,.071),Vector3(.156,.042,.177),TAPE,.62,.97,-.41)
  b.block(Vector3(x*.249,.326,.124),Vector3(.139,.099,.149),GLOVE,.52)
  b.block(Vector3(x*.202,.325,.215),Vector3(.137,.155,.238),FABRIC,.38,.9,.16,-x*.32)
  b.block(Vector3(x*.135,.297,.3),Vector3(.13,.121,.121),GLOVE,.59)
 var gear_offset:=b.points.size()
 # Игровой бластер с заметной окраской.
 b.block(Vector3(.078,.387,.271),Vector3(.096,.117,.342),INK,.21,1.,.28)
 b.block(Vector3(.078,.366,.402),Vector3(.104,.098,.177),METAL,.13,1.,.28)
 b.block(Vector3(.078,.31,.583),Vector3(.052,.053,.227),INK,.54,1.,.28)
 b.block(Vector3(.078,.284,.667),Vector3(.073,.071,.061),TAPE,.32,1.,.28)
 b.block(Vector3(.078,.275,.7),Vector3(.041,.041,.013),INK,.61,1.,.28)
 b.block(Vector3(.078,.462,.301),Vector3(.065,.067,.085),INK,.49,1.,.28)
 b.block(Vector3(.078,.458,.342),Vector3(.038,.03,.004),LENS,0.,1.,.28)
 # Вторая поза с опущенными руками использует ту же сетку корпуса.
 var base:=b.points.slice(0,base_count)
 var colors:=b.colors.slice(0,base_count)
 var gear:=b.points.slice(gear_offset)
 var gear_tints:=b.colors.slice(gear_offset)
 result.chest=b.bake(m)
 b.points=gear
 b.colors=gear_tints
 result.gear=b.bake(m)
 b.points=base
 b.colors=colors
 for side in [-1.,1.]:
  var x:float=side
  var twist:=-x*(.58 if x>0. else .34)
  var shoulder:=Vector3(.271*x,.411,-.018)
  b.block(shoulder,Vector3(.148,.32,.161),FABRIC,.58,1.,.34,twist)
  b.block(shoulder+Vector3(-.017*x,.035,.01),Vector3(.16,.085,.179),VEST,.57,1.,.34,twist)
  b.block(shoulder,Vector3(.16,.046,.179),TAPE,.57,1.,.34,twist)
  var elbow:=Vector3((.344 if x>0. else .319)*x,.283,-.072)
  b.block(elbow,Vector3(.148,.118,.145),GLOVE,.49)
  var hand:=Vector3(.60,.17,-.13) if x>0. else Vector3(-.372,.015,-.117)
  b.block((elbow+hand)*.5,Vector3(.14,.269,.139),FABRIC,.46,.91,.16,-1.15 if x>0. else .2)
  b.block(hand,Vector3(.136,.136,.128),GLOVE,.54)
 result.relaxed=b.bake(m)
 # Шлем, забрало и рельеф полумаски.
 b.block(Vector3(0,.113,.009),Vector3(.24,.262,.245),INK,.55,.92)
 b.block(Vector3(0,.213,-.021),Vector3(.31,.15,.317),VEST,.62,.94)
 b.block(Vector3(0,.294,-.02),Vector3(.296,.077,.296),FABRIC,.52,.69)
 b.block(Vector3(0,.319,-.022),Vector3(.106,.047,.236),STRAP,.24)
 b.block(Vector3(0,.195,.093),Vector3(.314,.039,.194),GLOVE,.44)
 b.block(Vector3(0,.17,.126),Vector3(.263,.093,.092),METAL,.38,1.04)
 b.block(Vector3(0,.168,.143),Vector3(.245,.071,.091),Color("084555"),.51,1.14)
 b.block(Vector3(0,.185,.179),Vector3(.19,.012,.022),LENS,.46)
 b.block(Vector3(-.048,.181,.192),Vector3(.055,.014,.006),Color("99e3df"),0.)
 b.block(Vector3(0,.089,.129),Vector3(.183,.118,.145),GLOVE,.66,1.17)
 for j in 3:b.block(Vector3(0,.055+.026*j,.2),Vector3(.074,.01,.012),METAL,0.)
 for x in [-1.,1.]:
  b.block(Vector3(x*.135,.151,-.016),Vector3(.079,.154,.118),GLOVE,.37)
  b.block(Vector3(x*.161,.157,-.025),Vector3(.039,.099,.097),STRAP,.57)
  b.block(Vector3(x*.104,.079,.136),Vector3(.072,.066,.088),METAL,.53)
  b.block(Vector3(x*.139,.247,-.015),Vector3(.027,.034,.127),TAPE,.13)
 result.helmet=b.bake(m)
 b.block(Vector3(0,-.213,0),Vector3(.154,.432,.199),FABRIC,.58,1.2)
 b.block(Vector3(0,-.219,0),Vector3(.19,.047,.227),VEST,.56,1.)
 b.block(Vector3(0,-.236,.087),Vector3(.149,.141,.064),STRAP,.23)
 b.block(Vector3(0,-.409,.018),Vector3(.168,.153,.177),GLOVE,.56)
 result.thigh=b.bake(m)
 b.block(Vector3(0,-.034,.092),Vector3(.122,.17,.065),METAL,.52)
 b.block(Vector3(0,-.221,-.018),Vector3(.153,.335,.164),FABRIC,.61,1.08)
 b.block(Vector3(0,-.282,0),Vector3(.154,.056,.174),VEST,.43)
 b.block(Vector3(0,-.36,0),Vector3(.161,.143,.177),GLOVE,.5)
 result.shin=b.bake(m)
 b.block(Vector3(0,-.016,.043),Vector3(.166,.102,.3),GLOVE,.46,.91)
 b.block(Vector3(0,-.062,.043),Vector3(.174,.047,.312),INK,.37)
 result.sole=b.bake(m)
 for i in 12:
  var a:=Vector3(.52,0,.37)*Vector3(cos(i*TAU/12.),0,sin(i*TAU/12.))
  var z:=Vector3(.52,0,.37)*Vector3(cos((i+1)*TAU/12.),0,sin((i+1)*TAU/12.))
  b.tri(Vector3.ZERO,a,z,Color(.027,.034,.03,.86))
  b.colors[-2]=Color(.03,.03,.03,0.)
  b.colors[-1]=Color(.03,.03,.03,0.)
 result.shade=b.bake(_mat(true))
 return result

func _part(parent:Node3D,mesh:Mesh,at:Vector3)->MeshInstance3D:
 var part:=MeshInstance3D.new()
 part.mesh=mesh
 # На старте за 600 м от деревни отдельные детали модели меньше пикселя.
 # Отсечение влияет только на рендер, логика и поза сохраняются.
 part.visibility_range_end=320.
 part.visibility_range_end_margin=12.
 part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 parent.add_child(part)
 part.position=at
 return part

func assemble(kit:Dictionary):
 add_child(pivot)
 _active_chest=kit.chest
 _relaxed_chest=kit.relaxed
 _dropped=_part(self,kit.gear,Vector3.ZERO)
 _dropped.hide()
 chest=_part(pivot,_active_chest,Vector3.ZERO)
 helmet=_part(chest,kit.helmet,UP*.54)
 for s in [-1.,1.]:
  var thigh:=_part(pivot,kit.thigh,SIDE*.099*s)
  var shin:=_part(thigh,kit.shin,UP*-.41)
  thighs.append(thigh)
  shins.append(shin)
  soles.append(_part(shin,kit.sole,UP*-.414))
 shade=_part(self,kit.shade,UP*.029)
 _joints=[pivot,chest,helmet,thighs[0],shins[0],soles[0],thighs[1],shins[1],soles[1]]

func pose(dt:float,speed:float,low:float,dir:Vector3,look:Vector3):
 if fallen:return
 var instant:=dt==0.
 if instant:shade.position.y=floor_height+.029
 if dir.length_squared()>.0001:
  var yaw:=atan2(dir.x,dir.z)
  heading=yaw if instant else lerp_angle(heading,yaw,1.-exp(-dt*11.))
 rotation.y=heading
 var angle:=clampf(wrapf(atan2(look.x,look.z)-heading,-PI,PI),-1.08,1.08) if look.length_squared()>.001 else 0.
 var k:=1. if instant else (1.-exp(-dt*9.5))
 crouch=lerpf(crouch,low,k)
 motion=lerpf(motion,speed,k)
 stance=lerpf(stance,angle,k)
 if motion>.01:stride+=dt*clampf(4.5+motion*2.35,5.,15.)
 pose_time+=dt
 var amount:=clampf(motion*.49,0.,1.)
 var run:=clampf((motion-1.5)*.51,0.,1.)
 var sway:=cos(stride)*amount
 var bend:=crouch*1.03
 var up:=sin(pose_time*3.1)*.004*maxf(0.,1.-crouch)
 pivot.position.y=floor_height+.909-.413*(1.-cos(bend)*cos(.39*amount))-.414*(1.-cos(crouch*.51))-.054*run+.017*amount*cos(stride*2.)+up
 pivot.position.z=-(.21 if floor_height>.0 else .112)*crouch
 chest.rotation=Vector3(.135*crouch+.184*run+amount*.031*sin(stride*2.),stance-.163*sway,.061*sway)
 helmet.rotation=Vector3(-.14*crouch-.12*run,.17*sway+stance*.29,-.042*sway)
 for j in 2:
  var s:=1. if j>0 else -1.
  var lift:=maxf(0.,sin(stride)*s)*amount*(.47+.64*run)
  var shin_bend:=.048+crouch*.503+lift
  var hip:=bend+sway*s*(.42+.2*run)+lift*.42
  thighs[j].rotation=Vector3(-hip,s*.14*crouch,s*crouch*.14)
  shins[j].rotation.x=shin_bend+hip*.75
  soles[j].rotation.x=-shin_bend+hip*.25+.56*lift

func emitter()->Vector3:
 return chest.to_global(Vector3(.078,.274,.708))

# Анимация выполняется только у выбывших персонажей. Весь путь задаётся
# во внутренних координатах модели, чтобы не смещать её точку на маршруте.
func knock_down(direction:Vector3):
 if fallen:return
 fallen=true
 _fall_time=0.
 _released=false
 _start_pose.clear()
 for joint in _joints:_start_pose.append(joint.transform)
 var push:=global_basis.transposed()*direction
 _side=1. if push.x>=0. else -1.
 _turn=clampf(atan2(-push.x,maxf(.16,-push.z)),-1.09,1.09)
 _touchdown=clampf(.27+.27*(pivot.position.y-floor_height),.36,.53)

func fall_tick(delta:float):
 if not fallen or _fall_time>=1.15:return
 _fall_time=minf(_fall_time+maxf(delta,0.),1.15)
 _apply_fall()

func finish_fall():
 if not fallen or _fall_time>=1.15:return
 _fall_time=1.15
 _apply_fall()
 reset_physics_interpolation()

func _apply_fall():
 var phase:=_fall_time/_touchdown
 var t:=minf(phase,1.)
 var slide:=smoothstep(0.,1.27,phase)
 var settle:=maxf(0.,_fall_time-_touchdown)
 var bounce:=maxf(0.,sin(settle*26.))*exp(-settle*12.)
 var yaw:=Basis(UP,_turn*smoothstep(0.,1.,t))
 var h0:=_start_pose[0].origin.y-floor_height
 var h:=lerpf(h0,.212,t*t)+.06*t*(1.-t)+.06*bounce
 var feet:=_start_pose[0].origin
 pivot.basis=yaw
 pivot.position=UP*(floor_height+h)+FORWARD*feet.z*(1.-slide)-yaw.z*slide*.27
 var tilt:=smoothstep(.02,1.02,phase)
 var twist:=_side*(.21*sin(t*PI)+.07*t)
 chest.basis=_start_pose[1].basis.slerp(Basis(SIDE,-1.555+.105*bounce)*Basis(UP,twist),tilt)
 helmet.basis=_start_pose[2].basis.slerp(Basis(UP,_side*.65)*Basis(SIDE,-.18-.19*bounce),smoothstep(.14,1.14,phase))
 # Двухзвенная нога с постоянной длиной сегментов. Пятки скользят
 # по полу, пока колени сгибаются и затем распрямляются в разное время.
 var mix:=smoothstep(.0,.50,phase)
 for i in 2:
  var s:=1. if i==1 else -1.
  var straight:=s==_side
  var spread:=smoothstep(.12,1.48 if straight else 1.65,phase)
  var z:=lerpf(.12,.803 if straight else .714,spread)
  var dy:=h-lerpf(.09,.137,spread)
  var knee:=acos(clampf((dy*dy+z*z-.41*.41-.414*.414)/(2.*.41*.414),-1.,1.))
  var hip:=-atan2(z,dy)-atan2(.414*sin(knee),.41+.414*cos(knee))
  var idx:=3+i*3
  var open:=s*lerpf(.1,.19 if straight else .42,slide)
  thighs[i].basis=_start_pose[idx].basis.slerp(Basis(UP,open)*Basis(SIDE,hip),mix)
  shins[i].basis=_start_pose[idx+1].basis.slerp(Basis(SIDE,knee),mix)
  var ankle:=lerpf(0.,-1.42,spread)-hip-knee
  soles[i].basis=_start_pose[idx+2].basis.slerp(Basis(SIDE,ankle)*Basis(FORWARD,s*.31*spread),mix)
 shade.scale=Vector3(1.+.32*tilt,1.,1.+2.67*tilt)
 shade.position=-yaw.z*.29*slide+UP*(floor_height+.029)
 shade.basis=yaw.scaled_local(shade.scale)
 if phase>=.48:
  if not _released:
   chest.mesh=_relaxed_chest
   _dropped.show()
   _drop_start=pivot.transform*chest.transform
   _released=true
  var fall:=clampf((_fall_time-_touchdown*.48)/.54,0.,1.)
  var rest:=Basis(UP,_turn+_side*.87)*Basis(FORWARD,_side*PI*.5)
  var offset:=Basis(UP,_turn)*Vector3(.88*_side,0.,.04)
  var at:=offset+UP*(floor_height+.062)-rest*Vector3(.078,.38,.35)
  _dropped.basis=_drop_start.basis.slerp(rest,smoothstep(0.,1.,fall))
  _dropped.position=_drop_start.origin.lerp(at,fall)+UP*fall*(1.-fall)*1.12+Basis(UP,_turn)*SIDE*_side*fall*(1.-fall)*.68

func revive():
 if not fallen:return
 fallen=false
 chest.mesh=_active_chest
 _dropped.hide()
 shade.transform=Transform3D(Basis.IDENTITY,UP*(floor_height+.029))
 for i in _joints.size():_joints[i].transform=_start_pose[i]
 _start_pose.clear()
 reset_physics_interpolation()
