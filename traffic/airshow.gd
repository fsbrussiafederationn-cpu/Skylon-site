extends Node
## Demonstration squadron. A bot can take the lead while the pilot flies
## freely to match its course; no animation rewrites the player's transform.
const Smoke=preload("res://traffic/smoke.gd")
const TONES:=["Белый","Алый","Синий","Мёд","Мята","Роза"]
const SHAPES:=["Клин","Стрела","Пеленг","Фронт"]
const PLACES:=["Ведущий","Слева","Справа","Слева сзади","Справа сзади"]
const SLOT:=[
    [Vector3.ZERO,Vector3(-39,5,38),Vector3(39,5,38),Vector3(-78,10,76),Vector3(78,10,76)],
    [Vector3.ZERO,Vector3(-27,5,58),Vector3(27,5,58),Vector3(-54,10,116),Vector3(54,10,116)],
    [Vector3.ZERO,Vector3(37,6,36),Vector3(74,12,72),Vector3(111,18,108),Vector3(148,24,144)],
    [Vector3.ZERO,Vector3(-43,2,2),Vector3(43,2,2),Vector3(-86,4,4),Vector3(86,4,4)]
]
var g
var prefs:Dictionary
var team
var lead:=-1
var place:=0
var shape:=0
var opened:=false
var score:=0.
var _measure:=0.
var _weight:=0.
var _previous:Array=[]
var _slots:Array=[]
var _transition:=0.
var _countdown:=0.
var _fan:=0.
var _fan_wait:=false
var _pitch_time:=-1.
var _entry:=Transform3D.IDENTITY
var _speed:=0.
var _loop_speed:=0.
var _circle_pos:=Vector3.ZERO
var _elapsed:=0.
var origin:=Vector3.ZERO
var course:=Basis.IDENTITY
var travel:=Vector3.ZERO
var _smoke:Smoke
var _tails:Array=[]
var _sample:=0.
var _last_cast:=0.
var _caption:=""
var _wheel:=false
var _held:=-99
var _pressed:=-1
var _anchor:=Vector2.ZERO
var _switch:=Rect2()
var _current_span:=0.
var _called:=false
var _best_time:=0.
var _recent:Array[Vector2]=[]
var _judge_at:=0.
var _rejoin:=0.
var _distance:=210.

func setup(game,settings:Dictionary):
    g=game
    team=g.formation
    team.show_team=self
    prefs=settings
    shape=int(prefs.get("shape",0))%SHAPES.size()
    lead=int(prefs.get("lead",-1))
    place=int(prefs.get("place",1)) if lead>=0 else 0
    origin=g.player.position
    course=g.player.basis
    _speed=g.player.velocity.length()
    travel=g.player.velocity
    _slots=_targets()
    _previous=_slots.duplicate()
    for i in 5:_tails.append(PackedVector3Array())
    _smoke=Smoke.new()
    team.add_child(_smoke)
    _caption="Держи строй   /   коснись кнопки «Группа»"
    _last_cast=4.
    team.reset_physics_interpolation()

func _targets()->Array:
    var targets:=[]
    var slots:Array=SLOT[shape]
    for i in 4:
        var k:=i+1
        if lead>=0:
            if i==lead:k=0
            elif k==place:k=lead+1
        var offset:Vector3=slots[k]-slots[place]
        if opened:
            var phase:=TAU*float(i)/4.+.55
            offset+=Vector3(cos(phase)*188.,55.+35.*i,sin(phase)*168.)
        targets.append(offset)
    return targets

func _morph():
    var old:=[]
    for i in 4:old.append(slot(i))
    _previous=old
    _transition=5.8
    _slots=_targets()

