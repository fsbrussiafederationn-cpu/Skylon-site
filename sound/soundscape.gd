extends Node
## A small, event-driven second layer over the existing mixer. No network,
## speech or per-frame audio synthesis. The simulation owns the triggers.
const Mix=preload("res://sound/audio.gd")
const Bank=preload("res://sound/field.gd")
const C=Mix.Channel
const TUNES := [
    [0,7,-99,12,10,-99,7,-99,3,-99,0,7,-99,2,-99,-99],
    [12,-99,7,5,-99,3,-99,0,7,10,-99,7,-99,5,3,-99],
    [0,-99,3,7,-99,12,7,-99,5,3,-99,2,0,-99,-99,-99]
]
var _g
var _mix:Mix
var _loops:Dictionary={}
var _ones:Array[AudioStreamPlayer]=[]
var _space:Dictionary={}
var _clock:=0.
var _lobby:=0.
var _beat:=-1
var _phase:=""
var _last_weather:=-1
var _last_fuel:=1.
var _last_thrust:=0.
var _last_refuel:=false
var _last_edge:=false
var _near_ground:=false
var _gear_alarm:=false
var _engine_due:=0.
var _scan_due:=0.
var _flight_id:=0
var _wing_joined:=false
var _shake:=false
var _prev_flash:=0.
var _thunder_delay:=-1.
var _thunder_pos:=Vector3.ZERO
var _ocean:=false
var _interior:=0.
var _remote:=0.
var _pitch:=1.
var _pending:=""
var _message_until:=0.
var _shown_rank:=-1
var _bay:=0.
var _cliffs:=0.
var _echo:=0.
var _freewheel:=0.
var _cover_open:=false
var _horn_due:=0.
var _ferry:Node3D
var _ferry_check:=0.
const ADVISORIES:={
    "low":"Запас топлива менее 20%",
    "reserve":"Остаток топлива менее 8%",
    "empty":"Топливо закончилось",
    "fuel":"Заправка завершена",
    "ground":"Впереди рельеф",
    "gear":"Шасси не выпущены",
    "edge":"Граница полётной зоны",
    "storm":"Гроза",
    "fog":"Плохая видимость",
    "bump":"Турбулентность"
}
var _pending_rank:=-1
var _pending_limit:=0.
var _played:Dictionary={}
var _weight:=1.
var _paused:=false

func setup(g):
    _g=g
    _mix=g.sound
    for i in 4:_ones.append(_player("Accent%d"%i,C.EFFECTS))
    reset()

func _player(label:String,bus:int)->AudioStreamPlayer:
    var node:=AudioStreamPlayer.new()
    add_child(node)
    node.name=label
    node.bus=_mix._buses[bus]
    return node

func _stop():
    for node in _ones:node.stop()
    for node in _loops.values():node.stop()
    for node in _space.values():
        if is_instance_valid(node):node.stop()
    _pending=""
    _pending_rank=-1
    _mix.motor_gain=1.
    _mix.motor_ratio=1.
    _mix.air_gain=1.
    _mix.music_gain=1.
    _mix.mechanical_gain=1.
    _mix.reflection(0.,0.)

func reset():
    _stop()
    # Positional nodes must live under the active 3D viewport. Never hold
    # references to old camera worlds across restart/replay.
    for node in _space.values():
        if is_instance_valid(node):node.queue_free()
    _space.clear()
    _clock=0.
    _lobby=0.
    _beat=-1
    _phase=""
    _last_weather=-1
    _last_fuel=1.
    _last_refuel=false
    _last_edge=false
    _gear_alarm=false
    _near_ground=false
    _engine_due=0.
    _scan_due=0.
    _flight_id=0
    _wing_joined=false
    _shake=false
    _prev_flash=0.
    _thunder_delay=-1.
    _ocean=false
    _interior=0.
    _remote=0.
    _pitch=1.
    _played.clear()
    _message_until=0.
    _shown_rank=-1
    _bay=0.
    _cliffs=0.
    _echo=0.
    _freewheel=0.
    _cover_open=false
    _horn_due=0.
    _ferry=null
    _ferry_check=0.
    _paused=false

