extends Node3D
## Ambient air traffic for Alpine Valley. All distances in scene metres.
## Call tick() from the same clock as the player's physics.
const Spars=preload("res://sortie/spars.gd")
const Stock=preload("res://systems/stock.gd")
const Civil=preload("res://traffic/civil.gd")
# Per-sortie assignment. Profiles are independent of aircraft models.
const CALLS:=["Ветер","Беркут","Тополь","Янтарь","Рысь","Вега","Парус","Кварц","Сапсан","Мираж","Сириус","Волна","Лотос","Феникс","Рубеж","Каскад","Ладога","Бриз","Сполох","Стриж"]
enum Role { TOUR, SURVEY, SHOW, ORBIT, TRANSIT }
const DUTIES:=["Облёт","Съёмка","Пилотаж","Круг","Перелёт"]
const WEATHER:=[0.,.04,.07,.18,.55,.09,.38,.72,.47,.12]
const GRID := 4
const SECTOR := preload("res://maps/registry.gd").WIDTH/GRID
const LOCAL := GRID*GRID
const COUNT := LOCAL+4
const THINK_FRAMES := 6
const Fall=preload("res://flight/airframe_fall.gd")
const BASE_SPEED := [182., 207., 51.]
const YAW_LIMIT := [.305, .365, .33]
const LIMIT := 28650.
const EDGE := 28250.

class Pilot:
    var node: Node3D
    var stock=Stock.new()
    var wing
    var down:=-1.
    var fall=Fall.new()
    var spar:=Spars.new()
    var last_hit:=0
    var patrol=preload("res://systems/patrol.gd").new()
    var chasing:=false
    var trail_point:=Vector3.ZERO
    var series:=0
    var break_left:=0.
    var kind := 0
    var speed := 0.
    var yaw := 0.
    var pitch := 0.
    var bank := 0.
    var climb := 0.
    var rate := 0.
    var pace := 0.
    var leg := 0
    var center := Vector3.ZERO
    var goal := Vector3.ZERO
    var course := Vector3.FORWARD
    var deadline := 0.
    var margin := 300.
    var returning := false
    var style:=0
    var skill:=0.
    var hand:=1.
    var cruise:=1.
    var start_lead:=0.
    var reserve:=0.
    var tour_leg:=-1
    var arrival:=0.
    var figure:=0
    var show_at:=0.
    var show_since:=-1.
    var storm_exposure:=0.
    var away:=false
    var trip:=0
    var complete_count:=0
    var recover_until:=0.
    var home:=Vector3.ZERO
    var route_side:=1.
    var comfort:=0.

var civil
var _g
var priority:=false
var _cloud:=0.
var _weather:=0
var _styles:=false
var _crossings:=0
var _player_yield:=0
var _homes:=[Vector3.ZERO]
var bots: Array[Node3D] = []
var _pilots: Array[Pilot] = []
var _terrain: Node
var _eye := Vector3.ZERO
var _motion := Vector3.ZERO
var _clock := 0.
var _frame := 0
var _rng := RandomNumberGenerator.new()

func setup(terrain: Node, make_model: Callable, run_seed: int = -1, expanded:=false) -> void:
    if is_instance_valid(civil):civil.free()
    _g=null
    _styles=false
    _cloud=0.
    _weather=0
    _homes=[Vector3.ZERO]
    for old in bots:
        old.free()
    bots.clear()
    _pilots.clear()
    _clock = 0.
    _frame = 0
    _terrain = terrain
    _eye = Vector3.ZERO
    _motion = Vector3.ZERO
    if run_seed < 0: _rng.randomize()
    else: _rng.seed = run_seed
    # Vary the aircraft mix in every sector, keeping faster types on long routes.
    var usage:=[0,0,0]
    var kinds := [0,1,0,1,0,2,2,2,2,1,0,1,1,0,2,2]
    for i in COUNT:
        var p := Pilot.new()
        if i < LOCAL:
            p.kind = kinds.pop_at(_rng.randi_range(0,kinds.size()-1))
            p.center = Vector3((i%GRID)-1.5, 0., floori(i/float(GRID))-1.5)*SECTOR
        else:
            p.kind = (i-LOCAL)%2
        p.node = Node3D.new()
        p.node.name = "Traffic_%02d" % (i+1)
        p.node.set_meta("kind",p.kind)
        p.node.set_meta("team",1)
        usage[p.kind]+=1
        var model_id:=p.kind+11 if expanded and p.kind<2 and usage[p.kind]%2==0 else p.kind
        p.node.set_meta("vehicle_id",model_id)
        var model:Node3D=make_model.call(model_id)
        p.node.add_child(model)
        if expanded and model.has_method("show_slots"):
            model.show_slots(true)
            p.wing=model.wing
        add_child(p.node)
        bots.append(p.node)
        _pilots.append(p)
        p.margin = _rng.randf_range(330.,575.)
        _place(i,false)
    for i in COUNT: _think(i)

