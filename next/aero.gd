extends RefCounted
## Solo academy rewards only newly earned stars. Practice remains separate
## from leaderboard, flight records, routes and the season.
const Course=preload("res://physics/syllabus.gd")
const Fleet=preload("res://fleet/catalog.gd")
var _last_stamp:=0
const Coach=preload("res://physics/coach.gd")
const Tracks=preload("res://physics/traces.gd")
const Dynamics=preload("res://physics/dynamics.gd")
const HOME=preload("res://maps/registry.gd")
const GOLD:=Color("eeb265")
const TEAL:=Color("7ee3ec")
const RED:=Color("ff7c68")
const OFFLINE:=["","Авиагоризонт","Высотомер","Скорость"]
const TRACKED:=["transform","velocity","speed","engine","acro","gear","flap","pitch","roll","heading","_roll_rate","_pitch_rate","_yaw_rate","_low_speed_time","stalled"]
var g
var prefs:Dictionary
var slow:=false
var training:=false
var _pending:=""
var _checkpoint:Dictionary={}
var _exercise:=0
var _coach
var instructor=preload("res://physics/instructor.gd").new()
var _traces
var _was_ground:=false
var _airtime:=0.
var _max_height:=0.
var _touchdown_time:=0.
var _awarded:=false
var _stop_distance:=-1.
var _last_request:=""
var _panel_pos:=Rect2()
var _panel_size:=Vector2.ZERO
var _plot_kind:=0
var _smash:=-1
var _got_home:=false
var _time_to_failure:=0.
var _service_created:=false

class ResetTouch extends Node:
    var owner_module
    var g
    func _input(e):
        if not is_instance_valid(g.hud) or g.paused or g.hidden_ui or g.phase not in ["flight","runway"] or not owner_module.training:return
        var restart_key:bool=e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_T
        var press:bool=(e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed and not e.canceled)
        if not restart_key and not press:return
        if not restart_key:
            var at:Vector2=g.hud.get_global_transform_with_canvas().affine_inverse()*e.position
            if not owner_module.instructor.intercept(owner_module,at):return
        else:owner_module._reset()
        get_viewport().set_input_as_handled()

func _on(key:String,default_value:=false)->String:
    return "Вкл" if prefs.get(key,default_value) else "Выкл"

func _fuel_hint()->String:
    var percent:=int(prefs.get("fuel",100))
    var seconds:=roundi(percent*.01*float(Dynamics.ENDURANCE[g.kind])*(1.62 if g.simulation==1 else 1.))
    return "%d%% · %d мин на макс."%[percent,roundi(seconds/60.)]

func _field(i:int)->String:
    return "Главная" if i==0 else HOME.FIELDS[g.region][i-1]

func _runway_key(id:int)->String:
    return "strip_%d_%d"%[g.region,id]

func _practice_area()->bool:
    if g.get("escort"):return false
    if g.mission>=0 or not g.free_flight or g.slalom or g.contract>=0 or g.range_mode:return false
    if g.up.has("story") and (g.up.story.get("active")!=null and int(g.up.story.active)>=0 or g.up.story.get("_pending")!=null and int(g.up.story._pending)>=0):return false
    return true

func selected()->int:
    return Course.pick(g.vehicle_id(),int(prefs.get("exercise",1)))

func _best(ex:int)->int:
    return Course.grade(clampi(int(prefs.get(Course.key(g.vehicle_id(),ex),0)),0,100))

