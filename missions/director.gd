extends Node3D
## Mission state lives for a single flight. Persistent medals and calendar
## bonuses are committed exactly once, synchronously with the game's win.
const Pilot:=preload("res://flight/player.gd")
const C:=preload("res://missions/catalog.gd")
const Markers:=preload("res://missions/markers.gd")
const Clock:=preload("res://flight/graphics.gd")
const LOCATIONS:=["gate","storm","narrow","missed","relay","scan","drop","find","drift"]
const WINGS:=["left","right","above","below","box","escort","lead"]
const COLORS:= [Color("ffcc83"),Color("8de2ef"),Color("a7f2cc")]
var tracked:=false
var target:=Vector3.ZERO
var gold:=0
var xp:=0
var finished:=false
var won:=false
var elapsed:=0.
var deadline:=0.
var instruction:=""
var detail:=""
var progress:=0.
var index:=0
var step:=""
var game
var id:=0
var card:Array
var ops:Array
var group:=0
var goals:Dictionary={}
var route:PackedVector3Array
var anchor:=Vector3.ZERO
var props
var pilot
var _speed_ref:=0.
var _race_meter:=0.
var _race_leg:=1
var _race_speed:=0.
var _offset:=0.
var _start_altitude:=0.
var _floor_y:=0.
var _last:=Vector3.ZERO
var _current_start:=Vector3.ZERO
var _timer:=0.
var _duration:=0.
var _fresh:=false
var _used_weather:=false
var _heading:=0.
var _did_land:=false
var _lap_val:=0.
var _noise:=0.
var _walk:=0.
var _leader:Node3D
var _hidden:=false
var _w_prev:=false
var _ace_roll:=0
var _ace_loop:=0
var _after_drop:=0.
var _unloaded:=false
var _meters:=0.
var _training:=false
var _checkpoint:Dictionary={}

# Checkpoints capture scalar/transform state rather than a live scene. The
# race clock, moving leader and weather index rewind with the player.
const KINEMATICS:=["transform","speed","airborne","stalled","velocity","roll","pitch","heading","engine","gear","flap","acro","_path","_roll_rate","_pitch_rate","_yaw_rate","_last_ground","_low_speed_time","_brake_pressure","_tyre_slip"]
const FLIGHT_FIELDS:=["phase","throttle","gear_down","flap_down","last_air","altitude","cam_frame","distance_mode","clock"]
const SECTION_FIELDS:=["elapsed","_last","_walk","_did_land","_lap_val","_w_prev","_race_leg","_race_meter"]
func _snapshot():
    if game.get("up")==null or not game.up.has("story"):return
    _checkpoint.clear()
    _checkpoint.step=index
    _checkpoint.weather=game.climate._index
    _checkpoint.fuel=game.dynamics.fuel
    _checkpoint.state=game.condition.integrity.duplicate()
    for k in KINEMATICS:_checkpoint[k]=pilot.get(k)
    for k in FLIGHT_FIELDS:_checkpoint[k]=game.get(k)
    for k in SECTION_FIELDS:_checkpoint[k]=get(k)
    if _leader:_checkpoint.leader=_leader.transform

func restart_step()->bool:
    if _checkpoint.is_empty() or finished or not game.paused:return false
    return restore(_checkpoint,true)

func restore(data:Dictionary,practice:=false)->bool:
    for key in KINEMATICS+FLIGHT_FIELDS+SECTION_FIELDS+["step","weather","fuel","state"]:
        if not data.has(key):return false
    if data.phase not in ["flight","runway"] or data.step<0 or data.step>=ops.size():return false
    if data.weather<0 or data.weather>9 or data.distance_mode not in [0,1,2,3,4]:return false
    if data.state.size()!=7 or not data.transform.is_finite():return false
    if _leader and not data.has("leader"):return false
    if group==4 and not (data._race_leg>=1 and data._race_leg<route.size()):return false
    _training=practice
    _checkpoint=data.duplicate(true)
    index=_checkpoint.step
    for k in KINEMATICS:pilot.set(k,_checkpoint[k])
    for k in FLIGHT_FIELDS:game.set(k,_checkpoint[k])
    for k in SECTION_FIELDS:set(k,_checkpoint[k])
    if _leader:_leader.transform=_checkpoint.leader
    if group==4:_opponent(0.)
    _unloaded=false
    _after_drop=0.
    if props.crate:props.crate.hide()
    game.climate.select(_checkpoint.weather)
    game.dynamics.fuel=_checkpoint.fuel
    game.condition.integrity.assign(_checkpoint.state)
    game.looking=Vector2.ZERO
    game.sticks=Vector2.ZERO
    game.pedals=0.
    game._mechanisms(0.,Vector2.ZERO,0.)
    game._follow(1.)
    game.recorder.begin(game)
    _begin()
    game.world.reset_physics_interpolation()
    return true

