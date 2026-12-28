extends Node3D
## Ground crew, follow-me vehicle and apron operations. Rigid models share a
## material, lights are paint only, movement stays out of the runway corridor.
const Kit=preload("res://cockpit/shell.gd")
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const DARK:=Color("1c252c")
const GREY:=Color("66727b")
const METAL:=Color("c2ccca")
const GLASS:=Color("324652")
const PALE:=Color("eee6d4")
const ORANGE:=Color("f69223")
const STRIPE:=Color("f9d556")
const RED:=Color("db4425")
const STANDS:=[Vector2(221,1380),Vector2(240,640),Vector2(237,-230)]
const ROAD:=32.
var g
var paint:=StandardMaterial3D.new()
var clock:=0.
var tug:Node3D
var guide:Node3D
var tanker:Node3D
var snow:Node3D
var greeter:Node3D
var arms:Array[Node3D]=[]
var legs:Array[Node3D]=[]
var snow_cover:Node3D
var apron:=Vector3.ZERO
var stand:=Vector3.ZERO
var destination:=Vector3.ZERO
var progress:=0.
var active:=false
var delay:=0.
var shelter:=0.
var fuel_stop:=0.
var moving_to:Vector3
var _speed:=0.
var _service:=false

var _marker:=0.

func _piece(k,title:String,p:Vector3,parent:Node=self,lit:=false)->MeshInstance3D:
    var node=k.finished(parent,title,paint)
    node.position=p
    node.visibility_range_end=2100.
    node.visibility_range_end_margin=90.
    if lit:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    return node

func _vehicle(label:String,c:Color,kind:int)->Node3D:
    var k:=Kit.new()
    var truck:=kind in [2,3,4]
    var length:=9.6 if truck else 4.9
    var radius:=.61 if truck else .43
    var width:=2.5 if truck else 2.05
    var h:=1.52 if truck else 1.03
    var cab:=length*.5-1.42
    k.box(Y*radius,Vector3(width*.88,.33,length),DARK)
    k.box(Y*h*.78,Vector3(width,h*.62,length-.12),c)
    k.box(Vector3(0,h*1.41,-cab),Vector3(width*.91,h*.72,2.1),GLASS)
    k.box(Vector3(0,h*1.8,-cab),Vector3(width,.22,2.32),PALE)
    k.box(Vector3(0,h*1.965,-cab),Vector3(width*.69,.21,.33),ORANGE)
    for side in [-1,1]:
        k.box(Vector3(.485*width*side,h*.85,0),Vector3(.09,.18,length-.12),PALE)
        for z in [-.92,.98]:
            k.box(Vector3(.44*width*side,h*1.4,z-cab),Vector3(.1,h*.72,.16),c)
        for j in ([-3.4,1.96,3.54] if truck else [-1.44,1.44]):
            var hub:=Vector3(side*width*.5,radius,j)
            k.tube(hub-X*.24,hub+X*.24,radius,radius,DARK,10)
            k.tube(hub-X*.26,hub+X*.26,radius*.54,radius*.54,METAL)
        k.box(Vector3(width*.34*side,h*.84,-length*.5),Vector3(.45,.26,.12),Color("fff6c2"))
        k.box(Vector3(width*.34*side,h*.84,length*.5),Vector3(.44,.22,.11),RED)
    match kind:
        0:
            # Black-yellow checks and a signboard visible from the aircraft.
            for j in 10:
                for i in 2:
                    k.box(Vector3((j-4.5)*.193,1.19+i*.20,2.45),Vector3(.194,.2,.08),STRIPE if (j+i)%2 else DARK)
            k.box(Vector3(0,1.89,2.2),Vector3(2,.79,.15),DARK)
            for i in range(-2,3):
                k.box(Vector3(i*.31,2.05-abs(i)*.14,2.29),Vector3(.29,.13,.06),STRIPE)
        1:
            k.beam(Z*1.7+Y*.8,Z*9.5+Y*.51,.17,.22,ORANGE)
            k.box(Vector3(0,1.33,1.22),Vector3(1.75,.41,2.12),GREY)
        2:
            k.tube(Vector3(0,2.26,-1.89),Vector3(0,2.26,4.52),1.23,1.23,METAL,14)
            for z in [-1.42,3.86]:
                k.tube(Vector3(0,2.26,z),Vector3(0,2.26,z+.39),1.25,1.25,ORANGE,14)
            k.box(Vector3(0,3.48,1.2),Vector3(.9,.2,6),GREY)
        3:
            k.box(Vector3(0,1.84,1.34),Vector3(2.35,1.2,6.6),c)
            k.box(Vector3(0,.63,-5.34),Vector3(4.,1.16,.5),ORANGE,Basis(Y,.22))
            k.box(Vector3(0,.12,-5.57),Vector3(4.,.23,.32),DARK,Basis(Y,.22))
    return _piece(k,label,Vector3.ZERO,self,true)