func callsign(plane:Node3D)->String:
    if not is_instance_valid(plane):return ""
    return plane.get_meta("callsign","")

func configure(g):
    _g=g
    _styles=true
    _weather=clampi(g.weather,0,9)
    _cloud=WEATHER[_weather]
    _homes=[Vector3.ZERO]
    if g.region_world!=null:
        for pt:Vector2 in g.region_world.strips:
            if pt.length()>1500.:_homes.append(Vector3(pt.x,0.,pt.y))
    var available:=CALLS.duplicate()
    for i in _pilots.size():
        var p:=_pilots[i]
        p.style=(i+floori(i/4.))%4 if i<LOCAL else Role.TRANSIT
        p.skill=_rng.randf_range(.15,1.)
        p.hand=1. if _rng.randi()%2==0 else -1.
        p.route_side=p.hand
        p.cruise=_rng.randf_range(.90,1.04)
        p.start_lead=_rng.randf_range(70.,190.)
        p.reserve=(1.-p.skill)*185.
        p.comfort=lerpf(1.35,.8,p.skill)
        p.node.set_meta("callsign",available.pop_at(_rng.randi_range(0,available.size()-1)))
        p.node.set_meta("duty",DUTIES[p.style])
        p.node.set_meta("skill",p.skill)
        p.home=_homes[i%_homes.size()]
        p.arrival=_clock+_rng.randf_range(45.,185.)
        p.deadline=0.
        p.show_at=_clock+_rng.randf_range(4.,25.)
        _think(i)
    if is_instance_valid(civil):civil.free()
    civil=Civil.new()
    add_child(civil)
    civil.setup(g)

func _floor_at(pos: Vector3) -> float:
    return maxf(0.,_terrain.ground_height(pos.x,pos.z))

func _destination(v: Vector3) -> Vector3:
    v.x = clampf(v.x,-EDGE,EDGE)
    v.z = clampf(v.z,-EDGE,EDGE)
    v.y = _floor_at(v) + _rng.randf_range(660.,1620.)
    return v

func _gate(edge: int, width: float) -> Vector3:
    # Each cross-country pilot enters from a different edge of the square.
    return Vector3(_rng.randf_range(-width,width),0.,-EDGE).rotated(Vector3.UP,edge*PI*.5)

func _spawn(i: int, replacing: bool) -> Vector3:
    var p := _pilots[i]
    var best := Vector3.ZERO
    var clearance := -1.
    for attempt in 24:
        var v: Vector3
        if i < LOCAL:
            v = p.center + Vector3(_rng.randf_range(-4760.,4760.),0.,_rng.randf_range(-4760.,4760.))
        else:
            v = _gate(i-LOCAL,18400.)
        # Keep a generous gap on replacement and avoid the previous spot.
        var gap := v.distance_squared_to(Vector3(_eye.x,0.,_eye.z)) if replacing else INF
        for other in bots:
            if other==p.node and not replacing: continue
            var q := other.position
            gap = minf(gap, v.distance_squared_to(Vector3(q.x,0.,q.z)))
        if gap>clearance:
            clearance=gap
            best=v
        if gap>=(2800.*2800. if replacing else 2200.*2200.): break
    return _destination(best)

func retire(index:int)->bool:
    if index<0 or index>=_pilots.size():return false
    var p:=_pilots[index]
    if p.down>=0.:return false
    p.down=0.
    p.fall.start(p.node,p.course*p.speed,p.hand,p.node.get_meta("vehicle_id",p.kind))
    p.chasing=false
    p.series=0
    p.node.set_meta("round_hp",0)
    p.node.set_meta("round_health",0)
    return true

func has_hot_wreck()->bool:
    for p in _pilots:
        if p.down>=0. and (not p.fall.grounded or p.fall.rest<Fall.FIRE_TIME):return true
    return false