func slot(i:int)->Vector3:
    var t:=1.-minf(1.,_transition/5.8)
    var arc:=sin(PI*t)
    var offset:Vector3=_previous[i].lerp(_slots[i],smoothstep(0.,1.,t))
    if _transition>0.:
        offset.y+=arc*float([-48,48,-91,91][i])
        offset.x+=arc*float([-28,28,-52,52][i])
    if _fan>0.:
        var s:=pow(minf(_fan,6.)/6.,1.45)
        offset.x+=float([-235,235,-480,480][i])*s
        offset.y+=float([110,110,220,220][i])*s
        offset.z+=s*145.
    return offset

func _tell(line:String):
    _caption=line
    _last_cast=3.

func _switch_lead(chosen:int):
    lead=chosen
    place=int(prefs.get("place",1)) if lead>=0 else 0
    origin=g.player.position
    course=g.player.basis
    _speed=maxf(52.,g.player.speed)
    travel=g.player.velocity
    _morph()
    _tell("Ты ведёшь" if lead<0 else "Ведущий   /   "+team.NAMES[lead])

func execute(command:int):
    if not team._started or not g.player.airborne:
        _tell("Дождись взлёта")
        return
    if _pitch_time>=0. or _countdown>0. or _fan>0.:
        _tell("Манёвр уже выполняется")
        return
    match command:
        0:
            opened=not opened
            _morph()
            _tell("Разойтись" if opened else "Сбор группы")
        1:
            _switch_lead(-1 if lead>=0 else int(prefs.get("last_lead",0)))
        2:
            if g.altitude<400. or absf(g.player.basis.z.y)>.36 or g.player.basis.y.y<.8:
                _tell("Для петли выровняйся выше 400 м")
                return
            _countdown=3.
            _tell("Петля через 3 с")
        3:
            _fan_wait=not _fan_wait
            _tell("Веер у полосы" if _fan_wait else "Веер отменён")
        4:
            shape=(shape+1)%SHAPES.size()
            _morph()
            _tell(SHAPES[shape])

func _pitch():
    _pitch_time=0.
    _entry=Transform3D(Basis.looking_at(Vector3(-course.z.x,0.,-course.z.z).normalized(),Vector3.UP),origin)
    _loop_speed=maxf(75. if g.kind!=2 else 43.,_speed)
    _tell("Петля   /   вход")
    g.sound.cue("chime")

func _airfield()->bool:
    var pos:=Vector2(g.player.position.x,g.player.position.z)
    if pos.length()<2400.:return true
    if g.region_world:
        for center in g.region_world.strips:
            if pos.distance_to(center)<2400.:return true
    return false