func pages()->Dictionary:
    var result:={}
    var exercise:=selected()
    var flying:bool=g.paused and _practice_area()
    var slot:Dictionary=prefs.get("pose",{})
    var pose_id:="Нет точки"
    if _valid(slot):
        var id:int=slot.get("airframe",slot.kind)
        pose_id=Fleet.NAMES[clampi(id,0,Fleet.COUNT-1)]+" · "+HOME.NAMES[slot.region]
    var block:=[
        ["exercise","Упражнение",Coach.TITLES[exercise]],
        ["brief","Разбор по шагам","Звёзды  %d / 3     •     25 XP и 50 G за звезду"%_best(exercise)],
        ["slow","Замедление тренировки","× 0,45" if prefs.get("slow",false) else "Обычное время"],
        ["trail","Объёмный след скорости",_on("trail",true)],
        ["go","Начать тренировку","Старт в воздухе"],
        ["save" if flying and g.player.airborne else "","Сохранить здесь","В свободном полёте" if not flying else "Записать точку"],
        ["jump" if _valid(slot) else "","Старт с моей точки",pose_id]
    ]
    if training and flying:
        block[4]=["again","Повторить сейчас",Coach.TITLES[_exercise]]
        block[1]=["brief","Сменить упражнение","Разбор по шагам"]
    result["Школа пилотажа"]=block
    var course:=[]
    for ex in Course.available(g.vehicle_id()):
        course.append(["lesson_%d"%ex,Coach.TITLES[ex],("Выбрано   ·   " if ex==exercise else "")+"%d / 3   зв."%_best(ex)])
    result["Зачёты  /  "+g.vehicle_name()]=course
    var field:=clampi(int(prefs.get("field",0)),0,2)
    var landing:=[
        ["field","Полоса тренажёра","0%d · "%(field+1)+_field(field)],
        ["runway","Тренировка посадки","На глиссаду"],
        ["brakes","Раздельное торможение",_on("brakes",true)],
        ["","Удерживай тормоз и педаль","Сильнее с этой стороны"]
    ]
    for i in 3:
        var best:Dictionary=prefs.get(_runway_key(i),{})
        landing.append(["","0%d · "%(i+1)+_field(i),("%d/100 · %.1f м от оси"%[best.score,best.x]) if not best.is_empty() else "Нет зачёта"])
    if 6 in Course.available(g.vehicle_id()):result["Посадка · лучшие оценки"]=landing
    result["Характер самолёта"]=[
        ["fuel","Топливо перед тренировкой",_fuel_hint()],
        ["blend","Помощь выравнивания","%d%%"%int(prefs.get("blend",100))],
        ["","В полёте с помощником","Пилотаж отключает её"],
        ["effects","Износ влияет на полёт",_on("effects")],
        ["","Стоянка обслуживания","Жёлтая рамка у ангара"],
        ["","Классический полёт","Без ветра и расхода"],
        ["","След скорости","Голубой → красный"]]
    var log:Array=g.condition.history if g.paused else prefs.get("log",[])
    var notes:=[["","Причина и остаток прочности","Время с начала"]]
    for event in log:notes.append(["",event[1],event[0]])
    if log.is_empty():notes.append(["","Без повреждений","—"])
    result["Бортовой журнал"]=notes
    return result

func choose(key:String,dir:int):
    var options:=Course.available(g.vehicle_id())
    if key.begins_with("lesson_"):
        var id:=int(key.trim_prefix("lesson_"))
        if id in options:
            prefs.exercise=id
            g.plus.index=0
            g.plus._row_start=0
        return
    match key:
        "exercise":prefs.exercise=options[posmod(options.find(selected())+dir,options.size())]
        "field":prefs.field=posmod(int(prefs.get(key,0))+dir,3)
        "slow":
            prefs.slow=not prefs.get(key,false)
            if training:slow=prefs.slow
        "trail","brakes","effects":
            prefs[key]=not prefs.get(key,key!="effects")
            if key=="trail" and not prefs.trail and _traces!=null:_traces.reset()
        "blend":prefs.blend=posmod(int(prefs.get(key,100))+dir*10,110)
        "fuel":prefs.fuel=posmod(int(prefs.get(key,100))-20+dir*10,90)+20
        "save":
            if g.paused and g.player.airborne and _practice_area():
                prefs.pose=_snapshot()
                g.plus.message("Точка сохранена · авиационный тренажёр")
        "again":
            if training and g.paused:
                g.plus.close_panel()
                g.resume()
                _reset()
        "brief":g.screen.academy.open(g.screen)
        "jump","go","runway","coach","exam":
            if key=="runway" and 6 not in options:return
            if g.phase!="menu" and not training:
                g.plus.message("Для новой тренировки вернись в ангар.")
                return
            if key=="jump":
                if not _valid(prefs.get("pose",{})):return
                g.kind=prefs.pose.kind
                if g.has_method("owns_vehicle"):
                    var model:int=prefs.pose.get("airframe",g.kind)
                    g.hangar_id=model if model>=3 and g.owns_vehicle(model) and preload("res://fleet/catalog.gd").slot(model)==g.kind else -1
                g.region=prefs.pose.region
                g.weather=prefs.pose.weather
                g.simulation=clampi(prefs.pose.get("sim",1),0,2)
            elif g.simulation==0:g.simulation=1
            _pending=key
            g.plus.close_panel()
            g.contract=-1
            g.practice_start=1
            g.mission=-1
            g.free_flight=true
            g.slalom=false
            g.range_mode=false
            g.wing=0
            g.launch()

