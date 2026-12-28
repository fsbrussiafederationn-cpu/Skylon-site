extends Node3D
## A flying route, separate from the five sandbox maps. The number of
## metres is authoritative, local 3D coordinates rebase every 10 km.
const Liner=preload("res://missions/airbridge/liner.gd")
const Land=preload("res://missions/airbridge/land.gd")
const Deck=preload("res://lobby/deck.gd")
const DISTANCE:=500000.
const SPEED:=225.
const STEP:=10000.
const LIMIT:=3000.
const GRACE:=30.
const STATION:=Vector3(-47.,-7.,137.)
const SKY:=Color("8cdfff")
var g
var liner=Liner.new()
var land=Land.new()
var metres:=0.
var origin:=0.
var distance:=0.
var lost:=0.
var following:=false
var phase:="Вылет"
var _last_leg:=0
var _warmth:=0.
var _autothrottle:=0.
var _start_time:=0.
var _saved_step:=0
var _designation:=""
var _clock:=0.

func setup(game,continuing:bool):
    g=game
    name="LongHaul"
    # Retain environment, materials and sun control for the normal weather
    # subsystem without processing/drawing a local valley below this route.
    for node in g.world.get_children():
        if node==self or node==g.player or node==g.camera or node.name in ["Day","Sun","Clouds"]:continue
        if node is Node3D:
            node.hide()
            node.process_mode=Node.PROCESS_MODE_DISABLED
    add_child(land)
    land.configure(g.region,g.effective_quality)
    g.ground_map.route_surface=terrain_height
    add_child(liner)
    if continuing:
        metres=g.escort_save.metres
        _start_time=g.escort_save.get("seconds",metres/SPEED)
    origin=floorf(metres/STEP)*STEP
    _saved_step=floori(metres/STEP)
    _last_leg=floori(metres/100000.)
    land.stream(metres,origin)
    _place()
    var p=g.player
    p.air_start(g.kind,station(),0.)
    g.throttle=.55 if g.kind==0 else .30
    p.engine=g.throttle
    p.velocity=track()*SPEED
    p.speed=p.velocity.length()
    p.basis=Basis.looking_at(p.velocity.normalized(),Vector3.UP)
    p.heading=fposmod(atan2(-p.basis.z.x,p.basis.z.z),TAU)
    p.pitch=asin(-p.basis.z.y)
    g.gear_down=false
    g.last_air=true
    g.phase="flight"
    g.altitude=p.position.y-floor_at(p.position)
    distance=liner.position.distance_to(p.position)
    g.cam_frame=p.basis.get_rotation_quaternion()
    _designation=Deck.ROUTES[g.region][1]
    g._say("Продолжаем маршрут до "+_designation if continuing else "Держись в пределах 3 км от Boeing")
    g.hud.draw.connect(_hud)
    print("[Airbridge] ",Deck.ROUTES[g.region]," start ",metres," / ",DISTANCE)

func station()->Vector3:
    return liner.position+liner.basis*STATION

func _at(d:float)->Vector3:
    var h:=3190.+470.*smoothstep(5300.,23500.,d)
    h+=1340.*smoothstep(97000.,152000.,d)
    h-=2300.*smoothstep(401000.,482000.,d)
    h-=910.*smoothstep(482000.,DISTANCE,d)
    var lateral:=1800.*sin(d*TAU/125000.)+520.*sin(d*TAU/50000.)
    return Vector3(lateral,h,origin-d)

func track()->Vector3:
    return (_at(metres+75.)-_at(metres-75.))/150.

func _place():
    var v:=track()
    var next:=_at(metres+900.)-_at(metres)
    var turn:float=clampf((next.normalized().x-v.normalized().x)*49.,-.37,.37)
    liner.position=_at(metres)
    liner.basis=Basis.looking_at(v.normalized(),Vector3.UP)*Basis(Vector3.FORWARD,turn)
    phase="Набор" if v.y>.003 else "Снижение" if v.y<-.003 else "Маршрут"
    if metres>494000.:phase="Прибытие"