func _wreck_ground(at:Vector3)->float:
    return _g._ground(at) if _g and _g.has_method("_ground") else _floor_at(at)

func _tumble(i:int,dt:float):
    var p:=_pilots[i]
    p.down+=dt
    if p.fall.step(p.node,dt,_wreck_ground):
        if _g and is_instance_valid(_g.get("air_effects")):
            _g.air_effects.impact(p.fall.contact,i)
    # Keep wrecks on the ground while they are being inspected. The pool
    # is bounded by the aircraft count; a far, cold wreck can be recycled.
    if p.fall.rest>=Fall.FIRE_TIME and p.node.position.distance_squared_to(_eye)>1900.*1900.:
        respawn(i)

func respawn(index: int) -> void:
    if index<0 or index>=bots.size(): return
    _place(index,true)
    bots[index].visible=true
    bots[index].reset_physics_interpolation()
    _think(index)

func _place(i: int, replacing: bool) -> void:
    var p := _pilots[i]
    p.down=-1.
    p.fall.reset()
    p.chasing=false
    p.series=0
    p.break_left=0.
    p.node.set_meta("round_hp",3)
    p.node.set_meta("round_health",100)
    p.node.set_meta("life",int(p.node.get_meta("life",0))+1)
    p.patrol.reset(p.node)
    restore_airframe(p)
    p.stock.configure(p.node.get_meta("vehicle_id",p.kind))
    if p.wing:p.wing.reset()
    p.show_since=-1.
    p.away=false
    p.recover_until=0.
    p.tour_leg=-1
    p.deadline = 0.
    p.returning = false
    p.pitch = 0.
    p.bank = 0.
    p.speed = BASE_SPEED[p.kind]
    p.node.position = _spawn(i,replacing)
    p.leg = i-LOCAL
    _waypoint(i)
    var d := p.goal-p.node.position
    p.yaw = atan2(d.x,-d.z)
    p.course = Vector3(sin(p.yaw),0.,-cos(p.yaw))
    p.node.rotation=Vector3(0,-p.yaw,0)

func restore_airframe(p:Pilot):
    p.spar.reset(p.node.get_meta("vehicle_id",p.kind))
    p.last_hit=0
    if _g and _g.get("sortie") and _g.sortie.live:_g.sortie.live.sections.restore(p.node)

func strike(actor:Node3D,where:Vector3,strong:=false):
    var i:=int(actor.get_meta("air_index",-1))
    if i<0 or i>=_pilots.size() or not _g or not _g.get("sortie") or not _g.sortie.live:return
    var p:=_pilots[i]
    var f:=p.spar
    var at:=actor.to_local(where)
    var zone:=f.classify(at)
    var logbook=_g.sortie.live.logbook
    p.last_hit=logbook.add(callsign(actor)+" · "+Spars.LABELS[zone],logbook.HIT,zone,at,i)
    var free:=f.jam
    f.mark(zone,102. if strong else 37.,at,p.bank,Vector2.ZERO)
    if f.jam!=free:logbook.add(callsign(actor)+" · "+f.diagnosis(),logbook.SYSTEM,zone,at,i,p.last_hit)
    if zone in [Spars.DISH,Spars.RADIO,Spars.BUS] and f.wear[zone]>=64.:p.patrol.broken=true
    _shed(p,i)

func _shed(p:Pilot,i:int):
    var f:=p.spar
    var part:=f.pending()
    while part:
        var ops=_g.sortie.live
        f.sever(part)
        ops.sections.detach(p.node,part,p.course*p.speed)
        var zone:=Spars.FIN if part==Spars.Sections.TAIL else part-1
        ops.logbook.add(callsign(p.node)+" · "+f.diagnosis(),ops.logbook.LOSS,zone,f.last_local,i,p.last_hit)
        p.patrol.broken=true
        p.patrol._refresh=0.
        part=f.pending()
    if f.bend_mask() or p.node.get_meta("bent",0):
        _g.sortie.live.sections.bend(p.node,f.bend_mask())

