extends Node3D
## Civil traffic is scenery, independent of the list of 20 competitors.
## The flight school uses paved connector 640 and taxis back at -940.
const Model=preload("res://traffic/airliner.gd")
const H:=.12
const END:=1630.
const RAD:=465.
const ARC:=PI*RAD
const HOLD:=63.
enum Stage { TAXI, HOLD_SHORT, LINE_UP, ROLL, CLIMB, CROSSWIND, DOWNWIND, BASE, FINAL, LAND, EXIT }
var trainer:MeshInstance3D
var liner:MeshInstance3D
var liner_velocity:=Vector3.ZERO
var _prop:MeshInstance3D
var _g
var _clock:=0.
var _wait:=0.
var _state:=Stage.TAXI
var _speed:=9.
var _bank:=0.
var _pitch:=0.
var _angle:=0.
var _s:=0.
var _height:=0.
var _orbit:=0.
var _delay:=0.
var _pattern_alt:=310.
var _approach:=0.
var _elapsed:=0.
var _slow:=1.
var _abort:=false
var _final_alt:=0.
var _wind:=0.
var _last_stage:=-1
var _laps:=0
var _goarounds:=0
var _touches:=0
var _departures:=0
var _holds:=0

func setup(g):
    _g=g
    var builder=Model.new()
    trainer=builder.make(false)
    liner=builder.make(true)
    add_child(trainer)
    add_child(liner)
    _prop=MeshInstance3D.new()
    var blade:=BoxMesh.new()
    blade.size=Vector3(.132,2.72,.085)
    var paint:=StandardMaterial3D.new()
    paint.albedo_color=Color("202732")
    blade.material=paint
    _prop.mesh=blade
    _prop.position=Vector3(0,1.54,-3.96)
    _prop.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    trainer.add_child(_prop)
    # Choose the local circuit altitude from the actual ground profile.
    for i in 25:
        var z:=lerpf(-END,END,i/24.)
        var a:=PI*i/24.
        _pattern_alt=maxf(_pattern_alt,_floor(-2.*RAD,z)+105.)
        _pattern_alt=maxf(_pattern_alt,_floor(RAD*(cos(a)-1.),-END-RAD*sin(a))+105.)
        _pattern_alt=maxf(_pattern_alt,_floor(-RAD*(cos(a)+1.),END+RAD*sin(a))+105.)
    _pattern_alt=minf(_pattern_alt,570.)
    _s=1375.
    _orbit=1.16+g.region*.83
    _airway(0.,0)
    _circuit(0.,Vector3(0.,0.,1300.),Vector3.ZERO,0)
    trainer.reset_physics_interpolation()
    liner.reset_physics_interpolation()

func _floor(x:float,z:float)->float:
    return maxf(0.,_g.ground_map.ground_height(x,z))

func _airway(dt:float,w:int):
    # Each region has an independent, broad elliptical passenger route.
    var turn:=1. if _g.region%2==0 else -1.
    _orbit+=turn*.019*dt
    var extra:=840. if w==7 else 170. if w==6 else 0.
    _wind=move_toward(_wind,extra,dt*12.)
    var pos:=Vector3(sin(_orbit)*11800.,3720.+_wind+235.*cos(_orbit*2.),cos(_orbit)*8050.-1100.)
    var front:=Vector3(cos(_orbit)*11800.,-470.*sin(_orbit*2.),-sin(_orbit)*8050.)*turn
    liner_velocity=front*.019
    var prior:Vector3=liner.position
    if dt>0.:
        pos.y=maxf(pos.y,_floor(pos.x,pos.z)+500.)
        # Smooth any extra clearance as higher ground passes beneath.
        if pos.y<prior.y:pos.y=maxf(pos.y,prior.y-dt*18.)
    else:pos.y=maxf(pos.y,_floor(pos.x,pos.z)+500.)
    liner.transform=Transform3D(Basis.looking_at(front,Vector3.UP)*Basis(Vector3.BACK,turn*.11),pos)