func setup(g):
    game=g
    pilot=g.player
    id=game.mission
    if not C.unlocked(game.campaign,id):
        id=0
        game.mission=0
    card=C.MISSIONS[id]
    group=C.group(id)
    ops=card[7]
    anchor=Vector3(card[5],0.,card[6])
    _speed_ref=pilot.takeoff_speed
    _routes()
    var start:int=card[4]
    if start==2:
        # Short final near the strip. A gentle negative flight path leaves
        # time to flare or go around even on the slowest airframe.
        var light_glider:bool=id==22 and game.kind==2
        anchor=Vector3(0,16.,1850.) if light_glider else Vector3(0,39.,2130.)
        _air_start(0.)
        var speed:=_speed_ref*(1.68 if light_glider else 1.52)
        pilot.speed=speed
        pilot.velocity=Vector3(0,-speed*.035,-speed)
        pilot.gear=1.
        game.gear_down=true
        game.throttle=.0 if id==22 else .23
        pilot.engine=game.throttle
        pilot.basis=Basis(Vector3.RIGHT,-.035)
    elif start>0:
        var theta:=0.
        if route.size()>1:
            var delta:=route[1]-anchor
            theta=atan2(delta.x,-delta.z)
            if str(ops[0][0])=="find":theta+=.20
        _air_start(theta)
    _start_altitude=pilot.position.y
    _last=pilot.position
    props=Markers.new()
    add_child(props)
    props.build(game,id,start==4,group==4,not goals.is_empty())
    if start==4:_init_leader()
    if group==4:
        _race_speed=Pilot.start_speed(game.kind)*[.97,1.03,1.07,1.10,1.13,1.04,1.12][id-31]
        # Competitor adapts to the aircraft, never to the pilot's position.
        deadline=_meters/_race_speed
        _opponent(0.)
    _begin()
    if is_instance_valid(g.hud):g.hud.draw.connect(_hud)

func _routes():
    var last:=anchor
    var ceiling:=maxf(1450.,float(game._ground(last))+810.)
    var first:=true
    for i in ops.size():
        var op:Array=ops[i]
        if op[0] not in LOCATIONS:continue
        var next:=Vector3(float(op[1]),0.,float(op[2]))
        var distance:=last.distance_to(next)
        var steps:=maxi(2,ceili(distance/210.))
        for j in range(steps+1):
            var p:=last.lerp(next,float(j)/steps)
            var half:=Vector3(160.,0.,0.)
            ceiling=maxf(ceiling,maxf(game._ground(p),maxf(game._ground(p+half),game._ground(p-half)))+650.)
        _meters+=distance
        goals[i]=next
        last=next
        first=false
    if group==5 or card[4]==4 or (first and card[4]==1):ceiling=maxf(ceiling,3950.)
    anchor.y=ceiling
    route.append(anchor)
    for i in goals:
        var p:Vector3=goals[i]
        p.y=97. if ops[i][0]=="missed" else ceiling
        goals[i]=p
        route.append(p)

func _air_start(theta:float):
    pilot.air_start(game.kind,anchor,theta)
    pilot.stability_assist=game.assist
    game.gear_down=game.kind==2
    game.throttle=.47
    game.last_air=true
    game.phase="flight"
    game.altitude=maxf(0.,anchor.y-game._ground(anchor))
    game.cam_frame=pilot.basis.get_rotation_quaternion()
    game._say(C.title(id))

