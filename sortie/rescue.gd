extends Node3D
## A short solo sortie. The disabled aircraft is not a target, never borrows
## a hostile slot and stays on the same continuous path from join to rollout.
const Registry=preload("res://maps/registry.gd")
const Sections=preload("res://sortie/sections.gd")
const Aircraft=preload("res://planes/aircraft.gd")
const TRACK:=Color("8ee8db")
const MUTED:=Color("bbd0df")
const TIME_LIMIT:=720.
const CHOICES:=[0,2]
const FINAL:=5070.
const CROSS:=1210.
const HOME:=0
enum Stage { FIND,INSPECT,DECIDE,ESCORT,APPROACH,ROLL,LANDED,DONE }
var stage:=Stage.FIND
var g
var mate
var location:=Vector3.ZERO
var speed:=113.
var distance:=0.
var destination:=-1
var target:=Vector3.ZERO
var gate:=Vector3.ZERO
var clock:=0.
var link:=0.
var confidence:=0.
var gear:=0.
var heading:=0.
var bank:=0.
var _scan:=-1.
var _lost:=0.
var _settled:=0.
var _at:=0.
var _touchdown:=0.
var _route:=PackedVector3Array()
var _arc:=PackedFloat32Array()
var _node:=0
var _preset:=0.
var _station:=Vector3.ZERO
var _sign:=1.
var _gate_height:=0.
var _trail:CPUParticles3D
var _next:=0.
var _line:=""
var _sub:=""
var _clock_note:=""
var _title:=""
var _legend:=["",""]
var _lower:=["",""]
var _cause:=0
var _message:=""
var _say_time:=0.

func setup(game,friend):
    g=game
    name="BringThemHome"
    mate=friend
    mate.name="Борт 27"
    mate.set_flying(true)
    mate.set_wear(Vector4(.29,.64,.15,.44))
    mate.engine_out=1
    mate.aileron_hold=Vector2(-.21,2.)
    mate.show()
    var p=g.player
    # Keep a generous sector beyond either runway. Pick one launch point
    # for all aircraft, including the fast variable-geometry fighter.
    var origin:=Vector3(12470.,2840.,23730.)
    origin.y=maxf(origin.y,g._ground(origin)+1230.)
    var course:Vector3=(Vector3(5180.,origin.y,12330.)-origin).normalized()
    heading=atan2(course.x,-course.z)
    p.air_start(g.kind,origin,heading)
    p._profile=g.sortie.live.health.tuned
    p.stability_assist=g.assist and g.sortie.active.realism!=2
    p.speed=166.
    p.velocity=course*p.speed
    p.gear=0.
    p.flap=0.
    g.throttle=.47
    g.altitude=origin.y-g._ground(origin)
    g.cam_frame=p.basis.get_rotation_quaternion()
    g.gear_down=false
    g.last_air=true
    g.phase="flight"
    g._mechanisms(2.4,Vector2.ZERO,0.)
    mate.position=origin+course*1150.+p.basis.x*112.-Vector3.UP*18.
    mate.position.y=maxf(mate.position.y,g._ground(mate.position)+180.)
    mate.basis=Basis(Vector3.DOWN,heading)
    mate.reset_physics_interpolation()
    _station=mate.position
    var segments=g.sortie.live.sections
    segments.bind(mate,mate)
    segments.detach(mate,Sections.OUTER,course*speed)
    _smoke()
    distance=mate.position.distance_to(p.position)
    target=mate.position
    for i in CHOICES.size():
        var k:int=CHOICES[i]
        _legend[i]=_field_name(k)
        _lower[i]="ВПП %02d"%(k+1)
    _note("Ведомый теряет топливо. Найди борт 27.")
    _status()