func _waypoint(i: int) -> void:
    var p := _pilots[i]
    var pos := p.node.position
    var flat := p.goal-pos
    flat.y = 0.
    var lead:=740.
    if _styles:
        lead=clampf(p.speed*(3.25+1.35*(1.-p.skill)) + p.start_lead,410.,1150.)
        # If a headwind pushes the aircraft past a turn, skip chasing the
        # marker in circles and resume the next leg.
        if _clock<p.deadline and flat.length()<lead*1.6 and flat.dot(p.course)<0.:lead*=1.6
    var divert:=_styles and p.style==Role.TRANSIT and not p.away and _clock>p.arrival and _cloud<.5
    if not divert and _clock<p.deadline and flat.length_squared()>lead*lead:return
    if _styles:
        p.tour_leg+=1
        if p.away:
            p.away=false
            p.trip+=1
            p.arrival=_clock+_rng.randf_range(145.,270.)
            p.home=_homes[(p.trip+i)%_homes.size()]
        elif divert:
            p.away=true
            p.goal=p.home+Vector3(p.hand*440.,_floor_at(p.home)+900.+(i-LOCAL)*215.,0.)
            p.deadline=_clock+pos.distance_to(p.goal)/p.speed+22.
            return
        if p.style in [Role.SURVEY,Role.ORBIT]:
            var n:=p.tour_leg
            var point:=p.center
            if p.style==Role.SURVEY:
                # Lawn-mower route. Cross-lanes alternate directions.
                var stripe:float=[-2280.,-680.,780.,2280.,780.,-680.][int(n/2.)%6]
                point+=Vector3(stripe*p.hand,0.,2900.*(1. if n%4 in [0,3] else -1.))
                p.goal=_destination(point)
                p.goal.y=_floor_at(point)+980.+p.reserve
            else:
                var bearing:float=i*.6+p.hand*TAU*(n%7)/7.
                point+=Vector3(sin(bearing)*2580.,0.,cos(bearing)*2580.)
                p.goal=_destination(point)
                p.goal.y=maxf(_floor_at(point)+780.,_floor_at(p.center)+1240.)
            p.deadline=_clock+pos.distance_to(p.goal)/p.speed+19.
            return
    if i < LOCAL:
        # Pick a distant point within this pilot's sector. The turns are free to
        # cross its edge. No position snapping or steering back toward the base.
        var best := p.center
        var distance := 0.
        for attempt in 8:
            var a := _rng.randf_range(0.,TAU)
            var v := p.center + Vector3(sin(a),0.,cos(a))*_rng.randf_range(4680.,7260.)
            var d := Vector2(v.x-pos.x,v.z-pos.z).length_squared()
            if d>distance:
                distance=d
                best=v
            if distance>8600.*8600.: break
        p.goal=_destination(best)
    else:
        p.leg=(p.leg+2)%4
        p.goal=_destination(_gate(p.leg,22200.))
    p.deadline=_clock+pos.distance_to(p.goal)/p.speed+17.

func _separate(p: Pilot, direction: Vector3, pos: Vector3, v: Vector3, radius: float) -> Vector3:
    var diff := p.node.position-pos
    if diff.length_squared()>1550.*1550.:return direction
    var rel := p.course*p.speed-v
    var t := clampf(-diff.dot(rel)/maxf(1.,rel.length_squared()),0.,2.8)
    var closest := diff+rel*t
    var dist := closest.length()
    if dist>=radius:return direction
    var right := p.course.cross(Vector3.UP)
    var sign_side := 1. if closest.dot(right)>=0 else -1.
    var push := (1.-dist/radius)
    var lift := 1. if closest.y>=0. else -1.
    if _styles:
        # Passing aircraft interrupt the show. The pilot has time to
        # recover before resuming the interrupted display.
        p.recover_until=_clock+2.6
        _crossings+=1
        if _eye==pos:_player_yield+=1
        if absf(closest.y)<16. and absf(closest.dot(right))<48.:
            sign_side=1.
    p.climb+=push*lift*.5
    return direction+right*sign_side*push*2.15