func _occupied(p:Vector3,v:Vector3)->bool:
    if is_instance_valid(_g.get("traffic")) and _g.traffic.get("priority"):return true
    for t in [0.,3.,7.,12.,16.]:
        var at:Vector3=p+v*t
        if at.y<140. and absf(at.x)<83. and absf(at.z)<1890.:return true
    return false

func _enter(stage:int):
    _state=stage
    _s=0.

func _circuit(dt:float,player:Vector3,vel:Vector3,w:int):
    _slow=move_toward(_slow,.76 if w in [4,6,7,8] else 1.,dt*.15)
    var pitch:=0.
    var bank:=0.
    var yaw:=0.
    var pos:=Vector3.ZERO
    var severe:=w==7
    var busy:=_occupied(player,vel)
    var speed:=9.*_slow
    var airspeed:=58.*(.67+.33*_slow)
    var alt:=_pattern_alt+_delay
    var braking:=2.8
    if _state==Stage.ROLL:speed=46.
    elif _state==Stage.HOLD_SHORT:speed=0.
    elif _state in [Stage.CLIMB,Stage.DOWNWIND,Stage.CROSSWIND]:speed=airspeed
    elif _state==Stage.BASE:speed=47.
    elif _state==Stage.FINAL:speed=38. if not _abort else airspeed
    elif _state==Stage.LAND:speed=9.*_slow
    elif _state==Stage.TAXI:
        # Taxi on the parallel road then the spur. Start slowing well
        # before the hold line so the aircraft never snaps to a stop.
        var left:=1532.+PI*12.+53.-_s
        speed=minf(speed,sqrt(maxf(0.,2.*2.2*left)))
    _speed=move_toward(_speed,speed,dt*(braking if _speed>speed else 3.2))
    _s+=dt*_speed
    match _state:
        Stage.TAXI:
            if _s<1532.:
                pos=Vector3(140.,0.,-916.+_s)
                yaw=PI
            elif _s<1532.+PI*12.:
                var a:=(_s-1532.)/24.
                pos=Vector3(116.+24.*cos(a),0.,616.+24.*sin(a))
                yaw=PI-a
            else:
                var t:=_s-1532.-PI*12.
                pos=Vector3(maxf(HOLD,116.-t),0.,640.)
                yaw=PI*.5
                if t>=53.-.01:
                    _enter(Stage.HOLD_SHORT)
                    _holds+=1
                    _wait=2.8
                    _speed=0.
        Stage.HOLD_SHORT:
            pos=Vector3(HOLD,0.,640.)
            yaw=PI*.5
            if busy or severe or (player.y<10. and absf(player.x)<170. and player.z>640. and player.z<1440.):
                _wait=3.0
            else:_wait-=dt
            if _wait<=0.:_enter(Stage.LINE_UP)
        Stage.LINE_UP:
            if _s<HOLD-25.:
                pos=Vector3(HOLD-_s,0.,640.)
                yaw=PI*.5
            else:
                var a:=minf(PI*.5,(_s-HOLD+25.)/25.)
                pos=Vector3(25.-25.*sin(a),0.,615.+25.*cos(a))
                yaw=PI*.5-a
                if a>=PI*.5:
                    _enter(Stage.ROLL)
        Stage.ROLL:
            pos=Vector3(0.,0.,615.-_s)
            pitch=smoothstep(29.,41.,_speed)*.14
            if _speed>=41.:
                _enter(Stage.CLIMB)
                _s=END-pos.z
                _departures+=1
                _final_alt=0.
        Stage.CLIMB:
            # Progress is measured from the southern pattern threshold.
            var z:=END-_s
            var gain:=1.-clampf((z+END)/(END+380.),0.,1.)
            _height=maxf(_final_alt,alt*smoothstep(0.,1.,gain))
            pos=Vector3(0.,_height,z)
            pitch=.055+minf(.23,alt*.0006)*sin(gain*PI)
            if z<=-END:_enter(Stage.CROSSWIND)
        Stage.CROSSWIND:
            var a:=minf(PI,_s/RAD)
            pos=Vector3(RAD*(cos(a)-1.),alt,-END-RAD*sin(a))
            bank=.49
            yaw=a
            if _s>=ARC:_enter(Stage.DOWNWIND)
        Stage.DOWNWIND:
            _delay=move_toward(_delay,110. if w in [4,6,7,8] else 0.,dt*2.)
            pos=Vector3(-RAD*2.,alt,_s-END)
            yaw=PI
            if _s>=END*2.:_enter(Stage.BASE)
        Stage.BASE:
            var a:=minf(PI,_s/RAD)
            _approach=minf(alt,165.)
            var f:=smoothstep(.04,.94,a/PI)
            pos=Vector3(-RAD*(cos(a)+1.),lerpf(alt,_approach,f),END+RAD*sin(a))
            yaw=a+PI
            bank=.38
            pitch=-.11*sin(a)
            if _s>=ARC:
                _enter(Stage.FINAL)
                _abort=false
        Stage.FINAL:
            var z:=END-_s
            if not _abort and z>695. and (busy or severe):
                _abort=true
                _goarounds+=1
                _final_alt=maxf(50.,trainer.position.y)
            if _abort:
                pos=Vector3(0.,_final_alt,z)
                pitch=.035
                if z<380.:
                    _enter(Stage.CLIMB)
                    _s=END-z
            else:
                var t:=clampf(_s/(END-430.),0.,1.)
                pos=Vector3(0.,_approach*(1.-t)*(1.-smoothstep(.82,1.,t)),z)
                pitch=lerpf(-.094,.087,smoothstep(.72,1.,t))
                if t>=1.:
                    _enter(Stage.LAND)
                    _touches+=1
        Stage.LAND:
            pos=Vector3(0.,0.,430.-_s)
            pitch=.087*(1.-smoothstep(0.,80.,_s))
            if _s>=1346.:_enter(Stage.EXIT)
        Stage.EXIT:
            if _s<PI*12.:
                var a:=_s/24.
                pos=Vector3(24.-24.*cos(a),0.,-916.-24.*sin(a))
                yaw=-a
            elif _s<PI*12.+92.:
                pos=Vector3(24.+_s-PI*12.,0.,-940.)
                yaw=-PI*.5
            else:
                var a:=minf(PI*.5,(_s-PI*12.-92.)/24.)
                pos=Vector3(116.+24.*sin(a),0.,-916.-24.*cos(a))
                yaw=-PI*.5-a
                if a>=PI*.5:
                    _laps+=1
                    _enter(Stage.TAXI)
    if pos.y>1. and (absf(pos.x)>42. or absf(pos.z)>1525.):
        pos.y=maxf(pos.y,_floor(pos.x,pos.z)+62.)
    if pos.y<1. and absf(pos.x)<2. and absf(pos.z)<1550.:pos.y=maxf(pos.y,H)
    _bank=lerpf(_bank,bank,1.-exp(-dt*2.6))
    _pitch=lerpf(_pitch,pitch,1.-exp(-dt*4.))
    var orientation:=Basis.from_euler(Vector3(_pitch,yaw,_bank))
    pos.y=maxf(pos.y,H+maxf(0.,_pitch)*.18)
    trainer.transform=Transform3D(orientation,pos)
    _prop.rotate_z(dt*(9.+_speed*.69))
    if _state!=_last_stage:
        _last_stage=_state
        trainer.set_meta("activity",Stage.keys()[_state])

func tick(dt:float,pos:Vector3,vel:Vector3,weather:int):
    _clock+=dt
    _airway(dt,weather)
    _circuit(dt,pos,vel,weather)