func tick(dt:float,frame:Basis):
    _elapsed+=dt
    _transition=maxf(0.,_transition-dt)
    _last_cast=maxf(0.,_last_cast-dt)
    if _pitch_time>=0.:
        _pitch_time+=dt
        var angle:=minf(TAU,_pitch_time*TAU/14.)
        var radius:=_loop_speed*14./TAU
        course=_entry.basis*Basis(Vector3.RIGHT,angle)
        origin=_entry.origin+_entry.basis*Vector3(0.,radius*(1.-cos(angle)),-radius*sin(angle))
        travel=-course.z*_loop_speed
        if angle>=TAU:
            _pitch_time=-1.
            _rejoin=3.
            _tell("Выход   /   синхронность %d%%"%roundi(score))
    elif lead<0:
        origin=origin.lerp(g.player.position,1.-exp(-dt)) if _rejoin>0. else g.player.position
        course=frame
        travel=g.player.velocity
        _speed=travel.length()
        _rejoin=maxf(0.,_rejoin-dt)
    else:
        # The bot's heading is independent of the pilot. At the edge, bank
        # back towards the valley instead of losing the group beyond the map.
        var flat:Vector3=Vector3(-course.z.x,0.,-course.z.z).normalized()
        var centre:=Vector3(-origin.x,0.,-origin.z)
        var bearing:=atan2(-flat.x,-flat.z)
        var turn:=0.
        if maxf(absf(centre.x),absf(centre.z))>25200.:
            var dest:=atan2(-centre.x,-centre.z)
            turn=clampf(angle_difference(bearing,dest),-.185,.185)
        var gap:=origin.distance_to(g.player.position)
        var pace:=_speed*(1.-.24*smoothstep(150.,700.,gap))
        if gap>1650.:
            _switch_lead(-1)
            _tell("Перегруппировка у твоего борта")
            return
        var y:=maxf(0.,g._ground(origin+flat*pace*4.)+480.-origin.y)
        var aim:=Basis(Vector3.UP,bearing+turn*dt)*Basis(Vector3.RIGHT,minf(.25,y*.002))*Basis(Vector3.FORWARD,-turn*1.7)
        course=course.slerp(aim,1.-exp(-dt*1.8)).orthonormalized()
        if turn!=0.:course=Basis(Vector3.UP,turn*dt)*course
        travel=-course.z*pace
        origin+=travel*dt
    if _countdown>0.:
        var prev:=ceili(_countdown)
        _countdown=maxf(0.,_countdown-dt)
        if _countdown<=0.:
            if absf(course.z.y)<.64 and g.altitude>300.:_pitch()
            else:_tell("Петля отменена   /   выровняйся")
        elif prev!=ceili(_countdown):
            _tell("Петля через %d с"%ceili(_countdown))
            g.sound.cue("click")
    if _fan_wait and _airfield() and g.altitude>200.:
        _fan_wait=false
        _fan=.001
        _tell("Финал   /   веер")
    if _fan>0.:
        _fan+=dt
        if _fan>6.:
            _morph()
            _fan=0.
            _tell("Синхронность %d%%   /   лучшие кадры"%roundi(score))
            _called=true
    _grade(dt)
    direct_view(dt)
    _update_smoke(dt)

func direct_view(dt:float):
    if g.distance_mode!=0 or not g.player.airborne:return
    var wing_span:=142. if shape in [0,1] and lead<0 else 220.
    if _fan>0. or opened:wing_span+=minf(295.,_fan*52.) if not opened else 210.
    _distance=lerpf(_distance,wing_span,1.-exp(-dt*2.35))
    var frame:=Basis(g.cam_frame)*Basis(Vector3.UP,g.looking.x)*Basis(Vector3.RIGHT,-g.looking.y)
    var target:Vector3=g.player.position+frame.z*34.+frame.y*7.
    var eye:=target+frame.z*_distance+frame.y*(_distance*.29)
    eye.y=maxf(eye.y,g._ground(eye)+4.)
    var line:=target-eye
    if line.length_squared()>64. and absf(line.normalized().dot(frame.y))<.998:
        g.camera.look_at_from_position(eye,target,frame.y)


func _grade(dt:float):
    if _elapsed<6. or not g.player.airborne:return
    var error:float=g.player.position.distance_to(origin)
    var time_lag:=maxf(0.,(origin-g.player.position).dot(-course.z))/maxf(25.,_speed)
    for i in 4:
        var n:Vector3=team.members[i].position
        var delta:=origin+course*slot(i)-n
        error+=delta.length()
        time_lag+=absf(delta.dot(-course.z))/maxf(25.,_speed)
    var quality:float=100.*exp(-error/275.-time_lag*.47)
    _measure+=quality*dt
    _weight+=dt
    score=_measure/_weight
    if _elapsed>=_judge_at:
        # Keep the best sample of the actual 21-second reel. A lifetime
        # record could otherwise put a bookmark before the clip's start.
        _judge_at=_elapsed+.1
        var now:float=g.recorder.now
        while not _recent.is_empty() and _recent[0].x<now-20.8:_recent.pop_front()
        while not _recent.is_empty() and _recent[-1].y<=quality:_recent.pop_back()
        _recent.append(Vector2(now,quality))
        _best_time=_recent[0].x