func _think(i: int) -> void:
    var p := _pilots[i]
    var pos := p.node.position
    _waypoint(i)
    var dest := p.goal
    var pace: float = BASE_SPEED[p.kind]*(1.+.094*sin(_clock*.18+i))
    var margin:=p.margin
    if _styles:
        var agility:float=lerpf(.88,1.03,p.skill)
        var style_speed:float=[.93,.89,1.,.96,1.03][p.style]
        pace*=p.cruise*agility*style_speed*(1.-_cloud*.22)
        margin+=p.reserve+_cloud*330.
        if _weather==4:margin+=130.
        dest.y+=_cloud*680.+p.reserve
        if p.style==Role.SHOW:dest.y+=280.
        if p.away:pace*=.84
        if _weather==7:
            # Give the moving rain pillar a wide berth, with hysteresis
            # to avoid flipping the chosen bypass side during the turn.
            var cell:=Vector3(sin(_clock*.012)*5100.,0.,cos(_clock*.018)*8800.)
            var junction:=Vector2(pos.x-cell.x,pos.z-cell.z)
            if junction.length()<3500.:
                if p.storm_exposure==0.:
                    p.route_side=signf(junction.dot(Vector2(-p.course.z,p.course.x)))
                    if p.route_side==0.:p.route_side=p.hand
                p.storm_exposure=clampf(1.-junction.length()/3500.,0.,1.)
                dest+=p.course.cross(Vector3.UP)*p.route_side*p.storm_exposure*4200.
            else:p.storm_exposure=0.
        if p.chasing:
            # Follow an old point on the player's trail as in a racing game.
            # Normal terrain, edge and separation rules keep priority.
            dest=p.trail_point
            pace=lerpf(pace,clampf((p.patrol.last-p.patrol.prior).length()*5.+35.,95.,380.),.75) if p.patrol.seen else pace
            p.show_since=-1.
        if p.patrol.stage in [p.patrol.Stage.HOME,p.patrol.Stage.HOLD]:
            dest=p.patrol.aim
            pace*=.9
            p.show_since=-1.
        elif p.patrol.risk>.24:
            dest=pos+p.course*940.
            dest.y=_floor_at(dest)+8.
            margin=lerpf(75.,8.,p.patrol.risk)
            p.show_since=-1.
        # Keep low crossings away from the runway axis and the local circuit.
        for center:Vector3 in _homes:
            if absf(pos.x-center.x)<1600. and absf(pos.z-center.z)<2900.:
                margin=maxf(margin,730.)
                dest.y=maxf(dest.y,1000.)
        # Respond to a falling flight path early, before the next ridge.
        if p.pitch<-.1:margin+=-p.pitch*p.speed*1.1
    var distance := maxf(absf(pos.x),absf(pos.z))
    if distance>LIMIT-(230. if _styles else 0.): p.returning=true
    elif distance<27900.: p.returning=false
    if p.returning:
        # Turn inwards with enough space for the bank to build up.
        var edge_dir := pos/Vector3(distance,1.,distance)
        edge_dir.y=0.
        dest=pos-edge_dir*4000.
        pace=minf(pace,180.)
    p.pace=pace
    var dir := dest-pos
    dir.y=0.
    dir=dir.normalized()
    p.climb=clampf((dest.y-pos.y)/maxf(620.,p.speed*5.),-.34,.49)
    for q in _pilots:
        if q==p or q.down>=0.: continue
        if pos.distance_squared_to(q.node.position)<1600.*1600.:
            dir=_separate(p,dir,q.node.position,q.course*q.speed,310.*(p.comfort+.34*_cloud if _styles else 1.))
    # Only local avoidance sees the player. Routes are independent of them.
    dir=_separate(p,dir,_eye,_motion,370.*(p.comfort+.5*_cloud if _styles else 1.))
    if _styles and is_instance_valid(civil):
        dir=_separate(p,dir,civil.liner.position,civil.liner_velocity,480.)
    var safe := -.4
    var side := p.course.cross(Vector3.UP)
    for factor in [1.,2.8,5.,8.,11.]:
        var travel: float=p.speed*factor
        var look := pos+p.course.lerp(dir.normalized(),minf(.43,factor*.062)).normalized()*travel
        var elevation := _floor_at(look)
        if factor>3.:
            var right := _floor_at(look+side*travel*.42)
            var left := _floor_at(look-side*travel*.42)
            if elevation>pos.y+travel*.25 and not p.returning:
                dir+=side*clampf((left-right)/900.,-.34,.34)
        safe=maxf(safe,(elevation+margin-pos.y)/travel)
    p.climb=clampf(maxf(p.climb,safe),-.39,.86)
    var desired := atan2(dir.x,-dir.z)
    var limit: float=YAW_LIMIT[p.kind]
    if _styles and not p.returning:
        limit*=maxf(.74,(.92+p.skill*.09)*(1.-_cloud*.16))
    p.rate=clampf(angle_difference(p.yaw,desired)*1.23,-limit,limit)
    if _styles:
        if p.style==Role.SURVEY and absf(p.rate)<.04: p.rate*=.68
        if safe>.2:p.recover_until=_clock+3.4
        if not p.chasing and p.style==Role.SHOW and _clock>=p.show_at and p.show_since<0. and not p.returning and _cloud<.45 and _clock>p.recover_until and absf(p.rate)<.12 and pos.y-_floor_at(pos)>580.:
            p.figure=(p.complete_count+i)%4
            p.show_since=_clock
            p.show_at=_clock+_rng.randf_range(20.,36.)
        if p.show_since>=0.:
            var u:=(_clock-p.show_since)/6.
            if u>=1.:
                p.complete_count+=1
                p.show_since=-1.
            elif _clock>=p.recover_until and _cloud<.45 and not p.returning:
                p.rate*=.15
                if p.figure==2:
                    p.climb=maxf(safe,.52*sin(TAU*u))
                if p.figure==3:
                    p.climb=maxf(safe,.41*sin(TAU*u))
                    p.rate=sin(TAU*u)*.27*p.hand
                if p.figure==1:
                    p.climb=maxf(safe,.18*sin(TAU*u))
    if p.kind==2:p.pace=minf(p.pace,236./3.6)
    p.pace*=1.-.07*absf(p.rate)/limit

