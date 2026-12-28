extends Node3D
## Кисти и предметы привязаны к камере. У оружия, магазина, кистей и
## предплечий отдельные точки вращения. Физикой и запасами управляет игра.
const G=preload("res://gear_model.gd")
const Hand=preload("res://hand_model.gd")
const X=Vector3.RIGHT
const Y=Vector3.UP
const Z=Vector3.BACK
const MAG=Vector3(0,8,-134)
var stage:=Node3D.new()
var gun:MeshInstance3D
var clip:MeshInstance3D
var flash:MeshInstance3D
var left:=Node3D.new()
var right:=Node3D.new()
var glove_l:=MeshInstance3D.new()
var glove_r:=MeshInstance3D.new()
var thumb:MeshInstance3D
var poses:Array[ArrayMesh]=[]
var sleeve_l:MeshInstance3D
var sleeve_r:MeshInstance3D
var arm:MeshInstance3D
var skin:ShaderMaterial
var knee:MeshInstance3D
var rubber:MeshInstance3D
var buckle:MeshInstance3D
var lever:MeshInstance3D
var tail:MeshInstance3D
var needle:MeshInstance3D
var plunger:MeshInstance3D
var bomb:MeshInstance3D
var joy:MeshInstance3D

func _ready():
 physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 add_child(stage)
 # Уменьшение вокруг оптического центра оставляет перспективу неизменной.
 stage.scale=Vector3.ONE*.00017
 var b:=G.new()
 gun=b.rifle()
 clip=b.magazine()
 var hands:=Hand.new()
 poses=[hands.moving_grip(),hands.glove_pose(Hand.STICKS),hands.glove_pose(Hand.MEDIC)]
 left.add_child(glove_l)
 right.add_child(glove_r)
 glove_l.scale.x=-1.
 for glove in [glove_l,glove_r]:
  glove.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 thumb=hands.thumb()
 right.add_child(thumb)
 sleeve_l=hands.combat_sleeve()
 sleeve_r=sleeve_l.duplicate() as MeshInstance3D
 # При одинаковой выкройке узор ткани на двух рукавах различается.
 var cloth:=hands.mat.duplicate() as ShaderMaterial
 cloth.set_shader_parameter("phase",Vector3(.34,.75,.49))
 sleeve_r.material_override=cloth
 arm=hands.bare_arm()
 skin=hands.mat.duplicate() as ShaderMaterial
 arm.material_override=skin
 knee=b.leg()
 knee.material_override=hands.mat
 rubber=b.band(false)
 buckle=b.band(true)
 b.tube(-X*54,X*54,7.,G.DARK)
 for i in [-1,1]:b.tube(X*i*36.,X*i*54.,8.,G.METAL)
 lever=b.mesh()
 b.box(Z*.5,Vector3(32,5,1),Color("b96933"))
 tail=b.mesh()
 needle=b.syringe()
 b.tube(-Y*63,Y,6.,G.CREAM)
 b.tube(-Y*6,Y,19.,G.BLUE)
 plunger=b.mesh()
 bomb=b.bomb()
 joy=b.controller()
 b.kind=4
 for i in 9:
  var dir:=Basis(Z,i*TAU/9.)*X
  b.tube(-Z*6.,dir*(47.+float((i*37)%57))-Z*(30.+float((41*i)%70)),16.,Color("ffb02d"),1.,6)
 b.tube(Z*9.,-Z*145.,27.,Color("fff3bc"),3.,8)
 flash=b.mesh()
 for item in [gun,clip,flash,left,right,sleeve_l,sleeve_r,arm,knee,rubber,buckle,lever,tail,needle,plunger,bomb,joy]:
  stage.add_child(item)
 pose("",0.,false,0.,0.,0.,0.,false)

func _basis(z:Vector3,y:=Y)->Basis:
 var f:=z.normalized()
 var s:=y.cross(f).normalized()
 return Basis(s,f.cross(s),f)

func _sleeve(hand:Node3D,sleeve:Node3D,side:float):
 var start:=hand.transform*Vector3(46*side,-34,47)
 var reach:=Vector3(389*side,-528 if side<0. else -465,-114)-start
 var rot:=_basis(reach)
 sleeve.transform=Transform3D(rot.scaled_local(Vector3(1.,1.,reach.length()/370.)),start)

func _hold(what:Transform3D,side:float)->Transform3D:
 var wrist:=Vector3(46*side,-34,47)
 return Transform3D(what.basis,what.origin-what.basis*wrist)

