extends Node3D
## Separate flight of the exhausted airframe, shell, pilot and seat.
## Fixed batches. No new objects or ragdoll solver during a bail-out.
const Kit=preload("res://cockpit/shell.gd")
const Sections=preload("res://sortie/sections.gd")
const Fleet=preload("res://fleet/catalog.gd")
const OUTFIT:=Color("505647")
const HARNESS:=Color("2a3336")
const STEEL:=Color("46535d")
const WEBBING:=Color("a99f79")
const IVORY:=Color("ebe6d0")
const RESCUE:=Color("e26637")
const SEAMS:=Color("928a78")
const STAGES:=["","ФОНАРЬ","КРЕСЛО","ПАРАШЮТ","НА ЗЕМЛЕ"]
var game
var pilot:MeshInstance3D
var seat:MeshInstance3D
var chute:MeshInstance3D
var cloth:MeshInstance3D
var _feet:Array[MeshInstance3D]=[]
var _thigh:Array[MeshInstance3D]=[]
var _shins:Array[MeshInstance3D]=[]
var _arms:Array[MeshInstance3D]=[]
var _hands:Array[MeshInstance3D]=[]
var _touch:=-1.
var _folded:=false
var _landing:=Vector3.ZERO
var _ground_drop:=Vector3.ZERO
var stage:=0
var age:=0.
var canopy:=0.
var _flight:=Vector3.ZERO
var _drift:=Vector3.ZERO
var _chair:=Vector3.ZERO
var _rest:=Basis.IDENTITY
var _neutral:=Basis.IDENTITY
var _chair_spin:=0.
var _in_air:=false
var requested:=false
var _floor:Callable