func _init_leader():
    _leader=props.leader
    _leader.position=pilot.position+Vector3(22.,7.,-103.)
    _leader.reset_physics_interpolation()
    for i in props.mates.size():
        var m=props.mates[i]
        m.position=_leader.position+Vector3(68.*(i*2-1),-6.,47.)
        m.reset_physics_interpolation()

func _opponent(dt:float):
    _race_meter+=dt*_race_speed
    while _race_leg<route.size()-1 and _race_meter>=route[_race_leg].distance_to(route[_race_leg-1]):
        _race_meter-=route[_race_leg].distance_to(route[_race_leg-1])
        _race_leg+=1
    var a:=route[_race_leg-1]
    var b:=route[_race_leg]
    var axis:=a.direction_to(b)
    var normal:=Vector3(-axis.z,0.,axis.x)
    var peer:Node3D=props.racecar
    peer.position=a+axis*(_race_meter+30.)+normal*42.+Vector3.UP*6.
    peer.basis=Basis.looking_at(axis)
    if dt==0.:peer.reset_physics_interpolation()

func _gate_radius(action:String)->float:
    return 245. if action=="narrow" else 86. if action=="missed" else 425.

func _begin():
    _timer=0.
    _duration=0.
    _fresh=true
    tracked=false
    progress=0.
    _used_weather=false
    _offset=pilot.position.y
    _heading=pilot.heading
    _ace_roll=game.records.rolls
    _ace_loop=game.records.loops
    _current_start=pilot.position
    _hidden=false
    step=ops[index][0]
    props.disable()
    var wing:=step in WINGS
    if _leader:
        _leader.visible=wing
        for m in props.mates:m.visible=wing
    if index in goals:
        target=goals[index]
        tracked=step!="find"
        _hidden=not tracked
        _floor_y=game._ground(target)
        var dir:Vector3=target-pilot.position
        dir.y=0.
        props.mark(step,target,dir.normalized() if dir.length_squared()>.1 else Vector3.FORWARD,_floor_y,_gate_radius(step))
        if index+1 in goals and ops[index+1][0] in ["gate","storm","narrow"]:
            var next:Vector3=goals[index+1]
            props.gate(props.next,next,target.direction_to(next),_gate_radius(ops[index+1][0]))
        props.update_fx(0.,target,tracked)
    elif step in ["land","glide","stop","brake"]:
        target=Vector3(0,.12,900.)
        tracked=step in ["land","glide"]
    if step=="return":_offset=_start_altitude
    if step=="watch":_walk=0.
    detail=C.title(id)
    instruction="Готов к вылету"

func _weather(n:int):
    if is_instance_valid(game.climate):game.climate.select(n)

func _complete(success:bool,reason:String):
    if finished:return
    finished=true
    won=success
    if success and not _training:
        var was:=C.best(game.campaign,id)
        _fresh=was<=0. or elapsed<was
        var coins:=C.commit(game.campaign,id,elapsed,C.day(),game.kind)
        xp=coins.x
        gold=coins.y
    game._finish(reason,success)

func summary()->String:
    var stamp:=Clock.format_time(elapsed)
    if _training:return "Тренировка    •    %s    •    Без наград"%stamp
    if won:return "%s   •   %s   •   %s"%[card[0],stamp,"Рекорд" if _fresh else "Пройдено"]
    return "%s   •   Этапы %d/%d   •   %s"%[card[0],index,ops.size(),stamp]

func _advance():
    if index>=ops.size()-1 and _after_drop>0.:
        _unloaded=true
        return
    index+=1
    if index==ops.size():
        _complete(true,"Глава пройдена" if group==0 else "Задание выполнено")
        return
    game.sound.cue("select")
    _begin()

func _hold(ok:bool,dt:float,need:float)->bool:
    _timer=_timer+dt if ok else 0.
    progress=clampf(_timer/need,0.,1.)
    detail="%.1f / %.1f с"%[_timer,need]
    return _timer>=need-.00001