func _treatment(action:String,t:float,is_leg:bool,drop:float):
 var injection:=action=="kit"
 var leg:=is_leg and not injection
 var tight:=action=="tourniquet"
 arm.visible=not leg
 knee.visible=leg
 if leg:
  var k:=Vector3(-.22,-.58,.81)
  knee.transform=Transform3D(_basis(k,Y+Z),Vector3(-5,-41,-601)+Y*drop)
  left.transform=Transform3D(Basis(Z,-.61)*Basis(Y,-.4),Vector3(-76,-78+drop,-511))
  sleeve_l.visible=true
 else:
  var dir:=Vector3(-.88,-.41,.24)
  arm.transform=Transform3D(_basis(dir,Y+Z*.70),Vector3(108,-85+drop,-396))
  left.transform=_hold(arm.transform,-1.)
  sleeve_l.visible=false
 var body:=knee.transform if leg else arm.transform
 var scale_band:=1.68 if leg else .95
 var center:=body*Vector3(0,0,205 if leg else 133)
 var top:=center+body.basis.y*(46.*scale_band)
 var hand:=Transform3D.IDENTITY
 if injection:
  var enter:=smoothstep(.24,.45,t)
  var press:=smoothstep(.47,.68,t)
  var retract:=smoothstep(.7,.82,t)
  skin.set_shader_parameter("contact",enter*(1.-retract))
  var angle:=Basis(X,.042)*Basis(Z,-.76+.15*enter)
  var offset:=(1.-enter)*Vector3(142,56,40)+retract*Vector3(164,13,65)
  var tip:=top+offset-angle.y*(11.+21.*enter)
  needle.visible=true
  plunger.visible=true
  needle.transform=Transform3D(angle.scaled(Vector3.ONE*1.14),tip)
  plunger.transform=needle.transform*Transform3D(Basis.IDENTITY,Y*(190.-43.*press))
  hand=Transform3D(angle*Basis(Y,.61),needle.transform*(Y*(128.-press*7.)-X*4.))
  thumb.show()
  _bend(thumb,press)
 else:
  skin.set_shader_parameter("contact",0.)
  var band:=buckle if tight else rubber
  var fasten:=smoothstep(.25,.55,t)
  var twist:=smoothstep(.55,.79,t)
  var wind:=fasten*(1.-fasten)*4.
  var lock:=.54+.46*fasten
  band.visible=t>.20
  band.transform=Transform3D(body.basis*Basis(Z,(1.-fasten)*1.24),center)
  band.scale=Vector3(lock*scale_band,lock*scale_band,1.)
  var ang:=twist*PI*1.21
  var grip:=top+body.basis.y*17.
  if tight:
   lever.visible=t>.51
   lever.transform=Transform3D(body.basis*Basis(Y,ang),center+body.basis.y*(scale_band*66.))
   grip=lever.position+lever.basis.x*21.
  else:
   var drag:=Vector3(139,-3,44)*sin(PI*twist)
   tail.visible=t>.53 and t<.79
   tail.transform=Transform3D(_basis(drag+Z).scaled_local(Vector3(1.,1.,drag.length()+1.)),grip)
   grip+=drag
  grip+=Vector3(120,50,45)*(1.-fasten)+Vector3(-91,37,44)*wind+Vector3(200,-20,85)*smoothstep(.78,.89,t)
  hand=Transform3D(Basis(Y,.53+sin(ang)*.44)*Basis(Z,-.69),grip+Vector3(20,6,9))
 right.transform=hand
 _sleeve(right,sleeve_r,1.)
 if leg:_sleeve(left,sleeve_l,-1.)

func _bend(glove:MeshInstance3D,amount:float):
 if not is_equal_approx(glove.get_blend_shape_value(0),amount):
  glove.set_blend_shape_value(0,amount)

var _run:=0.
var _side:=0.
var _follow:=Vector2.ZERO
var _corner:=0.
var _breath:=0.

func motion(run:float,side:float,follow:Vector2,corner:float):
 _run=run
 _side=side
 _follow=follow
 _corner=corner
 _breath=fmod(_breath+get_physics_process_delta_time()*1.85,TAU)