func _update_smoke(dt:float):
    _sample-=dt
    if _sample>0.:return
    _sample=.085
    _smoke.visible=prefs.get("smoke",true)
    if not _smoke.visible:
        for i in 5:_tails[i]=PackedVector3Array()
        return
    var palette:Array=prefs.get("colors",[0,1,2,3,4])
    for i in 5:
        var body:Node3D=g.player if i==0 else team.members[i-1]
        var base:Vector3=body.position+body.basis*Vector3(0.,1.7,6.)
        var path:PackedVector3Array=_tails[i]
        if not path.is_empty() and path[-1].distance_squared_to(base)>6400.:path.clear()
        path.append(base)
        if path.size()>38:path.remove_at(0)
        _tails[i]=path
    _smoke.paint(_tails,palette,g.camera.position)

func _layout(h):
    if _switch.has_area() and _current_span==h._area.size.x:return
    _current_span=h._area.size.x
    _switch=h._reflow("group",Rect2(h._area.end-Vector2(369.,77.),Vector2(92.,61.)))
    if not _switch.has_area():_switch=h._buttons.flare
    _anchor=h._area.get_center()+Vector2(182.,63.)

func _sector(at:Vector2)->int:
    var d:=at-_anchor
    if d.length()<36. or d.length()>164.:return -1
    return posmod(roundi(atan2(d.x,-d.y)/(PI*.5)),4)

func _input(e):
    if g.paused or g.phase!="flight" or g.hidden_ui or g.map_visible:
        _wheel=false
        _held=-99
        return
    var down:=false
    var up:=false
    var finger:=-1
    if e is InputEventScreenTouch:
        finger=e.index
        down=e.pressed
        up=not down
    elif e is InputEventScreenDrag:finger=e.index
    elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
        down=e.pressed
        up=not down
    elif not e is InputEventMouseMotion:return
    var point:Vector2=g.hud.get_global_transform_with_canvas().affine_inverse()*e.position
    if down and _held==-99:
        if not _wheel and not _switch.has_point(point):return
        _held=finger
        _pressed=-2 if not _wheel else -1
        _wheel=true
        g.sound.cue("click")
    if finger!=_held:return
    get_viewport().set_input_as_handled()
    if up:
        _held=-99
        var idx:=_sector(point)
        if _pressed==-2 and _switch.has_point(point):return
        _wheel=false
        if idx>=0 and not (e is InputEventScreenTouch and e.canceled):execute(idx)
    elif _pressed!=-2 or point.distance_to(_switch.get_center())>40.:_pressed=_sector(point)

func draw(h):
    if g.phase!="flight":return
    _layout(h)
    if not _wheel:
        h._plate(_switch,h.GOLD,true)
        h._text("Группа",_switch.get_center()+Vector2(0,-10),17,h.GOLD)
        h._text("%d%%"%roundi(score),_switch.get_center()+Vector2(0,12),15,h.WHITE)
    if _last_cast>0.:
        var center:Vector2=h._area.get_center()-Vector2(0,105.)
        h._plate(Rect2(center-Vector2(231.,21.),Vector2(462.,42.)))
        h._text(_caption,center,17,h.GOLD)
    if not _wheel:return
    var words:=["Сбор" if opened else "Разойтись","Ведущий" if lead<0 else "Я веду","Петля","Веер"]
    for i in 4:
        var dir:=Vector2.UP.rotated(i*PI*.5)
        var start:=float(i-1)*PI*.5-PI*.24
        var sector:=PackedVector2Array()
        for j in 17:sector.append(_anchor+Vector2.from_angle(start+j*.03*PI)*142.)
        for j in range(16,-1,-1):sector.append(_anchor+Vector2.from_angle(start+j*.03*PI)*36.)
        h.draw_colored_polygon(sector,Color("433024ef") if _pressed==i else Color("101b2af0"))
        h.draw_polyline(sector,h.GOLD if _pressed==i else h.EDGE,1.3,true)
        h._text(words[i],_anchor+dir*87.,16,h.GOLD if i==_pressed else h.WHITE)
    h.draw_circle(_anchor,29.,Color("101b2af0"))
    h._text("×",_anchor,25)