func _hangar():
    var pad:=Kit.new()
    pad.box(Y*-.19,Vector3(125,.36,52),GREY)
    pad.box(Y*.015,Vector3(109,.034,.22),STRIPE)
    for side in [-22,22]:
        pad.box(Vector3(29,9,side),Vector3(52,18,.45),GREY)
        pad.box(Vector3(29,8,side),Vector3(52,3,.6),ORANGE)
        for i in 7:
            pad.box(Vector3(3+i*8,9,side),Vector3(.49,18,1.),METAL)
        pad.box(Vector3(30,18.3,side*.5),Vector3(58,.53,24),METAL,Basis(X,.10*sign(side)))
        pad.box(Vector3(2.,9,side*.86),Vector3(.7,18,7.3),METAL)
        pad.box(Vector3(2.,8.,side*.86),Vector3(1.0,3,7.3),ORANGE)
    pad.box(Vector3(55,9.,0),Vector3(1.,18,44),DARK)
    pad.box(Vector3(3,17,0),Vector3(1.,2.8,45),DARK)
    for i in range(-9,10):
        pad.box(Vector3(i*6.4,.001,0),Vector3(.055,.016,51.9),DARK)
    for i in range(-4,5):
        pad.box(Vector3(0,.001,i*5.7+2.7),Vector3(124,.016,.06),DARK)
    for side in [-1,1]:
        pad.box(Vector3(-32,.003,side*17.),Vector3(54,.023,.24),PALE)
        for col in range(1,9):
            var x:=1.5+col*6.
            pad.box(Vector3(x,11.3,side*22.),Vector3(5.1,2.1,1.15),GLASS)
            pad.box(Vector3(x,11.3,side*22.),Vector3(5.2,.09,1.28),GREY)
            for j in [-1.6,-.54,.54,1.6]:
                pad.box(Vector3(x+j,11.3,side*22.),Vector3(.09,2.17,1.3),GREY)
            pad.box(Vector3(x,16.9,side*9.),Vector3(4.,.25,.68),PALE)
            pad.beam(Vector3(x,14.,side*21),Vector3(x,17.,side*16),.36,.41,DARK)
            pad.box(Vector3(x,17.2,0),Vector3(.32,.54,43),GREY)
        for j in range(8):
            pad.box(Vector3(1.63,9.1,side*(15.7+.82*j)),Vector3(.16,17.6,.063),GREY)
        for j in range(9):
            pad.box(Vector3(1.65,5+j*.29,side*14.75),Vector3(.19,.132,.52),DARK,Basis(X,side*.4))
        pad.box(Vector3(0.,15.2,side*12.5),Vector3(.82,.43,3.8),PALE)
        pad.box(Vector3(1.7,13.3,side*18.5),Vector3(.25,2.43,4.7),DARK)
        for dz in [-1,0,1]:
            pad.box(Vector3(1.5,13.3,side*18.5+dz),Vector3(.2,1.64,.32),ORANGE,Basis(X,.37))
    var roof=_piece(pad,"Annexe",Vector3(214,.12,1280),self,true)
    var mat:=ShaderMaterial.new()
    mat.shader=preload("res://airfield/service.gdshader")
    mat.set_shader_parameter("grain",preload("res://airfield/aggregate.png"))
    roof.material_override=mat
    # Collision proxies cover the solid walls only. The open bay stays usable.
    for side in [-22,22]:g.region_world._register(Vector3(243,9,1280+side),Vector3(52,18,.45))
    g.region_world._register(Vector3(269,9,1280),Vector3(.8,18,44))
    g.region_world._register(Vector3(244,18,1280),Vector3(57,2.,44))
    tug=_vehicle("Tractor",ORANGE,1)
    var stand_in:=Node3D.new()
    stand_in.name="TowPlane"
    tug.add_child(stand_in)
    stand_in.position=Vector3(0,0,15.1)
    for path in ["res://planes/0body.res","res://planes/0down.res"]:
        var part:=MeshInstance3D.new()
        part.mesh=load(path)
        part.visibility_range_end=1200.
        part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        stand_in.add_child(part)