func _valid(state:Dictionary)->bool:
    if state.get("kind",-1) not in [0,1,2] or state.get("region",-1) not in [0,1,2,3,4]:return false
    if int(state.get("weather",-1)) not in range(10):return false
    for key in TRACKED:
        if not state.has(key):return false
    return state.transform is Transform3D and state.transform.is_finite() and state.velocity is Vector3 and state.velocity.is_finite() and state.has("fuel") and state.has("throttle")

func _snapshot()->Dictionary:
    var state:={"kind":g.kind,"region":g.region,"weather":g.weather,"sim":g.simulation,"fuel":g.dynamics.fuel,"throttle":g.throttle,
        "front":g.climate.weather_fx.clock,"day":g.climate._cycle,"sun":g.climate._time,
        "down":g.gear_down,"flaps":g.flap_down,"game_time":g.dynamics._time,"wind":g.dynamics.wind,"wet":g.dynamics._wet,"air":g.dynamics._weather}
    if g.has_method("vehicle_id"):
        state.airframe=g.vehicle_id()
        if g.player.is_rotor():
            state.hold=g.player.rotor.hold
            state.manual=g.player.rotor.manual
            state.cyclic_rates=g.player.rotor._rates
            state.collective=g.player.rotor._lift
    for key in TRACKED:state[key]=g.player.get(key)
    return state

func _put_back(state:Dictionary):
    var p=g.player
    p.reset_runway(g.kind)
    p.airborne=true
    for key in TRACKED:p.set(key,state[key])
    if p.has_method("is_rotor") and p.is_rotor():
        p.rotor.reset(true)
        p.rotor.hold=state.get("hold",false)
        p.rotor.manual=state.get("manual",not p.stability_assist)
        p.rotor._rates=state.get("cyclic_rates",Vector3.ZERO)
        p.rotor._lift=clampf(state.get("collective",.5),0.,1.)
    g.throttle=state.throttle
    g.dynamics.fuel=state.fuel
    g.dynamics._time=state.get("game_time",0.)
    g.dynamics.wind=state.get("wind",Vector3.ZERO)
    g.dynamics._wet=state.get("wet",0.)
    g.dynamics._weather=state.get("air",Dynamics.AIR[g.weather])
    g.gear_down=state.get("down",p.gear>.5)
    g.flap_down=state.get("flaps",p.flap>.5)

func _begin_approach(field:int):
    var p=g.player
    var id:=clampi(field,0,2)
    var strip:Vector2=Vector2.ZERO if id==0 else p.strips[id-1]
    var position:=Vector3(strip.x,Course.entry_height(6),strip.y+2050.)
    position.y=maxf(position.y,g._ground(position)+42.)
    p.air_start(g.kind,position,0.)
    var speed:float=Course.entry_speed(g.vehicle_id(),6)
    p.gear=1.
    p.flap=0. if p._fixed_gear else 1.
    p.speed=speed
    p.basis=Basis(Vector3.RIGHT,-.042)
    p.pitch=-.042
    p.velocity=-p.basis.z*speed
    p.engine=.36
    g.gear_down=true
    g.flap_down=not p._fixed_gear
    g.throttle=.36