func _escort(dt:float,needed:float)->bool:
    # The leader follows a smooth racetrack, independent of the pilot's
    # camera. It turns away from the border if a rendezvous takes a while.
    var distance:=_leader.position.distance_to(pilot.position)
    var speed:=Pilot.start_speed(game.kind)*(1.+minf(.185,elapsed*.0155))
    if distance>450.:speed*=.66
    var z:float=_leader.position.z
    if z< -8400.:_walk=1.
    elif z>7200. and _walk>0. and _leader.basis.z.z<0.:_walk=-1.
    if _walk!=0.:
        var goal:=PI if _walk>0. else 0.
        _lap_val=move_toward(_lap_val,goal,dt*.35)
        # On the second end of a circuit follow the same arc back.
    var path:=Basis(Vector3.UP,_lap_val)
    _leader.position-=path.z*speed*dt
    _leader.basis=path
    for i in props.mates.size():
        var m=props.mates[i]
        m.position=_leader.position+path*Vector3(68.*(i*2-1),-6.,47.)
        m.basis=path
    target=_leader.position
    tracked=true
    var delta:Vector3=path.transposed()*(pilot.position-target)
    var station:=absf(delta.x)<156. and absf(delta.y)<104. and delta.z>12. and delta.z<325.
    var valid:bool=station
    match step:
        "escort":instruction="Держись позади в пределах 325 м"
        "box":
            instruction="Замкни строй за ведущим"
            valid=station and absf(delta.x)<48. and delta.z>65.
        "left":
            instruction="Левее ведущего на 12–156 м"
            valid=station and delta.x< -12.
        "right":
            instruction="Правее ведущего на 12–156 м"
            valid=station and delta.x>12.
        "above":
            instruction="Выше ведущего на 10–104 м"
            valid=station and delta.y>10.
        "below":
            instruction="Ниже ведущего на 10–104 м"
            valid=station and delta.y< -10.
        "lead":
            instruction="Выйди вперёд на 5–400 м"
            valid=delta.z< -5. and delta.z> -400. and absf(delta.x)<175. and absf(delta.y)<105.
    var result:=_hold(valid and pilot.airborne,dt,needed)
    if not valid:
        if delta.z>325.:detail="Догони звено"
        elif delta.z<12 and step!="lead":detail="Сбавь тягу"
        elif absf(delta.x)>156.:detail="Сместись к звену"
        elif absf(delta.y)>104.:detail="Сравняй высоту"
    return result

func _location(dt:float)->bool:
    var p:Vector3=pilot.position
    if step=="drift":
        target=goals[index]+Vector3(620.*sin(_duration*.074),0.,295.*sin(_duration*.11))
    var d:=Vector2(p.x-target.x,p.z-target.z).length()
    tracked=true
    progress=clampf(1.-d/maxf(1.,_current_start.distance_to(target)),0.,1.)
    detail="%.1f км"%(d*.001)
    if not pilot.airborne:
        if step=="missed":_complete(false,"Проход сорван")
        return false
    match step:
        "gate","narrow","storm","missed":
            var radius:=_gate_radius(step)
            var close:=p if p.is_equal_approx(_last) else Geometry3D.get_closest_point_to_segment(target,_last,p)
            var dy:=target.y-p.y
            instruction="Пройди золотую арку" if step!="missed" else "Уйди через арку без посадки"
            if absf(dy)>radius*.75:instruction="Выше на %d м"%roundi(dy) if dy>0 else "Ниже на %d м"%roundi(-dy)
            if group==4:
                detail="Финиш  %.1f с"%maxf(0.,deadline-elapsed)
                if absf(dy)<=radius*.75:instruction="Соперник  %d / %d    •    Ворота %d"%[_race_leg-1,ops.size(),index+1]
            if close.distance_to(target)<=radius:
                if step=="storm":_weather(6 if group==4 else 7)
                return true
        "relay":
            instruction="Пролети над маяком связи"
            return d<=670.
        "scan","drift":
            instruction="Держи крен до 22° в зоне 900 м"
            if d<=900.:return _hold(absf(pilot.roll)<.384 and not pilot.stalled,dt,2.15)
            _timer=0.
        "find":
            # Signal strength and coarse compass for a concealed locator.
            # Exact coordinates are exposed only within the final search area.
            _hidden=_hidden and d>1800.
            tracked=not _hidden
            if _hidden:
                _noise-=dt
                var heading:=atan2(target.x-p.x,p.z-target.z)
                var compass:int=posmod(roundi(rad_to_deg(heading)/20.)*20,360)
                instruction="Пеленг ≈ %03d°    •    Сигнал %d%%"%[compass,int(100.*progress)]
                detail="Идёт поиск"
                if _noise<=0.:
                    _noise=lerpf(1.7,.32,progress)
                    game.sound.cue("click")
            else:
                instruction="Сигнал точный. Сблизься до 500 м"
                return d<500.
        "drop":
            instruction="Доставка в зоне 750 м с креном до 35°"
            if d<750. and absf(pilot.roll)<.611 and not pilot.stalled:
                props.release(p)
                _after_drop=1.3
                game._say("Груз доставлен")
                return true
    return false