func setup(context):
    name="Escape"
    game=context
    if not Fleet.jet(game.vehicle_id()):return
    _floor=game._ground
    var m:=StandardMaterial3D.new()
    m.vertex_color_use_as_albedo=true
    m.vertex_color_is_srgb=true
    m.roughness=.86
    m.cull_mode=BaseMaterial3D.CULL_DISABLED
    var k:=Kit.new()
    k.ellipsoid(Vector3(0.,.04,0.),Vector3(.228,.349,.144),OUTFIT,Basis.IDENTITY,12)
    k.ellipsoid(Vector3(0.,.49,-.045),Vector3(.15,.16,.148),Color("c4c8bd"),Basis.IDENTITY,12)
    k.ellipsoid(Vector3(0.,.52,-.126),Vector3(.146,.093,.092),Color("192836"),Basis.IDENTITY,12)
    k.ellipsoid(Vector3(0.,.41,-.162),Vector3(.071,.064,.043),HARNESS)
    k.box(Vector3(0.,.04,.132),Vector3(.284,.42,.154),HARNESS)
    k.box(Vector3(0.,-.13,-.018),Vector3(.402,.066,.247),WEBBING)
    for s:float in [-1.,1.]:
        var shoulder:=Vector3(s*.163,.255,0.)
        k.beam(Vector3(s*.133,.288,-.094),Vector3(s*.089,-.12,-.141),.063,.032,WEBBING)
        k.beam(shoulder,Vector3(s*.222,.603,-.143),.032,.024,HARNESS)
        k.box(Vector3(s*.121,.074,-.102),Vector3(.085,.108,.085),STEEL)
    pilot=k.finished(self,"Harness",m)
    for s:float in [-1.,1.]:
        k=Kit.new()
        k.tube(Vector3.ZERO,Vector3(0.,-.405,0.),.112,.084,OUTFIT)
        k.ellipsoid(Vector3(0.,-.391,0.),Vector3(.09,.092,.096),OUTFIT, Basis.IDENTITY,6)
        k.box(Vector3(s*.094,-.262,0.),Vector3(.04,.137,.109),HARNESS)
        var leg:MeshInstance3D=k.finished(pilot,"Thigh",m)
        _thigh.append(leg)
        leg.position=Vector3(s*.108,-.175,.017)
        k=Kit.new()
        k.tube(Vector3.ZERO,Vector3(0.,-.418,0.),.083,.062,OUTFIT)
        k.box(Vector3(0.,0.,-.078),Vector3(.116,.127,.044),STEEL)
        var shin:MeshInstance3D=k.finished(leg,"Shin",m)
        shin.position=Vector3(0.,-.405,0.)
        _shins.append(shin)
        k=Kit.new()
        k.ellipsoid(Vector3(0.,0.,-.05),Vector3(.079,.077,.142),HARNESS)
        k.box(Vector3(0.,-.053,-.047),Vector3(.156,.032,.24),Color("202229"))
        var foot:MeshInstance3D=k.finished(shin,"Boot",m)
        foot.position=Vector3(0.,-.418,0.)
        _feet.append(foot)
        k=Kit.new()
        k.ellipsoid(Vector3.ZERO,Vector3(.088,.098,.107),OUTFIT)
        k.tube(Vector3.ZERO,Vector3(0.,-.265,0.),.087,.069,OUTFIT)
        k.box(Vector3(s*.079,-.067,0.),Vector3(.02,.076,.085),WEBBING)
        var arm:MeshInstance3D=k.finished(pilot,"Sleeve",m)
        _arms.append(arm)
        arm.position=Vector3(s*.18,.244,0.)
        arm.rotation.z=s*.235
        k=Kit.new()
        k.ellipsoid(Vector3.ZERO,Vector3(.071,.077,.078),OUTFIT,Basis.IDENTITY,6)
        k.tube(Vector3.ZERO,Vector3(0.,-.252,0.),.07,.053,OUTFIT)
        k.ellipsoid(Vector3(0.,-.272,0.),Vector3(.061,.076,.062),HARNESS)
        var hand:MeshInstance3D=k.finished(arm,"Glove",m)
        hand.position.y=-.265
        _hands.append(hand)
    k=Kit.new()
    k.box(Vector3(0.,.048,.25),Vector3(.551,1.34,.154),STEEL)
    k.box(Vector3(0.,.48,.15),Vector3(.335,.286,.22),HARNESS)
    k.box(Vector3(0.,-.287,0.),Vector3(.49,.149,.622),HARNESS)
    for s:float in [-1.,1.]:
        k.beam(Vector3(.255*s,-.34,.31),Vector3(.255*s,.7,.31),.068,.085,Color("66727c"))
        k.tube(Vector3(.115*s,-.311,.36),Vector3(.115*s,.393,.36),.065,.047,STEEL)
        k.box(Vector3(.25*s,-.17,-.02),Vector3(.07,.198,.364),STEEL)
        k.box(Vector3(.25*s,-.059,-.15),Vector3(.071,.046,.069),RESCUE)
    seat=k.finished(self,"Seat",m)
    k=Kit.new()
    for i in 24:
        var a:=TAU*i/24.
        var b:=TAU*(i+1)/24.
        var col:=RESCUE if i%6<=1 else IVORY
        for j in 6:
            var u:=j/6.
            var v:=(j+1)/6.
            var mid:=(a+b)*.5
            k.quad(_fabric(a,u),_fabric(mid,u,.062),_fabric(mid,v,.062),_fabric(a,v),col)
            k.quad(_fabric(mid,u,.062),_fabric(b,u),_fabric(b,v),_fabric(mid,v,.062),col)
            k.beam(_fabric(a,u),_fabric(a,v),.018,.018,SEAMS)
        var edge:=_fabric(a,1.)
        k.beam(edge,_fabric(b,1.),.033,.033,HARNESS)
        var hand:=Vector3(.222 if edge.x>0. else -.222,.603,-.143)
        k.beam(edge,hand,.018,.018,SEAMS)
    chute=k.finished(self,"RoundCanopy",m)
    # Share the fabric until the lines slacken. Fold it toward the ground
    # with a small vertex shader, outside the main per-frame scene cost.
    cloth=MeshInstance3D.new()
    cloth.name="LandingFabric"
    cloth.mesh=chute.mesh
    cloth.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var silk:=ShaderMaterial.new()
    silk.shader=preload("res://sortie/fabric.gdshader")
    cloth.material_override=silk
    add_child(cloth)
    cloth.hide()
    pilot.hide()
    seat.hide()
    chute.hide()

func _fabric(theta:float,f:float,rib:=0.)->Vector3:
    var r:=.26+3.46*sin(f*PI*.486)
    return Vector3(cos(theta)*r,5.51+2.35*cos(f*PI*.482)+rib,sin(theta)*r)

func start():
    if not pilot or stage>0:return
    var p=game.player
    if not p.airborne or p.crashed:return
    stage=1
    game.sortie.live.sections.detach(p,Sections.GLASS,p.velocity)
    game.sound.cue("release",.85,.94)
    var logbook=game.sortie.live.logbook
    logbook.add("Сброс фонаря",logbook.RESCUE,7,Vector3.ZERO,-1,logbook.events[-1].id if logbook.events else 0)
    var front:Vector3=-p.basis.z.slide(Vector3.UP).normalized()
    if front.length_squared()<.2:front=Vector3.FORWARD
    _rest=Basis.looking_at(front)
    _drift=game.dynamics.wind*.55

func _leave():
    stage=2
    var p=game.player
    var point:Vector3=game.cabin.eye()
    var pos:Vector3=p.to_global(point-Vector3.UP*.26)
    _neutral=p.global_basis.orthonormalized()
    if is_instance_valid(game.craft._riders):game.craft._riders.hide()
    pilot.global_transform=Transform3D(_neutral,pos)
    seat.global_transform=pilot.global_transform
    _flight=p.velocity+(_neutral.y*16.+Vector3.UP*9.)
    _in_air=true
    pilot.show()
    seat.show()
    pilot.reset_physics_interpolation()
    seat.reset_physics_interpolation()
    game.sound.cue("liftoff",.52,1.43)