func start():
    _checkpoint.clear()
    _airtime=0.
    _max_height=0.
    _touchdown_time=0.
    _awarded=false
    _was_ground=not g.player.airborne
    _stop_distance=-1.
    _panel_size=Vector2.ZERO
    _smash=-1
    _service_created=false
    _traces=Tracks.new()
    var request:=_pending
    _last_request=request
    _pending=""
    _exercise=0
    training=request!="" and _practice_area()
    slow=training and prefs.get("slow",false)
    if not training:
        if _practice_area() and g.dynamics.mode>0:
            g.dynamics.fuel=clampf(float(prefs.get("fuel",100))*.01,.2,1.)
        return
    _exercise=6 if request=="runway" and 6 in Course.available(g.vehicle_id()) else selected()
    g.dynamics.fuel=clampf(float(prefs.get("fuel",100))*.01,.2,1.)
    if request=="jump":
        _put_back(prefs.pose)
    elif _exercise==6:_begin_approach(prefs.get("field",0))
    elif _exercise==7:
        # A cruise-speed spawn left some jets just seconds to find the runway.
        var p=g.player
        p.air_start(g.kind,Vector3(0.,Course.entry_height(7),5250.),0.)
        p.position.y=maxf(p.position.y,g._ground(p.position)+240.)
        p.speed=Course.entry_speed(g.vehicle_id(),7)
        p.pitch=-.071
        p.basis=Basis(Vector3.RIGHT,p.pitch)
        p.velocity=-p.basis.z*p.speed
        g.gear_down=p._fixed_gear
        g.flap_down=false
        p.engine=.26
        g.throttle=.26
        g.distance_mode=2
    else:
        var p=g.player
        p.air_start(g.kind,Vector3(0.,3600.,1600.),0.)
        p.acro=not p.is_rotor()
        p.speed=Course.entry_speed(g.vehicle_id(),_exercise)
        g.throttle=.52
        if _exercise in [5,8,9,10]:g.throttle=.9
        elif _exercise==3:g.throttle=1.
        elif _exercise==1:g.throttle=.86
        elif _exercise==4:g.throttle=.72
        elif _exercise==2:g.throttle=0.
        elif p.is_rotor():
            g.throttle=.5
            p.rotor.manual=false
        p.velocity=Vector3.FORWARD*p.speed
        g.gear_down=p.gear>.5
        g.flap_down=false
        p.engine=g.throttle
    _checkpoint=_snapshot()
    var listener:=ResetTouch.new()
    listener.owner_module=self
    listener.g=g
    g.hud.add_child(listener)
    _reset()

func _reset():
    if not training or _checkpoint.is_empty():return
    g.weather=_checkpoint.weather
    g.climate.select(g.weather)
    g.climate._time=_checkpoint.get("sun",0.)
    g.climate._cycle=_checkpoint.get("day",0.)
    g.climate._next_flash=g.climate._time+3.8
    g.climate._charge=0.
    g.climate.weather_fx.clock=_checkpoint.get("front",0.)
    g.climate.weather_fx._initialized=false
    g.climate.weather_fx._dusk_age=g.climate._time
    g.climate._current=g.climate._weights(g.weather)
    g.climate._progress=1.
    if g.weather!=0:
        g.climate.weather_fx.tick(g.climate,0.)
        g.climate._apply()
        g.climate._effects()
    elif g.climate._env:g.climate._restore()
    var p=g.player
    _put_back(_checkpoint)
    g.clock=0.
    g.hud.clear_input()
    g.sticks=Vector2.ZERO
    g.pedals=0.
    g.controls.reset(g.profile())
    g.phase="flight"
    g.last_air=true
    g.returning=false
    g.altitude=p.position.y-g._ground(p.position)
    g.looking=Vector2.ZERO
    g.cam_frame=p.basis.get_rotation_quaternion()
    g.dynamics.restart()
    g.condition.begin(g.kind)
    g.cabin.set("offline",0)
    _touchdown_time=0.
    _stop_distance=-1.
    _got_home=false
    _smash=-1
    _time_to_failure=randf_range(3.,7.)
    _coach=Coach.new()
    _last_stamp=0
    _coach.begin(_exercise,p,g.invert)
    if _exercise==6:_coach._tell(0)
    _traces.reset()
    g._mechanisms(0.,Vector2.ZERO,0.)
    g._follow(1.)
    g.recorder.begin(g)
    g.world.reset_physics_interpolation()
    instructor.begin(self)
    g.notice_time=0.
    g.toast_left=0.
    g.hint=""
    g.hud.queue_redraw()