func _loop(id:String,bus:int,level:float,pitch:float=1.):
    if _mix._mix[bus]<=0.:level=0.
    var p:AudioStreamPlayer=_loops.get(id)
    if level<.0007 and (not p or not p.playing):return
    if not p:
        p=_player(id,bus)
        p.stream=Bank.CLIPS[id]
        _loops[id]=p
    if not p.playing:
        p.volume_linear=.0001
        p.pitch_scale=pitch
        p.play()
    var desired:=level*_mix._master_duck
    p.volume_linear=maxf(.0001,lerpf(p.volume_linear,desired,_weight))
    p.pitch_scale=lerpf(p.pitch_scale,pitch,_weight)
    if p.volume_linear<=.0007 and level<.0007:p.stop()

func _accent(id:String,bus:int,level:float,pitch:=1.):
    if _mix._mix[bus]<=0.:return
    for node in _ones:
        if node.playing:continue
        node.bus=_mix._buses[bus]
        node.stream=Bank.CLIPS[id]
        node.volume_linear=level
        node.pitch_scale=pitch
        node.play()
        return

func _music(dt:float):
    # Short countermelodies over the original score, with rests between
    # phrases and a broad pad as the sequence opens. No continuous arpeggio.
    _lobby+=dt
    var t:=fmod(_lobby,24.)
    var phrase:=smoothstep(.0,2.,t)*(1.-smoothstep(8.,11.,t))
    _mix.music_gain=1.-phrase*.27
    _loop("pad",C.MUSIC,.088*phrase,.5 if _g.kind==0 else 1.)
    var n:=int(t*2.)
    if n!=_beat:
        _beat=n
        if n<16:
            if n%4==0:_accent("drum",C.MUSIC,.118,.92)
            var key:int=TUNES[_g.kind][n]
            if key!=-99:_accent("keys",C.MUSIC,.112,pow(2.,float(key)/12.))


# Advisory text is independent of audio levels. Low priority tips cannot
# displace urgent messages, and routine actions need no commentary.
func _offer(id:String,rank:=1,interval:=7.,ttl:=2.8):
    if _clock<float(_played.get(id,-100.))+interval or _pending_rank>=rank:return
    _pending=id
    _pending_rank=rank
    _pending_limit=_clock+ttl

func _valid_message(id:String)->bool:
    match id:
        "gear":return _gear_alarm
        "ground":return _near_ground
        "edge":return _g.returning
        "bump":return _shake
        "storm":return _g.weather==7
        "fog":return _g.weather==4
        "low","reserve","empty":return not _g.dynamics.refueling
    return true

func _show_notice():
    if _pending.is_empty():return
    if _clock>_pending_limit or not _valid_message(_pending):
        _pending=""
        _pending_rank=-1
        return
    if _clock<_message_until and _pending_rank<=_shown_rank:return
    if _pending_rank<5 and _g.get("toast_left") and _g.toast_left>0.:return
    _played[_pending]=_clock
    _message_until=_clock+2.4
    _shown_rank=_pending_rank
    _g.toast=ADVISORIES[_pending]
    _g.toast_left=2.4
    _pending=""
    _pending_rank=-1