func terrain_height(x:float,z:float)->float:
    return land.height(x,origin-z)

func floor_at(p:Vector3)->float:
    return terrain_height(p.x,p.z)

func _shift():
    var next_origin:=floorf(metres/STEP)*STEP
    if next_origin==origin:return
    var delta:=Vector3.BACK*(next_origin-origin)
    origin=next_origin
    g.player.position+=delta
    g.camera.position+=delta
    g._drone+=delta
    liner.position+=delta
    if g.scenery:g.scenery.shift_origin(delta)
    for frame in g.recorder.ring:
        frame.pose.origin+=delta
        frame.view.origin+=delta
    land.stream(metres,origin)
    g.world.reset_physics_interpolation()

func toggle():
    var p=g.player
    if following:
        following=false
        g._say("Ручное управление")
        return
    if not p.airborne or p.stalled or p.speed<85. or p.basis.y.y<.45 or -p.basis.z.dot(track())<.4 or distance>2000.:
        g._say("Выровняй самолёт по курсу лайнера в пределах 2 км")
        return
    following=true
    _autothrottle=g.throttle
    g._say("Строй включён  ·  Стик вернёт управление")

# The optional station keeper has finite authority and no warp. A large
# displacement takes time to correct. Any pilot command disengages it.
func guide(dt:float,sc:Vector2,yaw:float,brake:bool)->bool:
    if not following:return false
    var p=g.player
    if sc.length()>.12 or absf(yaw)>.08 or brake or absf(g.throttle-_autothrottle)>.003 or not p.fuel_power:
        following=false
        g._say("Ручное управление")
        return false
    var error:Vector3=station()-p.position
    var desired:Vector3=track()*SPEED+(error*.23).limit_length(52.)
    var acceleration:Vector3=((desired-p.velocity)*1.3).limit_length(10.4)
    p.velocity+=acceleration*dt
    p.position+=p.velocity*dt
    p.speed=p.velocity.length()
    var roll:float=clampf(p.basis.x.dot(acceleration)*.067,-.55,.55)
    var turn:=Basis.looking_at(p.velocity.normalized(),Vector3.UP)*Basis(Vector3.FORWARD,roll)
    p.basis=p.basis.slerp(turn,1.-exp(-dt*2.7)).orthonormalized()
    p.pitch=asin(clampf(-p.basis.z.y,-1.,1.))
    p.heading=fposmod(atan2(-p.basis.z.x,p.basis.z.z),TAU)
    p.roll=atan2(-p.basis.x.y,p.basis.y.y)
    p._pitch_rate=0.
    p._roll_rate=0.
    p._yaw_rate=0.
    p._incidence=0.
    p.brushed=false
    var trim:=.55 if g.kind==0 else .32
    _autothrottle=lerpf(_autothrottle,clampf(trim+(p.speed-SPEED)*.004+acceleration.dot(track())*.04,.12,.95),1.-exp(-dt*1.6))
    g.throttle=_autothrottle
    p.engine=lerpf(p.engine,_autothrottle,1.-exp(-dt*2.65))
    if p.position.y<=floor_at(p.position):p.crashed=true
    return true

func can_retry()->bool:
    # A previous route may still be saved when a different one fails
    # before 10 km. Never resume the wrong pilot, aircraft or region.
    return _saved_step>0 and g.can_resume_leg() and g.escort_save.craft==g.vehicle_id() and g.escort_save.region==g.region

func checkpoint()->bool:
    var step:=floori(metres/STEP)
    if step==0 or step>=50 or distance>LIMIT or step<=_saved_step or not g.player.airborne or g.dynamics.fuel<=0.:return false
    var previous:Dictionary=g.escort_save
    g.escort_save={"version":1,"metres":step*STEP,"region":g.region,"weather":g.weather,
        "craft":g.vehicle_id(),"fuel":g.dynamics.fuel,"seconds":_start_time+g.clock}
    var err:Error=g.save_state()
    if err!=OK:
        g.escort_save=previous
        return false
    _saved_step=step
    return true