func before(_dt:float):
    var p=g.player
    p.assist_blend=clampf(float(prefs.get("blend",100))*.01,0.,1.)
    p.differential_brakes=prefs.get("brakes",true)
    g.condition.effects=prefs.get("effects",false)
    g.condition.apply(g)
    if g.condition.effects and not _service_created:
        _service_created=true
        g.condition.decorate(g.world)

func step(dt:float):
    if g.phase=="taxi":return
    var p=g.player
    var d=g.dynamics
    if p.airborne:
        _airtime+=dt
        _max_height=maxf(g.altitude,_max_height)
        _touchdown_time=0.
    if d.landed:
        _touchdown_time=13.
        _stop_distance=-1.
        var id:int=d.last_strip
        if id>=0 and not d.deck_landing and not training and not d.roll_map.is_empty():
            var key:=_runway_key(id)
            var best:Dictionary=prefs.get(key,{})
            if d.touchdown_score>best.get("score",-1):
                prefs[key]={"score":d.touchdown_score,"x":absf(d.roll_map[0].x)}
                g._persist_in=1.
        if _exercise==7 and _smash>0 and id==0:
            _got_home=true
            g._figure("Дома · посадка без прибора")
    if _touchdown_time>0.:
        if _stop_distance>=0. or p.strip_index(p.position)<0 or d._roll_distance>2400.:_touchdown_time-=dt
        if p.speed<.5 and _stop_distance<0.:
            _touchdown_time=11.
            _stop_distance=d._roll_distance
            if not _awarded and _was_ground and not training and _airtime>60. and _max_height>100. and not g.condition._damage_taken and _practice_area():
                _awarded=true
                g._award("Чистый вылет",25,40)
    if training:
        if p.airborne and prefs.get("trail",true):_traces.path(g.world,p,dt)
        else:_traces.split()
        if _exercise==7:
            if _smash<0 and g.clock>=_time_to_failure:
                _smash=randi_range(1,3)
                g.cabin.set("offline",_smash)
                g._say("Вернись на ВПП 01 · отказ прибора")
        else:_coach.tick(p,dt,g.altitude)
        if _exercise in [6,7] and not p.airborne and not p.crashed and _stop_distance>=0.:
            var required:=0 if _exercise==7 else int(prefs.get("field",0))
            if p.strip_index(p.position)==required and (_exercise==6 or _got_home):
                _coach.finish_landing(d.touchdown_score)
        _record_result()
        instructor.update(self,dt)

func _record_result():
    if _coach.stamp==_last_stamp:return
    _last_stamp=_coach.stamp
    if not training or _coach.failed or _coach.stars<1 or g.demo_id>=0 or (g.up.has("story") and g.up.story.training):return
    if _exercise not in Course.available(g.vehicle_id()):return
    var key:=Course.key(g.vehicle_id(),_exercise)
    var old:=clampi(int(prefs.get(key,0)),0,100)
    var gained:int=_coach.stars-Course.grade(old)
    if _coach.score<=old:
        _coach.bonus="Лучший · %d/100"%old
        return
    prefs[key]=_coach.score
    if gained>0:
        _coach.bonus="+%d XP   +%d G"%[Course.XP*gained,Course.GOLD*gained]
        g._award(Coach.TITLES[_exercise],Course.XP*gained,Course.GOLD*gained)
    else:_coach.bonus="Личный рекорд"
    g.save_state()