func _dispatch():
    var p=_g.player
    var d=_g.dynamics
    if _phase=="flight" and _g.phase=="runway" and d.touchdown_rate>4.2:
        _accent("thump",C.MECHANICS,.31)
    if _phase=="runway" and _g.phase=="flight":_freewheel=1.
    if _g.weather!=_last_weather and _clock>2.6:
        if _g.weather==7:_offer("storm")
        if _g.weather==4:_offer("fog")
        _last_weather=_g.weather
    if d.fuel<=0. and _last_fuel>0.:_offer("empty",7)
    elif d.fuel<=.08 and _last_fuel>.08:_offer("reserve",6)
    elif d.fuel<=.2 and _last_fuel>.2:_offer("low",5)
    if d.refueling!=_last_refuel:
        _accent("couple",C.MECHANICS,.22,1.12 if d.refueling else .84)
        if not d.refueling and d.fuel>=1.:_offer("fuel",2)
    _last_fuel=d.fuel
    _last_refuel=d.refueling
    if _g.returning and not _last_edge:_offer("edge",3,24.)
    _last_edge=_g.returning
    if _g.formation:_wing_joined=true
    var turbulence:bool=d.buffeting>.67 and p.airborne
    if turbulence and not _shake:_offer("bump",1,46.)
    _shake=turbulence
    # Check broad terrain in the direction of travel at a modest rate.
    if _clock<_scan_due:return
    _scan_due=_clock+.15
    var point:Vector3=p.position+p.velocity*1.6
    var strip:bool=p.strip_index(point)>=0 or p.strip_index(p.position)>=0
    var flat:float=_g.ground_map.ground_height(p.position.x,p.position.z)
    _ocean=flat<0.
    _cliffs=0.
    if _g.region in [0,2,3] and p.airborne and _g.altitude<800.:
        var side:=Vector2(p.basis.x.x,p.basis.x.z).normalized()*570.
        for sign_x in [-1,1]:
            var cliff:float=_g.ground_map.ground_height(p.position.x+side.x*sign_x,p.position.z+side.y*sign_x)
            _cliffs+=smoothstep(-52.,227.,cliff-p.position.y)*.5

    var gear:bool=not _mix.is_rotor() and p.airborne and strip and p.velocity.y<-.65 and _g.altitude<95. and p.gear<.1
    if gear and not _gear_alarm:_offer("gear",6,14.)
    _gear_alarm=gear
    var ground:bool=p.airborne and not strip and _g.altitude<430. and _g.ground_map.ground_height(point.x,point.z)>point.y+2.
    if ground and not _near_ground:_offer("ground",7,11.,1.4)
    _near_ground=ground

func _perspective(dt:float):
    var p=_g.player
    var k:int=_g.kind
    var d=_g.dynamics
    var at:Vector3=p.position
    var roof:float=smoothstep(178.,194.,at.x)*(1.-smoothstep(254.,260.,at.x))*(1.-smoothstep(22.,25.,absf(at.z-1380.)))*(1.-smoothstep(13.,19.,at.y))
    _bay=lerpf(_bay,roof,_weight)
    _echo=lerpf(_echo,_cliffs,_weight)
    _mix.reflection(_bay,_echo)
    if not p.airborne or _mix.is_rotor():_freewheel=0.
    elif _freewheel>0.:_freewheel=maxf(0.,_freewheel-dt/3.2)
    _loop("bearings",C.MECHANICS,.115*_freewheel*clampf(p.gear,.27,1.),.47+_freewheel)
    var spool:float=p.engine
    var offset:Vector3=_g.camera.position-p.position
    var orbit:=offset.normalized()
    var tail:float=maxf(.0,orbit.dot(p.basis.z))
    var seat:bool=_g.distance_mode==2
    var far:bool=_g.distance_mode==3
    var distance:=offset.length()
    var exterior:float=(.79+.21*tail) if not seat else 1.
    var closed:float=1.-clampf(_mix.canopy,0.,1.)
    _interior=lerpf(_interior,closed if seat else 0.,_weight)
    _remote=lerpf(_remote,smoothstep(40.,700.,distance) if far else 0.,_weight)
    var close:=1.-_remote*.94
    var red:float=clampf(orbit.dot(p.velocity)*.0011,-.28,.28) if far else 0.
    _pitch=lerpf(_pitch,1.+red,_weight)
    _mix.motor_ratio=_pitch
    var fuel:float=1. if d.fuel>0. else minf(1.,spool*2.7)
    _mix.motor_gain=exterior*close*fuel*(1.-.49*_interior)
    _mix.mechanical_gain=close
    _mix.air_gain=close*(1.-(.27 if k==2 else .65)*_interior)
    var cabin:float=_interior*(.4 if k==2 else 1.)
    _loop("cabin",C.MECHANICS,.059*cabin,.93+.15*spool)
    var rotor:=_mix.is_rotor()
    _loop("core%d"%k,C.ENGINE,.12*close*(.36+spool)*(.64+.55*_interior)*fuel if not rotor else 0.,(.72+spool*.55)*_pitch)
    _loop("jet",C.ENGINE,.138*close*tail*(1.-_interior)*smoothstep(.68,.99,spool) if k!=2 and not rotor else 0.,_pitch*(.8+.28*spool))
    if _clock>_engine_due and k!=2 and not far and not rotor:
        if _last_thrust<.74 and spool>=.74:
            _accent("rise",C.ENGINE,.13*close,.88 if k==0 else 1.15)
            _engine_due=_clock+2.
        elif _last_thrust>.38 and spool<=.38:
            _accent("vent",C.ENGINE,.126*close,.89 if k==0 else 1.08)
            _engine_due=_clock+2.
    _last_thrust=spool
    var air:float=smoothstep(.57,2.1,p.speed/maxf(1.,p.takeoff_speed)) if p.airborne else 0.
    var relative:Vector3=p.velocity-p.wind
    var side:=absf(relative.dot(p.basis.x))
    var load:float=smoothstep(.075,.5,absf(p._pitch_rate))+.42*absf(sin(p.roll))
    _loop("bracing",C.MECHANICS,.105*load*close*air*(.34+.66*_interior),.82+.31*air)
    _loop("whistle",C.WIND,.116*air*close*smoothstep(1.7,14.,side),.68+.54*air)
    var travelling:float=0. if p.airborne else smoothstep(1.,35.,p.speed)
    var wet:float=1. if p.afloat else d._wet
    _loop("spray",C.MECHANICS,.145*close*travelling*smoothstep(.09,.33,wet),.78+.48*travelling)
    _loop("dust",C.MECHANICS,.157*close*travelling if _g.phase=="runway" and not p.afloat and p.strip_index(p.position)<0 else 0.,.78+.34*travelling)
    var skid:=0. if p.afloat else smoothstep(.45,3.,absf(p._tyre_slip))
    _loop("skid",C.MECHANICS,.144*close*travelling*skid,.82+.26*skid)
    _loop("fuel",C.MECHANICS,.116*close if d.refueling else 0.,.94+.08*d.fuel)

