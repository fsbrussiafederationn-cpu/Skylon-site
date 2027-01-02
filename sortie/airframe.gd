extends Node3D
## Flight rig for the four licensed, UV-textured airframes. Geometry and
## attribution are in mesh/ and credits.gd. Axes match planes/aircraft.gd.
const Tyres=preload("res://planes/tyres.gd")
var panel_flaps:=Vector2(-1.,-1.)
var aileron_hold:=Vector2(2.,2.)
var leg_loss:=0
var frame:=13
var hull:MeshInstance3D
var wing_panels:Array[MeshInstance3D]=[]
var trailing:Array[MeshInstance3D]=[]
var elevators:Array[MeshInstance3D]=[]
var engines:Array[MeshInstance3D]=[]
var tyres:Array[MeshInstance3D]=[]
var legs:Array[MeshInstance3D]=[]
var propellers:Array[MeshInstance3D]=[]
var turret:MeshInstance3D
var rudder:MeshInstance3D
var hook:MeshInstance3D
var sweep:=0.
var manual_sweep:=-1
var vector:=0.
var catching:=false
var drive:=0.
var _spin:=0.
var _yaw:=0.
var _elev:=0.
var _visual:Node3D
var _centres:=PackedVector3Array()
var _air:=false

func _part(key:String)->MeshInstance3D:
    return _visual.find_child(key,true,false) as MeshInstance3D

func setup(id:int):
    frame=id
    _visual=load("res://sortie/mesh/%d.scn"%id).instantiate()
    add_child(_visual)
    hull=_part("Body")
    hook=_part("Hook")
    turret=_part("Dorsal")
    rudder=_part("Rudder")
    for item in ["Port","Starboard"]:
        if _part(item):wing_panels.append(_part(item))
    for suffix in ["L","R"]:
        if _part("Aileron"+suffix):trailing.append(_part("Aileron"+suffix))
        if _part("Elevator"+suffix):elevators.append(_part("Elevator"+suffix))
        if _part("Nozzle"+suffix):engines.append(_part("Nozzle"+suffix))
    for n in 4:
        if _part("Spinner"+str(n)):propellers.append(_part("Spinner"+str(n)))
    for suffix in ["L","R","N"]:
        var w:=_part("Wheel"+suffix)
        if not w:continue
        tyres.append(w)
        _centres.append(w.position)
        var leg:=_part("Leg"+suffix)
        if leg:
            legs.append(leg)
            var relative:=w.position-leg.position
            w.reparent(leg,false)
            w.position=relative
    deflect(Vector2.ZERO,0.,0.,1.)
    animate(.01,false,0.,0.,0.,0.)

func deflect(stick:Vector2,turn:float,flaps:float,gear:float):
    for i in legs.size():
        legs[i].visible=gear>.08 and not (leg_loss & (1<<i))
        legs[i].rotation.x=(1.-gear)*(-1.48 if i<2 else 1.5)
    if frame==16:
        for i in tyres.size():
            tyres[i].position=_centres[i]+Vector3(-.69 if i==0 else .69,-.649,.16)*gear
    for i in trailing.size():
        var s:=1. if i==1 else -1.
        var actual:=aileron_hold[i] if aileron_hold[i]<=1. else stick.x
        var flap:=panel_flaps[i] if panel_flaps[i]>=0. else flaps
        trailing[i].rotation.x=flap*.381+actual*s*.281
    for i in elevators.size():
        var side:=.0 if frame==16 else (1. if i==1 else -1.)
        elevators[i].rotation.x=stick.y*.318+side*stick.x*.083
    if rudder:rudder.rotation.y=-turn*.315

func roll_wheels(distance:float,dt:float):
    if absf(distance)<.00001:return
    for i in tyres.size():
        var tyre:=tyres[i]
        tyre.rotation.x-=Tyres.angle(distance,.54 if frame==16 else maxf(.23,_centres[i].y),dt)

func ground_pose(speed:float,air:bool,_pitch:float):
    drive=speed
    _air=air
    if frame==15:_visual.rotation.x=-.139*(1. if air else smoothstep(5.,40.,drive))

func aim(heading:float,angle:float):
    _yaw=heading
    _elev=angle

func animate(dt:float,running:bool,power:float,_pitch:float,_roll:float,_turn:float):
    if frame==13:
        var demand:=smoothstep(161.,404.,drive) if manual_sweep<0 else float(manual_sweep)
        sweep=move_toward(sweep,demand,dt*.285)
        for i in wing_panels.size():wing_panels[i].rotation.y=(1.-sweep)*.83*(-1. if i==0 else 1.)
        if hook:hook.rotation.x=move_toward(hook.rotation.x,.721 if catching else 0.,dt*1.45)
    elif frame==14:
        for n in engines:n.rotation.x=vector*1.515
    elif running:
        _spin=fposmod(_spin+dt*(8.+27.*power),TAU)
        for i in propellers.size():propellers[i].rotation.z=_spin+i*.48
        if turret:
            turret.rotation.y=lerp_angle(turret.rotation.y,_yaw,minf(1.,dt*4.))
            turret.rotation.x=move_toward(turret.rotation.x,_elev,dt*1.2)