func _worker():
    var body:=Kit.new()
    body.box(Y*1.18,Vector3(.33,.63,.52),ORANGE)
    body.box(Y*1.03,Vector3(.345,.11,.535),PALE)
    body.ellipsoid(Y*1.72,Vector3(.14,.20,.14),Color("aa7859"))
    body.ellipsoid(Y*1.84,Vector3(.18,.12,.17),STRIPE)
    body.box(Y*1.73,Vector3(.17,.18,.39),DARK)
    greeter=_piece(body,"Marshaller",Vector3.ZERO,self,true)
    for side in [-1,1]:
        var leg:=Kit.new()
        leg.beam(Vector3(0,-.85,.068*side),Vector3.ZERO,.15,.19,DARK)
        leg.box(Vector3(.05,-.85,.068*side),Vector3(.34,.16,.17),DARK)
        legs.append(_piece(leg,"Stride",Vector3(0,.94,.092*side),greeter))
        var arm:=Kit.new()
        arm.beam(Vector3.ZERO,Y*.68,.132,.169,DARK)
        arm.tube(Y*.57,Y*1.15,.076,.055,RED)
        arm.tube(Y*.9,Y*1.03,.079,.077,PALE)
        arms.append(_piece(arm,"Signal",Vector3(0,1.43,side*.30),greeter))
    var roof:=Kit.new()
    for side in [-3.,3.]:
        for front in [-2.,2.]:
            roof.box(Vector3(front,1.73,side),Vector3(.2,3.45,.2),GREY)
    roof.box(Y*3.47,Vector3(5.,.32,7.),STRIPE)
    _piece(roof,"Shelter",Vector3(171,.12,1358))

func build(game):
    g=game
    name="AirfieldServices"
    paint.vertex_color_use_as_albedo=true
    paint.vertex_color_is_srgb=true
    paint.roughness=.74
    _hangar()
    preload("res://airfield/logistics.gd").new().build(self,g.region_world)
    _worker()
    guide=_vehicle("FollowMe",STRIPE,0)
    guide.hide()
    tanker=_vehicle("Refueller",PALE,2)
    tanker.hide()
    snow=_vehicle("Plough",RED,3)
    var strip:=Kit.new()
    strip.box(Y*.04,Vector3(3.9,.09,314),Color("e1e9ee"))
    snow_cover=_piece(strip,"SnowTrack",Vector3(183,.13,-396))

    tick(0.)

func taxi(site:int):
    apron=Vector3.ZERO
    if site<3:
        stand=Vector3(STANDS[site].x,.12,STANDS[site].y)
    else:
        var offset:Vector2=g.region_world.strips[site-3]
        apron=Vector3(offset.x,0,offset.y)
        stand=apron+Vector3(155,.12,-230)
        # Guest aprons connect to the western lane. A marked link to the
        # runway runs across the north edge of the parking bays.
    destination=apron+Vector3(0,.12,stand.z-apron.z)
    g.player.reset_runway(g.kind)
    g.player.position=stand
    g.player.turn_course(-PI*.5)
    g.player.stability_assist=g.assist
    g.phase="runway"
    g.throttle=0.
    g.cam_frame=g.player.basis.get_rotation_quaternion()
    active=true
    if g.get("ground_drive"):g.ground_drive.enter(g,true)
    progress=21.
    _marker=0.
    guide.show()
    _guide(0.)
    g._say("Руление   ·   следуй за жёлтой машиной")
    g.world.reset_physics_interpolation()

func _course(at:float)->Vector3:
    var straight:=stand.x-destination.x-ROAD
    if at<straight:return stand-X*at
    var curve:=clampf((at-straight)/ROAD,0.,PI*.5)
    var excess:=maxf(0.,at-straight-PI*.5*ROAD)
    var pos:=destination+Vector3(ROAD*(1.-sin(curve)),0,ROAD*(cos(curve)-1.))
    return pos-Z*excess-X*smoothstep(8.,65.,excess)*46.