func _exercise(op:Array,dt:float)->bool:
    var a:=float(op[1]) if op.size()>1 else 0.
    var p=pilot
    var angle:=absf(rad_to_deg(p.roll))
    var stable:bool=p.airborne and not p.stalled and absf(p.velocity.y)<8. and angle<12.
    var distance:float=p.position.y-_offset
    var stroke:float=p.speed/p.takeoff_speed
    progress=0.
    detail=Clock.format_time(elapsed)
    if step in WINGS:return _escort(dt,a)
    match step:
        "lift":
            instruction="Набери %d м над землёй"%a
            progress=clampf(game.altitude/a,0.,1.)
            return p.airborne and game.altitude>=a
        "level":
            instruction="Крылья ровно   •   ±8 м/с"
            return _hold(stable,dt,a)
        "steady":
            instruction="Держи курс ±10° и высоту ±70 м"
            return _hold(p.airborne and absf(distance)<70. and absf(angle_difference(_heading,p.heading))<.175,dt,a)
        "gas","power":
            if step=="power":a=1.
            instruction="Удержи тягу %d%%"%roundi(100.*a)
            return _hold(absf(game.throttle-a)<.075,dt,1.3)
        "tilt":
            instruction="Крен 24–65° "+"вправо" if a>0 else "Крен 24–65° влево"
            return p.airborne and rad_to_deg(p.roll)*a>24. and angle<65.
        "look":
            instruction="Проведи по небу влево" if a>0 else "Проведи по небу вправо"
            return _hold(game.looking.x*a>.48,dt,.28)
        "center":
            instruction="Двойной тап по небу для возврата" if not game.hud.has_method("_option6") or game.hud._option6("reset",true) else "Поверни взгляд вперёд"
            return _hold(game.looking.length()<.10,dt,.9)
        "cabin","outside":
            instruction="Камера   /   Из кабины" if step=="cabin" else "Камера   /   Внешний вид"
            return game.distance_mode==2 if step=="cabin" else game.distance_mode!=2
        "gain","return","climb":
            var need:=_offset+a if step=="gain" else a if step=="climb" else _offset
            var delta:float=need-p.position.y
            instruction="Поднимись ещё на %d м"%roundi(delta) if delta>0. else "Снизься ещё на %d м"%roundi(-delta)
            return p.airborne and (absf(delta)<60. and not p.stalled if step=="return" else delta<=0.)
        "land","glide":
            if step=="glide":game.throttle=0.
            var x:float=p.position.x
            var drift:=absf(x)
            instruction="Планируй к полосе" if step=="glide" else "Плавно снижайся до касания"
            if game.altitude<6. and p.velocity.y< -4.:instruction="Выровняй самолёт"
            if stroke>1.8:instruction="Снизь скорость"
            if drift>16.:instruction="Левее оси" if x<0. else "Правее оси"
            detail="Вниз %.1f м/с"%maxf(-p.velocity.y,0.)
            if not p.airborne and _w_prev:_did_land=p.strip_index(p.position)>=0
            if not p.airborne and not _did_land:instruction="Взлети и сядь на ВПП"
            return _did_land and not p.airborne
        "stop":
            instruction="Тягу на ноль и зажми тормоз"
            return not p.airborne and p.speed<1. and _did_land and p.strip_index(p.position)>=0
        "brake":
            instruction="Удержи тормоз на полосе"
            return _hold(not p.airborne and p.strip_index(p.position)>=0 and (game.hud.brake or game._pad_brake or Input.is_key_pressed(KEY_B)),dt,.32)
        "roll","loop":
            instruction="Выполни полную бочку" if step=="roll" else "Замкни вертикальную петлю"
            return game.records.rolls>_ace_roll if step=="roll" else game.records.loops>_ace_loop
        "knife","inverted":
            instruction="Крен 74–106°" if step=="knife" else "На спине с креном от 160°"
            return _hold(p.airborne and not p.stalled and (angle>160. if step=="inverted" else absf(angle-90.)<16.),dt,a)
        "watch":
            var within:bool=p.airborne and game.altitude>160. and absf(p.position.x)<10000. and absf(p.position.z)<10000.
            instruction="Держи 160 м и выше в квадрате 20 км" if within else "Вернись к центру выше 160 м"
            if id==47 and _timer>25. and not _used_weather:
                _weather(8)
                _used_weather=true
            return _hold(within,dt,a)
        "fog":
            _weather(4)
            return true
    return false