func view(_dt:float):
    if not g.player.airborne and g.distance_mode<=2:
        g.camera.position.y+=g.dynamics.rolling_shake*.65

func _report():
    if g.condition.history.size()>0 and not training:prefs.log=g.condition.history.duplicate(true)

func stop():
    if training and g.phase=="end" and g.starting:_pending=_last_request
    _report()
    training=false
    slow=false
    _coach=null
    _traces=null
    _panel_size=Vector2.ZERO

func end(_win:bool):
    _report()

func _locate(h,kind:int)->Rect2:
    if _panel_size==h._area.size and _plot_kind==kind and h._valid("academy",_panel_pos):return _panel_pos
    _panel_size=h._area.size
    _plot_kind=kind
    var origin:Vector2=h._area.position
    var dims:=Vector2(224.,124. if kind==1 else 102. if kind==2 else 68.)
    var direct:=Rect2(origin+Vector2(0.,185.),dims)
    _panel_pos=direct if h._valid("academy",direct) else h._reflow("academy",direct)
    return _panel_pos

func _runway_plot(h,at:Rect2):
    var d=g.dynamics
    var path:PackedVector2Array=d.roll_map
    if path.is_empty():return
    var center:=at.get_center()
    var label:="ВПП %02d   ·   %d/100"%[1+d.last_strip,d.touchdown_score]
    var extent:=Vector2(32.5,1530.)
    if d.deck_landing:
        label="ПАЛУБА   ·   %d/100"%d.touchdown_score
        extent=Dynamics.Deck.DECK
    h._plate(at)
    h._text(label,center-Vector2(0,35),16,GOLD)
    var track:=Rect2(center-Vector2(97,19),Vector2(194,38))
    h.draw_rect(track,Color("263344"))
    h.draw_dashed_line(center-Vector2(96,0),center+Vector2(96,0),Color("b1bdd4"),1.,8.)
    var plotted:=PackedVector2Array()
    for i in range(0,path.size(),maxi(1,path.size()/120)):
        var v:=path[i]
        plotted.append(center+Vector2(clampf(-v.y/extent.y,-1.,1.)*95.,clampf(v.x/extent.x,-1.,1.)*17.))
    if plotted.size()>1:h.draw_polyline(plotted,TEAL,2.,true)
    h.draw_circle(plotted[0],3.7,GOLD)
    h.draw_circle(plotted[-1],3.,Color.WHITE)
    h._text("Ось %+.1f м · %d м"%[path[0].x,int(d._roll_distance)],center+Vector2(0,34),15,TEAL)

func draw(h):
    if g.hidden_ui or g.phase=="taxi":return
    if g.distance_mode==2:g.condition.canopy(h)
    if training and h._buttons.has("tag"):
        var slot:Rect2=h._buttons.tag
        h._plate(slot,TEAL)
        var at:=slot.get_center()
        h.draw_arc(at-Vector2(0,10),14.,-.55,TAU-.95,24,TEAL,2.4,true)
        h.draw_polyline(PackedVector2Array([at+Vector2(1,-22),at+Vector2(13,-22),at+Vector2(13,-34)]),TEAL,2.4,true)
        h._text("ПОВТОР",at+Vector2(0,22),14,TEAL)
    if g.condition.expanded>0.:return
    if _touchdown_time>0. and not g.player.airborne:
        var zone:=_locate(h,2)
        if zone.has_area():_runway_plot(h,zone)
    elif not training and (g.condition._repairing or (g.condition.effects and not g.player.airborne and g.condition.integrity.min()<100.)):
        var zone:=_locate(h,3)
        if not zone.has_area():return
        var center:=zone.get_center()
        h._plate(zone)
        var caption:="Сервис у ангара"
        var details:="Стоп в жёлтой рамке"
        if g.condition._repairing:
            details="%d%%"%int(g.condition.integrity.min())
        h._text(caption,center-Vector2(0,12),16,GOLD)
        h._text(details,center+Vector2(0,13),14,TEAL)