func tick(dt:float):
    if stage==0:return
    age+=dt
    if stage==1:
        if age<.225:return
        _leave()
    if stage==2 and age>=1.12:
        _chair=_flight+Vector3(2.,-7.,3.)
        stage=3
        chute.show()
        chute.global_transform=pilot.global_transform
        chute.reset_physics_interpolation()
        game.sound.cue("latch",.8,.7)
    if stage>=3 and seat.visible:
        _chair+=Vector3.DOWN*dt*9.81
        _chair*=exp(-dt*.28)
        seat.position+=_chair*dt
        _chair_spin+=dt*2.7
        seat.basis=_rest*Basis(Vector3(1.,.34,.65).normalized(),_chair_spin)
        if seat.position.y<=_floor.call(seat.position)+.35 or age>21.:seat.hide()
    if stage==4:
        _settle()
        return
    if not _in_air:return
    canopy=smoothstep(1.13,2.24,age)
    var side:=sin(age*1.49)*.094*canopy
    var level:=_neutral.slerp(_rest,smoothstep(.22,1.55,age)).orthonormalized()
    pilot.basis=level*Basis(Vector3.BACK,side)*Basis(Vector3.RIGHT,sin(age*2.64)*.076)
    var air:=_flight-_drift
    var resistance:=.19+canopy*1.74
    air.y+=dt*(22.*(1.-smoothstep(.26,.55,age))-9.81)
    air.y*=exp(-dt*(.036+canopy*1.57))
    air.x*=exp(-dt*resistance)
    air.z*=exp(-dt*resistance)
    _flight=_drift+air
    pilot.position+=_flight*dt
    if stage==2:seat.transform=pilot.transform
    else:
        var width:=.06+.94*canopy
        chute.transform=Transform3D(pilot.basis.scaled_local(Vector3(width,.085+.915*smoothstep(1.11,1.81,age),width)),pilot.position)
    var h:=_pose(smoothstep(.71,1.98,age),0.,0.)
    var ground:float=_floor.call(pilot.position)+h
    if pilot.position.y<=ground:
        pilot.position.y=ground
        _in_air=false
        stage=4
        pilot.basis=_rest
        _landing=pilot.position-Vector3.UP*h
        _touch=age
        if canopy>.5:
            var drop:=_landing+_rest*Vector3(0.,0.,4.4)
            drop.y=_floor.call(drop)
            _ground_drop=drop-_landing
            cloth.transform=Transform3D(_rest,pilot.position)
            cloth.material_override.set_shader_parameter("downwind",_rest.transposed()*(_ground_drop-Vector3.UP*h))
            cloth.show()
            cloth.reset_physics_interpolation()
        chute.hide()
        if seat.position.distance_to(pilot.position)<1.:seat.hide()

func _pose(raised:float,landed:float,compression:float)->float:
    var hip:=lerpf(.94,.28,raised)-.19*landed+.57*compression
    var knee:=-hip*1.41-.117-.38*compression
    for i in 2:
        var side:=1. if i else -1.
        var stride:=side*(.056*sin(age*3.1)*(1.-landed)+.108*landed)
        _thigh[i].rotation.x=hip+stride
        _shins[i].rotation.x=knee
        _feet[i].rotation.x=-hip-knee-stride
        _arms[i].rotation.x=lerpf(.48,.16,landed)+.13*compression
        _hands[i].rotation.x=lerpf(2.4,.37,landed)
    return .245+.405*cos(hip)+.418*cos(hip+knee)

func _settle():
    if _folded:return
    var t:=age-_touch
    _folded=t>=2.52
    var brace:=smoothstep(0.,.205,t)*(1.-smoothstep(.205,.93,t))
    var u:=smoothstep(.11,1.19,t)
    var h:=_pose(1.,u,brace)
    pilot.position=_landing+Vector3.UP*h
    if not cloth.visible:return
    var amount:=smoothstep(.0,2.52,t)
    cloth.material_override.set_shader_parameter("settle",amount)

func follow(cam:Camera3D,yaw:float,elevation:float):
    var at:Vector3=game.player.position+Vector3.UP*2.7 if stage==1 else pilot.position
    var landed:=smoothstep(0.,2.82,age-_touch) if stage==4 else 0.
    var open:=canopy*(1.-landed)
    var distance:=lerpf(9.-3.6*landed,16.8,open)
    var arm:=_rest*Basis(Vector3.UP,yaw+.89)*Vector3(0.,sin(elevation)*distance,cos(elevation)*distance)
    var focus:=at+Vector3.UP*3.58*open
    cam.position=focus+arm
    cam.position.y=maxf(cam.position.y,_floor.call(cam.position)+1.55)
    if (cam.position-focus).length_squared()>.08:cam.look_at(focus)
    cam.fov=52.