func advance(dt:float):
    if g.paused or g.phase=="end":return
    _clock+=dt
    land.prepare_ahead()
    metres=minf(DISTANCE,metres+dt*SPEED)
    _shift()
    _place()
    liner.blink(dt)
    var p=g.player
    distance=p.position.distance_to(liner.position)
    if distance<22.:
        g._finish("Опасное сближение с лайнером")
        return
    if distance>LIMIT:
        lost+=dt
        following=false
        if lost>=GRACE:
            g._finish("Лайнер вышел из зоны сопровождения")
            return
    else:
        lost=0.
    if floori(metres/STEP)>_saved_step and _clock>_warmth:
        checkpoint()
        _warmth=_clock+4.
    if metres>=DISTANCE:
        if distance<=LIMIT and p.airborne:
            g.escort_save={}
            g._finish("Boeing прибыл в город "+_designation,true)
        else:g._finish("Лайнер прибыл без сопровождения")
        return
    var n:=floori(metres/100000.)
    if n>_last_leg:
        _last_leg=n
        g._say("До города "+_designation+" осталось %d км"%(500-100*n))

func outcome()->String:
    return "Boeing 1383   /   %.1f из 500 км   /   %s"%[metres*.001,Deck.ROUTES[g.region][1]]

func _hud():
    var h=g.hud
    if not is_instance_valid(h) or g.escort!=self or g.starting or g.paused or not h.visible or g.phase!="flight" or not is_instance_valid(liner):return
    var area:Rect2=h._area
    var r:=Rect2(area.end.x-344.,area.position.y,192.,58.)
    var tone:Color=h.HOT if distance>LIMIT or distance<50. else SKY
    h._plate(r,tone)
    var c:=r.get_center()
    h._text("BOEING   /   1383",c-Vector2(0,12),14,tone)
    h._text(h._format_distance(distance)+"   ·   "+phase,c+Vector2(0,9),16,h.WHITE)
    if not h.looking:
        c=Vector2(area.get_center().x,area.end.y-110.)
        var label:="До города %s   ·   %.1f км"%[_designation,(DISTANCE-metres)*.001]
        if lost>0.:label="Вернись к лайнеру   ·   %d с"%ceili(GRACE-lost)
        elif distance<55.:label="Слишком близко"
        h._plate(Rect2(c-Vector2(197.,25.),Vector2(394.,50.)),tone)
        h._text(label,c-Vector2(0,4),17,tone if lost>0. else h.WHITE)
        h.draw_line(c+Vector2(-169.,14.),c+Vector2(169.,14.),h.EDGE,3.)
        h.draw_line(c+Vector2(-169.,14.),c+Vector2(-169.+338.*metres/DISTANCE,14.),tone,3.)
    var camera:Camera3D=g.camera
    var relative:Vector3=camera.to_local(liner.global_position)
    var in_front:=relative.z< -1.
    var zone:=Rect2(area.position+Vector2(250.,188.),area.size-Vector2(529.,340.))
    var pos:Vector2
    if in_front:pos=camera.unproject_position(liner.position)*h.size/Vector2(camera.get_viewport().size)
    else:pos=Vector2(zone.end.x+40. if relative.x>0 else zone.position.x-40.,zone.get_center().y)
    var at:=pos.clamp(zone.position,zone.end)
    if zone.has_point(pos) and in_front:
        if distance<450.:return
        at.y-=28.
        h._stroke(at-Vector2(8,3),at+Vector2(0,4),tone,2.)
        h._stroke(at+Vector2(0,4),at+Vector2(8,-3),tone,2.)
    else:
        var dir:Vector2=(pos-at).normalized()
        var x:=dir.orthogonal()
        h.draw_colored_polygon(PackedVector2Array([at+dir*11.,at-dir*7.+x*8.,at-dir*7.-x*8.]),tone)
    h._text("1383",at-Vector2(0,17),16,tone)