func _smoke():
    _trail=CPUParticles3D.new()
    _trail.name="LightSmoke"
    _trail.local_coords=false
    _trail.amount=31
    _trail.lifetime=2.3
    _trail.preprocess=.2
    _trail.position=Vector3(-1.32,2.25,8.35)
    _trail.direction=Vector3.BACK
    _trail.initial_velocity_min=2.
    _trail.initial_velocity_max=9.
    _trail.gravity=Vector3(0.,2.8,0.)
    _trail.scale_amount_min=.65
    _trail.scale_amount_max=1.3
    var gradient:=Gradient.new()
    gradient.offsets=PackedFloat32Array([0.,.16,1.])
    gradient.colors=PackedColorArray([Color(.13,.14,.17,.89),Color(.29,.31,.34,.68),Color(.74,.8,.86,0.)])
    _trail.color_ramp=gradient
    var curve:=Curve.new()
    curve.add_point(Vector2(0.,.13))
    curve.add_point(Vector2(1.,1.))
    _trail.scale_amount_curve=curve
    var geo:=SphereMesh.new()
    geo.radial_segments=7
    geo.rings=3
    geo.radius=6.6
    geo.height=13.2
    var mat:=StandardMaterial3D.new()
    mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.vertex_color_use_as_albedo=true
    mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    geo.material=mat
    _trail.mesh=geo
    _trail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    mate.add_child(_trail)

func _note(text:String):
    var book=g.sortie.live.logbook
    _cause=book.add(text,book.RESCUE,0 if _cause==0 else -1,Vector3(-6.,2.34,3.),-2,_cause)
    _message=text
    _say_time=3.
    _next=0.

func _center(i:int)->Vector3:
    var point:Vector2=Vector2.ZERO if i==0 else Registry.EXTRA[i-1]
    return Vector3(point.x,.12,point.y)

func _field_name(i:int)->String:
    return "Основная база" if i==HOME else Registry.FIELDS[g.region][i-1]

func _slope(at:Vector3,s:float)->float:
    var value:=.079
    for i in range(1500,5071,105):
        var point:=at+Vector3.BACK*i*s
        value=maxf(value,(g._ground(point)+minf(92.,(i-1400)*.079))/(i-CROSS))
    return value

func choose(i:int):
    if stage!=Stage.DECIDE or i<0 or i>=CHOICES.size():return
    destination=CHOICES[i]
    location=_center(destination)
    _title=_field_name(destination)+"   /   ВПП %02d"%(destination+1)
    # Choose the less obstructed side of the strip. Prefer the side
    # matching the formation's current direction for similar approaches.
    var a:=_slope(location,1.)
    var b:=_slope(location,-1.)
    _sign=1. if a<=b+.064 else -1.
    _gate_height=clampf((a if _sign>0. else b)*(FINAL-CROSS),390.,1900.)
    gate=location+Vector3(0.,_gate_height,_sign*FINAL)
    target=gate
    g.score=2
    stage=Stage.ESCORT
    _note("Веди к точке захода. Держи ведомого рядом.")
    if destination==0:g.sortie.live.support.reserve(true)
    g.sound.cue("chime",.32)