func tick(dt:float):
    if finished or dt<=0. or game.paused or game.phase not in ["flight","runway"] or pilot.crashed:return
    if _checkpoint.get("step",-1)!=index:_snapshot()
    elapsed+=dt
    _duration+=dt
    props.update_fx(dt,target,not _hidden)
    _after_drop=maxf(0.,_after_drop-dt)
    if _unloaded:
        instruction="Парашют раскрыт"
        if _after_drop<=0.:
            _unloaded=false
            _advance()
        return
    if group==4:
        _opponent(dt)
        if elapsed>deadline:
            _complete(false,"Соперник финишировал первым")
            return
    var ok:=_location(dt) if index in goals else _exercise(ops[index],dt)
    if ok:_advance()
    _last=pilot.position
    _w_prev=pilot.airborne

func _hud():
    if finished or game.paused or game.phase not in ["runway","flight"]:return
    var hud=game.hud
    var area:Rect2=hud._area
    var box:=Vector2(area.end.x-344.,area.position.y)
    var gold:Color=COLORS[0]
    var color:Color=COLORS[1]
    var at:=box+Vector2(96,29)
    var shift:=0.
    hud._plate(Rect2(box,Vector2(192,58)))
    if tracked:
        var d:Vector3=target-pilot.position
        var axis:float=atan2(d.x,-d.z)-pilot.heading
        var pos:=at-Vector2(69,0)
        var front:=Vector2.UP.rotated(axis)
        var right:=front.orthogonal()
        hud.draw_circle(pos,18.,hud.EDGE,false,1.2,true)
        hud.draw_colored_polygon(PackedVector2Array([pos+front*15.,pos-front*8.+right*7.,pos-front*4.,pos-front*8.-right*7.]),gold)
        shift=20.
    var status:="ЭТАП   %d / %d"%[mini(index+1,ops.size()),ops.size()]
    if _training:status="ТРЕНИРОВКА"
    hud._text(status,at+Vector2(shift,-13),15,gold)
    var detail_size:=16
    while detail_size>12 and hud._width(detail,detail_size)>(136. if tracked else 178.):
        detail_size-=1
    hud._text(detail,at+Vector2(shift,10),detail_size,color)
    hud.draw_rect(Rect2(box.x+11,box.y+54,170.*progress,2.5),color)
    if game.toast_left>0. or hud.looking or Input.is_key_pressed(KEY_V):return
    var prompt:=area.get_center()
    prompt.y=area.end.y-110.
    var size:=18
    while size>14 and hud._width(instruction,size)>375.:size-=1
    var half:=Vector2(hud._width(instruction,size)*.5+16,20)
    hud._plate(Rect2(prompt-half,half*2),gold)
    hud._text(instruction,prompt,size,hud.WHITE)