func tick(delta: float, player_pos: Vector3, player_vel: Vector3) -> void:
    _eye=player_pos
    _motion=player_vel
    _clock+=delta
    if _styles:
        _weather=clampi(_g.weather,0,9)
        _cloud=move_toward(_cloud,WEATHER[_weather],delta*.3)
        if is_instance_valid(civil):civil.tick(delta,player_pos,player_vel,_weather)
    var roll_alpha := 1.-exp(-delta*3.5)
    var pitch_alpha := 1.-exp(-delta*2.15)
    for i in _pilots.size():
        var p := _pilots[i]
        if p.down>=0.:
            _tumble(i,delta)
            continue
        p.stock.advance(delta)
        if _g and _g.get("rivals") and p.patrol.service(self,p,delta):continue
        if (i+_frame)%THINK_FRAMES==0:_think(i)
        var roll_target:=p.rate*2.77
        var climb_target:=atan(p.climb)
        var cruise:=p.pace
        if p.spar.total and _g and _g.get("sortie") and _g.sortie.live:
            var f:=p.spar
            var max_g:=4.3 if p.kind==2 else 6.2 if p.kind==0 else 7.5
            f.load_step(delta,1.+absf(p.rate)*p.speed/11.,max_g,p.bank)
            if f.pending() or f.bend_mask()!=p.node.get_meta("bent",0):_shed(p,i)
            roll_target=roll_target*f.response+f.roll_bias*(.39-.2*p.skill)
            climb_target=climb_target*f.lift-(1.-f.lift)*.095
            cruise*=clampf(1.-(f.wear[Spars.MOTOR]+f.wear[Spars.MOTOR+1])*.003,.53,1.)
        p.speed=move_toward(p.speed,cruise,delta*24.)
        p.bank=lerpf(p.bank,roll_target,roll_alpha)
        p.pitch=lerpf(p.pitch,climb_target,pitch_alpha)
        p.yaw=wrapf(p.yaw+delta*p.bank/2.77,-PI,PI)
        var horizontal := cos(p.pitch)
        p.course=Vector3(sin(p.yaw)*horizontal,sin(p.pitch),-cos(p.yaw)*horizontal)
        var pos := p.node.position+p.course*(p.speed*delta)
        pos.y=maxf(pos.y,_floor_at(pos)+lerpf(145.,6.,p.patrol.risk))
        var show_roll:=0.
        if _styles:
            if p.show_since>=0.:
                var u:=clampf((_clock-p.show_since)/6.,0.,1.)
                # Ease in and out of a wing salute, slow roll or climbing arc.
                if p.figure==0:show_roll=p.hand*.62*sin(u*TAU*2.)*sin(u*PI)
                if p.figure==1:show_roll=p.hand*TAU*smoothstep(.04,.96,u)
            if _weather in [6,7,8] and pos.y<4130.:
                show_roll+=sin(i+_clock*3.2)*_cloud*.047*(1.-p.skill*.63)
        p.node.transform=Transform3D(Basis.from_euler(Vector3(p.pitch,-p.yaw,-p.bank+show_roll)),pos)
    _frame+=1