func _join(dt:float):
    var p=g.player
    var pos:Vector3=mate.position
    var desired:=_station
    var desired_speed:=113.
    if stage==Stage.FIND or stage==Stage.INSPECT:
        if stage==Stage.FIND and distance<730.:
            stage=Stage.INSPECT
            _note("Осмотри левое крыло · ближе 360 м")
        if clock<27. or (distance<640. and clock<35.):
            desired=pos-mate.basis.z*640.
            desired.y=_station.y
        else:
            var delta:=pos-_station
            var across:=Vector3(delta.z,0.,-delta.x).normalized()
            desired=_station+delta.normalized()*1390.+across*945.
        if distance<360. and p.airborne and p.velocity.normalized().dot(-mate.basis.z)>.17:
            _scan-=dt
            if _scan<=0.:
                _scan=.2
                link=1. if g.clear_view(p.position+Vector3.UP*2.,pos+Vector3.UP*2.) else 0.
            confidence=minf(1.,confidence+dt*link*.61)
        else:
            link=0.
            confidence=maxf(0.,confidence-dt*.24)
        if confidence>=1.:
            stage=Stage.DECIDE
            g.score=1
            _note("Слева нет законцовки. Выбери полосу для пары.")
            g.sound.cue("chime",.36)
    else:
        var d:Vector3=-p.basis.z
        d.y=0.
        d=d.normalized()
        var right:=Vector3(-d.z,0.,d.x)
        var slot:Vector3=p.position+right*103.+d*49.+Vector3.UP*8.
        var sep:=pos.distance_to(slot)
        desired=slot+d*clampf(460.-sep*.58,16.,460.)
        desired_speed=clampf(p.speed+(slot-pos).dot(d)*.39+clampf(sep-220.,0.,800.)*.19,91.,229.)
        if not p.airborne or distance>3800.:
            desired=gate if stage==Stage.ESCORT else _station
            desired_speed=121.
            if pos.distance_to(desired)<1420.:
                desired=pos+mate.basis.x*190.
    var to:=desired-pos
    var error:=angle_difference(heading,atan2(to.x,-to.z))
    var turn:=clampf(error*1.83,-.325,.325)
    heading+=turn*dt
    speed=move_toward(speed,desired_speed,dt*15.3)
    var direction:=Vector3(sin(heading),0.,-cos(heading))
    var ahead:=pos+direction*speed*dt
    var terrain:float=g._ground(ahead+direction*speed*2.7)+126.
    var vertical:=clampf((maxf(desired.y,terrain)-pos.y)*.71,-72.,69.)
    ahead.y=maxf(pos.y+vertical*dt,g._ground(ahead)+55.)
    bank=lerpf(bank,-turn*2.12+.043*sin(clock*1.85),1.-exp(-dt*2.85))
    mate.position=ahead
    mate.basis=Basis(Vector3.DOWN,heading)*Basis(Vector3.RIGHT,atan2(vertical,speed))*Basis(Vector3.BACK,bank)
    if stage<Stage.ESCORT:target=mate.position
    if stage>=Stage.DECIDE:
        _lost=maxf(0.,_lost+(dt if distance>5600. else -dt*3.))
        if _lost>58.:
            _finish(false,"Пара потеряла контакт")
            return
    if stage==Stage.ESCORT:
        var prox:Vector3=p.position-gate
        if Vector2(prox.x,prox.z).length()<=1840. and absf(prox.y)<960. and distance<1650. and p.airborne:
            _begin_final()

func _begin_final():
    stage=Stage.APPROACH
    g.score=3
    _note("Ведомый на заходе. Садись за ним.")
    target=location
    _arc.clear()
    _route.clear()
    _node=1
    _at=0.
    var start:Vector3=mate.position
    var dest:=location+Vector3(-10.,.02,_sign*CROSS)
    var run:=maxf(980.,start.distance_to(dest))
    var control_a:Vector3=start-mate.basis.z*minf(970.,run*.21)
    var control_b:=dest+Vector3(0.,0.,_sign*minf(run*.62,2540.))
    for i in 83:
        var t:=float(i)/82.
        var v:=start.bezier_interpolate(control_a,control_b,dest,t)
        # Sample only once. Project the glide above hills, then smooth
        # their profile backwards so a later hill cannot cause a jump.
        var clearance:=smoothstep(.0,.68,1.-t)
        if i>0 and i<82:v.y=maxf(v.y,g._ground(v)+85.*clearance)
        _route.append(v)
    for i in range(81,0,-1):
        var next:=_route[i+1]
        _route[i].y=maxf(_route[i].y,next.y-.145*next.distance_to(_route[i]))
    for i in range(1,82):
        _route[i].y=maxf(_route[i].y,_route[i-1].y-.36*_route[i-1].distance_to(_route[i]))
    # Smooth any kinks above the protected runway threshold.
    for k in 4:
        for i in range(1,82):
            _route[i].y=maxf(_route[i].y,(_route[i-1].y+_route[i+1].y)*.5)
    _route[0]=start
    _arc.append(0.)
    for i in range(1,_route.size()):
        _arc.append(_arc[i-1]+_route[i].distance_to(_route[i-1]))
    _touchdown=_arc[-1]
    _preset=mate.rotation.z
    if destination==HOME:g.sortie.live.support.reserve(true)
    g.sound.cue("chime",.28)