func _source(id:String,bus:int,radius:float)->AudioStreamPlayer3D:
    if is_instance_valid(_space.get(id)):return _space[id]
    var voice:=AudioStreamPlayer3D.new()
    voice.bus=_mix._buses[bus]
    voice.unit_size=radius*.19
    voice.max_distance=radius
    voice.max_db=-14.
    voice.name="Field_"+id
    voice.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
    _g.world.add_child(voice)
    _space[id]=voice
    return voice

func _follow(id:String,source:Node3D,k:int,limit:float,pitch:float):
    if not source or not source.visible or _mix._mix[C.TRAFFIC]<=0. or source.position.distance_squared_to(_g.camera.position)>limit*limit:
        if _space.has(id):_space[id].stop()
        return
    var p:=_source(id,C.TRAFFIC,limit)
    p.position=source.position
    p.volume_db=-17.-_interior*4.
    p.pitch_scale=pitch
    if not p.playing:
        p.stream=Bank.CLIPS["core%d"%k]
        p.play()

func _space_mix(dt:float):
    var f=_g.formation
    if f:
        # Keep at most one audible wingmate on a low graphics profile.
        _follow("port",f.members[0],_g.kind,440.,1.025)
        _follow("starboard",f.members[1] if _g.effective_quality>=1 else null,_g.kind,440.,1.06)
        _follow("trainer",f.civil.trainer,2,520.,.9)
        _follow("airway",f.civil.liner,0,980.,.75)
    elif f==null and _wing_joined:
        for id in ["port","starboard","trainer","airway"]:
            if is_instance_valid(_space.get(id)):_space[id].stop()
        _wing_joined=false
    var flash:float=_g.climate._charge
    if flash>.5 and _prev_flash<.3 and _g.weather==7:
        var fallback:Vector3=_g.camera.position-_g.camera.basis.z*4200.
        var coord=_g.scenery.get("flash_origin") if _g.scenery else null
        _thunder_pos=coord if coord is Vector3 and coord!=Vector3.ZERO else fallback
        _thunder_delay=clampf(_g.camera.position.distance_to(_thunder_pos)*.00031,.42,2.38)
    _prev_flash=flash
    if _thunder_delay>=0.:
        _thunder_delay-=dt
        if _thunder_delay<=0.:
            _thunder_delay=-1.
            var p:=_source("thunder",C.EFFECTS,16500.)
            p.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
            p.position=_thunder_pos
            p.max_db=-4.
            p.volume_db=-2.-3.*_interior
            p.pitch_scale=.88+.16*absf(sin(_clock*4.8))
            p.stream=Bank.CLIPS.thunder
            p.play()