func _guide(dt:float):
    if not guide.visible:return
    var dist:float=guide.position.distance_to(g.player.position)
    var wanted:=clampf((58.-dist)*.47,0.,13.) if active else 18.
    _speed=move_toward(_speed,wanted,4.6*dt)
    progress+=_speed*dt
    var p:=_course(progress)
    guide.position=p
    guide.basis=Basis.looking_at(_course(progress+.1)-p,Y)
    if progress>stand.x-apron.x+145.:guide.hide()

func _fuel(dt:float):
    if g.dynamics.refueling and not _service:
        _service=true
        moving_to=g.player.position+g.player.basis*Vector3(13,.0,1)
        tanker.basis=g.player.basis*Basis(Y,PI*.5)
        tanker.position=moving_to+g.player.basis.x*35.
        tanker.show()
        tanker.reset_physics_interpolation()
    if not tanker.visible:return
    if g.dynamics.refueling: fuel_stop=move_toward(fuel_stop,1.,dt*.38)
    else:
        _service=false
        fuel_stop=move_toward(fuel_stop,0.,dt*.27)
        if fuel_stop<=0.:tanker.hide()
    tanker.position=moving_to+tanker.basis.z*35.*(1.-smoothstep(0.,1.,fuel_stop))

func tick(dt:float):
    clock+=dt
    if active:
        var p:Vector3=g.player.position-apron
        if g.player.airborne or (absf(p.x)<27. and absf(wrapf(g.player.heading,-PI,PI))<.32):
            active=false
            if g.get("ground_drive") and g.ground_drive.active:g.ground_drive.leave(g)
            g._say("Полоса свободна   ·   разрешён взлёт")
        else:
            _marker-=dt
            if _marker<=0.:
                _marker=.45
                g._say("Поворот вправо   ·   совмести нос с полосой" if p.x<48 else "К полосе   ·   вперёд и педали")
    _guide(dt)
    _fuel(dt)
    shelter=move_toward(shelter,1. if g.weather in [6,7] else 0.,dt*.046)
    delay-=dt
    if delay>0:return
    delay=0. if g.camera.position.distance_to(Vector3(180,0,690))<1480. else .22
    # Tow the aircraft out from its own open service bay, then return to cover.
    var pull:=fmod(clock,104.)
    tug.position=Vector3(234.-66.*(smoothstep(2.,31.,pull)-smoothstep(68.,100.,pull)),.12,1280)
    tug.rotation.y=PI*.5
    var stride:=smoothstep(0.,.024,minf(shelter,1.-shelter))
    var swing:=sin(shelter*TAU*39.)*stride
    greeter.position=Vector3(77+94.*shelter,.12+.062*absf(swing),1369.-11.*shelter)
    greeter.rotation.y=(.12 if g.weather in [6,7] else PI+.12)*stride
    var close:=greeter.position.distance_to(g.player.position)<32.
    for i in 2:
        var side:=1.-2.*i
        legs[i].rotation.z=side*swing*.59
        arms[i].rotation.x=side*lerpf(-.44 if close else .81+.59*sin(4*clock),2.96,maxf(stride,shelter))
        arms[i].rotation.z=-side*swing*.34
    snow.visible=g.weather==8
    snow_cover.visible=snow.visible
    if snow.visible:
        var amount:=clampf(fmod(clock*.017,1.)*1.18,0.,1.)
        snow.position=Vector3(183,.12,-552.+314.*amount)
        snow.rotation.y=PI
        snow_cover.scale.z=maxf(.001,1.-amount)
        snow_cover.position.z=-390.+157.*amount

func tower_view():
    var target:Vector3=tug.position if not active else (guide.position+g.player.position)*.5
    var field:=apron if active else Vector3.ZERO
    g.camera.position=field+Vector3(264,39.6,893) if field==Vector3.ZERO else field+Vector3(159,42,-140)
    g.camera.look_at(target+Y*1.85,Y)
    g.camera.fov=clampf(3750./g.camera.position.distance_to(target),9.,38.)