func _final(dt:float):
    speed=move_toward(speed,69.,22.*dt)
    gear=move_toward(gear,1.,dt/3.1)
    _at=minf(_touchdown,_at+speed*dt)
    while _node+1<_arc.size() and _arc[_node]<_at:_node+=1
    var a:=_route[_node-1]
    var b:=_route[_node]
    var w:=(_at-_arc[_node-1])/maxf(.001,_arc[_node]-_arc[_node-1])
    mate.position=a.lerp(b,w)
    var aim:=(b-a).normalized()
    var wanted:=Basis.looking_at(aim,Vector3.UP)
    var levelling:=smoothstep(.0,.21,_at/_touchdown)
    wanted=wanted*Basis(Vector3.BACK,_preset*(1.-levelling))
    mate.basis=mate.basis.slerp(wanted,1.-exp(-dt*3.6)).orthonormalized()
    if _at>=_touchdown:
        stage=Stage.ROLL
        _note("Ведомый коснулся полосы")
        _trail.emitting=false

func _roll(dt:float):
    speed=move_toward(speed,0.,dt*1.88)
    mate.position.z-=_sign*speed*dt
    var u:=1.-smoothstep(9.,27.,speed)
    mate.position.x=location.x-10.-u*11.
    mate.basis=mate.basis.slerp(Basis(Vector3.UP,0. if _sign>0. else PI),minf(1.,dt*4.)).orthonormalized()
    if speed<=.01:
        stage=Stage.LANDED
        g.score=4
        _note("Ведомый остановился · жду тебя на полосе")

func _finish(win:bool,text:String):
    if stage==Stage.DONE:return
    var s=g.sortie.live.scenario
    stage=Stage.DONE
    s.finished=true
    if win:
        g.score=5
        g.sortie.live.logbook.paired=true
    _note(text)
    g._finish(text,win)

func settled()->bool:
    var p=g.player
    return destination>=0 and not p.airborne and p.strip_index(p.position)==destination and p.speed<2. and g.throttle<.12 and not p.crashed

func tick(dt:float):
    if stage==Stage.DONE:return
    clock+=dt
    _say_time=maxf(0.,_say_time-dt)
    distance=mate.position.distance_to(g.player.position)
    if stage<Stage.ROLL and clock>=TIME_LIMIT:
        _finish(false,"У ведомого закончилось топливо")
        return
    var before:=stage
    if stage<=Stage.ESCORT:_join(dt)
    elif stage==Stage.APPROACH:_final(dt)
    elif stage==Stage.ROLL:_roll(dt)
    elif stage==Stage.LANDED:
        _settled=_settled+dt if settled() else 0.
        if _settled>1.5:
            _finish(true,"Оба самолёта на полосе")
            return
    if stage==Stage.DONE:return
    if stage!=Stage.LANDED:
        mate.controls(Vector2(.03,-.01),0.,gear*.92,gear)
        mate.wheel_step(dt,speed,stage<Stage.ROLL,gear)
        mate.animate(dt,.41 if stage<Stage.ROLL else 0.)
    _next-=dt
    if _next<=0. or stage!=before:
        _next=.18
        _status()


func _status():
    var p=g.player
    var d:Vector3=target-p.position
    var course:=posmod(roundi(rad_to_deg(atan2(d.x,-d.z))),360)
    _clock_note="%02d:%02d"%[int((TIME_LIMIT-clock)/60.),int(TIME_LIMIT-clock)%60] if stage<Stage.ROLL else ""
    if stage<=Stage.INSPECT:
        _line="Сблизься с бортом 27" if stage==Stage.FIND else "Осмотр  ·  %d%%"%roundi(confidence*100.)
        _sub="Курс %03d°    %d м   ·   высота %d м"%[course,roundi(distance),roundi(mate.position.y)]
    elif stage==Stage.DECIDE:
        _line="Потеря левой законцовки   /   Выбери ВПП"
        _sub="Ведомый идёт за тобой"
        for i in CHOICES.size():
            var center:=_center(CHOICES[i])
            _lower[i]="ВПП %02d   /   %.1f км"%[CHOICES[i]+1,center.distance_to(p.position)*.001]
    elif stage==Stage.ESCORT:
        _line="Жди ведомого   ·   %.1f км"%(distance*.001) if distance>1650. else "Точка захода   /   "+_title
        if _lost>1.:_line="Ведомый отстал. Вернись за %d с"%maxi(0,ceili(58.-_lost))
        _sub="%03d°    %.1f км   ·   снижайся до %d м"%[course,d.length()*.001,roundi(gate.y)] if p.position.y>gate.y else "%03d°    %.1f км   ·   высота %d м"%[course,d.length()*.001,roundi(gate.y)]
    else:
        _line=_title+"   ·   %03d°"%course
        _sub="На заходе   /   %.1f км до полосы"%(d.length()*.001) if stage==Stage.APPROACH else "Ведомый на пробеге" if stage==Stage.ROLL else "Ведомый сел. Садись на ту же полосу."
        if not p.airborne:_sub=hint()
    if _say_time>0. and stage!=Stage.DECIDE:_line=_message