func _weather():
    var p=_g.player
    var d=_g.dynamics
    var level:float=1.-smoothstep(2800.,4130.,_g.camera.position.y)
    var wet:float=.84 if _g.weather==6 else 1. if _g.weather==7 else 0.
    var snow:float=1. if _g.weather==8 else 0.
    # Stay in step with the existing gradual visual weather transition.
    var current=_g.climate.get("_current")
    if current is PackedFloat32Array and current.size()>=9:
        wet=current[6]*.84+current[7]
        snow=current[8]
    var rainfall=_g.climate.get("rain_factor")
    wet*=level*(float(rainfall) if rainfall!=null else 1.)
    var glass:float=.62+.5*_interior
    var fast:float=smoothstep(15.,184.,p.speed)
    _loop("metal_rain",C.WIND,.138*wet*_bay)
    _loop("drops",C.WIND,.166*glass*wet*(1.-_bay),.88+.42*fast)
    _loop("snow",C.WIND,.11*level*glass*snow,.68+.29*fast)
    var shake:float=maxf(d.buffeting,.43 if _g.weather==7 else .17 if _g.weather in [6,8] else 0.)
    _loop("gust",C.WIND,.171*shake*(1.-.3*_interior),.8+.23*fast)
    var low:float=(1.-smoothstep(12.,164.,_g.altitude))*(1.-.47*_interior)
    _loop("surf",C.WIND,.116*low if _ocean else 0.)
    _loop("town",C.TRAFFIC,.117*low if _g.region==4 and not _ocean else 0.)

func _landmark(id:String,point:Vector3,radius:float,gain:float):
    if _mix._mix[C.TRAFFIC]<=0. or _g.camera.position.distance_squared_to(point)>radius*radius:
        if is_instance_valid(_space.get(id)):_space[id].stop()
        return
    var s:=_source(id,C.TRAFFIC,radius)
    s.position=point
    s.volume_linear=gain*(1.-.54*_interior)
    if not s.playing:
        s.stream=Bank.CLIPS[id]
        s.play()

func _transport():
    var way=_g.scenery.get("_way") if _g.scenery else null
    if is_instance_valid(way) and way.visible:
        _landmark("rails",way._lead[3].origin,715.,.285)
    elif is_instance_valid(_space.get("rails")):_space.rails.stop()
    if _g.region not in [0,3]:return
    if _clock>_ferry_check:
        _ferry_check=_clock+3.
        _ferry=null
        for ship in get_tree().get_nodes_in_group("sonic_ferry"):
            if ship is Node3D and _g.world.is_ancestor_of(ship):
                _ferry=ship
                break
    var pos:=Vector3(-1880.,-12.,-2020.) if _g.region==0 else Vector3.INF
    if is_instance_valid(_ferry):pos=_ferry.global_position
    _landmark("propeller",pos,840.,.25)
    if _clock>_horn_due and _g.camera.position.distance_squared_to(pos)<1050.*1050.:
        _landmark("horn",pos,1150.,.54)
        _horn_due=_clock+22.

func tick(dt:float):
    if dt<=0.:return
    var open:bool=_mix.canopy>.45
    var moved:=open!=_cover_open
    _cover_open=open
    if _g.paused or _g.phase=="end" or _g.starting:
        if not _paused:
            _paused=true
            _stop()
        if moved and _g.paused:_mix.cue("cover%d"%_g.kind,.85,1. if open else .87)
        return
    if moved:_mix.cue("cover%d"%_g.kind,.85,1. if open else .87)
    _paused=false
    _weight=1.-exp(-dt*7.7)
    if _g.phase=="menu":
        if _flight_id!=0:reset()
        _music(dt)
        return
    if not _g.player or not _g.dynamics or not _g.camera:return
    if _flight_id!=_g.player.get_instance_id():
        reset()
        _flight_id=_g.player.get_instance_id()
        _last_thrust=_g.player.engine
    _clock+=dt
    _dispatch()
    _show_notice()
    _transport()
    _perspective(dt)
    _weather()
    _space_mix(dt)
    _phase=_g.phase