func pose(action:String,t:float,leg:bool,moving:float,phase:float,kick:float,aim:float,limp:bool):
 if gun==null:return
 var care:=action in ["kit","strap","tourniquet"]
 var swap:=care or action=="throw" or action=="launch"
 var change:=minf(smoothstep(0.,.24,t),1.-smoothstep(.80,1.,t)) if swap else 0.
 if action=="launch":change=smoothstep(0.,.39,t)
 var handoff:=change>.51
 thumb.hide()
 var grip:=Hand.CLOSED
 if handoff:
  if action=="launch":grip=Hand.STICKS
  elif action=="kit":grip=Hand.MEDIC
 var offhand:=Hand.STICKS if grip==Hand.STICKS else Hand.CLOSED
 if glove_l.mesh!=poses[offhand]:glove_l.mesh=poses[offhand]
 if glove_r.mesh!=poses[grip]:glove_r.mesh=poses[grip]
 if offhand==Hand.CLOSED:
  var relax:=.42-.20*smoothstep(.35,.52,t)+.18*smoothstep(.68,.81,t)
  _bend(glove_l,relax if handoff and care and (not leg or action=="kit") else 0.)
 if grip==Hand.CLOSED:
  _bend(glove_r,smoothstep(.54,.65,t) if action=="throw" else 0.)
 for item in [arm,knee,rubber,buckle,lever,tail,needle,plunger,joy,bomb,flash]:item.hide()
 gun.visible=not handoff
 clip.visible=not handoff
 sleeve_l.visible=true
 if handoff:
  var drop:=-(1.-change)*766.
  if care:
   _treatment(action,t,leg,drop)
   return
  if action=="throw":
   var raise:=smoothstep(.27,.44,t)
   var throw:=smoothstep(.44,.67,t)
   var travel:=Vector3(142,-114,-335).lerp(Vector3(189,4,-276),raise)
   travel=travel.lerp(Vector3(47,24,-578),throw)+Y*(drop-209.*smoothstep(.64,.83,t))
   bomb.visible=t<.58
   bomb.transform=Transform3D(Basis(X,-.51+raise*.7-throw*1.03)*Basis(Z,.28-throw*.91),travel)
   right.transform=bomb.transform*Transform3D(Basis(Y,.11),-Y*14.)
   left.transform=Transform3D(Basis(X,-.55)*Basis(Z,.65),Vector3(-103,-126+drop-131.*raise,-426))
  else:
   joy.show()
   joy.transform=Transform3D(Basis(X,-.44+.07*smoothstep(.57,.84,t)),Vector3(0,-90+drop,-394))
   left.transform=joy.transform*Transform3D(Basis(Y,.42),Vector3(-113,-32,7))
   right.transform=joy.transform*Transform3D(Basis(Y,-.42),Vector3(113,-32,7))
 else:
  var pull:=minf(smoothstep(0.,.29,t),1.-smoothstep(.79,1.,t)) if action=="reload" else 0.
  var movement:=moving*(1.-aim*.83)
  var bob:=Vector3(sin(phase)*11.,-absf(cos(phase))*14.,sin(phase*2.)*5.)*movement
  if limp:bob.y-=maxf(0.,cos(phase))*17.*movement
  var rot:=Basis(Y,.21*(1.-aim))*Basis(X,.066*(1.-aim)+kick*.057-change*.6)*Basis(Z,-.048*(1.-aim)-.95*pull)
  var origin:=Vector3(159,-220,-322).lerp(Vector3(0,-136,-340),aim)+bob
  origin+=Vector3(0,-change*650.,kick*24.)+Vector3(-64,127,-154)*pull
  # Отдача, запаздывание рук при смене взгляда и перекат с пятки на носок.
  var relaxed:=(1.-aim)*(1.-pull)*(1.-change)
  var run:=_run*relaxed
  var heel:=sin(phase-.48)
  var step:=cos(phase*2.-.72)
  origin+=Vector3(-19.*_side-22.*_follow.x,4.*sin(_breath)+17.*_follow.y,4.*cos(_breath))*relaxed
  origin+=Vector3(-21.+heel*24.,17.*step-18.,68.+12.*heel)*run
  rot=rot*Basis(Y,(.43+.06*heel)*run+relaxed*(.033*_side-.04*_follow.x))
  rot=rot*Basis(X,(-.21+.047*step)*run+relaxed*(.008*sin(_breath)+_follow.y*.047))
  rot=rot*Basis(Z,.28*run+relaxed*(.055*_corner+.051*_side+.021*heel*movement))
  gun.transform=Transform3D(rot,origin)
  right.transform=gun.transform*Transform3D(Basis(X,-.18),-Y*41.)
  left.transform=gun.transform*Transform3D(Basis(X,.78),Vector3(0,19,-323))
  var out:=minf(smoothstep(.22,.46,t),1.-smoothstep(.54,.76,t)) if action=="reload" else 0.
  clip.transform=gun.transform*Transform3D(Basis(X,.11*out),MAG-Y*out*208.)
  clip.position+=Vector3(-132,-283,67)*out
  if action=="reload":
   var grab:=minf(smoothstep(.02,.22,t),1.-smoothstep(.76,.97,t))
   left.transform=left.transform.interpolate_with(clip.transform*Transform3D(Basis(Y,.47),Vector3(0,-101,-10)),grab)
  if kick>.45:
   flash.show()
   flash.transform=gun.transform*Transform3D(Basis(Z,kick*2.).scaled(Vector3.ONE*kick),Vector3(0,40,-705))
 _sleeve(left,sleeve_l,-1.)
 _sleeve(right,sleeve_r,1.)