func hint()->String:
    if destination<0:return "Взлети и найди ведомого"
    if g.player.strip_index(g.player.position)!=destination:return "Другая полоса. Нужна "+_title
    if not settled():return "Убери тягу и зажми «Тормоз»"
    return "Оба на полосе" if stage==Stage.LANDED else "Ждём ведомого"

func choice(h,i:int)->Rect2:
    var factor:=clampf(minf(h.size.x/1150.,h.size.y/550.),.78,1.19)
    return Rect2(h.size*.5+Vector2(-201. if i==0 else 6.,72.)*factor,Vector2(195.,65.)*factor)

func hit(h,q:Vector2)->String:
    if stage==Stage.DECIDE and h.game.condition.expanded<=0.:
        for i in CHOICES.size():
            if choice(h,i).has_point(q):return "rescue/"+str(i)
    return ""

func paint(h):
    if stage==Stage.DONE or g.condition.expanded>0.:return
    var mid:Vector2=h.size*.5
    var f:=clampf(minf(h.size.x/1150.,h.size.y/550.),.78,1.19)
    var choose_strip:=stage==Stage.DECIDE
    var c:=mid+Vector2(0.,-134. if choose_strip else 110.)*f
    if stage>=Stage.INSPECT and stage!=Stage.DECIDE and not g.sortie.live.eyes.strict:
        var marker:Vector3=mate.position
        if g.camera.to_local(marker).z<-.5:
            var pos:Vector2=g.camera.unproject_position(marker)/Vector2(g.camera.get_viewport().size)*h.size
            if Rect2(Vector2(50,90),h.size-Vector2(100,190)).has_point(pos):
                h.draw_line(pos+Vector2(-12,-19),pos+Vector2(0,-13),TRACK,2.1,true)
                h.draw_line(pos+Vector2(12,-19),pos+Vector2(0,-13),TRACK,2.1,true)
    if stage!=Stage.DECIDE and not g.sortie.live.eyes.strict and g.camera.to_local(target).z<-.5:
        var pos:Vector2=g.camera.unproject_position(target)/Vector2(g.camera.get_viewport().size)*h.size
        if Rect2(Vector2(50,90),h.size-Vector2(100,195)).has_point(pos) and (stage!=Stage.INSPECT or distance>160.):
            h.draw_arc(pos,18.,0.,TAU,32,h.GOLD,1.6,true)
            h.draw_circle(pos,2.2,h.GOLD)
    var box:=Rect2(c-Vector2(219.,28.)*f,Vector2(438.,56.)*f)
    h.draw_rect(box,Color("08151fe8"))
    h.draw_line(box.position,Vector2(box.position.x,box.end.y),TRACK,2.4)
    var w:=box.size.x-22.*f
    var drift:=Vector2.ZERO
    if not _clock_note.is_empty():
        w-=58.*f
        drift.x-=27.*f
        h._text(_clock_note,box.end-Vector2(35.,27.)*f,roundi(15.*f),h.HOT if TIME_LIMIT-clock<90. else h.GOLD)
    h._caption(_line,c+drift-Vector2(0.,10.)*f,16.*f,TRACK,w)
    h._caption(_sub,c+drift+Vector2(0.,11.)*f,15.*f,MUTED,w)
    if choose_strip:
        for i in CHOICES.size():
            var zone:=choice(h,i)
            h._plate(zone,h.GOLD)
            h._caption(_legend[i],zone.get_center()-Vector2(0.,10.)*f,17.*f,h.WHITE,zone.size.x-8.)
            h._caption(_lower[i],zone.get_center()+Vector2(0.,12.)*f,14.*f,h.GOLD,zone.size.x-8.)
